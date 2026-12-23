-- 062: M05 — Financeiro: categorias, status, rateio entre obras (redesign, fase 3)
--
-- O que entra:
--   categorias          categoria obrigatória ligada a um grupo da DRE
--   lancamentos         colunas novas: categoria_id, datas de competência e de
--                       pagamento, modo de rateio, origem, parcelamento
--   lancamento_obras    rateio de um lançamento entre obras (obra nula = custo
--                       geral do escritório) + trava "soma do rateio = valor"
--   fn_salvar_lancamento / fn_excluir_lancamento   gravação transacional (rateio
--                       + parcelas) e regras de arredondamento
--   vw_lancamento_obra, vw_contas_situacao, vw_financeiro_pendencias,
--   vw_lancamentos_pendentes   fonte única dos números do financeiro de OBRAS
--
-- Decisões de 23-24/12/2026 que valem aqui:
--  * Financeiro de Serviços Técnicos é SEPARADO: lançamentos com servico_id
--    nunca entram em lancamento_obras nem nas views de Obras (as views filtram
--    servico_id is null).
--  * Sem obra e sem serviço: os grupos Administrativo, Impostos, Marketing,
--    Operacional e Capital (aporte, empréstimo, investidor: nunca têm obra,
--    decisão de 24/12/2026) viram CUSTO GERAL (linha de rateio com obra nula). O resto
--    (ex.: Custo Obra sem obra) fica SEM linha = pendência; o usuário organiza.
--  * Nada é inventado: categoria, obra, motivo e valores existentes não são
--    alterados. As colunas antigas (categoria, grupo, obra_id, data) continuam
--    sendo gravadas e lidas pelas telas atuais.
--  * Registros SEM workspace_id (restos de demonstração) são IGNORADOS.
--  * data_pagamento dos lançamentos já pagos = a data digitada (o botão "Pagar"
--    foi clicado junto da digitação nos 20 casos existentes).
--  * Categoria: criar, renomear e desativar sempre; excluir só se não houver
--    lançamento; "Sem categoria" é do sistema (seção 2b).
--
-- Diferenças em relação ao SQL da especificação (motivo):
--  * workspace_id + RLS em tudo; a "unidade" de Obras x Serviços é o servico_id
--    que já existe (a spec oferece as duas formas).
--  * grupo_dre aceita também 'receita_servico' (categoria "Pagamento de Cliente",
--    usada por Serviços), 'sem_categoria' (a categoria pendente) e
--    'movimentacao_financeira' (Aporte sócio, Empréstimo, Investidor): entra no
--    FLUXO DE CAIXA, mas a DRE (fn_dre, M06) IGNORA esse grupo.
--  * categorias tem 'grupo_legado' (rótulo antigo: "Custo Obra", "Marketing"...)
--    para as telas atuais continuarem funcionando até serem refeitas.
--  * origem_id é uuid (recebimentos.id é uuid; a spec dizia bigint).
--  * Nomes de categoria de receita mantidos: "Medição Caixa" e "Adiantamento
--    cliente" (a M04 usará esses nomes; a spec chamava de "Repasse de medição").
--  * Compatibilidade: gatilhos mantêm categoria_id, datas e o rateio "único"
--    sincronizados quando a tela ANTIGA grava; a tela nova usa as funções.
--  * Não cria o CHECK de status_pagamento (pago/pendente) ainda: a tela atual
--    ainda pode gravar outro valor; entra quando a tela de lançamentos for refeita.
--  * vw_financeiro_pendencias não tem "liberadas_sem_repasse": depende da M04.
--
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada.

-- ── 0. Data de hoje no horário de Brasília ────────────────────────────────
-- Evita o erro de "dia seguinte à noite" de current_date (o banco roda em UTC).

create or replace function public.hoje_br()
returns date
language sql
stable
as $$
  select (now() at time zone 'America/Fortaleza')::date
$$;

-- ── 1. categorias ─────────────────────────────────────────────────────────

create table if not exists public.categorias (
  id           int generated always as identity primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  nome         text not null,
  tipo         text not null check (tipo in ('entrada','saida')),
  grupo_dre    text not null check (grupo_dre in (
                 'receita_obra','receita_servico','custo_obra',
                 'despesa_administrativa','despesa_operacional','despesa_comercial',
                 'impostos','nao_operacional','movimentacao_financeira','sem_categoria')),
  grupo_legado text,                    -- rótulo usado hoje em lancamentos.grupo
  cor          text,
  pendente     boolean not null default false,   -- true só para "Sem categoria"
  ativo        boolean not null default true,
  ordem        smallint not null default 0,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (workspace_id, tipo, nome),
  check (pendente = (grupo_dre = 'sem_categoria'))
);

alter table public.categorias enable row level security;

drop policy if exists "categorias_select" on public.categorias;
drop policy if exists "categorias_insert" on public.categorias;
drop policy if exists "categorias_update" on public.categorias;
drop policy if exists "categorias_delete" on public.categorias;
create policy "categorias_select" on public.categorias
  for select to authenticated
  using (workspace_id = public.get_my_workspace_id());
create policy "categorias_insert" on public.categorias
  for insert to authenticated
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('financeiro', 'criar'));
create policy "categorias_update" on public.categorias
  for update to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('financeiro', 'editar'))
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('financeiro', 'editar'));
create policy "categorias_delete" on public.categorias
  for delete to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('financeiro', 'excluir'));

create or replace trigger categorias_auto_workspace
  before insert on public.categorias
  for each row execute function public.auto_set_workspace_id();
create or replace trigger categorias_updated_at
  before update on public.categorias
  for each row execute function public.set_updated_at();

