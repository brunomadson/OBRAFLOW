-- 070: M04b — Repasses do cliente, "A solicitar" calculado, início da Execução e views de medições
--
-- O que entra:
--   recebimentos (migration 048)   passa a ser o REPASSE do cliente: gatilhos criam/removem o lançamento de
--                                  entrada, validam a soma e levam a medição a "repassada" ou de volta a "liberada"
--   obra_etapa_historico.data_confirmada   marca as entradas em Execução vindas do lote importado
--   fn_confirmar_inicio_execucao   o usuário corrige a data de início da Execução
--   vw_execucao_data_a_confirmar   lista "confirmar data de início da Execução"
--   vw_medicao_saldo, vw_obra_medicao_resumo, vw_medicoes_a_solicitar, vw_medicoes_liberadas_sem_repasse
--   fn_medicoes_por_status(ini, fim)       contagem por status (pizza)
--   vw_financeiro_pendencias       ganha "liberadas sem repasse" (pendente desde a M05)
--
-- Decisões de 28/12/2026 (Bruno) que valem aqui:
--  * Só o REPASSE (o cliente transferiu para a empresa) é receita. A liberação da Caixa ao cliente não é.
--  * A tabela recebimentos é reaproveitada como repasse (em vez da medicao_repasses da especificação).
--    Categorias do lançamento mantidas da M05: "Medição Caixa" (repasse de medição) e "Adiantamento cliente"
--    (recursos próprios). O lançamento nasce "pago", na data do repasse, com rateio de 100% na obra.
--  * Compatível com a tela antiga: se quem insere já mandou o lancamento_id, o gatilho não cria outro.
--  * "A solicitar" calculado: obra em Execução, não pausada nem encerrada, com data de início da Execução
--    CONFIRMADA, sem 100% liberado, e (sem nenhuma medição há mais de N dias em Execução, ou última medição há
--    mais de N dias), com N = cfg('dias_alerta_medicao') (hoje 30; em branco desliga a regra).
--  * As entradas em Execução que vieram do lote importado (antes de 17/07/2026) NÃO geram alerta: ficam na lista
--    "confirmar data de início da Execução" para o Bruno corrigir (fn_confirmar_inicio_execucao).
--  * "Repassada" na contagem por status conta só as do período pedido (data do último repasse).
--
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada.

-- ── 1. recebimentos: conta bancária ───────────────────────────────────────

alter table public.recebimentos
  add column if not exists conta_bancaria_id uuid references public.contas_bancarias(id) on delete set null;

-- ── 2. Status da medição acompanha os repasses ────────────────────────────

