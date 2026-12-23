-- 063: M02 — Obras: Pausar, Encerrar, Reativar e histórico de etapas (redesign, fase 4)
--
-- O que entra:
--   obras                   colunas novas: pausa, encerramento, reativação,
--                           valor_fgts, data_entrega, composicao_inconsistente
--   obra_etapa_historico    toda passagem por etapa (entrou/saiu, avanço/retorno, motivo)
--   obra_pausas             cada pausa (início, fim, motivo, previsão)
--   fn_mudar_etapa_obra, fn_pausar_obra, fn_retomar_obra, fn_prorrogar_pausa,
--   fn_encerrar_obra, fn_reativar_obra
--   vw_obra_tempo_etapa, vw_obra_status, vw_etapas_stats,
--   vw_obra_cadastro_incompleto, vw_encerradas_por_motivo
--
-- Decisões de 23-24/12/2026 que valem aqui:
--  * "Stand By" deixa de ser etapa: vira PAUSAR (fica na etapa atual), ENCERRAR
--    (desistiu ou cancelado) e REATIVAR (abre um lead novo em Simulação).
--  * As 4 obras em Stand By são convertidas SEM inventar nada: MARIA SIBELLE ->
--    pausada (projeto); CLEMILTON e FERNANDA BRUNA -> desistiu (etapa guardada
--    conformidade); ELLEN THAYNA -> desistiu (eng_caixa). Motivo, detalhe e datas
--    ficam EM BRANCO e aparecem em vw_obra_cadastro_incompleto para o Bruno preencher.
--  * Histórico de etapas a partir do obra_log (linhas repetidas em seguida são
--    juntadas; "stand_by" não é etapa). Obras sem log recebem uma linha "inicio".
--    Atenção: parte das datas do obra_log é a da IMPORTAÇÃO EM LOTE (16/07/2026).
--  * data_entrega: preenchida pelo obra_log SÓ quando o registro NÃO é da
--    importação em lote de 16/07/2026 (essa não é a data real de entrega). O resto
--    fica em branco, na lista de pendências. As datas preenchidas são a do primeiro
--    registro de "entregue" no sistema (horário de Brasília), não necessariamente
--    a da entrega física: confira.
--  * Registros SEM workspace_id (restos de demonstração) são IGNORADOS.
--  * recursos_proprios continua informado; composicao_inconsistente só avisa.
--
-- Compatibilidade com as telas atuais (até serem refeitas):
--  * Quem ainda grava obras.etapa direto continua funcionando: o histórico é
--    mantido por gatilho e o botão antigo "Stand By" (que grava etapa = 'stand_by')
--    vira uma pausa sem motivo.
--  * A conferência de documentos faltando ao avançar etapa entra na M03
--    (fn_mudar_etapa_obra ganhará a checagem; o parâmetro p_forcar já existe).
--  * vw_obra_status é uma versão provisória: a regra de "em risco" por prazo +
--    físico liberado depende da M04 (medições).
--
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada.

-- ── 1. Colunas novas em obras ─────────────────────────────────────────────

alter table public.obras
  add column if not exists pausada                boolean not null default false,
  add column if not exists pausada_desde          timestamptz,
  add column if not exists motivo_pausa_id        bigint references public.motivos_retorno(id),
  add column if not exists detalhe_pausa          text,
  add column if not exists previsao_retomada      date,
  add column if not exists encerrada              boolean not null default false,
  add column if not exists encerrada_em           timestamptz,
  add column if not exists encerramento_tipo      text,
  add column if not exists motivo_encerramento_id bigint references public.motivos_retorno(id),
  add column if not exists detalhe_encerramento   text,
  add column if not exists lembrar_em             date,
  add column if not exists etapa_guardada         text,
  add column if not exists reativada_em           timestamptz,
  add column if not exists reativado_lead_id      uuid references public.leads(id) on delete set null,
  add column if not exists valor_fgts             numeric(14,2) not null default 0,
  add column if not exists data_entrega           date;

alter table public.obras drop constraint if exists obras_encerramento_tipo_check;
alter table public.obras add constraint obras_encerramento_tipo_check
  check (encerramento_tipo is null or encerramento_tipo in ('desistiu','cancelado'));
alter table public.obras drop constraint if exists obras_pausada_encerrada_check;
alter table public.obras add constraint obras_pausada_encerrada_check
  check (not (pausada and encerrada));
alter table public.obras drop constraint if exists obras_lembrar_em_check;
alter table public.obras add constraint obras_lembrar_em_check
  check (lembrar_em is null or encerramento_tipo = 'desistiu');

-- Aviso (não bloqueia): Financiado + Recursos próprios + Subsídio + FGTS diferente
-- do Valor de venda, com a mesma tolerância de R$ 1 da tela atual.
alter table public.obras
  add column if not exists composicao_inconsistente boolean generated always as (
    coalesce(valor_venda, 0) > 0
    and abs(  coalesce(valor_financiamento, 0) + coalesce(recursos_proprios, 0)
            + coalesce(valor_subsidio, 0) + coalesce(valor_fgts, 0)
            - coalesce(valor_venda, 0)) > 1
  ) stored;

