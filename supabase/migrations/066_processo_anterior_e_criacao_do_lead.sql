-- 066: M02d — Processo anterior do lead reativado, registro de criação do lead e lembretes
--
-- O que entra:
--   leads.lead_anterior_id / obra_anterior_id   de onde veio um lead reativado (processo anterior)
--   trg_lead_criado                             todo lead novo grava "criou o Lead." no histórico
--   fn_reativar_lead / fn_reativar_obra         passam a gravar o vínculo com o processo anterior
--   vw_lembretes_tentar_de_novo                 encerrados cujo "lembrar em" chegou (obra e lead);
--                                               quem já foi reativado NÃO entra (usada na M08)
--
-- Decisões de 26/12/2026 (Bruno):
--  * O lead reativado mostra o processo anterior: na linha do tempo, a data em que o cliente
--    entrou da primeira vez; no histórico, o processo antigo completo com link para abri-lo.
--  * Todo lead criado grava "criou o Lead." no histórico (hoje só gravava quando criado pela
--    tela; o lead reativado, criado pelo banco, ficava sem).
--  * Encerrados reativados continuam contando em "perdidos por motivo" (as views não mudam),
--    mas não geram lembrete "tentar de novo".
--
-- Sobre os leads que já existiam: quem ainda não tem o registro "criou o Lead." recebe um,
-- com a data em que o lead foi gravado no sistema (leads.created_at). Para leads importados
-- essa é a data da importação, não a do primeiro contato.
--
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada.

-- ── 1. De onde veio o lead reativado ──────────────────────────────────────
alter table public.leads
  add column if not exists lead_anterior_id uuid references public.leads(id) on delete set null,
  add column if not exists obra_anterior_id uuid references public.obras(id) on delete set null;

create index if not exists idx_leads_lead_anterior on public.leads (lead_anterior_id) where lead_anterior_id is not null;
create index if not exists idx_leads_obra_anterior on public.leads (obra_anterior_id) where obra_anterior_id is not null;

-- Leads reativados antes desta migration (vínculo vem do lado do processo antigo)
update public.leads n
   set lead_anterior_id = a.id
  from public.leads a
 where a.reativado_lead_id = n.id and n.lead_anterior_id is null;

update public.leads n
   set obra_anterior_id = o.id
  from public.obras o
 where o.reativado_lead_id = n.id and n.obra_anterior_id is null;

-- ── 2. Todo lead criado grava "criou o Lead." ─────────────────────────────
create or replace function public.trg_lead_criado()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_nome text;
begin
  if new.workspace_id is null then
    return null;                                           -- órfão: ignora
  end if;
  select nome into v_nome from public.profiles where id = auth.uid();
  insert into public.historico (lead_id, tipo, acao, usuario_id, usuario_nome, setor, etapa, workspace_id, created_at)
  values (new.id, 'lead', 'criou o Lead.',
          (select id from public.profiles where id = auth.uid()),
          coalesce(v_nome, 'Sistema'), 'comercial', new.etapa, new.workspace_id, new.created_at);
  return null;
end;
$$;

drop trigger if exists leads_registro_criacao on public.leads;
create trigger leads_registro_criacao
  after insert on public.leads
  for each row execute function public.trg_lead_criado();

-- Leads que já existiam sem o registro (a data é a de leads.created_at)
insert into public.historico (lead_id, tipo, acao, usuario_nome, setor, etapa, workspace_id, created_at)
select l.id, 'lead', 'criou o Lead.', 'Sistema', 'comercial', 'leads', l.workspace_id, l.created_at
  from public.leads l
 where l.workspace_id is not null
   and not exists (select 1 from public.historico h
                    where h.lead_id = l.id and h.tipo = 'lead' and h.acao = 'criou o Lead.');

-- ── 3. Reativar grava o vínculo com o processo anterior ───────────────────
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
    tamanho_imovel, com_muro, cliente_id, correspondente_id, responsavel_id, etapa, data_contato,
    lead_anterior_id
  ) values (
    v_ws, v_l.nome, v_l.cpf, v_l.telefone, v_l.email, v_l.nascimento, v_l.cidade, v_l.modalidade,
    v_l.tipo_renda, v_l.renda_bruta, v_l.com_conjuge, v_l.dependente, v_l.fgts_3anos, v_l.origem,
    v_l.origem_recurso, v_l.corretor, v_l.corretor_id, v_l.indicado_por, v_l.tamanho_imovel, v_l.com_muro,
    v_l.cliente_id, v_l.correspondente_id, v_l.responsavel_id, 'simulacao', public.hoje_br()::text,
    p_lead
  ) returning id into v_new;

  insert into public.lead_log (lead_id, etapa, user_id)
  values (v_new, 'simulacao', (select id from public.profiles where id = auth.uid()));

  update public.leads set reativada_em = now(), reativado_lead_id = v_new where id = p_lead;
  perform public.fn_registrar_historico_lead(p_lead, 'reativou o cliente: novo lead aberto em Simulação.', v_l.etapa_guardada);
  perform public.fn_registrar_historico_lead(v_new, 'lead reaberto a partir de um processo encerrado.', 'simulacao');
  return jsonb_build_object('ok', true, 'lead_id', v_new, 'ja_reativada', false);
