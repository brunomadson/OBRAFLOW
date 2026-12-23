-- 061: M01 — Configurações e catálogos (redesign, fase 2)
--
-- Tira das telas os números "mágicos" (30 dias, 7 dias...) e as listas fixas
-- (etapas, motivos) e coloca no banco, por workspace:
--
--   configuracoes      chave/valor numérico por workspace + função cfg()
--   etapas_obra        catálogo das etapas da obra, chave textual (slug)
--   etapas_comerciais  catálogo das etapas do lead, chave textual (slug)
--   motivos_retorno    motivos (retorno de etapa/status, pausar, encerrar)
--
-- Decisões de 23/12/2026 que valem aqui:
--  * Etapas continuam texto: obras.etapa e leads.etapa NÃO mudam. O catálogo
--    usa o slug (ex.: 'eng_caixa') como chave; as views futuras fazem
--    join com obras.etapa = etapas_obra.slug.
--  * "Stand By" NÃO entra no catálogo de etapas (vira Pausar/Encerrar na M02).
--    Por isso, até a M02, obras em 'stand_by' não têm linha no catálogo.
--  * "Contrato assinado" NÃO entra em etapas_comerciais (não é o campo
--    enviado_para_obras; a definição do funil fica para a M07).
--  * A chave 'drive_ligado' (padrão 0) é o interruptor do Google Drive.
--  * Prazos que JÁ existem na tabela config continuam valendo com o valor
--    atual (24/12/2026, regra do Bruno). Quando uma chave da especificação
--    é o mesmo prazo de uma coluna da config, NÃO se cria chave nova: cfg()
--    lê a coluna existente. São 3 equivalências:
--      dias_alerta_medicao -> config.pls_intervalo_dias
--      dias_alerta_laudo   -> config.pagamento_apos_laudo_dias
--      dias_alerta_repasse -> config.recebimento_pendente_alerta_dias
--    Só as chaves realmente novas entram em configuracoes: 10 de regra de negócio em branco e 4 técnicas com valor.
--    A tela Configurações › Prazos mostra as duas origens juntas (tarefa de tela).
--  * Esta migration NÃO altera nenhuma tabela existente nem dado existente.
--
-- Diferenças em relação ao SQL da especificação (motivo):
--  * workspace_id em todas as tabelas + RLS (a spec não tem multi-empresa).
--  * chave textual (slug) no lugar de id numérico (modelo atual do projeto).
--  * coluna "etapa_final" no lugar de "final" (evita palavra-chave do SQL).
--  * motivos_retorno ganha os contextos 'pausa' e 'encerramento' (5.31).
--
-- ANTES DE RODAR (consulta de leitura; devolve 1 linha por extensão ativa):
--   select extname, extversion from pg_extension
--    where extname in ('pg_trgm','unaccent','pg_cron') order by extname;
-- Esta migration não depende dessas extensões; elas são usadas nas M07, M10 e M11.
--
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada.

-- ── 1. configuracoes ──────────────────────────────────────────────────────

create table if not exists public.configuracoes (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  chave        text not null,
  valor        numeric,            -- null = em branco = regra/alerta DESLIGADO (cfg() devolve null)
  descricao    text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  primary key (workspace_id, chave)
);

-- ── 2. etapas_obra ────────────────────────────────────────────────────────

create table if not exists public.etapas_obra (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  slug         text not null,
  nome         text not null,
  ordem        smallint not null,
  meta_dias    int check (meta_dias is null or meta_dias > 0),
  etapa_final  boolean not null default false,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  primary key (workspace_id, slug),
  unique (workspace_id, nome)
);

-- ── 3. etapas_comerciais ──────────────────────────────────────────────────

create table if not exists public.etapas_comerciais (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  slug         text not null,
  nome         text not null,
  ordem        smallint not null,
  opcional     boolean not null default false,
  tipo         text not null check (tipo in ('andamento','ganho','perda')),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  primary key (workspace_id, slug),
  unique (workspace_id, nome)
);

-- ── 4. motivos_retorno ────────────────────────────────────────────────────

create table if not exists public.motivos_retorno (
  id           bigint generated always as identity primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  contexto     text not null check (contexto in ('obra','lead','medicao','pausa','encerramento')),
  nome         text not null,
  ordem        smallint not null default 0,
  ativo        boolean not null default true,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (workspace_id, contexto, nome)
);
create index if not exists idx_motivos_retorno_ws_contexto
  on public.motivos_retorno (workspace_id, contexto) where ativo;