-- Semente: as categorias que as telas atuais já oferecem (constants/financeiro.ts)
-- + "Sem categoria" (pendente) para entrada e saída. Roda para todo workspace novo.
create or replace function public.seed_categorias_padrao(p_workspace_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.categorias (workspace_id, nome, tipo, grupo_dre, grupo_legado, cor, pendente, ordem) values
    -- saídas
    (p_workspace_id, 'Material de construção',     'saida', 'custo_obra',             'Custo Obra',     '#3B82F6', false, 1),
    (p_workspace_id, 'Mão de obra',                'saida', 'custo_obra',             'Custo Obra',     '#3B82F6', false, 2),
    (p_workspace_id, 'Projetos e taxas técnicas',  'saida', 'custo_obra',             'Custo Obra',     '#3B82F6', false, 3),
    (p_workspace_id, 'INSS de obra',               'saida', 'custo_obra',             'Custo Obra',     '#3B82F6', false, 4),
    (p_workspace_id, 'Salário / Pro-labore',       'saida', 'despesa_administrativa', 'Administrativo', '#8B5CF6', false, 5),
    (p_workspace_id, 'Aluguel',                    'saida', 'despesa_administrativa', 'Administrativo', '#8B5CF6', false, 6),
    (p_workspace_id, 'Contador / Contabilidade',   'saida', 'despesa_administrativa', 'Administrativo', '#8B5CF6', false, 7),
    (p_workspace_id, 'Manutenção escritório',      'saida', 'despesa_administrativa', 'Administrativo', '#8B5CF6', false, 8),
    (p_workspace_id, 'Tarifas bancárias',          'saida', 'despesa_administrativa', 'Administrativo', '#8B5CF6', false, 9),
    (p_workspace_id, 'Combustível',                'saida', 'despesa_operacional',    'Operacional',    '#06B6D4', false, 10),
    (p_workspace_id, 'Cartório',                   'saida', 'despesa_operacional',    'Operacional',    '#06B6D4', false, 11),
    (p_workspace_id, 'Comissão corretor',          'saida', 'despesa_comercial',      'Comercial',      '#F59E0B', false, 12),
    (p_workspace_id, 'Bônus indicação',            'saida', 'despesa_comercial',      'Comercial',      '#F59E0B', false, 13),
    (p_workspace_id, 'Comissão de Indicação',      'saida', 'despesa_comercial',      'Comercial',      '#F59E0B', false, 14),
    (p_workspace_id, 'DAS / Simples Nacional',     'saida', 'impostos',               'Impostos',       '#EF4444', false, 15),
    (p_workspace_id, 'ISS',                        'saida', 'impostos',               'Impostos',       '#EF4444', false, 16),
    (p_workspace_id, 'INSS folha',                 'saida', 'impostos',               'Impostos',       '#EF4444', false, 17),
    (p_workspace_id, 'FGTS',                       'saida', 'impostos',               'Impostos',       '#EF4444', false, 18),
    (p_workspace_id, 'Influenciador',              'saida', 'despesa_comercial',      'Marketing',      '#EC4899', false, 19),
    (p_workspace_id, 'Tráfego pago',               'saida', 'despesa_comercial',      'Marketing',      '#EC4899', false, 20),
    (p_workspace_id, 'Agência e filmmaker',        'saida', 'despesa_comercial',      'Marketing',      '#EC4899', false, 21),
    (p_workspace_id, 'Sem categoria',              'saida', 'sem_categoria',          null,             '#94A3B8', true,  99),
    -- entradas
    (p_workspace_id, 'Medição Caixa',              'entrada', 'receita_obra',         'Receita Obras',  '#10B981', false, 1),
    (p_workspace_id, 'Adiantamento cliente',       'entrada', 'receita_obra',         'Receita Obras',  '#10B981', false, 2),
    (p_workspace_id, 'Venda de lote',              'entrada', 'receita_obra',         'Receita Obras',  '#10B981', false, 3),
    (p_workspace_id, 'Receita diversa',            'entrada', 'nao_operacional',      'Receita Outras', '#34D399', false, 4),
    (p_workspace_id, 'Aporte sócio',               'entrada', 'movimentacao_financeira', 'Capital',     '#6366F1', false, 5),
    (p_workspace_id, 'Empréstimo',                 'entrada', 'movimentacao_financeira', 'Capital',     '#6366F1', false, 6),
    (p_workspace_id, 'Investidor',                 'entrada', 'movimentacao_financeira', 'Capital',     '#6366F1', false, 7),
    (p_workspace_id, 'Pagamento de Cliente',       'entrada', 'receita_servico',      'Receita Serviços Técnicos', '#EC4899', false, 8),
    (p_workspace_id, 'Sem categoria',              'entrada', 'sem_categoria',        null,             '#94A3B8', true,  99)
  on conflict (workspace_id, tipo, nome) do nothing;
end;
$$;

revoke all on function public.seed_categorias_padrao(uuid) from public, anon, authenticated;

create or replace function public.trigger_seed_categorias_padrao()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.seed_categorias_padrao(new.id);
  return new;
end;
$$;

revoke all on function public.trigger_seed_categorias_padrao() from public, anon, authenticated;

drop trigger if exists workspaces_seed_categorias on public.workspaces;
create trigger workspaces_seed_categorias
  after insert on public.workspaces
  for each row execute function public.trigger_seed_categorias_padrao();

do $$
declare
  v_ws record;
begin
  for v_ws in select id from public.workspaces loop
    perform public.seed_categorias_padrao(v_ws.id);
  end loop;
end;
$$;

-- Categorias que já estão em uso nos lançamentos e não estão na semente:
-- entram com o grupo da DRE deduzido do rótulo antigo. O que não tem
-- correspondência (ex.: "Outros") NÃO é criado: cai em "Sem categoria".
insert into public.categorias (workspace_id, nome, tipo, grupo_dre, grupo_legado, ordem)
select x.workspace_id, x.categoria, x.tipo, x.grupo_dre, x.grupo, 90
  from (
    select distinct l.workspace_id, l.categoria, l.tipo, l.grupo,
           case l.grupo
             when 'Custo Obra'                 then 'custo_obra'
             when 'Administrativo'             then 'despesa_administrativa'
             when 'Operacional'                then 'despesa_operacional'
             when 'Comercial'                  then 'despesa_comercial'
             when 'Marketing'                  then 'despesa_comercial'
             when 'Impostos'                   then 'impostos'
             when 'Receita Obras'              then 'receita_obra'
             when 'Receita Serviços Técnicos'  then 'receita_servico'
             when 'Receita Outras'             then 'nao_operacional'
             when 'Capital'                    then 'nao_operacional'
           end as grupo_dre
      from public.lancamentos l
     where l.workspace_id is not null
       and l.categoria is not null
       and l.grupo is not null
  ) x
 where x.grupo_dre is not null
   and not exists (select 1 from public.categorias c
                    where c.workspace_id = x.workspace_id and c.tipo = x.tipo and c.nome = x.categoria)
on conflict (workspace_id, tipo, nome) do nothing;

-- ── 2. Colunas novas em lancamentos ───────────────────────────────────────

alter table public.lancamentos
  add column if not exists categoria_id     int references public.categorias(id),
  add column if not exists data_competencia date,
  add column if not exists data_pagamento   date,
  add column if not exists rateio_modo      text not null default 'unico',
  add column if not exists origem           text not null default 'manual',
  add column if not exists origem_id        uuid,
  add column if not exists parcelamento_id  uuid;

alter table public.lancamentos drop constraint if exists lancamentos_rateio_modo_check;
alter table public.lancamentos add constraint lancamentos_rateio_modo_check
  check (rateio_modo in ('unico','percentual','valor','iguais'));
alter table public.lancamentos drop constraint if exists lancamentos_origem_check;
alter table public.lancamentos add constraint lancamentos_origem_check
  check (origem in ('manual','repasse','comissao'));

-- ── 2b. Regras de uso das categorias ──────────────────────────────────────
-- Categoria pode ser CRIADA, RENOMEADA e DESATIVADA. Nunca é excluída se houver
-- lançamento (desative em vez de excluir). "Sem categoria" é do sistema.
-- Ao renomear, o texto antigo (lancamentos.categoria) acompanha, para as telas
-- atuais continuarem mostrando o nome certo.

create or replace function public.trg_categoria_protege()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_n int;
begin
  if tg_op = 'DELETE' then
    if old.pendente then
      raise exception 'A categoria "%" é do sistema e não pode ser excluída.', old.nome;
    end if;
    select count(*) into v_n from public.lancamentos where categoria_id = old.id;
    if v_n > 0 then
      raise exception 'A categoria "%" tem % lançamento(s) e não pode ser excluída. Desative-a em vez de excluir.',
        old.nome, v_n using errcode = 'foreign_key_violation';
    end if;
    return old;
  end if;

  if new.pendente is distinct from old.pendente then
    raise exception 'A marca de categoria pendente não pode ser alterada.';
  end if;
  if old.pendente
     and (new.nome is distinct from old.nome
          or new.tipo is distinct from old.tipo
          or new.grupo_dre is distinct from old.grupo_dre
          or new.ativo = false) then
    raise exception 'A categoria "%" é do sistema: não pode ser renomeada, alterada nem desativada.', old.nome;
  end if;
  if new.tipo is distinct from old.tipo
     and exists (select 1 from public.lancamentos where categoria_id = old.id) then
    raise exception 'A categoria "%" já tem lançamentos: não dá para trocar entre entrada e saída.', old.nome;
  end if;
  return new;
end;
$$;

create or replace function public.trg_categoria_renomeada()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.nome is distinct from old.nome then
    update public.lancamentos set categoria = new.nome
     where categoria_id = new.id and categoria is distinct from new.nome;
  end if;
  if new.grupo_legado is distinct from old.grupo_legado then
    update public.lancamentos set grupo = new.grupo_legado where categoria_id = new.id;
  end if;
  return null;
end;
$$;

drop trigger if exists categorias_protege on public.categorias;
create trigger categorias_protege
  before update or delete on public.categorias
  for each row execute function public.trg_categoria_protege();

drop trigger if exists categorias_renomeada on public.categorias;
create trigger categorias_renomeada
  after update on public.categorias
  for each row execute function public.trg_categoria_renomeada();

-- ── 3. lancamento_obras (rateio) ──────────────────────────────────────────

create table if not exists public.lancamento_obras (
  id            bigint generated always as identity primary key,
  workspace_id  uuid not null references public.workspaces(id) on delete cascade,
  lancamento_id uuid not null references public.lancamentos(id) on delete cascade,
  obra_id       uuid references public.obras(id),      -- null = custo geral (escritório)
  percentual    numeric(7,4) not null check (percentual > 0 and percentual <= 100),
  valor         numeric(14,2) not null check (valor > 0),
  created_at    timestamptz not null default now()
);

create unique index if not exists lancamento_obras_destino_unico
  on public.lancamento_obras (lancamento_id, coalesce(obra_id, '00000000-0000-0000-0000-000000000000'::uuid));
create index if not exists idx_lancamento_obras_obra on public.lancamento_obras (obra_id);
create index if not exists idx_lancamento_obras_lancamento on public.lancamento_obras (lancamento_id);

alter table public.lancamento_obras enable row level security;

drop policy if exists "lancamento_obras_select" on public.lancamento_obras;
drop policy if exists "lancamento_obras_insert" on public.lancamento_obras;
drop policy if exists "lancamento_obras_update" on public.lancamento_obras;
drop policy if exists "lancamento_obras_delete" on public.lancamento_obras;
create policy "lancamento_obras_select" on public.lancamento_obras
  for select to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('financeiro', 'visualizar'));
