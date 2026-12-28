-- 067: M03 — Documentos: catálogo, validade e avisos (redesign, fase 5)
--
-- O que entra:
--   documento_grupos         grupos de documentos (Docs Pessoais, Projetos, ...), por workspace
--   documento_tipos          cada documento: validade, obrigatório/opcional e a etapa em que AVISA
--   documentos               ganha tipo_id, emitido_em e vence_em (os arquivos continuam na mesma tabela)
--   fn_docs_situacao         situação de cada documento de um lead ou de uma obra
--   fn_docs_faltantes        o que falta (ou venceu) ao entrar numa etapa — só AVISO
--   vw_docs_pendencias_obras / vw_docs_pendencias_leads   lista de pendências
--
-- Decisões de 26/12/2026 (Bruno) que valem aqui:
--  * Documento NUNCA trava o processo, nem no Comercial nem em Obras. Faltando ou vencido é só
--    AVISO (ao avançar de etapa, na lista de pendências e nos alertas). fn_mudar_etapa_obra NÃO muda.
--  * Os mesmos registros servem para lead e obra: os documentos continuam em documentos.lead_id e a
--    obra enxerga os do lead de origem (obras.lead_id). Nada é movido nem copiado. Por isso a M03 NÃO
--    cria a tabela obra_documentos da especificação.
--  * Validade conta da DATA DE EMISSÃO (documentos.emitido_em). Dá para informar direto o vencimento
--    (documentos.vence_em). Ler a data do PDF sozinho fica como melhoria futura.
--    Só vencem: Inteiro teor do lote e Situação jurídica / Certidão de ônus (30 dias da emissão).
--  * Documento vencido conta como faltando para efeito do aviso.
--  * Etapa de aviso do LEAD: Documentos pessoais ao entrar em Documentação.
--    Etapa de aviso da OBRA: "na etapa em que a obra nasce" vira pendência desde a criação.
--      - Pessoais e Inteiro teor do lote: Projeto (pendência desde a criação da obra)
--      - Projeto arquitetônico: Licenças
--      - ART, PCI, Projeto legal aprovado, Memorial descritivo e Certidão de ônus: Eng. Caixa
--      - Alvará de construção: Contrato (e de novo na 1ª medição, M04: exigido_primeira_medicao)
--      - Declaração de construção (São Domingos do Maranhão) e Inscrição imobiliária (Trizidela do
--        Vale): Conformidade, só nesses municípios
--      - Contrato assinado e Registro de contrato: Execução, com lembrete só nos primeiros 30 dias
--        depois de entrar em Execução (aviso_prazo_dias, editável)
--      - Termo de recebimento e Termo de vistoria: Entregue
--      - CND IPTU, CND ITBI, CNO e SCPO: etapa de aviso EM BRANCO (o Bruno define em Configurações)
--      - OPCIONAIS (nunca avisam): Uso e ocupação do solo e Projeto complementar
--  * Grupos: Docs Pessoais e Projetos e Engenharia aparecem sempre na obra; Contrato aparece na etapa
--    Contrato; Entrega aparece a partir de Execução (para anexar antes de entregar). A tela lê
--    documento_grupos.aparece_na_etapa_obra. Medições (planilha, relatório, fotos) ficam para a M04.
--  * "Já tenho (está no Drive)" (decisão de 26/12/2026, 2ª revisão): dá para marcar um documento como já
--    existente fora do sistema, SEM anexar arquivo. Conta como enviado nos avisos, registra quem marcou e
--    quando (documentos.origem = 'marcado', marcado_por, marcado_em) e permite anexar ou vincular o arquivo
--    depois (origem passa para 'upload' ou 'link_drive'). Documento com validade exige a data de emissão
--    (ou de vencimento) mesmo marcado assim; o banco recusa sem ela.
--  * Obra já em Entregue não gera pendência nem alerta de documentos (a ficha mostra a situação, sem aviso).
--  * CNO, SCPO e Alvará são exigidos para a 1ª medição (exigido_primeira_medicao). Com a obra em Execução e
--    algum deles faltando, há LEMBRETE SEMANAL a partir da data em que entrou em Execução, até a 1ª medição
--    ser solicitada. Intervalo em Configurações (chave docs_lembrete_primeira_medicao_dias, padrão 7; em
--    branco desliga). Continua só aviso, nunca trava. O aviso do Alvará ao chegar em Contrato continua.
--  * Quem pode ver a obra ou o lead vê a SITUAÇÃO de cada documento (enviado / faltando / vencido /
--    vencimento / quem marcou), mesmo sem permissão de documentos. As funções de situação são
--    security definer, limitadas ao workspace e a obras/leads que o usuário pode ver, e NUNCA devolvem
--    caminho nem link de arquivo. O arquivo em si segue protegido pela permissão "documentos".
--  * Tudo é editável em Configurações › Documentos (permissão "configuracoes").
--  * Registros SEM workspace_id (restos de demonstração) são IGNORADOS.
--
-- Esta migration NÃO apaga nem altera arquivos existentes. documentos só ganha 3 colunas novas.
--
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada. Reexecutar NÃO desfaz o que
-- você editou nos tipos (o seed usa "on conflict do nothing").