-- ── 2. obra_etapa_historico e obra_pausas ─────────────────────────────────

create table if not exists public.obra_etapa_historico (
  id           bigint generated always as identity primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  obra_id      uuid not null references public.obras(id) on delete cascade,
  etapa        text not null,
  entrou_em    timestamptz not null default now(),
  saiu_em      timestamptz,
  direcao      text not null default 'avanco' check (direcao in ('inicio','avanco','retorno')),
  motivo_id    bigint references public.motivos_retorno(id),
  observacao   text,
  usuario_id   uuid,
  created_at   timestamptz not null default now()
);
create index if not exists idx_obra_etapa_hist_obra on public.obra_etapa_historico (obra_id, entrou_em);
create unique index if not exists obra_etapa_hist_uma_aberta
  on public.obra_etapa_historico (obra_id) where saiu_em is null;

create table if not exists public.obra_pausas (
  id               bigint generated always as identity primary key,
  workspace_id     uuid not null references public.workspaces(id) on delete cascade,
  obra_id          uuid not null references public.obras(id) on delete cascade,
  inicio           timestamptz not null,
  fim              timestamptz,
  motivo_id        bigint references public.motivos_retorno(id),
  detalhe          text,
  previsao_retomada date,
  criado_por       uuid,
  created_at       timestamptz not null default now()
);
create index if not exists idx_obra_pausas_obra on public.obra_pausas (obra_id, inicio);
create unique index if not exists obra_pausas_uma_aberta on public.obra_pausas (obra_id) where fim is null;

alter table public.obra_etapa_historico enable row level security;
alter table public.obra_pausas          enable row level security;

-- Só leitura para o usuário; a gravação é feita pelos gatilhos e funções (security definer).
drop policy if exists "obra_etapa_historico_select" on public.obra_etapa_historico;
create policy "obra_etapa_historico_select" on public.obra_etapa_historico
  for select to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('obras', 'visualizar'));
drop policy if exists "obra_pausas_select" on public.obra_pausas;
create policy "obra_pausas_select" on public.obra_pausas
  for select to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('obras', 'visualizar'));

-- ── 3. Migração dos dados existentes ──────────────────────────────────────
-- (antes dos gatilhos da seção 4, para não dispará-los. Só obras COM workspace.)

-- 3.1 As 4 obras em "Stand By" (decisão de 23/12/2026). Só troca o estado e
--     devolve a etapa; motivo, detalhe e datas NÃO são preenchidos.
--     O gatilho do obra_log é desligado só aqui, para não registrar "volta de etapa".
alter table public.obras disable trigger obras_log_etapa;

update public.obras o
   set etapa             = m.etapa_alvo,
       pausada           = m.pausar,
       encerrada         = not m.pausar,
       encerramento_tipo = case when m.pausar then null else 'desistiu' end,
       etapa_guardada    = case when m.pausar then null else m.etapa_alvo end
  from (values
         ('MARIA SIBELLE',  'projeto',      true),
         ('CLEMILTON',      'conformidade', false),
         ('ELLEN THAYNA',   'eng_caixa',    false),
         ('FERNANDA BRUNA', 'conformidade', false)
       ) as m(nome, etapa_alvo, pausar)
 where o.etapa = 'stand_by'
   and o.workspace_id is not null
   and upper(btrim(o.cliente)) = m.nome;

alter table public.obras enable trigger obras_log_etapa;

-- 3.2 Histórico de etapas a partir do obra_log: linhas repetidas em seguida viram
--     uma só; "stand_by" não conta; a última passagem fica aberta (etapa atual).
insert into public.obra_etapa_historico (workspace_id, obra_id, etapa, entrou_em, saiu_em, direcao, usuario_id)
select p.workspace_id, p.obra_id, p.etapa, p.created_at, p.saiu,
       case when p.n = 1 then 'inicio'
            when coalesce(eo.ordem, 0) < coalesce(ea.ordem, 0) then 'retorno'
            else 'avanco' end,
       p.user_id
  from (
    select c.*,
           row_number() over w as n,
           lag(c.etapa)  over w as etapa_ant,
           lead(c.created_at) over w as saiu
      from (
        select o.workspace_id, l.obra_id, l.etapa, l.created_at, l.id, l.user_id,
               lag(l.etapa) over (partition by l.obra_id order by l.created_at, l.id) as ant
          from public.obra_log l
          join public.obras o on o.id = l.obra_id
         where o.workspace_id is not null
           and l.etapa <> 'stand_by'
           and not exists (select 1 from public.obra_etapa_historico h where h.obra_id = l.obra_id)
      ) c
     where c.ant is distinct from c.etapa
    window w as (partition by c.obra_id order by c.created_at, c.id)
  ) p
  left join public.etapas_obra eo on eo.workspace_id = p.workspace_id and eo.slug = p.etapa
  left join public.etapas_obra ea on ea.workspace_id = p.workspace_id and ea.slug = p.etapa_ant;