end;
$$;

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
    tamanho_imovel, com_muro, cliente_id, correspondente_id, responsavel_id, etapa, data_contato,
    obra_anterior_id
  ) values (
    v_ws, v_o.cliente, v_o.cpf, v_o.telefone, v_o.email, v_o.nascimento, v_o.cidade, v_o.modalidade,
    v_o.tipo_renda, v_o.renda_bruta, v_o.com_conjuge, v_o.dependente, v_o.fgts_3anos, v_o.origem,
    v_o.origem_recurso, v_o.corretor, v_o.corretor_id, v_o.indicado_por, v_o.tamanho_imovel, v_o.com_muro,
    v_o.cliente_id, v_o.correspondente_id, v_o.responsavel_comercial_id, 'simulacao', public.hoje_br()::text,
    p_obra
  ) returning id into v_lead;

  insert into public.lead_log (lead_id, etapa, user_id)
  values (v_lead, 'simulacao', (select id from public.profiles where id = auth.uid()));

  update public.obras set reativada_em = now(), reativado_lead_id = v_lead where id = p_obra;
  perform public.fn_registrar_historico_obra(p_obra, 'reativou o cliente: novo lead aberto em Simulação.', v_o.etapa_guardada);
  perform public.fn_registrar_historico_lead(v_lead, 'lead reaberto a partir de uma obra encerrada.', 'simulacao');
  return jsonb_build_object('ok', true, 'lead_id', v_lead, 'ja_reativada', false);
end;
$$;

revoke all on function public.fn_reativar_lead(uuid) from public, anon;
revoke all on function public.fn_reativar_obra(uuid) from public, anon;
grant execute on function public.fn_reativar_lead(uuid) to authenticated, service_role;
grant execute on function public.fn_reativar_obra(uuid) to authenticated, service_role;

-- ── 4. Lembretes "tentar de novo" (obra e lead) ───────────────────────────
-- Encerrados cujo "lembrar em" chegou e que AINDA NÃO foram reativados.
-- A tela Hoje / Comercial que mostra isso entra na M08.
create or replace view public.vw_lembretes_tentar_de_novo with (security_invoker = true) as
select l.workspace_id, 'lead'::text as origem, l.id as registro_id, l.nome as cliente,
       l.encerramento_tipo as tipo, l.lembrar_em, l.etapa_guardada
  from public.leads l
 where l.encerrada and l.lembrar_em is not null and l.lembrar_em <= public.hoje_br()
   and l.reativado_lead_id is null and l.workspace_id is not null
union all
select o.workspace_id, 'obra'::text, o.id, o.cliente,
       o.encerramento_tipo, o.lembrar_em, o.etapa_guardada
  from public.obras o
 where o.encerrada and o.lembrar_em is not null and o.lembrar_em <= public.hoje_br()
   and o.reativado_lead_id is null and o.workspace_id is not null;

-- ── 5. Conferência (é o resultado que aparece ao rodar) ───────────────────
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha):
--   colunas_novas = true, leads_sem_registro_de_criacao = 0, gatilho_criacao = true,
--   reativados_sem_vinculo = 0
-- (leads_total e historico_criacao sobem se alguém criar lead antes de você rodar.)

select w.nome as workspace,
       (select count(*) = 2 from information_schema.columns
         where table_schema = 'public' and table_name = 'leads'
           and column_name in ('lead_anterior_id', 'obra_anterior_id'))                      as colunas_novas,
       (select count(*) from public.leads l where l.workspace_id = w.id)                    as leads_total,
       (select count(*) from public.historico h
         where h.workspace_id = w.id and h.tipo = 'lead' and h.acao = 'criou o Lead.')      as historico_criacao,
       (select count(*) from public.leads l
         where l.workspace_id = w.id
           and not exists (select 1 from public.historico h
                            where h.lead_id = l.id and h.tipo = 'lead' and h.acao = 'criou o Lead.')) as leads_sem_registro_de_criacao,
       exists (select 1 from pg_trigger where tgname = 'leads_registro_criacao')            as gatilho_criacao,
       (select count(*) from public.leads n
         where n.workspace_id = w.id and n.lead_anterior_id is null and n.obra_anterior_id is null
           and (exists (select 1 from public.leads a where a.reativado_lead_id = n.id)
                or exists (select 1 from public.obras o where o.reativado_lead_id = n.id)))  as reativados_sem_vinculo
  from public.workspaces w
 where w.nome = 'CONCRETIZE ENGENHARIA';

-- ── ROLLBACK (comentado) ──────────────────────────────────────────────────
-- drop view if exists public.vw_lembretes_tentar_de_novo;
-- drop trigger if exists leads_registro_criacao on public.leads;
-- drop function if exists public.trg_lead_criado();
-- Para voltar fn_reativar_lead / fn_reativar_obra: rode de novo as versões das migrations 065 e 063.
-- (as colunas novas de leads e os registros "criou o Lead." podem ficar.)
