-- 069: M04a — Medições: novo fluxo de status, valor de execução e histórico
--
-- O que entra:
--   obras.valor_construcao_pci         valor da construção na PCI (novo campo; o terreno da PCI já é obras.valor_lote)
--   configuracoes pct_terreno_financiado   % do terreno que a Caixa financia (padrão 80, editável)
--   vw_obra_valor_execucao             cálculo do valor de execução, aberto passo a passo
--   fn_valor_esperado(obra, %)         previsão de uma medição (só previsão)
--   medicoes                           numero_pls, numero_laudo; status 'paga' vira 'liberada'
--   medicao_status_historico           toda mudança de status, com motivo
--   fn_mudar_status_medicao            muda o status com as regras (campos, 100%, motivo, avisos)
--   gatilhos de medicoes               guardam as regras também para quem grava direto (telas antigas)
--
-- Decisões de 28/12/2026 (Bruno) que valem aqui:
--  * "Paga" no sistema antigo = a Caixa depositou na conta do CLIENTE; passa a se chamar "liberada".
--    Fluxo novo: a_solicitar -> solicitada -> laudo_emitido -> liberada -> repassada
--    ("repassada" é sempre automática: nasce dos repasses, na 070).
--  * VALOR DE EXECUÇÃO (o que vai para a obra; é sobre ele que a Caixa calcula o % da medição):
--        valor de execução = valor financiado - (% do terreno financiado x valor do terreno na PCI) + subsídio
--    com % do terreno = 80 (configuracoes.pct_terreno_financiado). Exemplo: financiado 160.000, terreno 40.000,
--    subsídio 2.000 -> 160.000 - 32.000 + 2.000 = 130.000; medição de 30% -> 39.000 esperado.
--    Mapeamento nos campos da obra: financiado = obras.valor_financiamento, terreno da PCI = obras.valor_lote
--    ("Valor Terreno (Lote)" na ficha), subsídio = obras.valor_subsidio.
--  * O valor esperado é só PREVISÃO (quanto vai cair; fluxo de caixa). Ao liberar, o % liberado e o valor que
--    REALMENTE caiu são obrigatórios; o valor informado é o que vale para repasse, financeiro e relatórios.
--    Diferença acima de 2% só gera AVISO (esperado x informado). Nunca trava.
--  * Valor em branco (financiado, terreno ou subsídio; financiado e terreno 0 também contam como em branco) ou
--    % do terreno em branco: previsão e conferência ficam DESLIGADAS para a obra (view mostra o que falta).
--    Subsídio 0 é um valor válido (obra sem subsídio).
--  * Limite de 100% por obra: soma dos % liberados <= 100, e % solicitado + % liberado das outras <= 100. Bloqueia.
--  * Qualquer status pode voltar; voltar pede motivo (lista "medicao"; "Outro" exige observação). Não dá para
--    voltar uma medição que já tem repasse (exclua os repasses antes).
--  * 1ª medição da obra ao virar "solicitada": a função devolve o que falta de Alvará, CNO e SCPO (documentos
--    com exigido_primeira_medicao). SÓ AVISO, nunca trava.
--  * As 2 medições de TESTE do MOISÉS (PLS 02 e PLS 03, obra entregue) são APAGADAS (backup feito antes).
--  * Compatibilidade: a tela antiga que grava status 'paga' continua funcionando (o gatilho troca por 'liberada').
--  * Registros SEM workspace_id (restos de demonstração) são IGNORADOS no histórico e nas regras, mas o status
--    'paga' deles também vira 'liberada' (para o novo CHECK valer para todas as linhas).
--
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada.

-- ── 1. Campos e configuração ──────────────────────────────────────────────

alter table public.obras add column if not exists valor_construcao_pci numeric(14,2);

