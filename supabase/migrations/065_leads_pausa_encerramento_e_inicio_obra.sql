-- 065: M02c — Pausar/Encerrar/Reativar para LEADS, default da etapa da obra e data de início da obra
--
-- O que entra:
--   obras.etapa             o valor padrão passa a ser 'projeto' (era 'contrato'): obra criada
--                           sem informar a etapa nasce em Projeto
--   fn_definir_inicio_obra  "aconteceu em": informa a data real em que a obra entrou na
--                           etapa inicial (só na criação, antes de qualquer mudança de etapa)
--   leads                   as mesmas colunas de pausa e encerramento da obra (063)
--   fn_pausar_lead, fn_retomar_lead, fn_prorrogar_pausa_lead, fn_encerrar_lead, fn_reativar_lead
--   vw_leads_encerrados_por_motivo, vw_lead_cadastro_incompleto
--
-- Decisões de 24/12/2026 (Bruno) que valem aqui:
--  * Mesma regra de datas da obra: o sistema não inventa data. "Desde quando" (pausar) e
--    "quando aconteceu" (encerrar) vêm da tela, padrão hoje, sem data futura.
--  * Pausar nunca muda a etapa do lead. Encerrar guarda a etapa em etapa_guardada.
--  * Reativar abre um lead NOVO em Simulação para o mesmo cliente (CPF obrigatório);
--    o lead encerrado fica guardado, apontando para o novo.
--  * Lead que já foi enviado para Obras não pode ser pausado nem encerrado (o processo
--    agora é da obra: use Pausar/Encerrar na obra).
--  * Lead encerrado não muda de etapa (o banco recusa).
--  * Os motivos são os mesmos da obra (contextos 'pausa' e 'encerramento' em Configurações).
--  * Registros SEM workspace_id (restos de demonstração) são IGNORADOS.
--  * Nenhum lead existente é alterado: todos continuam ativos, sem pausa nem encerramento.
--
-- Fica para a M07: histórico de etapas do lead (lead_etapa_historico) e a tabela de pausas
-- do lead. Aqui o registro de quem fez o quê vai para a tabela historico, como na obra.
--
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada.

-- ── 1. Obra nova nasce em Projeto ─────────────────────────────────────────
alter table public.obras alter column etapa set default 'projeto';

-- ── 2. Colunas novas em leads ─────────────────────────────────────────────
alter table public.leads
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
  add column if not exists reativado_lead_id      uuid references public.leads(id) on delete set null;

alter table public.leads drop constraint if exists leads_encerramento_tipo_check;
alter table public.leads add constraint leads_encerramento_tipo_check
  check (encerramento_tipo is null or encerramento_tipo in ('desistiu','cancelado'));
alter table public.leads drop constraint if exists leads_pausada_encerrada_check;
alter table public.leads add constraint leads_pausada_encerrada_check
  check (not (pausada and encerrada));
alter table public.leads drop constraint if exists leads_lembrar_em_check;
alter table public.leads add constraint leads_lembrar_em_check
  check (lembrar_em is null or encerramento_tipo = 'desistiu');

create index if not exists idx_leads_encerrada on public.leads (workspace_id) where encerrada;
create index if not exists idx_leads_pausada   on public.leads (workspace_id) where pausada;

-- ── 3. Gatilho do lead (datas e trava de etapa) ───────────────────────────
create or replace function public.trg_lead_antes()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'UPDATE' and coalesce(old.encerrada, false) and new.etapa is distinct from old.etapa then
    raise exception 'Este lead está encerrado. Reative antes de mudar de etapa.';
  end if;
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

drop trigger if exists leads_pausa_encerramento_antes on public.leads;
create trigger leads_pausa_encerramento_antes
  before insert or update on public.leads
  for each row execute function public.trg_lead_antes();

