-- 064: M02b — Datas informadas pelo usuário (entrega, pausa, encerramento, mudança de etapa)
--
-- Decisões de 24/12/2026 (Bruno): o sistema não inventa data.
--  * Entregue: a tela pede a "Data da entrega" (vem com hoje, pode escolher outro dia;
--    não aceita data futura nem anterior à data de início da obra). Sem data, não muda
--    para Entregue. O gatilho NÃO grava mais a data do dia sozinho: se a tela antiga
--    gravar a etapa direto, data_entrega fica em branco (lista de pendências).
--    Ao sair de Entregue, a data de entrega é limpa.
--  * Pausar e Encerrar: "desde quando" (padrão hoje, editável, sem data futura).
--  * Mudar de etapa: campo opcional "aconteceu em outro dia?", que vira o início da
--    passagem no histórico (e o fim da anterior). Não pode ser futura nem anterior à
--    entrada na etapa atual.
--
-- Muda as assinaturas de fn_mudar_etapa_obra, fn_pausar_obra e fn_encerrar_obra
-- (parâmetros novos no fim, com valor padrão; chamadas antigas continuam valendo,
-- exceto mudar para Entregue sem data, que agora é recusado).
--
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada.

-- ── 1. Data (dia) -> instante ─────────────────────────────────────────────
-- Hoje = agora; outro dia = meio-dia no horário de Brasília (evita virar o dia por fuso).

create or replace function public.fn_data_para_instante(p_data date)
returns timestamptz
language sql
stable
as $$
  select case
           when p_data is null or p_data = public.hoje_br() then now()
           else (p_data + time '12:00') at time zone 'America/Fortaleza'
         end
$$;

-- ── 2. Gatilhos: sem data de entrega automática; histórico com data informada ─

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

  -- Saiu de Entregue: a data de entrega deixa de valer (precisa ser informada de novo).
  -- NÃO há mais preenchimento automático ao entrar em Entregue.
  if tg_op = 'UPDATE' and old.etapa = 'entregue' and new.etapa is distinct from old.etapa then
    new.data_entrega := null;
  end if;

  -- Início da pausa / do encerramento (só se a tela/função não informou a data).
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

-- Histórico: a passagem anterior fecha e a nova abre no instante informado por
-- fn_mudar_etapa_obra (obraflow.entrou_em); sem informação, é agora.
create or replace function public.trg_obra_historico()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ordem_novo  smallint;
  v_ordem_antes smallint;
  v_quando      timestamptz;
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

  v_quando := coalesce(nullif(current_setting('obraflow.entrou_em', true), '')::timestamptz, now());
  select ordem into v_ordem_novo  from public.etapas_obra where workspace_id = new.workspace_id and slug = new.etapa;
  select ordem into v_ordem_antes from public.etapas_obra where workspace_id = new.workspace_id and slug = old.etapa;

  update public.obra_etapa_historico set saiu_em = v_quando where obra_id = new.id and saiu_em is null;
  insert into public.obra_etapa_historico (workspace_id, obra_id, etapa, entrou_em, direcao, motivo_id, observacao, usuario_id)
  values (new.workspace_id, new.id, new.etapa, v_quando,
          case when coalesce(v_ordem_novo, 0) < coalesce(v_ordem_antes, 0) then 'retorno' else 'avanco' end,
          nullif(current_setting('obraflow.motivo_id', true), '')::bigint,
          nullif(current_setting('obraflow.obs', true), ''),
          auth.uid());
  return null;
end;
$$;

-- ── 3. Funções com datas informadas ───────────────────────────────────────

drop function if exists public.fn_mudar_etapa_obra(uuid, text, bigint, text, boolean);
drop function if exists public.fn_pausar_obra(uuid, bigint, text, date);
drop function if exists public.fn_encerrar_obra(uuid, text, bigint, text, int);