create or replace function public.seed_medicoes_padrao(p_workspace_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.configuracoes (workspace_id, chave, valor, descricao) values
    (p_workspace_id, 'pct_terreno_financiado', 80,
     'Percentual do valor do terreno (PCI) que a Caixa financia; é descontado do financiado para chegar ao valor de execução')
  on conflict (workspace_id, chave) do nothing;
end;
$$;

revoke all on function public.seed_medicoes_padrao(uuid) from public, anon, authenticated;

create or replace function public.trigger_seed_medicoes_padrao()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.seed_medicoes_padrao(new.id);
  return new;
end;
$$;

revoke all on function public.trigger_seed_medicoes_padrao() from public, anon, authenticated;

drop trigger if exists workspaces_seed_medicoes on public.workspaces;
create trigger workspaces_seed_medicoes
  after insert on public.workspaces
  for each row execute function public.trigger_seed_medicoes_padrao();

do $$
declare
  v_ws record;
begin
  for v_ws in select id from public.workspaces loop
    perform public.seed_medicoes_padrao(v_ws.id);
  end loop;
end;
$$;

-- ── 2. Valor de execução (cálculo aberto) ─────────────────────────────────

create or replace view public.vw_obra_valor_execucao with (security_invoker = true) as
select o.workspace_id,
       o.id                       as obra_id,
       o.valor_financiamento      as financiado,
       o.valor_lote               as terreno_pci,
       c.pct                      as pct_terreno,
       o.valor_subsidio           as subsidio,
       o.valor_construcao_pci,
       (coalesce(o.valor_financiamento, 0) > 0 and coalesce(o.valor_lote, 0) > 0
        and o.valor_subsidio is not null and c.pct is not null)                              as calculo_completo,
       case when coalesce(o.valor_financiamento, 0) > 0 and coalesce(o.valor_lote, 0) > 0
                 and o.valor_subsidio is not null and c.pct is not null
            then round(o.valor_lote * c.pct / 100, 2) end                                    as abatimento_terreno,
       case when coalesce(o.valor_financiamento, 0) > 0 and coalesce(o.valor_lote, 0) > 0
                 and o.valor_subsidio is not null and c.pct is not null
            then round(o.valor_financiamento - o.valor_lote * c.pct / 100 + o.valor_subsidio, 2) end as valor_execucao,
       array_remove(array[
         case when coalesce(o.valor_financiamento, 0) <= 0 then 'valor financiado' end,
         case when coalesce(o.valor_lote, 0) <= 0 then 'valor do terreno (PCI)' end,
         case when o.valor_subsidio is null then 'subsídio (pode ser 0)' end,
         case when c.pct is null then '% do terreno financiado (Configurações)' end
       ], null)                                                                              as faltando
  from public.obras o
 cross join lateral (select public.cfg('pct_terreno_financiado') as pct) c
 where o.workspace_id is not null;

-- Previsão de uma medição: % x valor de execução. Devolve NULL se faltar algum valor (previsão desligada).
create or replace function public.fn_valor_esperado(p_obra uuid, p_pct numeric)
returns numeric
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_ws uuid := public.get_my_workspace_id();
  v_ve numeric;
begin
  if v_ws is null or p_pct is null or not public.has_permission('obras', 'visualizar') then
    return null;
  end if;
  select e.valor_execucao into v_ve
    from public.vw_obra_valor_execucao e
   where e.obra_id = p_obra and e.workspace_id = v_ws;
  if v_ve is null then
    return null;
  end if;
  return round(p_pct * v_ve / 100, 2);
end;
$$;

revoke all on function public.fn_valor_esperado(uuid, numeric) from public, anon;
grant execute on function public.fn_valor_esperado(uuid, numeric) to authenticated, service_role;

-- ── 3. medicoes: campos, status novo e limpeza dos dados de teste ─────────

alter table public.medicoes
  add column if not exists numero_pls   text,
  add column if not exists numero_laudo text;

-- Remove qualquer CHECK antigo sobre status (o nome varia) antes de migrar os valores
do $$
declare
  r record;
begin
  for r in
    select c.conname
      from pg_constraint c
     where c.conrelid = 'public.medicoes'::regclass
       and c.contype = 'c'
       and pg_get_constraintdef(c.oid) ilike '%status%'
  loop
    execute format('alter table public.medicoes drop constraint %I', r.conname);
  end loop;
end;
$$;

-- "Paga" (a Caixa depositou ao cliente) -> "liberada"
update public.medicoes set status = 'liberada' where status = 'paga';

-- Número do PLS a partir do nome ("PLS 02")
update public.medicoes
   set numero_pls = btrim(nome)
 where numero_pls is null and nome ~* '^\s*PLS';

-- Dados de teste do MOISÉS (obra entregue): PLS 02 e PLS 03
delete from public.medicoes m
 using public.obras o, public.workspaces w
 where m.obra_id = o.id
   and o.workspace_id = w.id and w.nome = 'CONCRETIZE ENGENHARIA'
   and upper(btrim(o.cliente)) = 'MOISÉS'
   and btrim(m.nome) in ('PLS 02', 'PLS 03')
   and m.status = 'liberada';

alter table public.medicoes drop constraint if exists medicoes_status_check;
alter table public.medicoes add constraint medicoes_status_check
  check (status in ('a_solicitar', 'solicitada', 'laudo_emitido', 'liberada', 'repassada'));

-- ── 4. Histórico de status ────────────────────────────────────────────────

create table if not exists public.medicao_status_historico (
  id           bigint generated always as identity primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  medicao_id   uuid not null references public.medicoes(id) on delete cascade,
  de           text,
  para         text not null,
  motivo_id    bigint references public.motivos_retorno(id),
  observacao   text,
  usuario_id   uuid,
  em           timestamptz not null default now()
);
create index if not exists idx_medicao_status_hist on public.medicao_status_historico (medicao_id, em);

alter table public.medicao_status_historico enable row level security;

-- Só leitura para o usuário; a gravação é feita pelos gatilhos e funções (security definer).
drop policy if exists "medicao_status_historico_select" on public.medicao_status_historico;
create policy "medicao_status_historico_select" on public.medicao_status_historico
  for select to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('obras', 'visualizar'));