-- ── 5. RLS ────────────────────────────────────────────────────────────────
-- Leitura: qualquer usuário do workspace (as views e os alertas de todo
-- mundo precisam ler os limites; não há dado sensível aqui).
-- Escrita: quem tem permissão no setor "configuracoes".

alter table public.configuracoes     enable row level security;
alter table public.etapas_obra       enable row level security;
alter table public.etapas_comerciais enable row level security;
alter table public.motivos_retorno   enable row level security;

drop policy if exists "configuracoes_select" on public.configuracoes;
drop policy if exists "configuracoes_insert" on public.configuracoes;
drop policy if exists "configuracoes_update" on public.configuracoes;
drop policy if exists "configuracoes_delete" on public.configuracoes;
create policy "configuracoes_select" on public.configuracoes
  for select to authenticated
  using (workspace_id = public.get_my_workspace_id());
create policy "configuracoes_insert" on public.configuracoes
  for insert to authenticated
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'criar'));
create policy "configuracoes_update" on public.configuracoes
  for update to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'editar'))
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'editar'));
create policy "configuracoes_delete" on public.configuracoes
  for delete to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'excluir'));

drop policy if exists "etapas_obra_select" on public.etapas_obra;
drop policy if exists "etapas_obra_insert" on public.etapas_obra;
drop policy if exists "etapas_obra_update" on public.etapas_obra;
drop policy if exists "etapas_obra_delete" on public.etapas_obra;
create policy "etapas_obra_select" on public.etapas_obra
  for select to authenticated
  using (workspace_id = public.get_my_workspace_id());
create policy "etapas_obra_insert" on public.etapas_obra
  for insert to authenticated
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'criar'));
create policy "etapas_obra_update" on public.etapas_obra
  for update to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'editar'))
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'editar'));
create policy "etapas_obra_delete" on public.etapas_obra
  for delete to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'excluir'));

drop policy if exists "etapas_comerciais_select" on public.etapas_comerciais;
drop policy if exists "etapas_comerciais_insert" on public.etapas_comerciais;
drop policy if exists "etapas_comerciais_update" on public.etapas_comerciais;
drop policy if exists "etapas_comerciais_delete" on public.etapas_comerciais;
create policy "etapas_comerciais_select" on public.etapas_comerciais
  for select to authenticated
  using (workspace_id = public.get_my_workspace_id());
create policy "etapas_comerciais_insert" on public.etapas_comerciais
  for insert to authenticated
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'criar'));
create policy "etapas_comerciais_update" on public.etapas_comerciais
  for update to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'editar'))
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'editar'));
create policy "etapas_comerciais_delete" on public.etapas_comerciais
  for delete to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'excluir'));

drop policy if exists "motivos_retorno_select" on public.motivos_retorno;
drop policy if exists "motivos_retorno_insert" on public.motivos_retorno;
drop policy if exists "motivos_retorno_update" on public.motivos_retorno;
drop policy if exists "motivos_retorno_delete" on public.motivos_retorno;
create policy "motivos_retorno_select" on public.motivos_retorno
  for select to authenticated
  using (workspace_id = public.get_my_workspace_id());
create policy "motivos_retorno_insert" on public.motivos_retorno
  for insert to authenticated
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'criar'));
create policy "motivos_retorno_update" on public.motivos_retorno
  for update to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'editar'))
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'editar'));
create policy "motivos_retorno_delete" on public.motivos_retorno
  for delete to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'excluir'));

-- ── 6. Gatilhos: workspace_id automático e updated_at ─────────────────────

create or replace trigger configuracoes_auto_workspace
  before insert on public.configuracoes
  for each row execute function public.auto_set_workspace_id();
create or replace trigger etapas_obra_auto_workspace
  before insert on public.etapas_obra
  for each row execute function public.auto_set_workspace_id();
create or replace trigger etapas_comerciais_auto_workspace
  before insert on public.etapas_comerciais
  for each row execute function public.auto_set_workspace_id();
create or replace trigger motivos_retorno_auto_workspace
  before insert on public.motivos_retorno
  for each row execute function public.auto_set_workspace_id();

create or replace trigger configuracoes_updated_at
  before update on public.configuracoes
  for each row execute function public.set_updated_at();
create or replace trigger etapas_obra_updated_at
  before update on public.etapas_obra
  for each row execute function public.set_updated_at();
create or replace trigger etapas_comerciais_updated_at
  before update on public.etapas_comerciais
  for each row execute function public.set_updated_at();