-- Mudar de etapa (avançar ou voltar). Nunca bloqueia voltar.
--   p_data_entrega: obrigatória ao mudar para Entregue.
--   p_aconteceu_em: opcional; quando a mudança ocorreu em outro dia.
-- (M03 acrescentará a conferência de documentos faltando; p_forcar já existe.)
create or replace function public.fn_mudar_etapa_obra(
  p_obra uuid, p_etapa text, p_motivo bigint default null, p_obs text default null,
  p_forcar boolean default false, p_data_entrega date default null, p_aconteceu_em date default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws      uuid := public.get_my_workspace_id();
  v_o       public.obras%rowtype;
  v_dir     text;
  v_quando  timestamptz;
  v_aberta  timestamptz;
  v_nome_de text;
  v_nome_para text;
  v_mot     text;
  v_acao    text;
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
  select nome into v_nome_para from public.etapas_obra where workspace_id = v_ws and slug = p_etapa;
  if not found then
    raise exception 'Etapa inválida: %.', p_etapa;
  end if;
  if p_motivo is not null then
    select nome into v_mot from public.motivos_retorno
     where id = p_motivo and workspace_id = v_ws and contexto = 'obra';
    if not found then
      raise exception 'Motivo inválido para mudança de etapa.';
    end if;
  end if;
  if v_o.etapa = p_etapa then
    return jsonb_build_object('ok', true, 'mudou', false);
  end if;

  -- data em que a mudança aconteceu (opcional)
  if p_aconteceu_em is not null then
    if p_aconteceu_em > public.hoje_br() then
      raise exception 'A data em que a mudança aconteceu não pode ser futura.';
    end if;
    v_quando := public.fn_data_para_instante(p_aconteceu_em);
    select entrou_em into v_aberta from public.obra_etapa_historico where obra_id = p_obra and saiu_em is null;
    if v_aberta is not null and v_quando < v_aberta then
      raise exception 'A data não pode ser anterior à entrada na etapa atual (%).',
        to_char(v_aberta at time zone 'America/Fortaleza', 'DD/MM/YYYY');
    end if;
  end if;

  -- data da entrega (obrigatória para Entregue)
  if p_etapa = 'entregue' then
    if p_data_entrega is null then
      raise exception 'Informe a data da entrega para mudar para Entregue.';
    end if;
    if p_data_entrega > public.hoje_br() then
      raise exception 'A data da entrega não pode ser futura.';
    end if;
    if v_o.data_inicio is not null and p_data_entrega < v_o.data_inicio then
      raise exception 'A data da entrega não pode ser anterior à data de início da obra (%).',
        to_char(v_o.data_inicio, 'DD/MM/YYYY');
    end if;
  elsif p_data_entrega is not null then
    raise exception 'A data de entrega só vale para a etapa Entregue.';
  end if;

  perform set_config('obraflow.motivo_id', coalesce(p_motivo::text, ''), true);
  perform set_config('obraflow.obs', coalesce(btrim(p_obs), ''), true);
  perform set_config('obraflow.entrou_em', coalesce(v_quando::text, ''), true);
  update public.obras
     set etapa = p_etapa,
         data_entrega = case when p_etapa = 'entregue' then p_data_entrega else null end
   where id = p_obra;
  perform set_config('obraflow.motivo_id', '', true);
  perform set_config('obraflow.obs', '', true);
  perform set_config('obraflow.entrou_em', '', true);

  select direcao into v_dir from public.obra_etapa_historico
   where obra_id = p_obra order by entrou_em desc, id desc limit 1;

  select nome into v_nome_de from public.etapas_obra where workspace_id = v_ws and slug = v_o.etapa;
  v_acao := 'moveu o cliente de "' || coalesce(v_nome_de, v_o.etapa) || '" para "' || v_nome_para || '"'
            || case when v_mot is not null then ' (motivo: ' || v_mot || ')' else '' end
            || case when p_aconteceu_em is not null
                    then ' (aconteceu em ' || to_char(p_aconteceu_em, 'DD/MM/YYYY') || ')' else '' end
            || '.';
  perform public.fn_registrar_historico_obra(p_obra, v_acao, p_etapa);

  return jsonb_build_object('ok', true, 'mudou', true, 'direcao', v_dir);
end;
$$;

-- Pausar. p_desde: desde quando (padrão hoje; não pode ser futura).
create or replace function public.fn_pausar_obra(
  p_obra uuid, p_motivo bigint, p_detalhe text default null, p_previsao date default null,
  p_desde date default null)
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
  if p_desde is not null and p_desde > public.hoje_br() then
    raise exception 'A data de início da pausa não pode ser futura.';
  end if;
  if p_previsao is not null and p_previsao < public.hoje_br() then
    raise exception 'A previsão para retomar não pode ser no passado.';
  end if;

  update public.obras
     set pausada = true, pausada_desde = public.fn_data_para_instante(p_desde), motivo_pausa_id = p_motivo,
         detalhe_pausa = nullif(btrim(p_detalhe), ''), previsao_retomada = p_previsao
   where id = p_obra;
  perform public.fn_registrar_historico_obra(
    p_obra,
    'pausou o processo (motivo: ' || v_mot || ')'
      || case when p_desde is not null and p_desde <> public.hoje_br()
              then ' desde ' || to_char(p_desde, 'DD/MM/YYYY') else '' end || '.',
    v_o.etapa);
  return jsonb_build_object('ok', true);
end;
$$;

-- Encerrar. p_em: quando aconteceu (padrão hoje; não pode ser futura).
create or replace function public.fn_encerrar_obra(
  p_obra uuid, p_tipo text, p_motivo bigint, p_detalhe text default null, p_lembrar_meses int default null,
  p_em date default null)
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
  if p_em is not null and p_em > public.hoje_br() then
    raise exception 'A data do encerramento não pode ser futura.';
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
     set encerrada = true, encerrada_em = public.fn_data_para_instante(p_em), encerramento_tipo = p_tipo,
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
      || ' (motivo: ' || v_mot || ')'
      || case when p_em is not null and p_em <> public.hoje_br()
              then ' em ' || to_char(p_em, 'DD/MM/YYYY') else '' end || '.',
    v_o.etapa);
  return jsonb_build_object('ok', true);