-- ── 1. Catálogo ───────────────────────────────────────────────────────────

create table if not exists public.documento_grupos (
  workspace_id          uuid not null references public.workspaces(id) on delete cascade,
  slug                  text not null,
  nome                  text not null,
  ordem                 smallint not null,
  aparece_na_etapa_obra text,                         -- slug de etapas_obra; null = sempre disponível
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now(),
  primary key (workspace_id, slug),
  unique (workspace_id, nome)
);

create table if not exists public.documento_tipos (
  id                       bigint generated always as identity primary key,
  workspace_id             uuid not null references public.workspaces(id) on delete cascade,
  grupo_slug               text not null,
  secao                    text not null,             -- onde o arquivo é guardado (documentos.secao)
  slug                     text not null,             -- documentos.tipo_doc
  nome                     text not null,
  ordem                    smallint not null default 0,
  multiplo                 boolean not null default false,
  condicao                 text check (condicao is null or condicao in ('com_conjuge','dependente','fgts_ou_clt')),
  somente_municipios       text[],                    -- só vale para obras desses municípios (sem acento, minúsculas)
  obrigatorio              boolean not null default true,   -- false = opcional: nunca avisa
  validade_dias            int check (validade_dias is null or validade_dias > 0),  -- null = não vence
  aviso_etapa_lead         text,                      -- slug de etapas_comerciais; null = não avisa no lead
  aviso_etapa_obra         text,                      -- slug de etapas_obra; null = não avisa na obra
  aviso_prazo_dias         int check (aviso_prazo_dias is null or aviso_prazo_dias > 0),
  exigido_primeira_medicao boolean not null default false,  -- avisar de novo ao pedir a 1ª medição (M04)
  ativo                    boolean not null default true,
  created_at               timestamptz not null default now(),
  updated_at               timestamptz not null default now(),
  unique (workspace_id, secao, slug),
  foreign key (workspace_id, grupo_slug) references public.documento_grupos (workspace_id, slug)
);
create index if not exists idx_documento_tipos_ws on public.documento_tipos (workspace_id, grupo_slug, ordem);

drop trigger if exists documento_grupos_updated_at on public.documento_grupos;
create trigger documento_grupos_updated_at before update on public.documento_grupos
  for each row execute function public.set_updated_at();
drop trigger if exists documento_tipos_updated_at on public.documento_tipos;
create trigger documento_tipos_updated_at before update on public.documento_tipos
  for each row execute function public.set_updated_at();

-- ── 2. RLS (leitura: workspace; escrita: permissão em "configuracoes") ────

alter table public.documento_grupos enable row level security;
alter table public.documento_tipos  enable row level security;

drop policy if exists "documento_grupos_select" on public.documento_grupos;
drop policy if exists "documento_grupos_insert" on public.documento_grupos;
drop policy if exists "documento_grupos_update" on public.documento_grupos;
drop policy if exists "documento_grupos_delete" on public.documento_grupos;
create policy "documento_grupos_select" on public.documento_grupos
  for select to authenticated using (workspace_id = public.get_my_workspace_id());
create policy "documento_grupos_insert" on public.documento_grupos
  for insert to authenticated
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'criar'));
create policy "documento_grupos_update" on public.documento_grupos
  for update to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'editar'))
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'editar'));
create policy "documento_grupos_delete" on public.documento_grupos
  for delete to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'excluir'));

drop policy if exists "documento_tipos_select" on public.documento_tipos;
drop policy if exists "documento_tipos_insert" on public.documento_tipos;
drop policy if exists "documento_tipos_update" on public.documento_tipos;
drop policy if exists "documento_tipos_delete" on public.documento_tipos;
create policy "documento_tipos_select" on public.documento_tipos
  for select to authenticated using (workspace_id = public.get_my_workspace_id());
create policy "documento_tipos_insert" on public.documento_tipos
  for insert to authenticated
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'criar'));
create policy "documento_tipos_update" on public.documento_tipos
  for update to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'editar'))
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'editar'));
create policy "documento_tipos_delete" on public.documento_tipos
  for delete to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('configuracoes', 'excluir'));

-- ── 3. Seed padrão por workspace ──────────────────────────────────────────