create or replace trigger motivos_retorno_updated_at
  before update on public.motivos_retorno
  for each row execute function public.set_updated_at();

-- ── 7. cfg(): lê um limite do workspace do usuário ────────────────────────
-- Procura primeiro em configuracoes; se a chave for uma das 3 equivalentes a
-- prazos que já existem, lê a coluna da tabela config (valor atual do cliente).
-- Devolve null se a chave não existir OU se o valor estiver em branco — e
-- null significa "regra desligada": as views devem ignorar a regra, nunca
-- trocar o null por um número padrão escondido.
--
-- Versão de 1 argumento: SECURITY DEFINER só para não depender da permissão
-- "configuracoes: visualizar" (as views e os alertas de qualquer usuário
-- precisam do limite). Continua isolada: só devolve valores do workspace do
-- próprio usuário (get_my_workspace_id()).
-- Versão de 2 argumentos: para tarefas agendadas (pg_cron), que não têm
-- usuário logado. NÃO é exposta a usuários (execute só para o service_role).

create or replace function public.cfg(p_chave text)
returns numeric
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select c.valor
       from public.configuracoes c
      where c.workspace_id = public.get_my_workspace_id()
        and c.chave = p_chave),
    (select case p_chave
              when 'dias_alerta_medicao' then k.pls_intervalo_dias
              when 'dias_alerta_laudo'   then k.pagamento_apos_laudo_dias
              when 'dias_alerta_repasse' then k.recebimento_pendente_alerta_dias
            end
       from public.config k
      where k.workspace_id = public.get_my_workspace_id()
      limit 1)
  )
$$;

create or replace function public.cfg(p_chave text, p_workspace_id uuid)
returns numeric
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select c.valor
       from public.configuracoes c
      where c.workspace_id = p_workspace_id
        and c.chave = p_chave),
    (select case p_chave
              when 'dias_alerta_medicao' then k.pls_intervalo_dias
              when 'dias_alerta_laudo'   then k.pagamento_apos_laudo_dias
              when 'dias_alerta_repasse' then k.recebimento_pendente_alerta_dias
            end
       from public.config k
      where k.workspace_id = p_workspace_id
      limit 1)
  )
$$;

revoke all on function public.cfg(text) from public, anon;
grant execute on function public.cfg(text) to authenticated, service_role;
revoke all on function public.cfg(text, uuid) from public, anon, authenticated;
grant execute on function public.cfg(text, uuid) to service_role;

-- ── 8. Semente por workspace ──────────────────────────────────────────────
-- Roda sozinha para todo workspace novo (mesmo padrão de seed_cargos_padrao)
-- e abaixo para os workspaces que já existem. Nunca sobrescreve: se a chave
-- ou a etapa já existe, fica como está.