create or replace function public.fn_status_medicao_pelos_repasses(p_medicao uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_m    public.medicoes%rowtype;
  v_soma numeric;
  v_novo text;
begin
  select * into v_m from public.medicoes where id = p_medicao;
  if not found or v_m.status not in ('liberada', 'repassada') then
    return;
  end if;
  select coalesce(sum(r.valor), 0) into v_soma
    from public.recebimentos r where r.medicao_id = p_medicao and r.origem_tipo = 'medicao';
  v_novo := case when v_soma > 0 and v_soma >= coalesce(v_m.valor_liberado, 0) - 0.01 then 'repassada' else 'liberada' end;
  if v_novo <> v_m.status then
    perform set_config('obraflow.repasse_auto', '1', true);
    perform set_config('obraflow.obs', case when v_novo = 'repassada' then 'Repasse completo' else 'Repasse excluído ou parcial' end, true);
    update public.medicoes set status = v_novo where id = p_medicao;
    perform set_config('obraflow.repasse_auto', '', true);
    perform set_config('obraflow.obs', '', true);
  end if;
end;
$$;

revoke all on function public.fn_status_medicao_pelos_repasses(uuid) from public, anon, authenticated;

-- ── 3. Gatilhos de recebimentos ───────────────────────────────────────────

create or replace function public.trg_recebimento_antes()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws   uuid;
  v_m    public.medicoes%rowtype;
  v_soma numeric;
  v_cat  text;
  v_desc text;
  v_lanc uuid;
begin
  select workspace_id into v_ws from public.obras where id = new.obra_id;
  if v_ws is null then
    return new;                                            -- obra órfã: não mexe
  end if;
  if new.workspace_id is null then
    new.workspace_id := v_ws;
  end if;

  if new.origem_tipo = 'medicao' then
    select * into v_m from public.medicoes where id = new.medicao_id for update;
    if not found or v_m.obra_id <> new.obra_id then
      raise exception 'A medição não pertence a esta obra.';
    end if;
    if v_m.status not in ('liberada', 'repassada') then
      raise exception 'Só dá para registrar repasse de uma medição liberada.';
    end if;
    select coalesce(sum(r.valor), 0) into v_soma
      from public.recebimentos r where r.medicao_id = new.medicao_id and r.origem_tipo = 'medicao';
    if v_soma + new.valor > coalesce(v_m.valor_liberado, 0) + 0.01 then
      raise exception '%', 'Repasse maior que o liberado: faltam apenas R$ '
        || to_char(greatest(coalesce(v_m.valor_liberado, 0) - v_soma, 0), 'FM999999990.00') || '.';
    end if;
  end if;

  -- Tela nova: o banco cria o lançamento. Tela antiga: já veio com o lancamento_id, não duplica.
  if new.lancamento_id is null then
    v_cat  := case new.origem_tipo when 'medicao' then 'Medição Caixa' else 'Adiantamento cliente' end;
    v_desc := case when new.origem_tipo = 'medicao'
                   then 'Repasse ' || coalesce(v_m.numero_pls, v_m.nome, 'da medição')
                   else 'Adiantamento do cliente' end;
    insert into public.lancamentos
      (workspace_id, tipo, categoria, grupo, descricao, valor, data, data_confirmacao, forma_pagamento,
       status_pagamento, obra_id, conta_bancaria_id, obs)
    values
      (v_ws, 'entrada', v_cat, 'Receita Obras', v_desc, new.valor, new.data,
       (new.data + time '12:00') at time zone 'America/Fortaleza', new.forma_pagamento,
       'pago', new.obra_id, new.conta_bancaria_id, new.obs)
    returning id into v_lanc;
    new.lancamento_id := v_lanc;
  end if;
  return new;
end;
$$;

create or replace function public.trg_recebimento_depois()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.lancamento_id is not null then
    update public.lancamentos
       set origem = 'repasse', origem_id = new.id
     where id = new.lancamento_id and origem = 'manual';
  end if;
  if new.origem_tipo = 'medicao' and new.medicao_id is not null then
    perform public.fn_status_medicao_pelos_repasses(new.medicao_id);
  end if;
  return null;
end;
$$;

create or replace function public.trg_recebimento_apos_excluir()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if old.lancamento_id is not null then
    delete from public.lancamentos where id = old.lancamento_id;
  end if;
  if old.origem_tipo = 'medicao' and old.medicao_id is not null then
    perform public.fn_status_medicao_pelos_repasses(old.medicao_id);
  end if;
  return null;
end;
$$;

-- Repasse não se edita: exclui e registra de novo (o lançamento e o status ficam coerentes)
create or replace function public.trg_recebimento_nao_editar()
returns trigger
language plpgsql
as $$
begin
  if new.valor is distinct from old.valor or new.medicao_id is distinct from old.medicao_id
     or new.obra_id is distinct from old.obra_id or new.origem_tipo is distinct from old.origem_tipo then
    raise exception 'Para corrigir um repasse, exclua e registre de novo.';
  end if;
  return new;
end;
$$;

drop trigger if exists recebimentos_antes_insert on public.recebimentos;
create trigger recebimentos_antes_insert
  before insert on public.recebimentos
  for each row execute function public.trg_recebimento_antes();

drop trigger if exists recebimentos_nao_editar on public.recebimentos;
create trigger recebimentos_nao_editar
  before update on public.recebimentos
  for each row execute function public.trg_recebimento_nao_editar();

drop trigger if exists recebimentos_depois_insert on public.recebimentos;
create trigger recebimentos_depois_insert
  after insert on public.recebimentos
  for each row execute function public.trg_recebimento_depois();

drop trigger if exists recebimentos_depois_delete on public.recebimentos;
create trigger recebimentos_depois_delete
  after delete on public.recebimentos
  for each row execute function public.trg_recebimento_apos_excluir();

-- ── 4. Data de início da Execução: confirmar ──────────────────────────────

do $$
begin
  if not exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'obra_etapa_historico' and column_name = 'data_confirmada') then
    alter table public.obra_etapa_historico add column data_confirmada boolean not null default true;
    -- Entradas em Execução vindas do lote importado (antes de 17/07/2026) não são datas reais
    update public.obra_etapa_historico
       set data_confirmada = false
     where etapa = 'execucao' and entrou_em < timestamptz '2026-07-17 00:00:00+00';
  end if;