create or replace function public.seed_documentos_padrao(p_workspace_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.documento_grupos (workspace_id, slug, nome, ordem, aparece_na_etapa_obra) values
    (p_workspace_id, 'pessoal',     'Docs Pessoais',             1, null::text),
    (p_workspace_id, 'projetos',    'Projetos',                  2, null::text),
    (p_workspace_id, 'engenharia',  'Engenharia e Conformidade', 3, null::text),
    (p_workspace_id, 'contrato',    'Contrato',                  4, 'contrato'),
    (p_workspace_id, 'entrega',     'Entrega',                   6, 'execucao')
  on conflict (workspace_id, slug) do nothing;

  -- (grupo, secao, slug, nome, ordem, multiplo, condicao, somente_municipios, obrigatorio,
  --  validade_dias, aviso_etapa_lead, aviso_etapa_obra, aviso_prazo_dias, exigido_primeira_medicao)
  insert into public.documento_tipos
    (workspace_id, grupo_slug, secao, slug, nome, ordem, multiplo, condicao, somente_municipios,
     obrigatorio, validade_dias, aviso_etapa_lead, aviso_etapa_obra, aviso_prazo_dias, exigido_primeira_medicao)
  select p_workspace_id, v.*
    from (values
      -- Docs pessoais (titular)
      ('pessoal','pessoal','cnh_rg',            'CNH ou RG',                      1, false, null::text, null::text[], true,  null::int, 'documentacao', 'projeto',  null::int, false),
      ('pessoal','pessoal','comp_residencia',   'Comprovante de Residência',      2, false, null,       null,         true,  null,      'documentacao', 'projeto',  null,      false),
      ('pessoal','pessoal','comp_estado_civil', 'Comprovante de Estado Civil',    3, false, null,       null,         true,  null,      'documentacao', 'projeto',  null,      false),
      ('pessoal','pessoal','ctps',              'Carteira de Trabalho Digital',   4, false, null,       null,         true,  null,      'documentacao', 'projeto',  null,      false),
      ('pessoal','pessoal','extrato_fgts',      'Extrato do FGTS',                5, false, 'fgts_ou_clt', null,      true,  null,      'documentacao', 'projeto',  null,      false),
      ('pessoal','pessoal','comp_renda',        'Comprovante de Renda',           6, true,  null,       null,         true,  null,      'documentacao', 'projeto',  null,      false),
      -- Cônjuge
      ('pessoal','conjuge','cnh_rg',            'CNH ou RG',                      1, false, 'com_conjuge', null,      true,  null,      'documentacao', 'projeto',  null,      false),
      ('pessoal','conjuge','ctps',              'Carteira de Trabalho Digital',   2, false, 'com_conjuge', null,      true,  null,      'documentacao', 'projeto',  null,      false),
      ('pessoal','conjuge','comp_renda',        'Comprovante de Renda',           3, true,  'com_conjuge', null,      true,  null,      'documentacao', 'projeto',  null,      false),
      -- Dependente
      ('pessoal','dependente_1','cnh_rg',                'CNH ou RG',               1, false, 'dependente', null,      true,  null,      'documentacao', 'projeto',  null,      false),
      ('pessoal','dependente_1','certidao_nascimento',   'Certidão de Nascimento',  2, false, 'dependente', null,      true,  null,      'documentacao', 'projeto',  null,      false),
      ('pessoal','dependente_1','declaracao_parentesco', 'Declaração de Parentesco',3, false, 'dependente', null,      true,  null,      'documentacao', 'projeto',  null,      false),
      -- Projetos
      ('projetos','projetos','projeto_arq',     'Projeto Arquitetônico',          1, false, null,       null,         true,  null,      null,           'licencas', null,      false),
      ('projetos','projetos','projeto_comp',    'Projeto Complementar',           2, false, null,       null,         false, null,      null,           null,       null,      false),
      -- Engenharia e conformidade
      ('engenharia','engenharia','inteiro_teor',      'Inteiro Teor do Lote',                  1,  false, null, null, true,  30,   null, 'projeto',      null, false),
      ('engenharia','engenharia','situacao_juridica', 'Situação Jurídica / Certidão de Ônus',  2,  false, null, null, true,  30,   null, 'eng_caixa',    null, false),
      ('engenharia','engenharia','art',               'ART',                                   3,  false, null, null, true,  null, null, 'eng_caixa',    null, false),
      ('engenharia','engenharia','pci',               'PCI',                                   4,  false, null, null, true,  null, null, 'eng_caixa',    null, false),
      ('engenharia','engenharia','projeto_legal',     'Projeto Legal Aprovado',                5,  false, null, null, true,  null, null, 'eng_caixa',    null, false),
      ('engenharia','engenharia','memorial',          'Memorial Descritivo',                   6,  false, null, null, true,  null, null, 'eng_caixa',    null, false),
      ('engenharia','engenharia','alvara',            'Alvará de Construção',                  7,  false, null, null, true,  null, null, 'contrato',     null, true),
      ('engenharia','engenharia','uso_ocupacao',      'Uso e Ocupação do Solo',                8,  false, null, null, false, null, null, null,           null, false),
      ('engenharia','engenharia','cnd_iptu',          'CND IPTU',                              9,  false, null, null, true,  null, null, null,           null, false),
      ('engenharia','engenharia','cnd_itbi',          'CND ITBI',                              10, false, null, null, true,  null, null, null,           null, false),
      ('engenharia','engenharia','cno',               'CNO',                                   11, false, null, null, true,  null, null, null,           null, true),
      ('engenharia','engenharia','scpo',              'SCPO',                                  12, false, null, null, true,  null, null, null,           null, true),
      ('engenharia','engenharia','declaracao_construcao','Declaração de Construção',          13, false, null, array['sao domingos do maranhao'], true, null, null, 'conformidade', null, false),
      ('engenharia','engenharia','inscricao_imobiliaria','Inscrição Imobiliária',              14, false, null, array['trizidela do vale'],        true, null, null, 'conformidade', null, false),
      -- Contrato
      ('contrato','contrato','contrato_assinado','Contrato Assinado',             1, false, null, null, true, null, null, 'execucao', 30, false),
      ('contrato','contrato','registro_contrato','Registro de Contrato',          2, false, null, null, true, null, null, 'execucao', 30, false),
      -- Entrega
      ('entrega','entrega','termo_recebimento',  'Termo de Recebimento',          1, false, null, null, true, null, null, 'entregue', null, false),
      ('entrega','entrega','termo_vistoria',     'Termo de Vistoria',             2, false, null, null, true, null, null, 'entregue', null, false)
    ) as v(grupo_slug, secao, slug, nome, ordem, multiplo, condicao, somente_municipios,
           obrigatorio, validade_dias, aviso_etapa_lead, aviso_etapa_obra, aviso_prazo_dias, exigido_primeira_medicao)
  on conflict (workspace_id, secao, slug) do nothing;

  -- Intervalo do lembrete de CNO/SCPO/Alvará faltando em Execução (em branco = desligado)
  insert into public.configuracoes (workspace_id, chave, valor, descricao) values
    (p_workspace_id, 'docs_lembrete_primeira_medicao_dias', 7,
     'Intervalo (dias) do lembrete de CNO, SCPO e Alvará faltando com a obra em Execução, até a 1ª medição ser solicitada')
  on conflict (workspace_id, chave) do nothing;
end;
$$;

revoke all on function public.seed_documentos_padrao(uuid) from public, anon, authenticated;

create or replace function public.trigger_seed_documentos_padrao()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.seed_documentos_padrao(new.id);
  return new;
end;
$$;

revoke all on function public.trigger_seed_documentos_padrao() from public, anon, authenticated;

drop trigger if exists workspaces_seed_documentos on public.workspaces;
create trigger workspaces_seed_documentos
  after insert on public.workspaces
  for each row execute function public.trigger_seed_documentos_padrao();

-- Workspaces que já existem (hoje: só a CONCRETIZE ENGENHARIA).
do $$
declare
  v_ws record;
begin
  for v_ws in select id from public.workspaces loop
    perform public.seed_documentos_padrao(v_ws.id);
  end loop;
end;
$$;

-- ── 4. documentos: tipo, emissão e vencimento ─────────────────────────────

alter table public.documentos
  add column if not exists tipo_id    bigint references public.documento_tipos(id) on delete set null,
  add column if not exists emitido_em date,
  add column if not exists vence_em   date,
  add column if not exists origem     text not null default 'upload' check (origem in ('upload', 'marcado', 'link_drive')),
  add column if not exists marcado_por uuid references public.profiles(id),
  add column if not exists marcado_em  timestamptz,
  add column if not exists link_externo text;

alter table public.documentos drop constraint if exists documentos_vence_apos_emissao_check;
alter table public.documentos add constraint documentos_vence_apos_emissao_check
  check (vence_em is null or emitido_em is null or vence_em >= emitido_em);

create index if not exists idx_documentos_tipo on public.documentos (tipo_id) where ativo is not false;

create or replace function public.trg_documento_tipo()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws       uuid;
  v_validade int;
begin
  v_ws := coalesce(new.workspace_id, public.get_my_workspace_id());
  if v_ws is null or (new.lead_id is null and new.obra_id is null) then
    return new;                                    -- órfão ou documento de serviço: não mexe
  end if;
  if new.emitido_em is not null and new.emitido_em > public.hoje_br() then
    raise exception 'A data de emissão não pode ser futura.';
  end if;
  if new.tipo_id is null then
    select t.id into new.tipo_id
      from public.documento_tipos t
     where t.workspace_id = v_ws and t.secao = new.secao and t.slug = new.tipo_doc;
  end if;
  -- "Já tenho (está no Drive)": registra quem marcou e quando
  if new.origem = 'marcado' then
    if new.marcado_por is null then
      new.marcado_por := (select p.id from public.profiles p where p.id = auth.uid());
    end if;
    if new.marcado_em is null then
      new.marcado_em := now();
    end if;
  end if;
  -- mudou só a emissão: o vencimento calculado antes deixa de valer e é recalculado
  if tg_op = 'UPDATE' and new.emitido_em is distinct from old.emitido_em
     and new.vence_em is not distinct from old.vence_em then
    new.vence_em := null;
  end if;
  if new.tipo_id is not null then
    select t.validade_dias into v_validade from public.documento_tipos t where t.id = new.tipo_id;
  end if;
  -- vencimento = emissão + validade do tipo, quando o vencimento não foi informado direto
  if v_validade is not null and new.vence_em is null and new.emitido_em is not null then
    new.vence_em := new.emitido_em + v_validade;
  end if;
  -- documento que vence precisa de data mesmo quando só marcado como "já tenho"
  if new.origem = 'marcado' and v_validade is not null and new.emitido_em is null and new.vence_em is null then
    raise exception 'Informe a data de emissão (ou de vencimento) deste documento.';
  end if;
  return new;
end;
$$;

drop trigger if exists documentos_resolver_tipo on public.documentos;
create trigger documentos_resolver_tipo
  before insert or update of secao, tipo_doc, tipo_id, emitido_em, vence_em, origem on public.documentos
  for each row execute function public.trg_documento_tipo();

-- Documentos que já existem (só os de lead/obra COM workspace)
update public.documentos d
   set tipo_id = t.id
  from public.documento_tipos t
 where d.tipo_id is null
   and d.workspace_id is not null
   and (d.lead_id is not null or d.obra_id is not null)
   and t.workspace_id = d.workspace_id and t.secao = d.secao and t.slug = d.tipo_doc;

-- ── 5. Funções: situação, faltantes e pendências (SÓ AVISO, nunca travam) ──

-- Remove versões anteriores (o retorno mudou); as views são recriadas na seção 6.
drop view if exists public.vw_docs_pendencias_obras;
drop view if exists public.vw_docs_pendencias_leads;
drop function if exists public.fn_docs_faltantes(uuid, uuid, text);
drop function if exists public.fn_docs_situacao(uuid, uuid, text);

-- Texto sem acento e em minúsculas (para comparar município)
create or replace function public.fn_norm_texto(p_texto text)
returns text
language sql
immutable
as $$
  select btrim(translate(lower(coalesce(p_texto, '')),
    'áàâãäéèêëíìîïóòôõöúùûüç', 'aaaaaeeeeiiiiooooouuuuc'))
$$;

-- Situação de cada documento aplicável a um LEAD (p_lead) ou a uma OBRA (p_obra).
--   * security definer: quem pode VER a obra/lead vê a situação, mesmo sem permissão de documentos.
--     Limitada ao workspace do usuário. NUNCA devolve caminho nem link do arquivo (só tem_arquivo).
--   * p_etapa_alvo: simula a etapa (slug) — "e se o processo entrasse nesta etapa?" — para o aviso ao avançar.
--   situacao        faltando | enviado | vencido   (vencido conta como faltando para o aviso)
--   aviso_agora     obrigatório e a etapa de aviso já chegou (sempre falso para obra já Entregue)
--   alerta_ativo    aviso_agora e ainda falta (para quem tem aviso_prazo_dias, só nos primeiros N dias
--                   depois de a obra entrar na etapa de aviso) OU lembrete semanal ativo
--   lembrete_semanal  CNO/SCPO/Alvará faltando com a obra em Execução, até a 1ª medição ser solicitada;
--                   ultimo_lembrete / proximo_lembrete são as datas dos lembretes (a cada N dias a
--                   partir da entrada em Execução)
--   origem          upload | marcado ("já tenho") | link_drive; marcado_por_nome / marcado_em dizem quem e quando
--   sem_data        o tipo vence mas o documento veio sem data de emissão/vencimento
create or replace function public.fn_docs_situacao(
  p_lead uuid default null, p_obra uuid default null, p_etapa_alvo text default null)
returns table (
  tipo_id bigint, grupo_slug text, secao text, slug text, nome text, ordem smallint, multiplo boolean,
  obrigatorio boolean, validade_dias int, aviso_etapa text, aviso_agora boolean, alerta_ativo boolean,
  situacao text, vence_em date, tem_arquivo boolean, origem text, marcado_por_nome text, marcado_em timestamptz,
  sem_data boolean, exigido_primeira_medicao boolean,
  lembrete_semanal boolean, ultimo_lembrete date, proximo_lembrete date)
language plpgsql
stable
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
  v_ws        uuid := public.get_my_workspace_id();
  v_hoje      date := public.hoje_br();
  v_ctx       text;
  v_obra_id   uuid;
  v_lead_id   uuid;
  v_conj      boolean;
  v_dep       boolean;
  v_fgts      boolean;
  v_clt       boolean;
  v_cidade    text;
  v_ordem     int;
  v_entregue  boolean := false;
  v_exec      boolean := false;
  v_med       boolean := false;
  v_exec_dia  date;
  v_int       int;
  v_o         public.obras%rowtype;
  v_l         public.leads%rowtype;
  v_renda_clt constant text[] := array['CLT', 'Carteira Assinada', 'Funcionário Público'];
begin
  if v_ws is null then
    return;
  end if;

  if p_obra is not null then
    if not public.has_permission('obras', 'visualizar') then return; end if;
    select * into v_o from public.obras where id = p_obra and workspace_id = v_ws;
    if not found then return; end if;
    v_ctx := 'obra'; v_obra_id := v_o.id; v_lead_id := v_o.lead_id;
    v_conj := coalesce(v_o.com_conjuge, false);  v_dep := coalesce(v_o.dependente, false);
    v_fgts := coalesce(v_o.fgts_3anos, false);   v_clt := coalesce(v_o.tipo_renda, '') = any (v_renda_clt);
    v_cidade := public.fn_norm_texto(v_o.cidade);
    select e.ordem into v_ordem from public.etapas_obra e
     where e.workspace_id = v_ws and e.slug = coalesce(p_etapa_alvo, v_o.etapa);
    select coalesce(e.etapa_final, false) into v_entregue from public.etapas_obra e
     where e.workspace_id = v_ws and e.slug = v_o.etapa;
    v_entregue := coalesce(v_entregue, false);
    v_exec := (v_o.etapa = 'execucao') and not v_o.encerrada;
    select exists (select 1 from public.medicoes m where m.obra_id = v_o.id and m.status <> 'a_solicitar') into v_med;
    v_int := public.cfg('docs_lembrete_primeira_medicao_dias')::int;
    select (min(h.entrou_em) at time zone 'America/Fortaleza')::date into v_exec_dia
      from public.obra_etapa_historico h where h.obra_id = v_o.id and h.etapa = 'execucao';
    v_exec_dia := coalesce(v_exec_dia, v_hoje);
  elsif p_lead is not null then
    if not public.has_permission('comercial', 'visualizar') then return; end if;
    select * into v_l from public.leads where id = p_lead and workspace_id = v_ws;
    if not found then return; end if;
    v_ctx := 'lead'; v_lead_id := v_l.id;
    v_conj := coalesce(v_l.com_conjuge, false);  v_dep := coalesce(v_l.dependente, false);
    v_fgts := coalesce(v_l.fgts_3anos, false);   v_clt := coalesce(v_l.tipo_renda, '') = any (v_renda_clt);
    select c.ordem into v_ordem from public.etapas_comerciais c
     where c.workspace_id = v_ws and c.slug = coalesce(p_etapa_alvo, v_l.etapa);
  else
    return;
  end if;

  return query
  select t.id, t.grupo_slug, t.secao, t.slug, t.nome, t.ordem, t.multiplo, t.obrigatorio, t.validade_dias,
         x.aviso_etapa,
         (x.aviso_agora and not v_entregue),
         ((x.aviso_agora and not v_entregue and d.situacao <> 'enviado'
            and (t.aviso_prazo_dias is null or v_ctx <> 'obra'
                 or (v_hoje - coalesce((x.entrada at time zone 'America/Fortaleza')::date, v_hoje)) <= t.aviso_prazo_dias))
          or lm.ativo),
         d.situacao, d.vence, (d.origem is not null and d.origem <> 'marcado'), d.origem,
         (select p.nome from public.profiles p where p.id = d.marcado_por), d.marcado_em,
         d.sem_data, t.exigido_primeira_medicao,
         lm.ativo,
         case when lm.ativo then v_exec_dia + ((v_hoje - v_exec_dia) / v_int) * v_int end,
         case when lm.ativo then v_exec_dia + ((v_hoje - v_exec_dia) / v_int) * v_int + v_int end
    from public.documento_tipos t
    join public.documento_grupos g on g.workspace_id = t.workspace_id and g.slug = t.grupo_slug
    cross join lateral (
      select a.etapa as aviso_etapa,
             (t.obrigatorio and a.ordem is not null and v_ordem is not null and v_ordem >= a.ordem) as aviso_agora,
             (select min(h.entrou_em) from public.obra_etapa_historico h
               where v_ctx = 'obra' and h.obra_id = v_obra_id and h.etapa = a.etapa) as entrada
        from (select case when v_ctx = 'obra' then t.aviso_etapa_obra else t.aviso_etapa_lead end as etapa,
                     case when v_ctx = 'obra'
                          then (select e.ordem from public.etapas_obra e
                                 where e.workspace_id = t.workspace_id and e.slug = t.aviso_etapa_obra)
                          else (select c.ordem from public.etapas_comerciais c
                                 where c.workspace_id = t.workspace_id and c.slug = t.aviso_etapa_lead) end as ordem) a
    ) x
    cross join lateral (
      select case when count(*) = 0 then 'faltando'
                  when bool_or(vv.venc is null or vv.venc >= v_hoje) then 'enviado'
                  else 'vencido' end                                                  as situacao,
             max(vv.venc)                                                             as vence,
             (array_agg(vv.origem order by (vv.venc is null or vv.venc >= v_hoje) desc, vv.created_at desc))[1]      as origem,
             (array_agg(vv.marcado_por order by (vv.venc is null or vv.venc >= v_hoje) desc, vv.created_at desc))[1] as marcado_por,
             (array_agg(vv.marcado_em order by (vv.venc is null or vv.venc >= v_hoje) desc, vv.created_at desc))[1]  as marcado_em,
             coalesce(bool_or(t.validade_dias is not null and vv.venc is null), false) as sem_data
        from (select dd.created_at, dd.origem, dd.marcado_por, dd.marcado_em,
                     coalesce(dd.vence_em,
                              case when t.validade_dias is not null and dd.emitido_em is not null
                                   then dd.emitido_em + t.validade_dias end) as venc
                from public.documentos dd
               where dd.ativo is not false
                 and dd.workspace_id = t.workspace_id
                 and (dd.obra_id = v_obra_id or dd.lead_id = v_lead_id)
                 and (dd.tipo_id = t.id
                      or (dd.tipo_id is null and dd.secao = t.secao and dd.tipo_doc = t.slug))) vv
    ) d
    cross join lateral (
      select (v_ctx = 'obra' and t.exigido_primeira_medicao and v_exec and not v_entregue and not v_med
              and d.situacao <> 'enviado' and v_int is not null and v_int > 0) as ativo
    ) lm
   where t.workspace_id = v_ws
     and t.ativo
     and (v_ctx = 'obra' or t.grupo_slug = 'pessoal')                -- lead só tem os documentos pessoais
     and (t.condicao is null
          or (t.condicao = 'com_conjuge' and v_conj)
          or (t.condicao = 'dependente'  and v_dep)
          or (t.condicao = 'fgts_ou_clt' and (v_fgts or v_clt)))
     and (t.somente_municipios is null or v_cidade = any (t.somente_municipios))
   order by g.ordem, t.secao, t.ordem, t.id;
end;
$$;

-- O que falta (ou venceu) ao entrar na etapa p_etapa_alvo. Só informa; quem chama decide o que mostrar.
create or replace function public.fn_docs_faltantes(
  p_lead uuid default null, p_obra uuid default null, p_etapa_alvo text default null)
returns table (tipo_id bigint, nome text, secao text, situacao text, vence_em date, aviso_etapa text)
language sql
stable
set search_path = public
as $$
  select s.tipo_id, s.nome, s.secao, s.situacao, s.vence_em, s.aviso_etapa
    from public.fn_docs_situacao(p_lead, p_obra, p_etapa_alvo) s
   where s.aviso_agora and s.situacao <> 'enviado'
$$;

revoke all on function public.fn_norm_texto(text)                     from public, anon;
revoke all on function public.fn_docs_situacao(uuid, uuid, text)      from public, anon;
revoke all on function public.fn_docs_faltantes(uuid, uuid, text)     from public, anon;
grant execute on function public.fn_norm_texto(text)                  to authenticated, service_role;
grant execute on function public.fn_docs_situacao(uuid, uuid, text)   to authenticated, service_role;
grant execute on function public.fn_docs_faltantes(uuid, uuid, text)  to authenticated, service_role;

-- ── 6. Views de pendências (security_invoker: respeitam a RLS de quem consulta) ──

-- Obras com documento faltando/vencido cuja etapa de aviso já chegou (obras encerradas ficam de fora)
create or replace view public.vw_docs_pendencias_obras with (security_invoker = true) as
select o.workspace_id, o.id as obra_id, o.cliente, o.etapa,
       d.tipo_id, d.secao, d.nome, d.situacao, d.vence_em, d.aviso_etapa, d.alerta_ativo,
       d.lembrete_semanal, d.proximo_lembrete
  from public.obras o
 cross join lateral public.fn_docs_situacao(null, o.id) d
 where o.workspace_id is not null and not o.encerrada
   and (d.aviso_agora or d.lembrete_semanal) and d.situacao <> 'enviado';

-- Leads (ainda não enviados para Obras; a obra carrega os documentos depois) na mesma situação
create or replace view public.vw_docs_pendencias_leads with (security_invoker = true) as
select l.workspace_id, l.id as lead_id, l.nome as cliente, l.etapa,
       d.tipo_id, d.secao, d.nome, d.situacao, d.vence_em, d.aviso_etapa, d.alerta_ativo
  from public.leads l
  join public.etapas_comerciais c on c.workspace_id = l.workspace_id and c.slug = l.etapa and c.tipo <> 'perda'
 cross join lateral public.fn_docs_situacao(l.id, null) d
 where l.workspace_id is not null and not l.encerrada and not coalesce(l.enviado_para_obras, false)
   and c.ordem >= coalesce((select min(c2.ordem)
                              from public.documento_tipos t2
                              join public.etapas_comerciais c2
                                on c2.workspace_id = t2.workspace_id and c2.slug = t2.aviso_etapa_lead
                             where t2.workspace_id = l.workspace_id and t2.ativo and t2.obrigatorio), 1000)
   and d.aviso_agora and d.situacao <> 'enviado';

-- ── 7. Conferência (é o resultado que aparece ao rodar) ───────────────────
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha):
--   grupos = 5, tipos = 32, opcionais = 2, obrigatorios_sem_etapa_de_aviso = 4,
--   com_validade = 2, exigidos_primeira_medicao = 3, lembrete_dias = 7, funcoes = 3,
--   trigger_documentos = true, colunas_documentos = true