-- 3.3 Obras sem nenhuma passagem (sem log, ou só com log de stand_by): uma linha
--     "inicio" na etapa atual, com a data de criação da obra. O histórico dessas
--     começa de verdade a partir de agora (decisão R2).
insert into public.obra_etapa_historico (workspace_id, obra_id, etapa, entrou_em, direcao)
select o.workspace_id, o.id, o.etapa, o.created_at, 'inicio'
  from public.obras o
 where o.workspace_id is not null
   and o.etapa <> 'stand_by'
   and not exists (select 1 from public.obra_etapa_historico h where h.obra_id = o.id);

-- 3.4 data_entrega pelo obra_log, mas SÓ quando o registro não é da importação em
--     lote. O lote foi feito em 16/07/2026 entre 02:39 e 13:56 (UTC); tudo antes de
--     17/07/2026 (UTC) é o dia em que a obra entrou no sistema, não o da entrega.
--     Essas ficam em branco para preenchimento (lista de pendências).
update public.obras o
   set data_entrega = (x.primeiro at time zone 'America/Fortaleza')::date
  from (
    select l.obra_id, min(l.created_at) as primeiro
      from public.obra_log l
     where l.etapa = 'entregue'
     group by l.obra_id
  ) x
 where o.id = x.obra_id
   and o.workspace_id is not null
   and o.etapa = 'entregue'
   and o.data_entrega is null
   and x.primeiro >= timestamptz '2026-07-17 00:00:00+00';

-- ── 4. Gatilhos em obras ──────────────────────────────────────────────────

create or replace function public.trg_obra_antes()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Botão antigo "Stand By" (grava etapa = 'stand_by') vira uma pausa na etapa atual.
  if tg_op = 'UPDATE' and new.etapa = 'stand_by' and old.etapa is distinct from 'stand_by' then
    new.etapa := old.etapa;
    if not coalesce(old.pausada, false) and not coalesce(old.encerrada, false) then
      new.pausada := true;
    end if;
  end if;

  -- Entrou em Entregue sem data de entrega: vale hoje (horário de Brasília).
  if tg_op = 'UPDATE' and new.etapa = 'entregue' and new.etapa is distinct from old.etapa
     and new.data_entrega is null then
    new.data_entrega := public.hoje_br();
  end if;

  -- Início da pausa / do encerramento.
  if new.pausada and (tg_op = 'INSERT' or not coalesce(old.pausada, false)) and new.pausada_desde is null then
    new.pausada_desde := now();
  end if;
  if new.encerrada then
    new.pausada := false;
    if (tg_op = 'INSERT' or not coalesce(old.encerrada, false)) and new.encerrada_em is null then
      new.encerrada_em := now();
    end if;
  end if;

  return new;
end;
$$;

-- Histórico de etapas: toda mudança de etapa fecha a passagem aberta e abre outra.
-- Motivo e observação (opcionais) chegam por fn_mudar_etapa_obra.
create or replace function public.trg_obra_historico()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ordem_novo  smallint;
  v_ordem_antes smallint;
begin
  if new.workspace_id is null then
    return null;                                           -- órfã: ignora
  end if;
  if tg_op = 'INSERT' then
    insert into public.obra_etapa_historico (workspace_id, obra_id, etapa, direcao, usuario_id)
    values (new.workspace_id, new.id, new.etapa, 'inicio', auth.uid());
    return null;
  end if;
  if new.etapa is not distinct from old.etapa then
    return null;
  end if;

  select ordem into v_ordem_novo  from public.etapas_obra where workspace_id = new.workspace_id and slug = new.etapa;
  select ordem into v_ordem_antes from public.etapas_obra where workspace_id = new.workspace_id and slug = old.etapa;

  update public.obra_etapa_historico set saiu_em = now() where obra_id = new.id and saiu_em is null;
  insert into public.obra_etapa_historico (workspace_id, obra_id, etapa, direcao, motivo_id, observacao, usuario_id)
  values (new.workspace_id, new.id, new.etapa,
          case when coalesce(v_ordem_novo, 0) < coalesce(v_ordem_antes, 0) then 'retorno' else 'avanco' end,
          nullif(current_setting('obraflow.motivo_id', true), '')::bigint,
          nullif(current_setting('obraflow.obs', true), ''),
          auth.uid());
  return null;
end;
$$;

-- Registro das pausas: abre ao pausar, fecha ao retomar (ou ao encerrar).
create or replace function public.trg_obra_pausa_registro()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.workspace_id is null then
    return null;
  end if;
  if new.pausada and not coalesce(old.pausada, false) then
    insert into public.obra_pausas (workspace_id, obra_id, inicio, motivo_id, detalhe, previsao_retomada, criado_por)
    values (new.workspace_id, new.id, coalesce(new.pausada_desde, now()), new.motivo_pausa_id,
            new.detalhe_pausa, new.previsao_retomada, auth.uid())
    on conflict do nothing;
  elsif not new.pausada and coalesce(old.pausada, false) then
    update public.obra_pausas set fim = now() where obra_id = new.id and fim is null;
  end if;
  return null;
end;
$$;

drop trigger if exists obras_compat_antes on public.obras;
create trigger obras_compat_antes
  before insert or update on public.obras
  for each row execute function public.trg_obra_antes();