end;
$$;

create or replace function public.fn_confirmar_inicio_execucao(p_obra uuid, p_data date)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws    uuid := public.get_my_workspace_id();
  v_o     public.obras%rowtype;
  v_h     public.obra_etapa_historico%rowtype;
  v_ant   timestamptz;
  v_novo  timestamptz;
begin
  if v_ws is null then
    raise exception 'Usuário sem workspace.' using errcode = '42501';
  end if;
  if not public.has_permission('obras', 'editar') then
    raise exception 'Você não tem permissão para alterar obras.' using errcode = '42501';
  end if;
  select * into v_o from public.obras where id = p_obra and workspace_id = v_ws;
  if not found then
    raise exception 'Obra não encontrada.';
  end if;
  if v_o.etapa <> 'execucao' then
    raise exception 'A obra não está em Execução.';
  end if;
  if p_data is null then
    raise exception 'Informe a data.';
  end if;
  if p_data > public.hoje_br() then
    raise exception 'A data não pode ser futura.';
  end if;
  select * into v_h from public.obra_etapa_historico
   where obra_id = p_obra and etapa = 'execucao' and saiu_em is null
   order by entrou_em desc limit 1;
  if not found then
    raise exception 'Não achei a passagem da obra por Execução.';
  end if;
  v_novo := public.fn_data_para_instante(p_data);
  select h.entrou_em into v_ant from public.obra_etapa_historico h
   where h.obra_id = p_obra and h.saiu_em = v_h.entrou_em order by h.id desc limit 1;
  if v_ant is not null and v_novo < v_ant then
    raise exception 'A data não pode ser anterior à entrada na etapa anterior (%).',
      to_char(v_ant at time zone 'America/Fortaleza', 'DD/MM/YYYY');
  end if;
  update public.obra_etapa_historico set saiu_em = v_novo where obra_id = p_obra and saiu_em = v_h.entrou_em;
  update public.obra_etapa_historico set entrou_em = v_novo, data_confirmada = true where id = v_h.id;
  perform public.fn_registrar_historico_obra(
    p_obra, 'confirmou o início da Execução em ' || to_char(p_data, 'DD/MM/YYYY') || '.', 'execucao');
  return jsonb_build_object('ok', true);
end;
$$;

revoke all on function public.fn_confirmar_inicio_execucao(uuid, date) from public, anon;
grant execute on function public.fn_confirmar_inicio_execucao(uuid, date) to authenticated, service_role;

-- ── 5. Views ──────────────────────────────────────────────────────────────