-- ── 4. Funções do lead (todas conferem a permissão em Comercial) ──────────
create or replace function public.fn_registrar_historico_lead(p_lead uuid, p_acao text, p_etapa text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws   uuid;
  v_nome text;
begin
  select workspace_id into v_ws from public.leads where id = p_lead;
  select nome into v_nome from public.profiles where id = auth.uid();
  insert into public.historico (lead_id, tipo, acao, usuario_id, usuario_nome, setor, etapa, workspace_id)
  values (p_lead, 'comercial', p_acao,
          (select id from public.profiles where id = auth.uid()),
          coalesce(v_nome, 'Sistema'), 'comercial', p_etapa, v_ws);
end;
$$;

revoke all on function public.fn_registrar_historico_lead(uuid, text, text) from public, anon, authenticated;

-- Pausar. p_desde: desde quando (padrão hoje; não pode ser futura).
create or replace function public.fn_pausar_lead(
  p_lead uuid, p_motivo bigint, p_detalhe text default null, p_previsao date default null,
  p_desde date default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws  uuid := public.get_my_workspace_id();
  v_l   public.leads%rowtype;
  v_mot text;
begin
  if v_ws is null then
    raise exception 'Usuário sem workspace.' using errcode = '42501';
  end if;
  if not public.has_permission('comercial', 'editar') then
    raise exception 'Você não tem permissão para alterar leads.' using errcode = '42501';
  end if;
  select * into v_l from public.leads where id = p_lead and workspace_id = v_ws for update;
  if not found then
    raise exception 'Lead não encontrado.';
  end if;
  if v_l.encerrada then
    raise exception 'Este lead está encerrado. Reative antes de pausar.';
  end if;
  if v_l.pausada then
    raise exception 'O lead já está pausado.';
  end if;
  if coalesce(v_l.enviado_para_obras, false) then
    raise exception 'Este lead já foi enviado para Obras. Pause a obra.';
  end if;
  select nome into v_mot from public.motivos_retorno
   where id = p_motivo and workspace_id = v_ws and contexto = 'pausa' and ativo;
  if not found then
    raise exception 'Escolha o motivo da pausa.';
  end if;
  if p_desde is not null and p_desde > public.hoje_br() then
    raise exception 'A data de início da pausa não pode ser futura.';
  end if;
  if p_previsao is not null and p_previsao < public.hoje_br() then
    raise exception 'A previsão para retomar não pode ser no passado.';
  end if;

  update public.leads
     set pausada = true, pausada_desde = public.fn_data_para_instante(p_desde), motivo_pausa_id = p_motivo,
         detalhe_pausa = nullif(btrim(p_detalhe), ''), previsao_retomada = p_previsao
   where id = p_lead;
  perform public.fn_registrar_historico_lead(
    p_lead,
    'pausou o processo (motivo: ' || v_mot || ')'
      || case when p_desde is not null and p_desde <> public.hoje_br()
              then ' desde ' || to_char(p_desde, 'DD/MM/YYYY') else '' end || '.',
    v_l.etapa);
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.fn_retomar_lead(p_lead uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws uuid := public.get_my_workspace_id();
  v_l  public.leads%rowtype;
begin
  if v_ws is null then
    raise exception 'Usuário sem workspace.' using errcode = '42501';
  end if;
  if not public.has_permission('comercial', 'editar') then
    raise exception 'Você não tem permissão para alterar leads.' using errcode = '42501';
  end if;
  select * into v_l from public.leads where id = p_lead and workspace_id = v_ws for update;
  if not found then
    raise exception 'Lead não encontrado.';
  end if;
  if not v_l.pausada then
    raise exception 'O lead não está pausado.';
  end if;

  update public.leads
     set pausada = false, pausada_desde = null, motivo_pausa_id = null,
         detalhe_pausa = null, previsao_retomada = null
   where id = p_lead;
  perform public.fn_registrar_historico_lead(p_lead, 'retomou o processo.', v_l.etapa);
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.fn_prorrogar_pausa_lead(p_lead uuid, p_nova_previsao date)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws uuid := public.get_my_workspace_id();
  v_l  public.leads%rowtype;
begin
  if v_ws is null then
    raise exception 'Usuário sem workspace.' using errcode = '42501';
  end if;
  if not public.has_permission('comercial', 'editar') then
    raise exception 'Você não tem permissão para alterar leads.' using errcode = '42501';
  end if;
  select * into v_l from public.leads where id = p_lead and workspace_id = v_ws for update;
  if not found then
    raise exception 'Lead não encontrado.';
  end if;
  if not v_l.pausada then
    raise exception 'O lead não está pausado.';
  end if;
  if p_nova_previsao is null or p_nova_previsao < public.hoje_br() then
    raise exception 'Informe uma nova previsão que não esteja no passado.';
  end if;

  update public.leads set previsao_retomada = p_nova_previsao where id = p_lead;
  perform public.fn_registrar_historico_lead(p_lead, 'prorrogou a pausa.', v_l.etapa);
  return jsonb_build_object('ok', true);
end;
$$;

-- Encerrar: Desistiu (pode voltar; lembrar em 3, 6 ou 12 meses, ou nunca) ou Cancelado
-- (definitivo, sem lembrete). p_em: quando aconteceu (padrão hoje; não pode ser futura).
create or replace function public.fn_encerrar_lead(
  p_lead uuid, p_tipo text, p_motivo bigint, p_detalhe text default null, p_lembrar_meses int default null,
  p_em date default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws  uuid := public.get_my_workspace_id();
  v_l   public.leads%rowtype;
  v_mot text;
begin
  if v_ws is null then
    raise exception 'Usuário sem workspace.' using errcode = '42501';
  end if;
  if not public.has_permission('comercial', 'editar') then
    raise exception 'Você não tem permissão para alterar leads.' using errcode = '42501';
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
  if p_em is not null and p_em > public.hoje_br() then
    raise exception 'A data do encerramento não pode ser futura.';
  end if;
  select * into v_l from public.leads where id = p_lead and workspace_id = v_ws for update;
  if not found then
    raise exception 'Lead não encontrado.';
  end if;
  if v_l.encerrada then
    raise exception 'Este lead já está encerrado.';
  end if;
  if coalesce(v_l.enviado_para_obras, false) then
    raise exception 'Este lead já foi enviado para Obras. Encerre a obra.';
  end if;
  select nome into v_mot from public.motivos_retorno
   where id = p_motivo and workspace_id = v_ws and contexto = 'encerramento' and ativo;
  if not found then
    raise exception 'Escolha o motivo do encerramento.';
  end if;

  update public.leads
     set encerrada = true, encerrada_em = public.fn_data_para_instante(p_em), encerramento_tipo = p_tipo,
         motivo_encerramento_id = p_motivo, detalhe_encerramento = nullif(btrim(p_detalhe), ''),
         lembrar_em = case when p_lembrar_meses is null then null
                           else (public.hoje_br() + make_interval(months => p_lembrar_meses))::date end,
         etapa_guardada = v_l.etapa,
         pausada = false, pausada_desde = null, motivo_pausa_id = null,
         detalhe_pausa = null, previsao_retomada = null
   where id = p_lead;
  perform public.fn_registrar_historico_lead(
    p_lead,
    case when p_tipo = 'desistiu' then 'registrou que o cliente desistiu' else 'registrou o cancelamento' end
      || ' (motivo: ' || v_mot || ')'
      || case when p_em is not null and p_em <> public.hoje_br()
              then ' em ' || to_char(p_em, 'DD/MM/YYYY') else '' end || '.',
    v_l.etapa);
  return jsonb_build_object('ok', true);
end;
$$;

-- Reativar: abre um lead NOVO em Simulação para o mesmo cliente, com o cadastro já
-- preenchido. O lead encerrado continua guardado, apontando para o novo. CPF obrigatório.
create or replace function public.fn_reativar_lead(p_lead uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws  uuid := public.get_my_workspace_id();
  v_l   public.leads%rowtype;
  v_new uuid;
begin
  if v_ws is null then
    raise exception 'Usuário sem workspace.' using errcode = '42501';
  end if;
  if not public.has_permission('comercial', 'editar') or not public.has_permission('comercial', 'criar') then
    raise exception 'Você não tem permissão para reativar (precisa editar e criar no Comercial).' using errcode = '42501';
  end if;
  select * into v_l from public.leads where id = p_lead and workspace_id = v_ws for update;
  if not found then
    raise exception 'Lead não encontrado.';
  end if;
  if not v_l.encerrada then
    raise exception 'Só dá para reativar um lead encerrado.';
  end if;
  if v_l.reativado_lead_id is not null then
    return jsonb_build_object('ok', true, 'lead_id', v_l.reativado_lead_id, 'ja_reativada', true);
  end if;
  if nullif(btrim(coalesce(v_l.cpf, '')), '') is null then
    raise exception 'Preencha o CPF do cliente antes de reativar (obrigatório na etapa Simulação).';
  end if;

  insert into public.leads (
    workspace_id, nome, cpf, telefone, email, nascimento, cidade, modalidade, tipo_renda, renda_bruta,
    com_conjuge, dependente, fgts_3anos, origem, origem_recurso, corretor, corretor_id, indicado_por,
    tamanho_imovel, com_muro, cliente_id, correspondente_id, responsavel_id, etapa, data_contato
  ) values (
    v_ws, v_l.nome, v_l.cpf, v_l.telefone, v_l.email, v_l.nascimento, v_l.cidade, v_l.modalidade,
    v_l.tipo_renda, v_l.renda_bruta, v_l.com_conjuge, v_l.dependente, v_l.fgts_3anos, v_l.origem,
    v_l.origem_recurso, v_l.corretor, v_l.corretor_id, v_l.indicado_por, v_l.tamanho_imovel, v_l.com_muro,
    v_l.cliente_id, v_l.correspondente_id, v_l.responsavel_id, 'simulacao', public.hoje_br()::text
  ) returning id into v_new;

  insert into public.lead_log (lead_id, etapa, user_id)
  values (v_new, 'simulacao', (select id from public.profiles where id = auth.uid()));

  update public.leads set reativada_em = now(), reativado_lead_id = v_new where id = p_lead;
  perform public.fn_registrar_historico_lead(p_lead, 'reativou o cliente: novo lead aberto em Simulação.', v_l.etapa_guardada);
  perform public.fn_registrar_historico_lead(v_new, 'lead reaberto a partir de um processo encerrado.', 'simulacao');
  return jsonb_build_object('ok', true, 'lead_id', v_new, 'ja_reativada', false);
end;
$$;

-- ── 5. "Aconteceu em": data real da entrada da obra na etapa inicial ──────
-- Só vale na criação: a obra precisa ter exatamente uma passagem de etapa, ainda aberta.
create or replace function public.fn_definir_inicio_obra(p_obra uuid, p_data date)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws uuid := public.get_my_workspace_id();
  v_o  public.obras%rowtype;
  n    int;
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
  if p_data is null then
    raise exception 'Informe a data.';
  end if;
  if p_data > public.hoje_br() then
    raise exception 'A data não pode ser futura.';
  end if;
  select count(*) into n from public.obra_etapa_historico where obra_id = p_obra;
  if n <> 1 or not exists (select 1 from public.obra_etapa_historico
                            where obra_id = p_obra and saiu_em is null and direcao = 'inicio') then
    raise exception 'A data de início só pode ser informada logo na criação da obra.';
  end if;

  update public.obra_etapa_historico
     set entrou_em = public.fn_data_para_instante(p_data)
   where obra_id = p_obra and saiu_em is null;
  perform public.fn_registrar_historico_obra(
    p_obra,
    'informou que a obra entrou na etapa inicial em ' || to_char(p_data, 'DD/MM/YYYY') || '.',
    v_o.etapa);
  return jsonb_build_object('ok', true);
end;
$$;

revoke all on function public.fn_pausar_lead(uuid, bigint, text, date, date)                    from public, anon;
revoke all on function public.fn_retomar_lead(uuid)                                             from public, anon;
revoke all on function public.fn_prorrogar_pausa_lead(uuid, date)                               from public, anon;
revoke all on function public.fn_encerrar_lead(uuid, text, bigint, text, int, date)             from public, anon;
revoke all on function public.fn_reativar_lead(uuid)                                            from public, anon;
revoke all on function public.fn_definir_inicio_obra(uuid, date)                                from public, anon;
grant execute on function public.fn_pausar_lead(uuid, bigint, text, date, date)                 to authenticated, service_role;
grant execute on function public.fn_retomar_lead(uuid)                                          to authenticated, service_role;
grant execute on function public.fn_prorrogar_pausa_lead(uuid, date)                            to authenticated, service_role;
grant execute on function public.fn_encerrar_lead(uuid, text, bigint, text, int, date)          to authenticated, service_role;
grant execute on function public.fn_reativar_lead(uuid)                                         to authenticated, service_role;
grant execute on function public.fn_definir_inicio_obra(uuid, date)                             to authenticated, service_role;

-- ── 6. Views (security_invoker: respeitam a RLS de quem consulta) ─────────

-- Perdidos por motivo (leads encerrados)
create or replace view public.vw_leads_encerrados_por_motivo with (security_invoker = true) as
select l.workspace_id,
       l.encerramento_tipo                                as tipo,
       coalesce(m.nome, 'Motivo não informado')           as motivo,
       count(*)                                           as leads
  from public.leads l
  left join public.motivos_retorno m on m.id = l.motivo_encerramento_id
 where l.encerrada and l.workspace_id is not null
 group by l.workspace_id, l.encerramento_tipo, coalesce(m.nome, 'Motivo não informado');

-- O que falta preencher nos leads pausados/encerrados (só mostra quem tem falta)
create or replace view public.vw_lead_cadastro_incompleto with (security_invoker = true) as
select x.workspace_id, x.lead_id, x.nome, x.etapa, x.faltando
  from (
    select l.workspace_id,
           l.id   as lead_id,
           l.nome,
           l.etapa,
           array_remove(array[
             case when l.pausada and l.motivo_pausa_id is null then 'motivo da pausa' end,
             case when l.pausada and l.previsao_retomada is null then 'previsão de retomada' end,
             case when l.encerrada and l.motivo_encerramento_id is null then 'motivo do encerramento' end,
             case when l.encerrada and l.encerramento_tipo = 'desistiu' and l.lembrar_em is null then 'lembrar em' end
           ], null) as faltando
      from public.leads l
     where l.workspace_id is not null
  ) x
 where cardinality(x.faltando) > 0;

-- ── 7. Conferência (é o resultado que aparece ao rodar) ───────────────────
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha), antes de alguém pausar/encerrar lead:
--   etapa_padrao_obra = 'projeto', leads_pausados = 0, leads_encerrados = 0,
--   leads_com_colunas = true, funcoes_novas = 6
-- (leads_orfaos_ignorados é só informativo: leads sem workspace, que não são tocados.)

select w.nome as workspace,
       (select regexp_replace(column_default, '^''(.*)''::text$', '\1')
          from information_schema.columns
         where table_schema = 'public' and table_name = 'obras' and column_name = 'etapa') as etapa_padrao_obra,
       (select count(*) from public.leads l where l.workspace_id = w.id and l.pausada)     as leads_pausados,
       (select count(*) from public.leads l where l.workspace_id = w.id and l.encerrada)   as leads_encerrados,
       (select count(*) = 14 from information_schema.columns
         where table_schema = 'public' and table_name = 'leads'
           and column_name in ('pausada','pausada_desde','motivo_pausa_id','detalhe_pausa','previsao_retomada',
                               'encerrada','encerrada_em','encerramento_tipo','motivo_encerramento_id',
                               'detalhe_encerramento','lembrar_em','etapa_guardada','reativada_em',
                               'reativado_lead_id'))                                        as leads_com_colunas,
       (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
         where n.nspname = 'public'
           and p.proname in ('fn_pausar_lead','fn_retomar_lead','fn_prorrogar_pausa_lead',
                             'fn_encerrar_lead','fn_reativar_lead','fn_definir_inicio_obra'))  as funcoes_novas,
       (select count(*) from public.leads l where l.workspace_id is null)                  as leads_orfaos_ignorados
  from public.workspaces w
 where w.nome = 'CONCRETIZE ENGENHARIA';

-- ── ROLLBACK (comentado) ──────────────────────────────────────────────────
-- drop trigger if exists leads_pausa_encerramento_antes on public.leads;
-- drop function if exists public.trg_lead_antes();
-- drop function if exists public.fn_pausar_lead(uuid, bigint, text, date, date);
-- drop function if exists public.fn_retomar_lead(uuid);
-- drop function if exists public.fn_prorrogar_pausa_lead(uuid, date);
-- drop function if exists public.fn_encerrar_lead(uuid, text, bigint, text, int, date);
-- drop function if exists public.fn_reativar_lead(uuid);
-- drop function if exists public.fn_definir_inicio_obra(uuid, date);
-- drop function if exists public.fn_registrar_historico_lead(uuid, text, text);
-- drop view if exists public.vw_leads_encerrados_por_motivo, public.vw_lead_cadastro_incompleto;
-- alter table public.obras alter column etapa set default 'contrato';
-- (as colunas novas de leads podem ficar; são todas anuláveis ou com default)