drop trigger if exists obras_historico_etapa on public.obras;
create trigger obras_historico_etapa
  after insert or update of etapa on public.obras
  for each row execute function public.trg_obra_historico();

drop trigger if exists obras_pausa_registro on public.obras;
create trigger obras_pausa_registro
  after update of pausada on public.obras
  for each row execute function public.trg_obra_pausa_registro();

-- ── 5. Funções (a tela nova usa estas; todas conferem a permissão em Obras) ─

create or replace function public.fn_registrar_historico_obra(p_obra uuid, p_acao text, p_etapa text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws   uuid;
  v_lead uuid;
  v_nome text;
begin
  select workspace_id, lead_id into v_ws, v_lead from public.obras where id = p_obra;
  select nome into v_nome from public.profiles where id = auth.uid();
  insert into public.historico (obra_id, lead_id, tipo, acao, usuario_id, usuario_nome, setor, etapa, workspace_id)
  values (p_obra, v_lead, 'obras', p_acao,
          (select id from public.profiles where id = auth.uid()),
          coalesce(v_nome, 'Sistema'), 'obras', p_etapa, v_ws);
end;
$$;

revoke all on function public.fn_registrar_historico_obra(uuid, text, text) from public, anon, authenticated;

-- Mudar de etapa (avançar ou voltar) com motivo opcional. Nunca bloqueia voltar.
-- (M03 acrescentará a conferência de documentos faltando; p_forcar já existe.)
create or replace function public.fn_mudar_etapa_obra(
  p_obra uuid, p_etapa text, p_motivo bigint default null, p_obs text default null, p_forcar boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws  uuid := public.get_my_workspace_id();
  v_o   public.obras%rowtype;
  v_dir text;
begin
  if v_ws is null then
    raise exception 'Usuário sem workspace.' using errcode = '42501';
  end if;
  if not public.has_permission('obras', 'editar') then
    raise exception 'Você não tem permissão para alterar obras.' using errcode = '42501';
  end if;
  select * into v_o from public.obras where id = p_obra and workspace_id = v_ws for update;
  if not found then
    raise exception 'Obra não encontrada.';
  end if;
  if v_o.encerrada then
    raise exception 'Esta obra está encerrada. Reative antes de mudar de etapa.';
  end if;
  if not exists (select 1 from public.etapas_obra where workspace_id = v_ws and slug = p_etapa) then
    raise exception 'Etapa inválida: %.', p_etapa;
  end if;
  if p_motivo is not null
     and not exists (select 1 from public.motivos_retorno
                      where id = p_motivo and workspace_id = v_ws and contexto = 'obra') then
    raise exception 'Motivo inválido para mudança de etapa.';
  end if;
  if v_o.etapa = p_etapa then
    return jsonb_build_object('ok', true, 'mudou', false);
  end if;

  perform set_config('obraflow.motivo_id', coalesce(p_motivo::text, ''), true);
  perform set_config('obraflow.obs', coalesce(btrim(p_obs), ''), true);
  update public.obras set etapa = p_etapa where id = p_obra;
  perform set_config('obraflow.motivo_id', '', true);
  perform set_config('obraflow.obs', '', true);

  select direcao into v_dir from public.obra_etapa_historico
   where obra_id = p_obra order by entrou_em desc, id desc limit 1;
  return jsonb_build_object('ok', true, 'mudou', true, 'direcao', v_dir);
end;
$$;

create or replace function public.fn_pausar_obra(
  p_obra uuid, p_motivo bigint, p_detalhe text default null, p_previsao date default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws  uuid := public.get_my_workspace_id();
  v_o   public.obras%rowtype;
  v_mot text;
begin
  if v_ws is null then
    raise exception 'Usuário sem workspace.' using errcode = '42501';
  end if;
  if not public.has_permission('obras', 'editar') then
    raise exception 'Você não tem permissão para alterar obras.' using errcode = '42501';
  end if;
  select * into v_o from public.obras where id = p_obra and workspace_id = v_ws for update;
  if not found then
    raise exception 'Obra não encontrada.';
  end if;
  if v_o.encerrada then
    raise exception 'Esta obra está encerrada. Reative antes de pausar.';
  end if;
  if v_o.pausada then
    raise exception 'A obra já está pausada.';
  end if;
  select nome into v_mot from public.motivos_retorno
   where id = p_motivo and workspace_id = v_ws and contexto = 'pausa' and ativo;
  if not found then
    raise exception 'Escolha o motivo da pausa.';
  end if;
  if p_previsao is not null and p_previsao < public.hoje_br() then
    raise exception 'A previsão para retomar não pode ser no passado.';
  end if;

  update public.obras
     set pausada = true, pausada_desde = now(), motivo_pausa_id = p_motivo,
         detalhe_pausa = nullif(btrim(p_detalhe), ''), previsao_retomada = p_previsao
   where id = p_obra;
  perform public.fn_registrar_historico_obra(p_obra, 'pausou o processo (motivo: ' || v_mot || ').', v_o.etapa);
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.fn_retomar_obra(p_obra uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws uuid := public.get_my_workspace_id();
  v_o  public.obras%rowtype;
begin
  if v_ws is null then
    raise exception 'Usuário sem workspace.' using errcode = '42501';
  end if;
  if not public.has_permission('obras', 'editar') then
    raise exception 'Você não tem permissão para alterar obras.' using errcode = '42501';
  end if;
  select * into v_o from public.obras where id = p_obra and workspace_id = v_ws for update;
  if not found then
    raise exception 'Obra não encontrada.';
  end if;
  if not v_o.pausada then
    raise exception 'A obra não está pausada.';
  end if;

  update public.obras
     set pausada = false, pausada_desde = null, motivo_pausa_id = null,
         detalhe_pausa = null, previsao_retomada = null
   where id = p_obra;
  perform public.fn_registrar_historico_obra(p_obra, 'retomou o processo.', v_o.etapa);
  return jsonb_build_object('ok', true);
end;
$$;

-- "Retomar ou prorrogar": nova previsão para retomar.
create or replace function public.fn_prorrogar_pausa(p_obra uuid, p_nova_previsao date)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws uuid := public.get_my_workspace_id();
  v_o  public.obras%rowtype;
begin
  if v_ws is null then
    raise exception 'Usuário sem workspace.' using errcode = '42501';
  end if;
  if not public.has_permission('obras', 'editar') then
    raise exception 'Você não tem permissão para alterar obras.' using errcode = '42501';
  end if;
  select * into v_o from public.obras where id = p_obra and workspace_id = v_ws for update;
  if not found then
    raise exception 'Obra não encontrada.';
  end if;
  if not v_o.pausada then
    raise exception 'A obra não está pausada.';
  end if;
  if p_nova_previsao is null or p_nova_previsao < public.hoje_br() then
    raise exception 'Informe uma nova previsão que não esteja no passado.';
  end if;

  update public.obras set previsao_retomada = p_nova_previsao where id = p_obra;
  update public.obra_pausas set previsao_retomada = p_nova_previsao where obra_id = p_obra and fim is null;
  perform public.fn_registrar_historico_obra(p_obra, 'prorrogou a pausa.', v_o.etapa);
  return jsonb_build_object('ok', true);
end;
$$;

-- Encerrar: Desistiu (pode voltar; lembrar em 3, 6 ou 12 meses, ou nunca) ou
-- Cancelado (definitivo, sem lembrete).
create or replace function public.fn_encerrar_obra(
  p_obra uuid, p_tipo text, p_motivo bigint, p_detalhe text default null, p_lembrar_meses int default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws  uuid := public.get_my_workspace_id();
  v_o   public.obras%rowtype;
  v_mot text;
begin
  if v_ws is null then
    raise exception 'Usuário sem workspace.' using errcode = '42501';
  end if;
  if not public.has_permission('obras', 'editar') then
    raise exception 'Você não tem permissão para alterar obras.' using errcode = '42501';
  end if;
  if p_tipo is null or p_tipo not in ('desistiu','cancelado') then
    raise exception 'Escolha o que aconteceu: Desistiu ou Cancelado.';
  end if;
  if p_lembrar_meses is not null and p_tipo = 'cancelado' then
    raise exception 'Cancelado é definitivo e não tem lembrete.';
  end if;
  if p_lembrar_meses is not null and p_lembrar_meses not in (3, 6, 12) then
    raise exception 'O lembrete pode ser em 3, 6 ou 12 meses.';
  end if;
  select * into v_o from public.obras where id = p_obra and workspace_id = v_ws for update;
  if not found then
    raise exception 'Obra não encontrada.';
  end if;
  if v_o.encerrada then
    raise exception 'Esta obra já está encerrada.';
  end if;
  if v_o.etapa = 'entregue' then
    raise exception 'Uma obra entregue não pode ser encerrada.';
  end if;
  select nome into v_mot from public.motivos_retorno
   where id = p_motivo and workspace_id = v_ws and contexto = 'encerramento' and ativo;
  if not found then
    raise exception 'Escolha o motivo do encerramento.';
  end if;

  update public.obras
     set encerrada = true, encerrada_em = now(), encerramento_tipo = p_tipo,
         motivo_encerramento_id = p_motivo, detalhe_encerramento = nullif(btrim(p_detalhe), ''),
         lembrar_em = case when p_lembrar_meses is null then null
                           else (public.hoje_br() + make_interval(months => p_lembrar_meses))::date end,
         etapa_guardada = v_o.etapa,
         pausada = false, pausada_desde = null, motivo_pausa_id = null,
         detalhe_pausa = null, previsao_retomada = null
   where id = p_obra;
  perform public.fn_registrar_historico_obra(
    p_obra,
    case when p_tipo = 'desistiu' then 'registrou que o cliente desistiu' else 'registrou o cancelamento' end
      || ' (motivo: ' || v_mot || ').',
    v_o.etapa);
  return jsonb_build_object('ok', true);
end;
$$;

-- Reativar: abre um processo novo (lead em Simulação) para o mesmo cliente, com o
-- cadastro já preenchido. A obra encerrada continua guardada, ligada ao lead novo.
-- O CPF é obrigatório na Simulação (decisão de 23/12/2026).
create or replace function public.fn_reativar_obra(p_obra uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws   uuid := public.get_my_workspace_id();
  v_o    public.obras%rowtype;
  v_lead uuid;
begin
  if v_ws is null then
    raise exception 'Usuário sem workspace.' using errcode = '42501';
  end if;
  if not public.has_permission('obras', 'editar') or not public.has_permission('comercial', 'criar') then
    raise exception 'Você não tem permissão para reativar (precisa editar Obras e criar no Comercial).' using errcode = '42501';
  end if;
  select * into v_o from public.obras where id = p_obra and workspace_id = v_ws for update;
  if not found then
    raise exception 'Obra não encontrada.';
  end if;
  if not v_o.encerrada then
    raise exception 'Só dá para reativar uma obra encerrada.';
  end if;
  if v_o.reativado_lead_id is not null then
    return jsonb_build_object('ok', true, 'lead_id', v_o.reativado_lead_id, 'ja_reativada', true);
  end if;
  if nullif(btrim(coalesce(v_o.cpf, '')), '') is null then
    raise exception 'Preencha o CPF do cliente antes de reativar (obrigatório na etapa Simulação).';
  end if;

  insert into public.leads (
    workspace_id, nome, cpf, telefone, email, nascimento, cidade, modalidade, tipo_renda, renda_bruta,
    com_conjuge, dependente, fgts_3anos, origem, origem_recurso, corretor, corretor_id, indicado_por,
    tamanho_imovel, com_muro, cliente_id, correspondente_id, responsavel_id, etapa, data_contato
  ) values (
    v_ws, v_o.cliente, v_o.cpf, v_o.telefone, v_o.email, v_o.nascimento, v_o.cidade, v_o.modalidade,
    v_o.tipo_renda, v_o.renda_bruta, v_o.com_conjuge, v_o.dependente, v_o.fgts_3anos, v_o.origem,
    v_o.origem_recurso, v_o.corretor, v_o.corretor_id, v_o.indicado_por, v_o.tamanho_imovel, v_o.com_muro,
    v_o.cliente_id, v_o.correspondente_id, v_o.responsavel_comercial_id, 'simulacao', public.hoje_br()::text
  ) returning id into v_lead;

  insert into public.lead_log (lead_id, etapa, user_id)
  values (v_lead, 'simulacao', (select id from public.profiles where id = auth.uid()));

  update public.obras set reativada_em = now(), reativado_lead_id = v_lead where id = p_obra;
  perform public.fn_registrar_historico_obra(p_obra, 'reativou o cliente: novo lead aberto em Simulação.', v_o.etapa_guardada);
  return jsonb_build_object('ok', true, 'lead_id', v_lead, 'ja_reativada', false);
end;
$$;

revoke all on function public.fn_mudar_etapa_obra(uuid, text, bigint, text, boolean) from public, anon;
revoke all on function public.fn_pausar_obra(uuid, bigint, text, date)               from public, anon;
revoke all on function public.fn_retomar_obra(uuid)                                  from public, anon;
revoke all on function public.fn_prorrogar_pausa(uuid, date)                         from public, anon;
revoke all on function public.fn_encerrar_obra(uuid, text, bigint, text, int)        from public, anon;
revoke all on function public.fn_reativar_obra(uuid)                                 from public, anon;
grant execute on function public.fn_mudar_etapa_obra(uuid, text, bigint, text, boolean) to authenticated, service_role;
grant execute on function public.fn_pausar_obra(uuid, bigint, text, date)               to authenticated, service_role;
grant execute on function public.fn_retomar_obra(uuid)                                  to authenticated, service_role;
grant execute on function public.fn_prorrogar_pausa(uuid, date)                         to authenticated, service_role;
grant execute on function public.fn_encerrar_obra(uuid, text, bigint, text, int)        to authenticated, service_role;
grant execute on function public.fn_reativar_obra(uuid)                                 to authenticated, service_role;

-- ── 6. Views (security_invoker: respeitam a RLS de quem consulta) ─────────

-- Dias em cada etapa: soma de TODAS as passagens, descontando o tempo pausado.
create or replace view public.vw_obra_tempo_etapa with (security_invoker = true) as
select h.workspace_id,
       h.obra_id,
       h.etapa,
       count(*)                                        as passagens,
       count(*) filter (where h.direcao = 'retorno')   as retornos,
       round(sum(greatest(
         extract(epoch from (coalesce(h.saiu_em, now()) - h.entrou_em)) / 86400.0
         - coalesce((select sum(extract(epoch from (least(coalesce(p.fim, now()), coalesce(h.saiu_em, now()))
                                                   - greatest(p.inicio, h.entrou_em))) / 86400.0)
                       from public.obra_pausas p
                      where p.obra_id = h.obra_id
                        and p.inicio < coalesce(h.saiu_em, now())
                        and coalesce(p.fim, now()) > h.entrou_em), 0),
         0)))::int                                     as dias
  from public.obra_etapa_historico h
 group by h.workspace_id, h.obra_id, h.etapa;

-- Situação de cada obra (versão provisória: a regra de "em risco" por prazo e
-- físico liberado entra com a M04). Prazo/meta em branco = regra desligada.
create or replace view public.vw_obra_status with (security_invoker = true) as
select o.workspace_id,
       o.id                    as obra_id,
       o.etapa,
       e.nome                  as etapa_nome,
       e.ordem                 as etapa_ordem,
       o.pausada,
       o.encerrada,
       t.dias                  as dias_na_etapa,
       coalesce(t.retornos, 0) as voltou_vezes,
       e.meta_dias,
       case when o.prazo_conclusao < public.hoje_br()
                 and not coalesce(e.etapa_final, false) and not o.encerrada
            then public.hoje_br() - o.prazo_conclusao end as dias_atraso,
       case
         when o.encerrada                         then 'encerrada'
         when coalesce(e.etapa_final, false)      then 'entregue'
         when o.pausada                           then 'pausada'
         when o.prazo_conclusao < public.hoje_br() then 'atrasada'
         when e.meta_dias is not null and t.dias > e.meta_dias then 'em_risco'
         else 'no_prazo'
       end                     as situacao
  from public.obras o
  left join public.etapas_obra e on e.workspace_id = o.workspace_id and e.slug = o.etapa
  left join public.vw_obra_tempo_etapa t on t.obra_id = o.id and t.etapa = o.etapa
 where o.workspace_id is not null;

-- Estatística por etapa (tela Obras · visão geral). Encerradas ficam de fora.
create or replace view public.vw_etapas_stats with (security_invoker = true) as
select e.workspace_id,
       e.slug      as etapa,
       e.nome,
       e.ordem,
       e.meta_dias,
       (select count(*) from public.obras o
         where o.workspace_id = e.workspace_id and o.etapa = e.slug
           and not o.pausada and not o.encerrada)                                   as obras_agora,
       (select round(avg(t.dias))::int
          from public.vw_obra_tempo_etapa t
          join public.obras o on o.id = t.obra_id
         where t.workspace_id = e.workspace_id and t.etapa = e.slug and not o.encerrada
           and not exists (select 1 from public.obra_etapa_historico h
                            where h.obra_id = t.obra_id and h.etapa = e.slug and h.saiu_em is null)) as tempo_medio_dias,
       (select count(distinct h.obra_id) from public.obra_etapa_historico h
         where h.workspace_id = e.workspace_id and h.etapa = e.slug and h.direcao = 'retorno') as voltaram,
       (select count(*) from public.vw_obra_status s
         where s.workspace_id = e.workspace_id and s.etapa = e.slug
           and not s.pausada and not s.encerrada
           and e.meta_dias is not null and s.dias_na_etapa > e.meta_dias)           as acima_meta
  from public.etapas_obra e;

-- O que falta preencher em cada obra (lista de pendências; só mostra obras com falta)
create or replace view public.vw_obra_cadastro_incompleto with (security_invoker = true) as
select x.workspace_id, x.obra_id, x.cliente, x.etapa, x.faltando
  from (
    select o.workspace_id,
           o.id      as obra_id,
           o.cliente,
           o.etapa,
           array_remove(array[
             case when nullif(btrim(coalesce(o.cidade, '')), '') is null then 'cidade' end,
             case when coalesce(o.valor_venda, 0) = 0 then 'valor de venda' end,
             case when o.data_inicio is null and coalesce(e.ordem, 0) >= 6 then 'data de assinatura' end,
             case when o.prazo_conclusao is null and coalesce(e.ordem, 0) >= 6 then 'previsão de término' end,
             case when coalesce(e.etapa_final, false) and o.data_entrega is null then 'data de entrega' end,
             case when o.responsavel_id is null then 'responsável' end,
             case when o.pausada and o.motivo_pausa_id is null then 'motivo da pausa' end,
             case when o.pausada and o.detalhe_pausa is null then 'detalhe da pausa' end,
             case when o.pausada and o.previsao_retomada is null then 'previsão de retomada' end,
             case when o.encerrada and o.motivo_encerramento_id is null then 'motivo do encerramento' end,
             case when o.encerrada and o.detalhe_encerramento is null then 'detalhe do encerramento' end,
             case when o.encerrada and o.encerrada_em is null then 'data do encerramento' end,
             case when o.encerrada and o.encerramento_tipo = 'desistiu' and o.lembrar_em is null then 'lembrar em' end
           ], null) as faltando
      from public.obras o
      left join public.etapas_obra e on e.workspace_id = o.workspace_id and e.slug = o.etapa
     where o.workspace_id is not null
  ) x
 where cardinality(x.faltando) > 0;

-- Perdidos por motivo (obras encerradas)
create or replace view public.vw_encerradas_por_motivo with (security_invoker = true) as
select o.workspace_id,
       o.encerramento_tipo                                as tipo,
       coalesce(m.nome, 'Motivo não informado')           as motivo,
       count(*)                                           as obras,
       coalesce(sum(o.valor_venda), 0)                    as valor_venda
  from public.obras o
  left join public.motivos_retorno m on m.id = o.motivo_encerramento_id
 where o.encerrada and o.workspace_id is not null
 group by o.workspace_id, o.encerramento_tipo, coalesce(m.nome, 'Motivo não informado');

-- ── 7. Conferência (é o resultado que aparece ao rodar) ───────────────────
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha), com os dados de 24/12/2026:
--   obras = 58, obras_com_historico = 58, linhas_historico = 123,
--   pausadas = 1, encerradas = 3, ainda_stand_by = 0,
--   entregues = 17, entregues_com_data_entrega = 10, entregues_sem_data_entrega = 7,
--   historico_diferente_da_etapa = 0, obras_orfas_ignoradas = 9.
-- (obras e linhas_historico crescem se entrarem obras novas ou mudanças de etapa
--  antes de você rodar; as outras colunas não mudam.)

select w.nome as workspace,
       (select count(*) from public.obras o where o.workspace_id = w.id)                                          as obras,
       (select count(distinct h.obra_id) from public.obra_etapa_historico h where h.workspace_id = w.id)          as obras_com_historico,
       (select count(*) from public.obra_etapa_historico h where h.workspace_id = w.id)                           as linhas_historico,
       (select count(*) from public.obras o where o.workspace_id = w.id and o.pausada)                            as pausadas,
       (select count(*) from public.obras o where o.workspace_id = w.id and o.encerrada)                          as encerradas,
       (select count(*) from public.obras o where o.workspace_id = w.id and o.etapa = 'stand_by')                 as ainda_stand_by,
       (select count(*) from public.obras o where o.workspace_id = w.id and o.etapa = 'entregue')                 as entregues,
       (select count(*) from public.obras o where o.workspace_id = w.id and o.etapa = 'entregue'
           and o.data_entrega is not null)                                                                        as entregues_com_data_entrega,
       (select count(*) from public.obras o where o.workspace_id = w.id and o.etapa = 'entregue'
           and o.data_entrega is null)                                                                            as entregues_sem_data_entrega,
       (select count(*) from public.obras o join public.obra_etapa_historico h
                 on h.obra_id = o.id and h.saiu_em is null
         where o.workspace_id = w.id and h.etapa is distinct from o.etapa)                                        as historico_diferente_da_etapa,
       (select count(*) from public.obras o where o.workspace_id is null)                                         as obras_orfas_ignoradas
  from public.workspaces w
 order by w.nome;

-- ── Consultas opcionais de revisão (somente leitura; rode à parte) ────────
-- As 4 obras que estavam em Stand By e o que falta preencher em cada uma:
--   select o.cliente, o.etapa, o.pausada, o.encerrada, o.encerramento_tipo, o.etapa_guardada, c.faltando
--     from public.obras o
--     left join public.vw_obra_cadastro_incompleto c on c.obra_id = o.id
--    where o.pausada or o.encerrada;
-- Entregues e a data de entrega (a em branco foi a data da importação, não a real):
--   select cliente, data_entrega from public.obras
--    where workspace_id is not null and etapa = 'entregue' order by data_entrega nulls first, cliente;
-- Lista geral de pendências de cadastro:
--   select cliente, etapa, faltando from public.vw_obra_cadastro_incompleto order by cliente;

-- ── ROLLBACK (comentado; rode só se precisar desfazer esta migration) ─────
-- (Se rodar, as 4 obras ficam como estão: pausada/encerrada sem etapa stand_by.)
-- drop view if exists public.vw_encerradas_por_motivo;
-- drop view if exists public.vw_obra_cadastro_incompleto;
-- drop view if exists public.vw_etapas_stats;
-- drop view if exists public.vw_obra_status;
-- drop view if exists public.vw_obra_tempo_etapa;
-- drop function if exists public.fn_reativar_obra(uuid);
-- drop function if exists public.fn_encerrar_obra(uuid, text, bigint, text, int);
-- drop function if exists public.fn_prorrogar_pausa(uuid, date);
-- drop function if exists public.fn_retomar_obra(uuid);
-- drop function if exists public.fn_pausar_obra(uuid, bigint, text, date);
-- drop function if exists public.fn_mudar_etapa_obra(uuid, text, bigint, text, boolean);
-- drop function if exists public.fn_registrar_historico_obra(uuid, text, text);
-- drop trigger if exists obras_pausa_registro on public.obras;
-- drop trigger if exists obras_historico_etapa on public.obras;
-- drop trigger if exists obras_compat_antes on public.obras;
-- drop function if exists public.trg_obra_pausa_registro();
-- drop function if exists public.trg_obra_historico();
-- drop function if exists public.trg_obra_antes();
-- drop table if exists public.obra_pausas;
-- drop table if exists public.obra_etapa_historico;
-- alter table public.obras
--   drop column if exists composicao_inconsistente, drop column if exists data_entrega,
--   drop column if exists valor_fgts, drop column if exists reativado_lead_id,
--   drop column if exists reativada_em, drop column if exists etapa_guardada,
--   drop column if exists lembrar_em, drop column if exists detalhe_encerramento,
--   drop column if exists motivo_encerramento_id, drop column if exists encerramento_tipo,
--   drop column if exists encerrada_em, drop column if exists encerrada,
--   drop column if exists previsao_retomada, drop column if exists detalhe_pausa,
--   drop column if exists motivo_pausa_id, drop column if exists pausada_desde,
--   drop column if exists pausada;