-- Histórico que já existia dentro da própria medição (coluna historico: [{data, status}])
insert into public.medicao_status_historico (workspace_id, medicao_id, de, para, em)
select o.workspace_id, m.id,
       lag(h.status) over (partition by m.id order by h.ord),
       h.status, h.em
  from public.medicoes m
  join public.obras o on o.id = m.obra_id and o.workspace_id is not null
 cross join lateral (
   select case t.e->>'status' when 'paga' then 'liberada' else t.e->>'status' end as status,
          coalesce((t.e->>'data')::timestamptz, m.created_at)                      as em,
          t.ord
     from jsonb_array_elements(coalesce(m.historico, '[]'::jsonb)) with ordinality as t(e, ord)
    where (t.e->>'status') in ('a_solicitar', 'solicitada', 'laudo_emitido', 'paga', 'liberada', 'repassada')
 ) h
 where not exists (select 1 from public.medicao_status_historico x where x.medicao_id = m.id);

-- Medição sem nenhum histórico ganha uma linha com o status atual
insert into public.medicao_status_historico (workspace_id, medicao_id, de, para, em)
select o.workspace_id, m.id, null, m.status, m.created_at
  from public.medicoes m
  join public.obras o on o.id = m.obra_id and o.workspace_id is not null
 where not exists (select 1 from public.medicao_status_historico x where x.medicao_id = m.id);

-- ── 5. Gatilhos de medicoes (valem também para quem grava direto) ─────────

create or replace function public.trg_medicao_antes()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_soma numeric;
begin
  -- tela antiga grava 'paga'
  if new.status = 'paga' then
    new.status := 'liberada';
  end if;

  -- "repassada" nasce só dos repasses (gatilho da 070 liga esta chave)
  if new.status = 'repassada'
     and (tg_op = 'INSERT' or old.status is distinct from 'repassada')
     and coalesce(current_setting('obraflow.repasse_auto', true), '') <> '1' then
    raise exception 'O status "Repassada" é automático: registre o repasse do cliente.';
  end if;

  -- limite de 100% por obra
  select coalesce(sum(m.pct_liberada), 0) into v_soma
    from public.medicoes m
   where m.obra_id = new.obra_id and m.id <> new.id and m.status in ('liberada', 'repassada');

  if new.status in ('liberada', 'repassada') and coalesce(new.pct_liberada, 0) > 0 then
    if v_soma + new.pct_liberada > 100.0001 then
      raise exception '%', 'A obra já tem ' || trim(to_char(v_soma, 'FM990.99')) || '% liberado; o máximo para esta medição é '
        || trim(to_char(greatest(100 - v_soma, 0), 'FM990.99')) || '%.';
    end if;
  elsif new.status in ('solicitada', 'laudo_emitido') and coalesce(new.pct_solicitada, 0) > 0 then
    if v_soma + new.pct_solicitada > 100.0001 then
      raise exception '%', 'A obra já tem ' || trim(to_char(v_soma, 'FM990.99')) || '% liberado; o máximo para solicitar é '
        || trim(to_char(greatest(100 - v_soma, 0), 'FM990.99')) || '%.';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists medicoes_regras_antes on public.medicoes;