select w.nome as workspace,
       (select count(*) from public.documento_grupos g where g.workspace_id = w.id)                          as grupos,
       (select count(*) from public.documento_tipos t where t.workspace_id = w.id)                           as tipos,
       (select count(*) from public.documento_tipos t where t.workspace_id = w.id and not t.obrigatorio)     as opcionais,
       (select count(*) from public.documento_tipos t
         where t.workspace_id = w.id and t.obrigatorio and t.aviso_etapa_lead is null and t.aviso_etapa_obra is null) as obrigatorios_sem_etapa_de_aviso,
       (select count(*) from public.documento_tipos t where t.workspace_id = w.id and t.validade_dias is not null) as com_validade,
       (select count(*) from public.documento_tipos t where t.workspace_id = w.id and t.exigido_primeira_medicao) as exigidos_primeira_medicao,
       (select c.valor from public.configuracoes c
         where c.workspace_id = w.id and c.chave = 'docs_lembrete_primeira_medicao_dias')                    as lembrete_dias,
       (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
         where n.nspname = 'public' and p.proname in ('fn_docs_situacao', 'fn_docs_faltantes', 'fn_norm_texto')) as funcoes,
       exists (select 1 from pg_trigger where tgname = 'documentos_resolver_tipo')                           as trigger_documentos,
       (select count(*) = 7 from information_schema.columns
         where table_schema = 'public' and table_name = 'documentos'
           and column_name in ('tipo_id', 'emitido_em', 'vence_em', 'origem', 'marcado_por', 'marcado_em', 'link_externo')) as colunas_documentos
  from public.workspaces w
 where w.nome = 'CONCRETIZE ENGENHARIA';

-- ── ROLLBACK (comentado) ──────────────────────────────────────────────────
-- drop view if exists public.vw_docs_pendencias_obras, public.vw_docs_pendencias_leads;
-- drop function if exists public.fn_docs_faltantes(uuid, uuid, text);
-- drop function if exists public.fn_docs_situacao(uuid, uuid, text);
-- drop function if exists public.fn_norm_texto(text);
-- drop trigger if exists documentos_resolver_tipo on public.documentos;
-- drop function if exists public.trg_documento_tipo();
-- alter table public.documentos drop column if exists tipo_id, drop column if exists emitido_em, drop column if exists vence_em,
--   drop column if exists origem, drop column if exists marcado_por, drop column if exists marcado_em, drop column if exists link_externo;
-- delete from public.configuracoes where chave = 'docs_lembrete_primeira_medicao_dias';
-- drop trigger if exists workspaces_seed_documentos on public.workspaces;
-- drop function if exists public.trigger_seed_documentos_padrao();
-- drop function if exists public.seed_documentos_padrao(uuid);
-- drop table if exists public.documento_tipos, public.documento_grupos;