create or replace function public.seed_configuracoes_padrao(p_workspace_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Limites usados pelas regras (cap. 3.7 da especificação).
  -- DECISÃO DE 24/12/2026: as 10 chaves de REGRA DE NEGÓCIO nascem em BRANCO
  -- (null) — o Bruno preenche em Configurações › Prazos, porque mudam com as
  -- regras da Caixa. Em branco = a regra/alerta fica desligado; nenhum número
  -- padrão escondido no código ou no banco substitui o branco. As 4 chaves
  -- TÉCNICAS mantêm o valor sugerido (limite_cards_kanban, video_max_segundos,
  -- drive_tentativas, drive_ligado).
  -- Ficam de fora: relatorio_prazo_semana (não numérico; entra na M14) e
  -- pp_sugerir_medicao (a especificação ainda marca como "definir").
  -- (dias_alerta_medicao, dias_alerta_laudo e dias_alerta_repasse NÃO são
  --  semeadas: equivalem a pls_intervalo_dias, pagamento_apos_laudo_dias e
  --  recebimento_pendente_alerta_dias da tabela config; ver cfg().)
  insert into public.configuracoes (workspace_id, chave, valor, descricao) values
    (p_workspace_id, 'dias_lead_parado',      null, 'Lead sem movimentação há X dias aparece em "Leads parados"'),
    (p_workspace_id, 'dias_arquivar_lead',    null, 'Lead parado há X dias é arquivado automaticamente'),
    (p_workspace_id, 'dias_risco_prazo',      null, 'Obra a menos de X dias da previsão com físico abaixo do esperado vira "Em risco"'),
    (p_workspace_id, 'pp_divergencia_custo',  null, 'Custo realizado acima do físico em mais de X pontos percentuais gera alerta'),
    (p_workspace_id, 'limite_cards_kanban',   20,  'Cartões exibidos por coluna no pipeline antes do "ver todos"'),
    (p_workspace_id, 'po_dias_sem_agendar',   null, 'Chamado de pós-obra em aberto há mais de X dias sem agendamento vira alerta vermelho'),
    (p_workspace_id, 'po_horas_urgente',      null, 'Chamado urgente sem agendamento há X horas avisa de novo o coordenador e o CEO'),
    (p_workspace_id, 'po_link_dias_validade', null, 'Validade, em dias, do link de confirmar visita e de assinar termo'),
    (p_workspace_id, 'pp_salto_relatorio',    null, 'Etapa que subir mais que X pontos percentuais numa semana pede conferência do engenheiro'),
    (p_workspace_id, 'semanas_sem_avanco',    null, 'Etapa iniciada e não concluída sem avanço há X relatórios gera aviso'),
    (p_workspace_id, 'pp_abaixo_previsto',    null, 'Obra com % geral abaixo do previsto no cronograma em mais de X pontos percentuais aparece no Hoje'),
    (p_workspace_id, 'video_max_segundos',    120, 'Duração máxima de vídeo no celular, em segundos'),
    (p_workspace_id, 'drive_tentativas',      3,   'Tentativas de envio ao Google Drive antes de marcar erro e avisar'),
    (p_workspace_id, 'drive_ligado',          0,   'Google Drive ligado (1) ou desligado (0). Desligado, os arquivos ficam no Supabase como pendentes; ao ligar, a fila envia tudo')
  on conflict (workspace_id, chave) do nothing;

  -- Etapas da obra. "Stand By" não entra (vira Pausar/Encerrar na M02).
  -- meta_dias: TODAS em branco (decisão de 24/12/2026). O Bruno preenche o
  -- prazo de cada etapa em Configurações › Prazos. Em branco = sem meta
  -- (a etapa nunca aparece como "acima da meta").
  insert into public.etapas_obra (workspace_id, slug, nome, ordem, meta_dias, etapa_final) values
    (p_workspace_id, 'projeto',      'Projeto',      1, null::int, false),
    (p_workspace_id, 'licencas',     'Licenças',     2, null::int, false),
    (p_workspace_id, 'eng_caixa',    'Eng. Caixa',   3, null::int, false),
    (p_workspace_id, 'conformidade', 'Conformidade', 4, null::int, false),
    (p_workspace_id, 'contrato',     'Contrato',     5, null::int, false),
    (p_workspace_id, 'execucao',     'Execução',     6, null::int, false),
    (p_workspace_id, 'entregue',     'Entregue',     7, null::int, true)
  on conflict (workspace_id, slug) do nothing;

  -- Etapas comerciais (mesmos slugs e nomes de src/constants/etapas.ts).
  -- Sem "Contrato assinado" (decisão de 23/12/2026; definição do funil na M07).
  insert into public.etapas_comerciais (workspace_id, slug, nome, ordem, opcional, tipo) values
    (p_workspace_id, 'leads',        'Lead',               1,  false, 'andamento'),
    (p_workspace_id, 'simulacao',    'Simulação',          2,  false, 'andamento'),
    (p_workspace_id, 'reuniao',      'Reunião',            3,  true,  'andamento'),
    (p_workspace_id, 'documentacao', 'Documentação',       4,  false, 'andamento'),
    (p_workspace_id, 'analise',      'Análise de Crédito', 5,  false, 'andamento'),
    (p_workspace_id, 'aprovada',     'Aprovada',           6,  false, 'ganho'),
    (p_workspace_id, 'reprovada',    'Reprovada',          99, false, 'perda')
  on conflict (workspace_id, slug) do nothing;

  -- Motivos. obra/lead/medicao: lista da especificação (M01).
  -- pausa/encerramento: listas definidas em 23/12/2026 (imagem 5.31).
  insert into public.motivos_retorno (workspace_id, contexto, nome, ordem) values
    (p_workspace_id, 'obra',         'Documentação pendente',                  1),
    (p_workspace_id, 'obra',         'Exigência da Caixa',                     2),
    (p_workspace_id, 'obra',         'Ajuste de projeto',                      3),
    (p_workspace_id, 'obra',         'Outro',                                  4),
    (p_workspace_id, 'lead',         'Cliente pediu nova reunião',             1),
    (p_workspace_id, 'lead',         'Documento reenviado',                    2),
    (p_workspace_id, 'lead',         'Nova simulação',                         3),
    (p_workspace_id, 'lead',         'Outro',                                  4),
    (p_workspace_id, 'medicao',      'Vistoria refeita pela Caixa',            1),
    (p_workspace_id, 'medicao',      'Divergência no PLS',                     2),
    (p_workspace_id, 'medicao',      'Documento pendente',                     3),
    (p_workspace_id, 'medicao',      'Outro',                                  4),
    (p_workspace_id, 'pausa',        'Problema na renda / crédito',            1),
    (p_workspace_id, 'pausa',        'Aguardando documento do cliente',        2),
    (p_workspace_id, 'pausa',        'Pendência na Caixa',                     3),
    (p_workspace_id, 'pausa',        'Pedido do cliente',                      4),
    (p_workspace_id, 'pausa',        'Outro',                                  5),
    (p_workspace_id, 'encerramento', 'Sem recurso para a entrada',             1),
    (p_workspace_id, 'encerramento', 'Problema de renda / crédito',            2),
    (p_workspace_id, 'encerramento', 'Desistiu da compra',                     3),
    (p_workspace_id, 'encerramento', 'Comprou com outra empresa',              4),
    (p_workspace_id, 'encerramento', 'Cancelou a aprovação na Caixa',          5),
    (p_workspace_id, 'encerramento', 'Outro',                                  6)
  on conflict (workspace_id, contexto, nome) do nothing;
end;
$$;

revoke all on function public.seed_configuracoes_padrao(uuid) from public, anon, authenticated;

create or replace function public.trigger_seed_configuracoes_padrao()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.seed_configuracoes_padrao(new.id);
  return new;
end;
$$;

revoke all on function public.trigger_seed_configuracoes_padrao() from public, anon, authenticated;

drop trigger if exists workspaces_seed_configuracoes on public.workspaces;
create trigger workspaces_seed_configuracoes
  after insert on public.workspaces
  for each row execute function public.trigger_seed_configuracoes_padrao();

-- Workspaces que já existem (hoje: só a CONCRETIZE ENGENHARIA).
do $$
declare
  v_ws record;
begin
  for v_ws in select id from public.workspaces loop
    perform public.seed_configuracoes_padrao(v_ws.id);
  end loop;
end;
$$;

-- ── 9. Conferência (é o resultado que aparece ao rodar) ───────────────────
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha):
--   configuracoes = 14, configuracoes_preenchidas = 4 (as 4 técnicas),
--   etapas_obra = 7, etapas_com_meta = 0, etapas_comerciais = 7,
--   motivos_retorno = 23.