create trigger medicoes_regras_antes
  before insert or update on public.medicoes
  for each row execute function public.trg_medicao_antes();

create or replace function public.trg_medicao_historico()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws uuid;
begin
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then
    return null;
  end if;
  select workspace_id into v_ws from public.obras where id = new.obra_id;
  if v_ws is null then
    return null;                                           -- órfã: ignora
  end if;
  insert into public.medicao_status_historico (workspace_id, medicao_id, de, para, motivo_id, observacao, usuario_id)
  values (v_ws, new.id, case when tg_op = 'UPDATE' then old.status end, new.status,
          nullif(current_setting('obraflow.motivo_id', true), '')::bigint,
          nullif(current_setting('obraflow.obs', true), ''),
          auth.uid());
  return null;
end;
$$;

drop trigger if exists medicoes_historico_status on public.medicoes;
create trigger medicoes_historico_status
  after insert or update of status on public.medicoes
  for each row execute function public.trg_medicao_historico();

-- ── 6. fn_mudar_status_medicao ────────────────────────────────────────────
-- p_dados (jsonb), campos usados conforme o status de destino:
--   solicitada:    pct_solicitada, data_envio_caixa
--   laudo_emitido: data_laudo, numero_laudo
--   liberada:      pct_liberada, valor_liberado, data_liberacao  (os três são obrigatórios)
-- Devolve {ok, mudou, avisos: {valor: {...}, documentos: [...]}}. Avisos nunca travam.