create policy "lancamento_obras_insert" on public.lancamento_obras
  for insert to authenticated
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('financeiro', 'criar'));
create policy "lancamento_obras_update" on public.lancamento_obras
  for update to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('financeiro', 'editar'))
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('financeiro', 'editar'));
create policy "lancamento_obras_delete" on public.lancamento_obras
  for delete to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('financeiro', 'excluir'));

create or replace trigger lancamento_obras_auto_workspace
  before insert on public.lancamento_obras
  for each row execute function public.auto_set_workspace_id();

-- Trava no banco (mesmo que a tela falhe): a soma do rateio tem que ser igual
-- ao valor do lançamento. Conferida no fim da transação (deferida), para que
-- várias linhas possam ser gravadas juntas.
create or replace function public.trg_rateio_check()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id    uuid;
  v_total numeric;
  v_soma  numeric;
begin
  -- (if/else e não "case": o id de lancamento_obras é número e o lancamento_id é uuid)
  if tg_table_name = 'lancamentos' then
    v_id := new.id;
  else
    v_id := coalesce(new.lancamento_id, old.lancamento_id);
  end if;
  select valor into v_total from public.lancamentos where id = v_id;
  if v_total is null then
    return null;                           -- lançamento apagado junto com as linhas
  end if;
  select coalesce(sum(valor), 0) into v_soma from public.lancamento_obras where lancamento_id = v_id;
  if v_soma > 0 and abs(v_soma - v_total) > 0.009 then
    raise exception 'O rateio soma R$ % mas o lançamento é de R$ %.', v_soma, v_total
      using errcode = 'check_violation';
  end if;
  return null;
end;
$$;

drop trigger if exists rateio_check_linhas on public.lancamento_obras;
create constraint trigger rateio_check_linhas
  after insert or update or delete on public.lancamento_obras
  deferrable initially deferred
  for each row execute function public.trg_rateio_check();

drop trigger if exists rateio_check_valor on public.lancamentos;
create constraint trigger rateio_check_valor
  after update of valor on public.lancamentos
  deferrable initially deferred
  for each row execute function public.trg_rateio_check();

-- ── 4. Migração dos dados existentes ──────────────────────────────────────
-- (antes dos gatilhos de compatibilidade da seção 5, para não dispará-los.)
-- Só lançamentos COM workspace; os sem workspace são ignorados.

-- 4.1 Regra transitória do rótulo antigo: quais grupos viram custo geral
--     quando o lançamento não tem obra (decisão de 23/12/2026).
create or replace function public.fn_sem_obra_e_custo_geral(p_grupo text)
returns boolean
language sql
immutable
as $$
  select coalesce(p_grupo in ('Administrativo', 'Impostos', 'Marketing', 'Operacional', 'Capital'), false)
$$;

-- 4.2 Categoria: casa pelo nome (e tipo); o que não casar vai para "Sem categoria".
update public.lancamentos l
   set categoria_id = coalesce(
         (select c.id from public.categorias c
           where c.workspace_id = l.workspace_id and c.tipo = l.tipo and c.nome = l.categoria),
         (select c.id from public.categorias c
           where c.workspace_id = l.workspace_id and c.tipo = l.tipo and c.pendente))
 where l.workspace_id is not null
   and l.categoria_id is null;

-- 4.3 Datas. Competência = data. Pagamento (só dos pagos) = a data digitada
--     (decisão de 24/12/2026: nos 20 casos com "Pagar", o botão foi clicado de
--     0 a 5 minutos depois de criar o lançamento, ou seja, é só a hora da
--     digitação; a data real do pagamento é a que foi digitada).
--     Nada é inventado: pendentes ficam sem data de pagamento.
update public.lancamentos
   set data_competencia = data
 where workspace_id is not null and data_competencia is null;

update public.lancamentos
   set data_pagamento = data
 where workspace_id is not null
   and status_pagamento = 'pago'
   and data_pagamento is null;