end;
$$;

revoke all on function public.fn_data_para_instante(date) from public, anon;
grant execute on function public.fn_data_para_instante(date) to authenticated, service_role;
revoke all on function public.fn_mudar_etapa_obra(uuid, text, bigint, text, boolean, date, date) from public, anon;
revoke all on function public.fn_pausar_obra(uuid, bigint, text, date, date)                     from public, anon;
revoke all on function public.fn_encerrar_obra(uuid, text, bigint, text, int, date)              from public, anon;
grant execute on function public.fn_mudar_etapa_obra(uuid, text, bigint, text, boolean, date, date) to authenticated, service_role;
grant execute on function public.fn_pausar_obra(uuid, bigint, text, date, date)                     to authenticated, service_role;
grant execute on function public.fn_encerrar_obra(uuid, text, bigint, text, int, date)              to authenticated, service_role;

-- ── 4. Conferência (é o resultado que aparece ao rodar) ───────────────────
-- Esperado: 1 linha por função nova, com existe = true (3 funções com assinatura nova
-- + fn_data_para_instante) e nenhuma assinatura antiga sobrando.

select p.proname as funcao,
       pg_get_function_identity_arguments(p.oid) as argumentos
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname in ('fn_mudar_etapa_obra', 'fn_pausar_obra', 'fn_encerrar_obra', 'fn_data_para_instante')
 order by p.proname;

-- ── ROLLBACK (comentado) ──────────────────────────────────────────────────
-- Volte a rodar as seções 4 e 5 da 063 (gatilhos e funções) para restaurar as versões
-- anteriores; depois: drop function if exists public.fn_data_para_instante(date);