-- Saldo de cada medição: liberado, repassado e o que falta o cliente repassar
create or replace view public.vw_medicao_saldo with (security_invoker = true) as
select o.workspace_id,
       m.id                                              as medicao_id,
       m.obra_id,
       coalesce(m.numero_pls, m.nome)                    as numero,
       m.status,
       m.pct_solicitada,
       m.pct_liberada,
       e.valor_execucao,
       case when e.valor_execucao is not null and coalesce(m.pct_liberada, m.pct_solicitada) is not null
            then round(coalesce(m.pct_liberada, m.pct_solicitada) * e.valor_execucao / 100, 2) end as valor_esperado,
       m.valor_liberado,
       m.data_liberacao,
       coalesce(sum(r.valor), 0)                         as repassado,
       case when m.status in ('liberada', 'repassada')
            then coalesce(m.valor_liberado, 0) - coalesce(sum(r.valor), 0) else 0 end as a_receber,
       case when m.status = 'liberada' then public.hoje_br() - m.data_liberacao end     as dias_sem_repasse
  from public.medicoes m
  join public.obras o on o.id = m.obra_id and o.workspace_id is not null
  left join public.vw_obra_valor_execucao e on e.obra_id = o.id
  left join public.recebimentos r on r.medicao_id = m.id and r.origem_tipo = 'medicao'
 group by o.workspace_id, m.id, e.valor_execucao;

-- Liberadas em que o cliente ainda não repassou tudo
create or replace view public.vw_medicoes_liberadas_sem_repasse with (security_invoker = true) as
select s.workspace_id, s.medicao_id, s.obra_id, o.cliente, s.numero, s.valor_liberado, s.repassado, s.a_receber,
       s.data_liberacao, s.dias_sem_repasse
  from public.vw_medicao_saldo s
  join public.obras o on o.id = s.obra_id
 where s.status = 'liberada' and s.a_receber > 0.01;

-- Resumo por obra
create or replace view public.vw_obra_medicao_resumo with (security_invoker = true) as
select o.workspace_id,
       o.id                                                                                   as obra_id,
       coalesce(sum(m.pct_liberada) filter (where m.status in ('liberada', 'repassada')), 0)  as pct_liberado_acum,
       100 - coalesce(sum(m.pct_liberada) filter (where m.status in ('liberada', 'repassada')), 0) as saldo_a_medir,
       count(m.id)                                                                            as qtd_medicoes,
       max(coalesce(m.data_liberacao, m.data_envio_caixa)) filter (where m.status <> 'a_solicitar') as ultima_medicao_em,
       public.hoje_br() - max(coalesce(m.data_liberacao, m.data_envio_caixa)) filter (where m.status <> 'a_solicitar') as dias_sem_medicao,
       coalesce(sum(s.valor_liberado) filter (where m.status in ('liberada', 'repassada')), 0) as valor_liberado_total,
       coalesce(sum(s.repassado), 0)                                                          as repassado_total,
       coalesce(sum(s.a_receber), 0)                                                          as a_receber_total
  from public.obras o
  left join public.medicoes m on m.obra_id = o.id
  left join public.vw_medicao_saldo s on s.medicao_id = m.id
 where o.workspace_id is not null
 group by o.workspace_id, o.id;

-- Obras em Execução cuja data de início ainda precisa ser confirmada (não geram alerta de "a solicitar")
create or replace view public.vw_execucao_data_a_confirmar with (security_invoker = true) as
select o.workspace_id, o.id as obra_id, o.cliente,
       (h.entrou_em at time zone 'America/Fortaleza')::date as entrou_em
  from public.obras o
  join public.obra_etapa_historico h on h.obra_id = o.id and h.etapa = 'execucao' and h.saiu_em is null
 where o.workspace_id is not null and o.etapa = 'execucao' and not o.encerrada and not h.data_confirmada;