-- 4.4 Lançamentos criados por "Registrar recebimento" são gerados pelo sistema.
update public.lancamentos l
   set origem = 'repasse', origem_id = r.id
  from public.recebimentos r
 where r.lancamento_id = l.id
   and l.workspace_id is not null
   and l.origem = 'manual';

-- 4.5 Parcelas antigas: agrupa as parcelas da mesma compra.
with g as (
  select workspace_id, tipo, categoria, obra_id, parcela_total,
         regexp_replace(descricao, '\s*\(\d+/\d+\)\s*$', '') as descricao_base,
         gen_random_uuid() as pid
    from public.lancamentos
   where workspace_id is not null and parcela_total > 1 and parcelamento_id is null
   group by workspace_id, tipo, categoria, obra_id, parcela_total,
            regexp_replace(descricao, '\s*\(\d+/\d+\)\s*$', '')
)
update public.lancamentos l
   set parcelamento_id = g.pid
  from g
 where l.workspace_id = g.workspace_id
   and l.tipo = g.tipo
   and l.categoria is not distinct from g.categoria
   and l.obra_id is not distinct from g.obra_id
   and l.parcela_total = g.parcela_total
   and regexp_replace(l.descricao, '\s*\(\d+/\d+\)\s*$', '') = g.descricao_base
   and l.parcelamento_id is null;

-- 4.6 Rateio: lançamento com obra -> 100% na obra; sem obra e sem serviço nos
--     grupos de custo geral -> linha com obra nula. O resto fica sem linha
--     (pendência). Lançamento de serviço nunca entra aqui.
insert into public.lancamento_obras (workspace_id, lancamento_id, obra_id, percentual, valor)
select l.workspace_id, l.id, l.obra_id, 100, round(l.valor, 2)
  from public.lancamentos l
 where l.workspace_id is not null
   and l.servico_id is null
   and (l.obra_id is not null or public.fn_sem_obra_e_custo_geral(l.grupo))
   and not exists (select 1 from public.lancamento_obras r where r.lancamento_id = l.id);

-- ── 5. Compatibilidade com as telas atuais ────────────────────────────────
-- Enquanto a tela de lançamentos antiga grava direto em "lancamentos" (sem
-- categoria_id, sem rateio), estes gatilhos mantêm os campos novos coerentes.
-- A tela nova usa fn_salvar_lancamento, que liga o aviso
-- 'obraflow.rateio_manual' para os gatilhos não mexerem no rateio.

create or replace function public.trg_lancamento_antes()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws  uuid;
  v_cat int;
begin
  v_ws := coalesce(new.workspace_id, public.get_my_workspace_id());

  -- categoria_id a partir do nome (tela antiga grava só o texto)
  if v_ws is not null
     and ((tg_op = 'INSERT' and new.categoria_id is null)
       or (tg_op = 'UPDATE'
           and new.categoria is distinct from old.categoria
           and new.categoria_id is not distinct from old.categoria_id)) then
    select c.id into v_cat from public.categorias c
     where c.workspace_id = v_ws and c.tipo = new.tipo and c.nome = new.categoria
     limit 1;
    if v_cat is null then
      select c.id into v_cat from public.categorias c
       where c.workspace_id = v_ws and c.tipo = new.tipo and c.pendente
       limit 1;
    end if;
    new.categoria_id := v_cat;
  end if;

  -- datas
  if tg_op = 'UPDATE' then
    if new.data_competencia is not distinct from old.data_competencia
       and old.data_competencia is not distinct from old.data
       and new.data is distinct from old.data then
      new.data_competencia := new.data;
    end if;
    -- se a data digitada muda e a de pagamento a acompanhava, continua acompanhando
    if new.status_pagamento = 'pago' and old.status_pagamento = 'pago'
       and new.data_pagamento is not distinct from old.data_pagamento
       and old.data_pagamento is not distinct from old.data
       and new.data is distinct from old.data then
      new.data_pagamento := new.data;
    end if;
  end if;
  if new.data_competencia is null then
    new.data_competencia := new.data;
  end if;
  if new.status_pagamento = 'pago' then
    if new.data_pagamento is null then
      -- Regra: vale a data digitada. Exceção: item que estava pendente e foi
      -- marcado como pago (botão "Pagar") mais de 1 hora depois de criado vale o
      -- dia do clique; clique logo após a criação é só hora de digitação.
      new.data_pagamento := case
        when tg_op = 'UPDATE'
             and old.status_pagamento is distinct from 'pago'
             and new.data_confirmacao is not null
             and new.data_confirmacao > old.created_at + interval '1 hour'
          then (new.data_confirmacao at time zone 'America/Fortaleza')::date
        else new.data
      end;
    end if;
  else
    new.data_pagamento := null;
  end if;

  return new;
end;
$$;

create or replace function public.trg_lancamento_depois()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.workspace_id is null then
    return null;                                           -- órfão: ignora
  end if;
  if current_setting('obraflow.rateio_manual', true) = '1' then
    return null;                                           -- veio de fn_salvar_lancamento
  end if;
  if new.servico_id is not null then
    delete from public.lancamento_obras where lancamento_id = new.id;
    return null;                                           -- serviço: fora do rateio de obras
  end if;
  if new.rateio_modo <> 'unico' then
    return null;                                           -- rateio manual: não mexer
  end if;
  if tg_op = 'UPDATE'
     and new.obra_id is not distinct from old.obra_id
     and new.valor is not distinct from old.valor
     and new.grupo is not distinct from old.grupo
     and new.servico_id is not distinct from old.servico_id then
    return null;                                           -- nada que afete o rateio
  end if;

  delete from public.lancamento_obras where lancamento_id = new.id;
  if new.obra_id is not null or public.fn_sem_obra_e_custo_geral(new.grupo) then
    insert into public.lancamento_obras (workspace_id, lancamento_id, obra_id, percentual, valor)
    values (new.workspace_id, new.id, new.obra_id, 100, round(new.valor, 2));
  end if;
  return null;
end;
$$;

drop trigger if exists lancamentos_compat_antes on public.lancamentos;
create trigger lancamentos_compat_antes
  before insert or update on public.lancamentos
  for each row execute function public.trg_lancamento_antes();

drop trigger if exists lancamentos_compat_depois on public.lancamentos;
create trigger lancamentos_compat_depois
  after insert or update on public.lancamentos
  for each row execute function public.trg_lancamento_depois();

-- ── 6. Cálculo do rateio (arredondamento: a última linha absorve os centavos) ─

create or replace function public.fn_calcular_rateio(p_total numeric, p_modo text, p_itens jsonb)
returns table (obra_id uuid, percentual numeric, valor numeric)
language plpgsql
immutable
as $$
declare
  v_n      int := coalesce(jsonb_array_length(p_itens), 0);
  v_obras  uuid[]    := '{}';
  v_in_pct numeric[] := '{}';
  v_in_val numeric[] := '{}';
  v_pcts   numeric[] := '{}';
  v_vals   numeric[] := '{}';
  v_soma   numeric;
  v_ac_pct numeric := 0;
  v_ac_val numeric := 0;
  i        int;