create or replace function public.fn_mudar_status_medicao(
  p_medicao uuid, p_status text, p_motivo bigint default null, p_obs text default null,
  p_dados jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws       uuid := public.get_my_workspace_id();
  v_hoje     date := public.hoje_br();
  m          public.medicoes%rowtype;
  o          public.obras%rowtype;
  v_ant      int;
  v_novo     int;
  v_mot      text;
  v_pct      numeric;
  v_val      numeric;
  v_dia      date;
  v_envio    date;
  v_laudo    date;
  v_esp      numeric;
  v_avisos   jsonb := '{}'::jsonb;
  v_docs     jsonb;
  v_primeira boolean;
begin
  if v_ws is null then
    raise exception 'Usuário sem workspace.' using errcode = '42501';
  end if;
  if not public.has_permission('obras', 'editar') then
    raise exception 'Você não tem permissão para alterar medições.' using errcode = '42501';
  end if;
  if p_status is null or p_status not in ('a_solicitar', 'solicitada', 'laudo_emitido', 'liberada', 'repassada') then
    raise exception 'Status de medição inválido: %.', p_status;
  end if;
  if p_status = 'repassada' then
    raise exception 'O status "Repassada" é automático: registre o repasse do cliente.';
  end if;

  select * into m from public.medicoes where id = p_medicao for update;
  if not found then
    raise exception 'Medição não encontrada.';
  end if;
  select * into o from public.obras where id = m.obra_id and workspace_id = v_ws;
  if not found then
    raise exception 'Medição não encontrada.';
  end if;
  if o.encerrada then
    raise exception 'Esta obra está encerrada.';
  end if;
  if m.status = p_status then
    return jsonb_build_object('ok', true, 'mudou', false, 'avisos', v_avisos);
  end if;

  v_ant  := case m.status when 'a_solicitar' then 1 when 'solicitada' then 2 when 'laudo_emitido' then 3
                          when 'liberada' then 4 when 'repassada' then 5 else 0 end;
  v_novo := case p_status when 'a_solicitar' then 1 when 'solicitada' then 2 when 'laudo_emitido' then 3
                          when 'liberada' then 4 else 0 end;

  -- voltar: não com repasse registrado; pede motivo
  if v_novo < v_ant then
    if exists (select 1 from public.recebimentos r where r.medicao_id = m.id and r.origem_tipo = 'medicao') then
      raise exception 'Esta medição já tem repasse registrado: exclua os repasses antes de voltar o status.';
    end if;
    if p_motivo is null then
      raise exception 'Informe o motivo para voltar o status da medição.';
    end if;
    select nome into v_mot from public.motivos_retorno
     where id = p_motivo and workspace_id = v_ws and contexto = 'medicao' and ativo;
    if not found then
      raise exception 'Motivo inválido para voltar o status da medição.';
    end if;
    if v_mot = 'Outro' and nullif(btrim(coalesce(p_obs, '')), '') is null then
      raise exception 'Descreva o motivo (Outro) na observação.';
    end if;
  end if;

  -- campos de cada status
  v_pct   := m.pct_solicitada;
  v_envio := m.data_envio_caixa;
  v_laudo := m.data_laudo;

  if p_status = 'solicitada' then
    v_pct   := coalesce(nullif(p_dados->>'pct_solicitada', '')::numeric, m.pct_solicitada);
    v_envio := coalesce(nullif(p_dados->>'data_envio_caixa', '')::date, m.data_envio_caixa, v_hoje);
    if v_pct is null or v_pct <= 0 or v_pct > 100 then
      raise exception 'Informe o percentual solicitado (entre 0 e 100).';
    end if;
    if v_envio > v_hoje then
      raise exception 'A data de envio à Caixa não pode ser futura.';
    end if;
  elsif p_status = 'laudo_emitido' then
    v_laudo := coalesce(nullif(p_dados->>'data_laudo', '')::date, m.data_laudo, v_hoje);
    if v_laudo > v_hoje then
      raise exception 'A data do laudo não pode ser futura.';
    end if;
  elsif p_status = 'liberada' then
    v_pct := coalesce(nullif(p_dados->>'pct_liberada', '')::numeric, m.pct_liberada);
    v_val := coalesce(nullif(p_dados->>'valor_liberado', '')::numeric, m.valor_liberado);
    v_dia := coalesce(nullif(p_dados->>'data_liberacao', '')::date, m.data_liberacao);
    if v_pct is null or v_pct <= 0 or v_pct > 100 then
      raise exception 'Informe o percentual liberado (entre 0 e 100).';
    end if;
    if v_val is null or v_val <= 0 then
      raise exception 'Informe o valor que realmente caiu na conta do cliente.';
    end if;
    if v_dia is null then
      raise exception 'Informe a data da liberação.';
    end if;
    if v_dia > v_hoje then
      raise exception 'A data da liberação não pode ser futura.';
    end if;
  end if;

  -- 1ª medição da obra? (para o aviso de documentos)
  v_primeira := p_status = 'solicitada' and m.status = 'a_solicitar'
                and not exists (select 1 from public.medicoes x
                                 where x.obra_id = m.obra_id and x.id <> m.id and x.status <> 'a_solicitar');

  perform set_config('obraflow.motivo_id', coalesce(p_motivo::text, ''), true);
  perform set_config('obraflow.obs', coalesce(btrim(p_obs), ''), true);

  update public.medicoes
     set status           = p_status,
         pct_solicitada   = case when p_status = 'solicitada' then v_pct else pct_solicitada end,
         data_envio_caixa = case when p_status = 'solicitada' then v_envio else data_envio_caixa end,
         data_laudo       = case when p_status = 'laudo_emitido' then v_laudo else data_laudo end,
         numero_laudo     = case when p_status = 'laudo_emitido'
                                 then coalesce(nullif(btrim(p_dados->>'numero_laudo'), ''), numero_laudo) else numero_laudo end,
         pct_liberada     = case when p_status = 'liberada' then v_pct when v_novo < 4 then null else pct_liberada end,
         valor_liberado   = case when p_status = 'liberada' then v_val when v_novo < 4 then null else valor_liberado end,
         data_liberacao   = case when p_status = 'liberada' then v_dia when v_novo < 4 then null else data_liberacao end
   where id = p_medicao;

  perform set_config('obraflow.motivo_id', '', true);
  perform set_config('obraflow.obs', '', true);

  -- AVISO: valor informado x esperado (só liberada; só se a previsão estiver ligada)
  if p_status = 'liberada' then
    v_esp := public.fn_valor_esperado(m.obra_id, v_pct);
    if v_esp is not null and v_esp > 0 and abs(v_val - v_esp) > 0.02 * v_esp then
      v_avisos := v_avisos || jsonb_build_object('valor', jsonb_build_object(
        'esperado', v_esp, 'informado', v_val, 'diferenca_pct', round((v_val - v_esp) / v_esp * 100, 2)));
    end if;
  end if;

  -- AVISO: documentos exigidos na 1ª medição (Alvará, CNO, SCPO) que ainda faltam
  if v_primeira then
    select jsonb_agg(jsonb_build_object('nome', d.nome, 'situacao', d.situacao) order by d.nome) into v_docs
      from public.fn_docs_situacao(null, m.obra_id) d
     where d.exigido_primeira_medicao and d.situacao <> 'enviado';
    if v_docs is not null then
      v_avisos := v_avisos || jsonb_build_object('documentos', v_docs);
    end if;
  end if;

  return jsonb_build_object('ok', true, 'mudou', true, 'avisos', v_avisos);
end;
$$;

revoke all on function public.fn_mudar_status_medicao(uuid, text, bigint, text, jsonb) from public, anon;
grant execute on function public.fn_mudar_status_medicao(uuid, text, bigint, text, jsonb) to authenticated, service_role;

-- ── 7. Conferência (é o resultado que aparece ao rodar) ───────────────────
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha), com os dados de 28/12/2026:
--   pct_terreno = 80, medicoes_da_concretize = 0 (as 2 de teste do MOISÉS foram apagadas),
--   medicoes_paga_restantes = 0, check_status = true, funcoes = 2, gatilhos = 2,
--   obras_em_execucao = 20, obras_em_execucao_sem_valores = 20 (ou menos, se você já preencheu valores)
-- (medicoes_orfas_ignoradas é só informativo: medições de obras sem workspace.)