-- "A solicitar": medições gravadas nesse status + obras em Execução que estão há tempo sem medir
create or replace view public.vw_medicoes_a_solicitar with (security_invoker = true) as
select o.workspace_id, o.id as obra_id, o.cliente, null::uuid as medicao_id, 'automatica'::text as tipo,
       (public.hoje_br() - coalesce(u.ultima, x.entrada_dia))::int as dias,
       case when u.ultima is null
            then (public.hoje_br() - x.entrada_dia)::text || ' dias em execução, nenhuma medição'
            else 'última medição há ' || (public.hoje_br() - u.ultima)::text || ' dias' end as motivo
  from public.obras o
 cross join lateral (
   select (h.entrou_em at time zone 'America/Fortaleza')::date as entrada_dia, h.data_confirmada
     from public.obra_etapa_historico h
    where h.obra_id = o.id and h.etapa = 'execucao' and h.saiu_em is null
    order by h.entrou_em desc limit 1) x
 cross join lateral (
   select max(coalesce(m.data_liberacao, m.data_envio_caixa, m.created_at::date)) as ultima,
          coalesce(sum(m.pct_liberada) filter (where m.status in ('liberada', 'repassada')), 0) as pct
     from public.medicoes m
    where m.obra_id = o.id and m.status <> 'a_solicitar') u
 where o.workspace_id is not null and o.etapa = 'execucao' and not o.pausada and not o.encerrada
   and x.data_confirmada
   and u.pct < 100
   and public.cfg('dias_alerta_medicao') is not null
   and (public.hoje_br() - coalesce(u.ultima, x.entrada_dia)) > public.cfg('dias_alerta_medicao')
union all
select o.workspace_id, o.id, o.cliente, m.id, 'gravada'::text, null::int,
       coalesce(m.numero_pls, m.nome, 'Medição') || ' registrada como "a solicitar"'
  from public.medicoes m
  join public.obras o on o.id = m.obra_id and o.workspace_id is not null
 where m.status = 'a_solicitar' and not o.encerrada;

-- Contagem por status (pizza). "Repassada" só conta as do período (data do último repasse).
create or replace function public.fn_medicoes_por_status(p_ini date, p_fim date)
returns table (status text, qtd bigint)
language sql
stable
set search_path = public
as $$
  with ws as (select public.get_my_workspace_id() as id),
  gravadas as (
    select count(*) as n from public.medicoes m
      join public.obras o on o.id = m.obra_id join ws on o.workspace_id = ws.id
     where m.status = 'a_solicitar'),
  calculadas as (
    select count(distinct v.obra_id) as n from public.vw_medicoes_a_solicitar v join ws on v.workspace_id = ws.id
     where v.tipo = 'automatica'
       and not exists (select 1 from public.medicoes m where m.obra_id = v.obra_id and m.status = 'a_solicitar'))
  select 'a_solicitar'::text, ((select n from gravadas) + (select n from calculadas))::bigint
  union all
  select m.status, count(*)::bigint
    from public.medicoes m join public.obras o on o.id = m.obra_id join ws on o.workspace_id = ws.id
   where m.status in ('solicitada', 'laudo_emitido', 'liberada')
   group by m.status
  union all
  select 'repassada'::text, count(*)::bigint
    from public.medicoes m join public.obras o on o.id = m.obra_id join ws on o.workspace_id = ws.id
   where m.status = 'repassada'
     and (select max(r.data) from public.recebimentos r where r.medicao_id = m.id and r.origem_tipo = 'medicao')
         between p_ini and p_fim
$$;

revoke all on function public.fn_medicoes_por_status(date, date) from public, anon;
grant execute on function public.fn_medicoes_por_status(date, date) to authenticated, service_role;