begin
  if p_total is null or p_total <= 0 then
    raise exception 'Valor do lançamento inválido para o rateio.';
  end if;
  if v_n = 0 then
    return;                                  -- sem destino: nenhuma linha (pendência)
  end if;
  if p_modo not in ('unico','percentual','valor','iguais') then
    raise exception 'Modo de rateio inválido: %.', p_modo;
  end if;

  for i in 0 .. v_n - 1 loop
    v_obras  := array_append(v_obras,  nullif(p_itens->i->>'obra_id', '')::uuid);
    v_in_pct := array_append(v_in_pct, nullif(p_itens->i->>'percentual', '')::numeric);
    v_in_val := array_append(v_in_val, nullif(p_itens->i->>'valor', '')::numeric);
  end loop;

  if (select count(*) from unnest(v_obras) as t(o) where o is not null)
     <> (select count(distinct o) from unnest(v_obras) as t(o) where o is not null) then
    raise exception 'A mesma obra aparece mais de uma vez no rateio.';
  end if;
  if (select count(*) from unnest(v_obras) as t(o) where o is null) > 1 then
    raise exception 'Só pode haver uma linha de custo geral no rateio.';
  end if;

  if p_modo = 'unico' then
    if v_n <> 1 then
      raise exception 'Rateio único exige exatamente um destino.';
    end if;
    v_pcts := array[100::numeric];
    v_vals := array[round(p_total, 2)];

  elsif p_modo = 'iguais' then
    for i in 1 .. v_n loop
      if i < v_n then
        v_vals   := array_append(v_vals, round(p_total / v_n, 2));
        v_pcts   := array_append(v_pcts, round(100.0 / v_n, 4));
        v_ac_val := v_ac_val + v_vals[i];
        v_ac_pct := v_ac_pct + v_pcts[i];
      else
        v_vals := array_append(v_vals, round(p_total, 2) - v_ac_val);
        v_pcts := array_append(v_pcts, 100 - v_ac_pct);
      end if;
    end loop;

  elsif p_modo = 'percentual' then
    if exists (select 1 from unnest(v_in_pct) as t(x) where x is null or x <= 0) then
      raise exception 'Informe o percentual de cada destino do rateio.';
    end if;
    select sum(x) into v_soma from unnest(v_in_pct) as t(x);
    if abs(v_soma - 100) > 0.0001 then
      raise exception 'Os percentuais do rateio somam % e precisam somar 100.', v_soma;
    end if;
    for i in 1 .. v_n loop
      v_pcts := array_append(v_pcts, v_in_pct[i]);
      if i < v_n then
        v_vals   := array_append(v_vals, round(p_total * v_in_pct[i] / 100, 2));
        v_ac_val := v_ac_val + v_vals[i];
      else
        v_vals := array_append(v_vals, round(p_total, 2) - v_ac_val);
      end if;
    end loop;

  else  -- 'valor'
    if exists (select 1 from unnest(v_in_val) as t(x) where x is null or x <= 0) then
      raise exception 'Informe o valor de cada destino do rateio.';
    end if;
    select sum(x) into v_soma from unnest(v_in_val) as t(x);
    if abs(v_soma - round(p_total, 2)) > 0.009 then
      raise exception 'Os valores do rateio somam R$ % mas o lançamento é de R$ %.', v_soma, round(p_total, 2);
    end if;
    for i in 1 .. v_n loop
      v_vals := array_append(v_vals, v_in_val[i]);
      if i < v_n then
        v_pcts   := array_append(v_pcts, round(v_in_val[i] / p_total * 100, 4));
        v_ac_pct := v_ac_pct + v_pcts[i];
      else
        v_pcts := array_append(v_pcts, 100 - v_ac_pct);
      end if;
    end loop;
  end if;

  for i in 1 .. v_n loop
    if v_vals[i] <= 0 or v_pcts[i] <= 0 then
      raise exception 'O rateio gerou valor zerado para um dos destinos. Ajuste os percentuais.';
    end if;
    obra_id    := v_obras[i];
    percentual := v_pcts[i];
    valor      := v_vals[i];
    return next;
  end loop;
end;
$$;

-- ── 7. fn_salvar_lancamento: grava lançamento + parcelas + rateio, numa transação ─
-- payload (jsonb):
--   id              uuid        (só ao editar)
--   escopo          'esta' | 'esta_e_seguintes'   (ao editar uma parcela)
--   tipo            'entrada' | 'saida'
--   categoria_id    int         (obrigatória; não pode ser "Sem categoria")
--   descricao, valor (total da compra), data, data_vencimento, forma_pagamento,
--   status_pagamento ('pago'|'pendente'), data_pagamento, conta_bancaria_id, obs
--   rateio          { modo: 'unico'|'percentual'|'valor'|'iguais',
--                     itens: [ { obra_id: uuid|null, percentual?, valor? } ] }
--                   (itens vazio = sem obra = pendência; obra_id null = custo geral)
--   parcelas        [ { vencimento, valor, status_pagamento?, data_pagamento? } ]
--                   (2 ou mais = compra parcelada; a soma tem que dar o valor)
-- Parcelas + rateio: o rateio vale para cada parcela com os mesmos percentuais.
-- Devolve { ok, ids, parcelamento_id }.