select w.nome as workspace,
       (select c.valor from public.configuracoes c where c.workspace_id = w.id and c.chave = 'pct_terreno_financiado') as pct_terreno,
       (select count(*) from public.medicoes m join public.obras o on o.id = m.obra_id where o.workspace_id = w.id)       as medicoes_da_concretize,
       (select count(*) from public.medicoes m where m.status = 'paga')                                                  as medicoes_paga_restantes,
       exists (select 1 from pg_constraint where conname = 'medicoes_status_check')                                      as check_status,
       (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
         where n.nspname = 'public' and p.proname in ('fn_mudar_status_medicao', 'fn_valor_esperado'))                   as funcoes,
       (select count(*) from pg_trigger where tgname in ('medicoes_regras_antes', 'medicoes_historico_status'))          as gatilhos,
       (select count(*) from public.obras o where o.workspace_id = w.id and o.etapa = 'execucao')                        as obras_em_execucao,
       (select count(*) from public.vw_obra_valor_execucao e join public.obras o on o.id = e.obra_id
         where o.workspace_id = w.id and o.etapa = 'execucao' and not e.calculo_completo)                                 as obras_em_execucao_sem_valores,
       (select count(*) from public.medicoes m join public.obras o on o.id = m.obra_id and o.workspace_id is null)       as medicoes_orfas_ignoradas
  from public.workspaces w
 where w.nome = 'CONCRETIZE ENGENHARIA';

-- ── ROLLBACK (comentado) ──────────────────────────────────────────────────
-- drop function if exists public.fn_mudar_status_medicao(uuid, text, bigint, text, jsonb);
-- drop trigger if exists medicoes_historico_status on public.medicoes;
-- drop trigger if exists medicoes_regras_antes on public.medicoes;
-- drop function if exists public.trg_medicao_historico();
-- drop function if exists public.trg_medicao_antes();
-- drop table if exists public.medicao_status_historico;
-- alter table public.medicoes drop constraint if exists medicoes_status_check;
-- (os status 'liberada' voltam a 'paga' só se você quiser: update public.medicoes set status = 'paga' where status = 'liberada';)
-- drop function if exists public.fn_valor_esperado(uuid, numeric);
-- drop view if exists public.vw_obra_valor_execucao;
-- delete from public.configuracoes where chave = 'pct_terreno_financiado';
-- (as 2 medições de teste apagadas só voltam pelo backup)