-- Pendências do financeiro: ganha "liberadas sem repasse" (as 4 primeiras colunas não mudam)
create or replace view public.vw_financeiro_pendencias with (security_invoker = true) as
select x.workspace_id,
       count(*) filter (where x.sem_categoria)                           as sem_categoria_qtd,
       coalesce(sum(x.valor) filter (where x.sem_categoria), 0)          as sem_categoria_valor,
       count(*) filter (where x.sem_obra)                                as sem_obra_qtd,
       coalesce(sum(x.valor) filter (where x.sem_obra), 0)               as sem_obra_valor,
       (select count(*) from public.vw_medicoes_liberadas_sem_repasse v
         where v.workspace_id = x.workspace_id)                          as liberadas_sem_repasse_qtd,
       (select coalesce(sum(v.a_receber), 0) from public.vw_medicoes_liberadas_sem_repasse v
         where v.workspace_id = x.workspace_id)                          as liberadas_sem_repasse_valor
  from (
    select l.workspace_id,
           l.valor,
           coalesce(c.pendente, true) as sem_categoria,
           not exists (select 1 from public.lancamento_obras r where r.lancamento_id = l.id) as sem_obra
      from public.lancamentos l
      left join public.categorias c on c.id = l.categoria_id
     where l.servico_id is null
       and l.origem = 'manual'
       and l.workspace_id is not null
  ) x
 group by x.workspace_id;

-- ── 6. Conferência (é o resultado que aparece ao rodar) ───────────────────
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha), com os dados de 28/12/2026:
--   gatilhos_recebimentos = 4, execucao_data_a_confirmar = 10, obras_em_execucao = 20,
--   views = 5, funcoes = 3, coluna_conta = true, coluna_data_confirmada = true
-- (a_solicitar_agora e as medições variam com o tempo: não entram na conferência)

select w.nome as workspace,
       (select count(*) from pg_trigger where tgname in ('recebimentos_antes_insert', 'recebimentos_nao_editar',
                                                         'recebimentos_depois_insert', 'recebimentos_depois_delete')) as gatilhos_recebimentos,
       (select count(*) from public.vw_execucao_data_a_confirmar v where v.workspace_id = w.id)                       as execucao_data_a_confirmar,
       (select count(*) from public.obras o where o.workspace_id = w.id and o.etapa = 'execucao')                     as obras_em_execucao,
       (select count(*) from pg_views where schemaname = 'public'
         and viewname in ('vw_medicao_saldo', 'vw_obra_medicao_resumo', 'vw_medicoes_a_solicitar',
                          'vw_medicoes_liberadas_sem_repasse', 'vw_execucao_data_a_confirmar'))                        as views,
       (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
         where n.nspname = 'public' and p.proname in ('fn_confirmar_inicio_execucao', 'fn_medicoes_por_status',
                                                     'fn_status_medicao_pelos_repasses'))                              as funcoes,
       exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'recebimentos'
                and column_name = 'conta_bancaria_id')                                                                as coluna_conta,
       exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'obra_etapa_historico'
                and column_name = 'data_confirmada')                                                                  as coluna_data_confirmada
  from public.workspaces w
 where w.nome = 'CONCRETIZE ENGENHARIA';

-- ── ROLLBACK (comentado) ──────────────────────────────────────────────────
-- drop trigger if exists recebimentos_depois_delete on public.recebimentos;
-- drop trigger if exists recebimentos_depois_insert on public.recebimentos;
-- drop trigger if exists recebimentos_nao_editar on public.recebimentos;
-- drop trigger if exists recebimentos_antes_insert on public.recebimentos;
-- drop function if exists public.trg_recebimento_nao_editar(), public.trg_recebimento_apos_excluir(),
--   public.trg_recebimento_depois(), public.trg_recebimento_antes();
-- drop function if exists public.fn_status_medicao_pelos_repasses(uuid);
-- drop function if exists public.fn_confirmar_inicio_execucao(uuid, date);
-- drop function if exists public.fn_medicoes_por_status(date, date);
-- drop view if exists public.vw_obra_medicao_resumo, public.vw_medicoes_a_solicitar,
--   public.vw_medicoes_liberadas_sem_repasse, public.vw_medicao_saldo, public.vw_execucao_data_a_confirmar;
-- Para voltar vw_financeiro_pendencias: rode de novo a definição da migration 062.
-- alter table public.obra_etapa_historico drop column if exists data_confirmada;
-- alter table public.recebimentos drop column if exists conta_bancaria_id;