select w.nome as workspace,
       (select count(*) from public.configuracoes     c where c.workspace_id = w.id)                       as configuracoes,
       (select count(*) from public.configuracoes     c where c.workspace_id = w.id and c.valor is not null) as configuracoes_preenchidas,
       (select count(*) from public.etapas_obra       e where e.workspace_id = w.id)                       as etapas_obra,
       (select count(*) from public.etapas_obra       e where e.workspace_id = w.id and e.meta_dias is not null) as etapas_com_meta,
       (select count(*) from public.etapas_comerciais e where e.workspace_id = w.id)                       as etapas_comerciais,
       (select count(*) from public.motivos_retorno   m where m.workspace_id = w.id)                       as motivos_retorno
  from public.workspaces w
 order by w.nome;

-- ── Verificações opcionais (somente leitura; rode à parte se quiser) ──────
-- Etapas de obras que não estão no catálogo (esperado até a M02: 'stand_by'):
--   select o.etapa, count(*) from public.obras o
--    where not exists (select 1 from public.etapas_obra e
--                       where e.workspace_id = o.workspace_id and e.slug = o.etapa)
--    group by o.etapa;
-- Etapas de leads que não estão no catálogo (esperado: nenhuma):
--   select l.etapa, count(*) from public.leads l
--    where not exists (select 1 from public.etapas_comerciais e
--                       where e.workspace_id = l.workspace_id and e.slug = l.etapa)
--    group by l.etapa;

-- ── ROLLBACK (comentado; rode só se precisar desfazer esta migration) ─────
-- drop trigger if exists workspaces_seed_configuracoes on public.workspaces;
-- drop function if exists public.trigger_seed_configuracoes_padrao();
-- drop function if exists public.seed_configuracoes_padrao(uuid);
-- drop function if exists public.cfg(text, uuid);
-- drop function if exists public.cfg(text);
-- drop table if exists public.motivos_retorno;
-- drop table if exists public.etapas_comerciais;
-- drop table if exists public.etapas_obra;
-- drop table if exists public.configuracoes;