create or replace function public.fn_salvar_lancamento(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws         uuid := public.get_my_workspace_id();
  v_id         uuid := nullif(p_payload->>'id', '')::uuid;
  v_escopo     text := coalesce(nullif(p_payload->>'escopo', ''), 'esta');
  v_tipo       text;
  v_valor      numeric;
  v_data       date;
  v_venc       date;
  v_status     text;
  v_forma      text;
  v_conta      uuid;
  v_obs        text;
  v_desc       text;
  v_dpag       date;
  v_cat        public.categorias%rowtype;
  v_tem_rateio boolean := jsonb_exists(p_payload, 'rateio');
  v_modo       text := coalesce(nullif(p_payload #>> '{rateio,modo}', ''), 'unico');
  v_itens      jsonb := coalesce(p_payload #> '{rateio,itens}', '[]'::jsonb);
  v_itens_pct  jsonb;
  v_parcelas   jsonb := p_payload->'parcelas';
  v_np         int := coalesce(jsonb_array_length(v_parcelas), 0);
  v_pid        uuid;
  v_ids        uuid[] := '{}';
  v_row        public.lancamentos%rowtype;
  v_t          public.lancamentos%rowtype;
  v_novo       uuid;
  v_obra_unica uuid;
  v_valor_k    numeric;
  v_venc_k     date;
  v_status_k   text;
  v_data_k     date;
  v_dpag_k     date;
  v_soma       numeric := 0;
  v_itens_old  jsonb;
  k            int;
begin
  if v_ws is null then
    raise exception 'Usuário sem workspace.' using errcode = '42501';
  end if;
  if not public.has_permission('financeiro', case when v_id is null then 'criar' else 'editar' end) then
    raise exception 'Você não tem permissão para % lançamentos.',
      case when v_id is null then 'criar' else 'editar' end using errcode = '42501';
  end if;

  v_tipo := p_payload->>'tipo';
  if v_tipo is null or v_tipo not in ('entrada','saida') then
    raise exception 'Tipo inválido: use entrada ou saída.';
  end if;
  v_valor := nullif(p_payload->>'valor', '')::numeric;
  if v_valor is null or v_valor <= 0 then
    raise exception 'Informe um valor maior que zero.';
  end if;
  v_data := nullif(p_payload->>'data', '')::date;
  if v_data is null then
    raise exception 'Informe a data.';
  end if;
  v_desc := btrim(coalesce(p_payload->>'descricao', ''));
  if v_desc = '' then
    raise exception 'Informe a descrição.';
  end if;
  v_venc   := nullif(p_payload->>'data_vencimento', '')::date;
  v_status := coalesce(nullif(p_payload->>'status_pagamento', ''),
                       case when v_tipo = 'entrada' then 'pago' else 'pendente' end);
  if v_status not in ('pago','pendente') then
    raise exception 'Status inválido: use pago ou pendente.';
  end if;
  v_forma := nullif(p_payload->>'forma_pagamento', '');
  v_conta := nullif(p_payload->>'conta_bancaria_id', '')::uuid;
  v_obs   := nullif(p_payload->>'obs', '');
  v_dpag  := nullif(p_payload->>'data_pagamento', '')::date;

  select * into v_cat from public.categorias
   where id = nullif(p_payload->>'categoria_id', '')::int and workspace_id = v_ws and ativo;
  if not found then
    raise exception 'Escolha uma categoria válida.';
  end if;
  if v_cat.tipo <> v_tipo then
    raise exception 'A categoria "%" não é de %.', v_cat.nome,
      case when v_tipo = 'entrada' then 'entrada' else 'saída' end;
  end if;
  if v_cat.pendente then
    raise exception 'Escolha uma categoria (não use "Sem categoria").';
  end if;
  if v_conta is not null
     and not exists (select 1 from public.contas_bancarias where id = v_conta and workspace_id = v_ws) then
    raise exception 'Conta bancária não encontrada.';
  end if;
  if exists (select 1 from jsonb_array_elements(v_itens) e
              where nullif(e->>'obra_id', '') is not null
                and not exists (select 1 from public.obras o
                                 where o.id = (e->>'obra_id')::uuid and o.workspace_id = v_ws)) then
    raise exception 'Alguma obra do rateio não existe neste workspace.';
  end if;

  perform set_config('obraflow.rateio_manual', '1', true);

  -- compatibilidade com as telas antigas: obra_id só quando há UM destino com obra
  if v_modo = 'unico' and jsonb_array_length(v_itens) = 1 then
    v_obra_unica := nullif(v_itens->0->>'obra_id', '')::uuid;
  end if;

  -- compra parcelada: o rateio vale para cada parcela com os mesmos percentuais
  if jsonb_array_length(v_itens) > 0 and (v_np > 1 or v_tem_rateio) then
    select jsonb_agg(jsonb_build_object('obra_id', r.obra_id, 'percentual', r.percentual))
      into v_itens_pct
      from public.fn_calcular_rateio(v_valor, v_modo, v_itens) r;
  end if;

  if v_id is null then
    -- ── novo lançamento (ou compra parcelada) ───────────────────────────
    if v_np > 1 then
      v_pid := gen_random_uuid();
      for k in 0 .. v_np - 1 loop
        v_soma := v_soma + coalesce(nullif(v_parcelas->k->>'valor', '')::numeric, 0);
      end loop;
      if abs(v_soma - v_valor) > 0.009 then
        raise exception 'As parcelas somam R$ % mas o total é R$ %.', v_soma, v_valor;
      end if;
    end if;

    for k in 0 .. greatest(v_np, 1) - 1 loop
      if v_np > 1 then
        v_valor_k  := nullif(v_parcelas->k->>'valor', '')::numeric;
        v_venc_k   := nullif(v_parcelas->k->>'vencimento', '')::date;
        v_status_k := coalesce(nullif(v_parcelas->k->>'status_pagamento', ''), 'pendente');
        if v_valor_k is null or v_valor_k <= 0 then
          raise exception 'A parcela % está com valor inválido.', k + 1;
        end if;
        if v_venc_k is null then
          raise exception 'Informe o vencimento da parcela %.', k + 1;
        end if;
        if v_status_k not in ('pago','pendente') then
          raise exception 'Status inválido na parcela %.', k + 1;
        end if;
        v_data_k := v_venc_k;                 -- convenção da tela atual: data = vencimento da parcela
        v_dpag_k := nullif(v_parcelas->k->>'data_pagamento', '')::date;
      else
        v_valor_k := v_valor; v_venc_k := v_venc; v_status_k := v_status;
        v_data_k := v_data;   v_dpag_k := v_dpag;
      end if;

      insert into public.lancamentos (
        workspace_id, user_id, tipo, categoria, grupo, categoria_id, descricao, valor, data,
        data_vencimento, data_pagamento, forma_pagamento, status_pagamento, conta_bancaria_id,
        obs, obra_id, rateio_modo, origem, parcelamento_id, parcela_num, parcela_total
      ) values (
        v_ws, auth.uid(), v_tipo, v_cat.nome, v_cat.grupo_legado, v_cat.id,
        case when v_np > 1 then v_desc || ' (' || (k + 1) || '/' || v_np || ')' else v_desc end,
        v_valor_k, v_data_k, v_venc_k,
        case when v_status_k = 'pago' then coalesce(v_dpag_k, v_data_k) end,
        v_forma, v_status_k, v_conta, v_obs, v_obra_unica, v_modo, 'manual', v_pid,
        case when v_np > 1 then k + 1 end, case when v_np > 1 then v_np end
      ) returning id into v_novo;
      v_ids := array_append(v_ids, v_novo);

      insert into public.lancamento_obras (workspace_id, lancamento_id, obra_id, percentual, valor)
      select v_ws, v_novo, r.obra_id, r.percentual, r.valor
        from public.fn_calcular_rateio(
               v_valor_k,
               case when v_np > 1 and v_itens_pct is not null then 'percentual' else v_modo end,
               case when v_np > 1 and v_itens_pct is not null then v_itens_pct else v_itens end) r;
    end loop;

  else
    -- ── edição ──────────────────────────────────────────────────────────
    if v_np > 1 then
      raise exception 'Um lançamento existente não pode virar compra parcelada.';
    end if;
    if v_escopo not in ('esta','esta_e_seguintes') then
      raise exception 'Escopo inválido: use esta ou esta_e_seguintes.';
    end if;
    select * into v_row from public.lancamentos
     where id = v_id and workspace_id = v_ws for update;
    if not found then
      raise exception 'Lançamento não encontrado.';
    end if;
    if v_row.servico_id is not null then
      raise exception 'Este lançamento é de Serviços técnicos e não pode ser editado aqui.';
    end if;
    if v_row.origem <> 'manual' then
      raise exception 'Este lançamento foi gerado automaticamente (%) e não pode ser editado aqui.', v_row.origem;
    end if;

    for v_t in
      select * from public.lancamentos
       where workspace_id = v_ws and origem = 'manual' and servico_id is null
         and (id = v_id
              or (v_escopo = 'esta_e_seguintes' and v_row.parcelamento_id is not null
                  and parcelamento_id = v_row.parcelamento_id and parcela_num >= v_row.parcela_num))
       order by parcela_num nulls first
       for update
    loop
      if v_t.id = v_id then
        -- a parcela escolhida recebe todos os campos
        update public.lancamentos set
          tipo = v_tipo, categoria = v_cat.nome, grupo = v_cat.grupo_legado, categoria_id = v_cat.id,
          descricao = v_desc, valor = v_valor, data = v_data, data_vencimento = v_venc,
          forma_pagamento = v_forma, status_pagamento = v_status,
          data_pagamento = case when v_status = 'pago' then coalesce(v_dpag, v_t.data_pagamento, v_data) end,
          conta_bancaria_id = v_conta, obs = v_obs,
          obra_id     = case when v_tem_rateio then v_obra_unica else obra_id end,
          rateio_modo = case when v_tem_rateio then v_modo else rateio_modo end
         where id = v_t.id;
        v_valor_k := v_valor;
      else
        -- as seguintes: só campos compartilhados (valor, vencimento e status continuam os delas)
        update public.lancamentos set
          categoria = v_cat.nome, grupo = v_cat.grupo_legado, categoria_id = v_cat.id,
          forma_pagamento = v_forma, conta_bancaria_id = v_conta, obs = v_obs,
          obra_id     = case when v_tem_rateio then v_obra_unica else obra_id end,
          rateio_modo = case when v_tem_rateio then v_modo else rateio_modo end
         where id = v_t.id;
        v_valor_k := v_t.valor;
      end if;
      v_ids := array_append(v_ids, v_t.id);

      if v_tem_rateio then
        delete from public.lancamento_obras where lancamento_id = v_t.id;
        insert into public.lancamento_obras (workspace_id, lancamento_id, obra_id, percentual, valor)
        select v_ws, v_t.id, r.obra_id, r.percentual, r.valor
          from public.fn_calcular_rateio(
                 v_valor_k,
                 case when v_t.id = v_id or v_itens_pct is null then v_modo else 'percentual' end,
                 case when v_t.id = v_id or v_itens_pct is null then v_itens else v_itens_pct end) r;
      elsif v_valor_k is distinct from v_t.valor then
        -- sem novo rateio, mas o valor mudou: mantém os mesmos percentuais
        select jsonb_agg(jsonb_build_object('obra_id', obra_id, 'percentual', percentual))
          into v_itens_old from public.lancamento_obras where lancamento_id = v_t.id;
        if v_itens_old is not null then
          delete from public.lancamento_obras where lancamento_id = v_t.id;
          insert into public.lancamento_obras (workspace_id, lancamento_id, obra_id, percentual, valor)
          select v_ws, v_t.id, r.obra_id, r.percentual, r.valor
            from public.fn_calcular_rateio(v_valor_k, 'percentual', v_itens_old) r;
        end if;
      end if;
    end loop;
    v_pid := v_row.parcelamento_id;
  end if;

  -- desliga o aviso: ele vale só enquanto esta função grava (senão vazaria para
  -- outras gravações da mesma transação e os gatilhos de compatibilidade parariam)
  perform set_config('obraflow.rateio_manual', '', true);

  return jsonb_build_object('ok', true, 'ids', to_jsonb(v_ids), 'parcelamento_id', v_pid);
end;
$$;

create or replace function public.fn_excluir_lancamento(p_id uuid, p_escopo text default 'esta')
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws  uuid := public.get_my_workspace_id();
  v_row public.lancamentos%rowtype;
  v_n   int;
begin
  if v_ws is null then
    raise exception 'Usuário sem workspace.' using errcode = '42501';
  end if;
  if not public.has_permission('financeiro', 'excluir') then
    raise exception 'Você não tem permissão para excluir lançamentos.' using errcode = '42501';
  end if;
  if p_escopo not in ('esta','esta_e_seguintes','todas') then
    raise exception 'Escopo inválido: use esta, esta_e_seguintes ou todas.';
  end if;
  select * into v_row from public.lancamentos where id = p_id and workspace_id = v_ws for update;
  if not found then
    raise exception 'Lançamento não encontrado.';
  end if;
  if v_row.servico_id is not null then
    raise exception 'Este lançamento é de Serviços técnicos e não pode ser excluído aqui.';
  end if;
  if v_row.origem <> 'manual' then
    raise exception 'Este lançamento foi gerado automaticamente (%). Exclua o registro de origem.', v_row.origem;
  end if;

  delete from public.lancamentos
   where workspace_id = v_ws and origem = 'manual' and servico_id is null
     and (id = p_id
          or (v_row.parcelamento_id is not null and parcelamento_id = v_row.parcelamento_id
              and (p_escopo = 'todas'
                   or (p_escopo = 'esta_e_seguintes' and parcela_num >= v_row.parcela_num))));
  get diagnostics v_n = row_count;
  return jsonb_build_object('ok', true, 'excluidos', v_n);
end;
$$;

revoke all on function public.fn_calcular_rateio(numeric, text, jsonb)   from public, anon;
revoke all on function public.fn_salvar_lancamento(jsonb)               from public, anon;
revoke all on function public.fn_excluir_lancamento(uuid, text)         from public, anon;
grant execute on function public.fn_calcular_rateio(numeric, text, jsonb) to authenticated, service_role;
grant execute on function public.fn_salvar_lancamento(jsonb)             to authenticated, service_role;
grant execute on function public.fn_excluir_lancamento(uuid, text)       to authenticated, service_role;

-- ── 8. Views (fonte única; só financeiro de OBRAS: servico_id is null) ────
-- security_invoker: respeitam a RLS de quem consulta.

-- Valor de cada lançamento atribuído a cada obra (obra nula = custo geral)
create or replace view public.vw_lancamento_obra with (security_invoker = true) as
select l.workspace_id,
       l.id               as lancamento_id,
       r.id               as rateio_id,
       r.obra_id,
       l.tipo,
       l.categoria_id,
       l.status_pagamento as status,
       l.data,
       l.data_pagamento,
       l.data_competencia,
       l.data_vencimento,
       r.percentual,
       r.valor,
       r.valor * case when l.tipo = 'saida' then -1 else 1 end as valor_assinado
  from public.lancamentos l
  join public.lancamento_obras r on r.lancamento_id = l.id
 where l.servico_id is null;

-- Situação das contas a pagar (cards Pagos / A vencer / Vencidos e pizza)
create or replace view public.vw_contas_situacao with (security_invoker = true) as
select l.id as lancamento_id,
       l.workspace_id,
       l.descricao,
       l.valor,
       l.data,
       l.data_vencimento,
       l.data_pagamento,
       l.status_pagamento as status,
       l.categoria_id,
       l.obra_id,
       l.conta_bancaria_id,
       l.forma_pagamento,
       l.parcelamento_id,
       l.parcela_num,
       l.parcela_total,
       case
         when l.status_pagamento = 'pago'            then 'pago'
         when l.data_vencimento < public.hoje_br()   then 'vencido'
         else 'a_vencer'
       end as situacao,
       case
         when l.status_pagamento = 'pago'                      then null
         when l.data_vencimento is null                        then 'sem_data'
         when l.data_vencimento < public.hoje_br()             then null
         when l.data_vencimento = public.hoje_br()             then 'hoje'
         when l.data_vencimento <= public.hoje_br() + 7        then '7_dias'
         when l.data_vencimento <= public.hoje_br() + 30       then '30_dias'
         else 'apos_30'
       end as faixa_vencimento
  from public.lancamentos l
 where l.tipo = 'saida'
   and l.servico_id is null;

-- Pendências de cadastro, por workspace
create or replace view public.vw_financeiro_pendencias with (security_invoker = true) as
select x.workspace_id,
       count(*) filter (where x.sem_categoria)                           as sem_categoria_qtd,
       coalesce(sum(x.valor) filter (where x.sem_categoria), 0)          as sem_categoria_valor,
       count(*) filter (where x.sem_obra)                                as sem_obra_qtd,
       coalesce(sum(x.valor) filter (where x.sem_obra), 0)               as sem_obra_valor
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

-- A lista do que precisa ser organizado (para a tela de pendências)
create or replace view public.vw_lancamentos_pendentes with (security_invoker = true) as
select l.workspace_id,
       l.id        as lancamento_id,
       l.tipo,
       l.descricao,
       l.valor,
       l.data,
       l.categoria as categoria_texto,
       coalesce(c.pendente, true) as sem_categoria,
       not exists (select 1 from public.lancamento_obras r where r.lancamento_id = l.id) as sem_obra
  from public.lancamentos l
  left join public.categorias c on c.id = l.categoria_id
 where l.servico_id is null
   and l.origem = 'manual'
   and l.workspace_id is not null
   and (coalesce(c.pendente, true)
        or not exists (select 1 from public.lancamento_obras r where r.lancamento_id = l.id));

-- ── 9. Índices ────────────────────────────────────────────────────────────

create index if not exists idx_lancamentos_status_venc    on public.lancamentos (status_pagamento, data_vencimento);
create index if not exists idx_lancamentos_data_pagamento on public.lancamentos (data_pagamento);
create index if not exists idx_lancamentos_categoria      on public.lancamentos (categoria_id);
create index if not exists idx_lancamentos_parcelamento   on public.lancamentos (parcelamento_id) where parcelamento_id is not null;

-- ── 10. Conferência (é o resultado que aparece ao rodar) ──────────────────
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha), com os dados de 24/12/2026
-- (240 lançamentos; os totais crescem se entrarem lançamentos novos):
--   categorias = 31, lancamentos = 240, sem_categoria_id = 0,
--   em_sem_categoria = 7, linhas_de_rateio = 215, linhas_custo_geral = 13,
--   sem_obra_pendentes = 17, pagos = 239, pagos_sem_data_pagamento = 0,
--   orfaos_ignorados = 61 (lançamentos sem workspace, não tocados).
-- Regras que valem sempre: sem_categoria_id = 0; custo_geral = 13; sem_obra_pendentes = 17;
-- linhas_de_rateio = lancamentos - 8 (de serviço) - 17 (pendentes);
-- em_sem_categoria = 7 mais os novos lançamentos "Outros" que tiverem entrado.

select w.nome as workspace,
       (select count(*) from public.categorias c where c.workspace_id = w.id)                                              as categorias,
       (select count(*) from public.lancamentos l where l.workspace_id = w.id)                                             as lancamentos,
       (select count(*) from public.lancamentos l where l.workspace_id = w.id and l.categoria_id is null)                  as sem_categoria_id,
       (select count(*) from public.lancamentos l join public.categorias c on c.id = l.categoria_id
         where l.workspace_id = w.id and c.pendente)                                                                        as em_sem_categoria,
       (select count(*) from public.lancamento_obras r where r.workspace_id = w.id)                                        as linhas_de_rateio,
       (select count(*) from public.lancamento_obras r where r.workspace_id = w.id and r.obra_id is null)                  as linhas_custo_geral,
       (select count(*) from public.lancamentos l where l.workspace_id = w.id and l.servico_id is null
           and not exists (select 1 from public.lancamento_obras r where r.lancamento_id = l.id))                          as sem_obra_pendentes,
       (select count(*) from public.lancamentos l where l.workspace_id = w.id and l.status_pagamento = 'pago')             as pagos,
       (select count(*) from public.lancamentos l where l.workspace_id = w.id and l.status_pagamento = 'pago'
           and l.data_pagamento is null)                                                                                    as pagos_sem_data_pagamento,
       (select count(*) from public.lancamentos l where l.workspace_id is null)                                            as orfaos_ignorados
  from public.workspaces w
 order by w.nome;

-- ── Consultas opcionais de revisão (somente leitura; rode à parte) ────────
-- Lançamentos pagos cuja data de pagamento é diferente da data digitada
-- (esperado logo após a migration: nenhum):
--   select id, descricao, valor, data as data_digitada, data_pagamento
--     from public.lancamentos
--    where workspace_id is not null and status_pagamento = 'pago'
--      and data_pagamento is distinct from data
--    order by data_pagamento;
-- O que ficou pendente de organizar (sem categoria e/ou sem obra):
--   select * from public.vw_lancamentos_pendentes order by sem_categoria desc, valor desc;
-- Pendências em números:
--   select * from public.vw_financeiro_pendencias;

-- ── ROLLBACK (comentado; rode só se precisar desfazer esta migration) ─────
-- drop view if exists public.vw_lancamentos_pendentes;
-- drop view if exists public.vw_financeiro_pendencias;
-- drop view if exists public.vw_contas_situacao;
-- drop view if exists public.vw_lancamento_obra;
-- drop function if exists public.fn_excluir_lancamento(uuid, text);
-- drop function if exists public.fn_salvar_lancamento(jsonb);
-- drop function if exists public.fn_calcular_rateio(numeric, text, jsonb);
-- drop trigger if exists lancamentos_compat_depois on public.lancamentos;
-- drop trigger if exists lancamentos_compat_antes  on public.lancamentos;
-- drop function if exists public.trg_lancamento_depois();
-- drop function if exists public.trg_lancamento_antes();
-- drop trigger if exists rateio_check_valor on public.lancamentos;
-- drop trigger if exists rateio_check_linhas on public.lancamento_obras;
-- drop function if exists public.trg_rateio_check();
-- drop function if exists public.fn_sem_obra_e_custo_geral(text);
-- drop table if exists public.lancamento_obras;
-- alter table public.lancamentos
--   drop column if exists parcelamento_id, drop column if exists origem_id,
--   drop column if exists origem, drop column if exists rateio_modo,
--   drop column if exists data_pagamento, drop column if exists data_competencia,
--   drop column if exists categoria_id;
-- drop trigger if exists categorias_renomeada on public.categorias;
-- drop trigger if exists categorias_protege on public.categorias;
-- drop function if exists public.trg_categoria_renomeada();
-- drop function if exists public.trg_categoria_protege();
-- drop trigger if exists workspaces_seed_categorias on public.workspaces;
-- drop function if exists public.trigger_seed_categorias_padrao();
-- drop function if exists public.seed_categorias_padrao(uuid);
-- drop table if exists public.categorias;
-- drop function if exists public.hoje_br();
