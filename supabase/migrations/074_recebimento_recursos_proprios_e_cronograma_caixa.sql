-- 074: M06b — Plano de recebimento dos recursos próprios, lote da Concretize e cronograma pela entrada da Caixa
--
-- Decisões de 29/12/2026 (Bruno):
--  1. Entrada da Caixa no cronograma = % do mês (deslocado pelo atraso da obra) × VALOR DE EXECUÇÃO
--     (vw_obra_valor_execucao, M04). Não usa o valor de venda. Valor de execução em branco → entrada da Caixa em
--     branco (a view traz o que falta preencher em execucao_faltando); saldo e capital de giro ficam em branco.
--  2. Plano de recebimento dos recursos próprios do cliente (entrada + parcelas):
--     * tabela obra_recebimento_parcelas (financeiro: mesmas permissões de recebimentos); sem plano = nenhuma linha;
--     * fn_gerar_parcelas_recursos_proprios gera entrada + N parcelas mensais (a última absorve o arredondamento);
--       depois cada parcela se edita (data/valor), inclui e exclui direto na tabela;
--     * soma das parcelas diferente dos recursos próprios = só aviso (diferenca_plano na view), nunca trava;
--     * o adiantamento do cliente (recebimentos, origem recursos_proprios) escolhe a parcela que quita
--       (recebimentos.parcela_id; a tela sugere a mais antiga em aberto, fn_parcela_aberta_mais_antiga).
--       O que passar do saldo da parcela ABATE AUTOMATICAMENTE as próximas parcelas em aberto, por vencimento.
--       Só recusa se o pagamento for maior que o saldo total em aberto de todas as parcelas da obra.
--     * a divisão fica na tabela recebimento_parcela_alocacoes (recebimento × parcela × valor): o "pago" de cada
--       parcela é a soma das alocações. Excluir o adiantamento apaga as alocações e reabre TODAS as parcelas que ele
--       abateu. A parcela escolhida não muda depois (para trocar, exclui e registra de novo).
--     * status da parcela: paga, atrasada (vencida com saldo), parcial (tem pagamento, falta valor, no prazo), a_vencer.
--     * as parcelas entram no cronograma como entrada prevista no mês do vencimento (a grade se estende antes do mês 1
--       e depois do último mês quando há parcelas lá). Sem calendário: aviso parcelas_sem_calendario.
--     * Financeiro: vw_financeiro_pendencias ganha parcelas atrasadas (quantidade e valor). O alerta é da M08.
--  3. Terreno (lote). Valor de venda = construção + terreno = valor financiado + entrada do cliente (recursos
--     próprios) + subsídio. Se a soma das fontes for MENOR ou MAIOR que a venda, a view mostra a diferença
--     (diferenca_venda); nunca trava.
--     * Lote de TERCEIRO (padrão): a Caixa paga 80% do terreno da PCI ao dono do lote; o cliente costuma pagar os
--       20% restantes à Concretize (dentro da entrada) e a Concretize repassa ao dono a parte dele. O que é
--       realmente pago ao dono pode ser diferente da PCI → campo novo obras.valor_pago_dono_lote (em branco até
--       o Bruno preencher; em branco usa o terreno da PCI e a view avisa: lote_pago_nao_informado).
--       - base de lucro = venda − valor pago ao dono (custo máximo, custo orçado e lucro previsto saem dela);
--       - repasse ao dono (a pagar) = valor pago ao dono − (% do terreno × terreno da PCI), mínimo 0. É SAÍDA da
--         Concretize: entra no cronograma como saída prevista no mês de obras.data_repasse_dono_lote; sem data,
--         aparece à parte (repasse_sem_mes / a_pagar_dono_lote), fora da grade de meses;
--       - o pagamento vai para o Financeiro na categoria "Repasse terreno ao proprietário" (criada aqui, grupo da
--         DRE "movimentacao_financeira": entra no fluxo de caixa, FICA FORA da DRE e do custo da obra).
--     * Lote da CONCRETIZE (obras.lote_da_concretize = SIM): base de lucro = venda inteira; a parte do terreno que
--       a Caixa financia (% do terreno × terreno da PCI) entra como receita no mês da assinatura ("entrada do
--       terreno"); sem repasse ao dono.
--     * lucro_fim é o saldo final da GRADE (só o que tem mês); o que está sem mês (repasse sem data, recursos
--       próprios sem plano) aparece em colunas à parte.
--
-- Cria: obras.lote_da_concretize, obras.valor_pago_dono_lote, obras.data_repasse_dono_lote, recebimentos.parcela_id,
--       categoria "Repasse terreno ao proprietário", fn_fmt_brl, obra_recebimento_parcelas,
--       recebimento_parcela_alocacoes, fn_parcela_aberta_mais_antiga, fn_alocar_recebimento (interna),
--       fn_realocar_recebimentos_obra, fn_gerar_parcelas_recursos_proprios, vw_obra_parcelas,
--       vw_obra_parcelas_resumo.
-- Recria: vw_obra_cronograma_base / _calc / _resumo (da 073), vw_financeiro_pendencias (com 2 colunas no fim).
-- Não altera dados das obras.
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada.

-- ── 1. Colunas novas ──────────────────────────────────────────────────────

alter table public.obras
  add column if not exists lote_da_concretize     boolean not null default false,
  add column if not exists valor_pago_dono_lote   numeric(14,2),
  add column if not exists data_repasse_dono_lote date;

-- Categoria do repasse ao dono do lote: passagem de dinheiro, não custo (fora da DRE)
create or replace function public.seed_categorias_lote(p_workspace_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.categorias (workspace_id, nome, tipo, grupo_dre, grupo_legado, cor, pendente, ordem)
  values (p_workspace_id, 'Repasse terreno ao proprietário', 'saida', 'movimentacao_financeira', 'Capital', '#64748B', false, 40)
  on conflict (workspace_id, tipo, nome) do nothing;
end;
$$;

revoke all on function public.seed_categorias_lote(uuid) from public, anon, authenticated;

create or replace function public.trigger_seed_categorias_lote()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.seed_categorias_lote(new.id);
  return new;
end;
$$;

revoke all on function public.trigger_seed_categorias_lote() from public, anon, authenticated;

drop trigger if exists workspaces_seed_categorias_lote on public.workspaces;
create trigger workspaces_seed_categorias_lote
  after insert on public.workspaces
  for each row execute function public.trigger_seed_categorias_lote();

do $$
declare
  v_ws record;
begin
  for v_ws in select id from public.workspaces loop
    perform public.seed_categorias_lote(v_ws.id);
  end loop;
end;
$$;

-- ── 2. Formata dinheiro para mensagens: 2200 → "R$ 2.200,00" ─────────────

create or replace function public.fn_fmt_brl(p_valor numeric)
returns text
language sql
immutable
as $$
  select 'R$ ' || replace(replace(replace(
           to_char(round(coalesce(p_valor, 0), 2), 'FM999,999,999,990.00'), ',', '#'), '.', ','), '#', '.');
$$;

-- ── 3. Parcelas do plano de recebimento ───────────────────────────────────

create table if not exists public.obra_recebimento_parcelas (
  id           bigint generated always as identity primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  obra_id      uuid not null references public.obras(id) on delete cascade,
  tipo         text not null default 'parcela' check (tipo in ('entrada', 'parcela')),
  vencimento   date not null,
  valor        numeric(12,2) not null check (valor > 0),
  created_at   timestamptz not null default now()
);
create index if not exists idx_obra_recebimento_parcelas_obra on public.obra_recebimento_parcelas (obra_id, vencimento);

-- Divisão de cada adiantamento entre as parcelas (recebimento × parcela × valor)
create table if not exists public.recebimento_parcela_alocacoes (
  id             bigint generated always as identity primary key,
  workspace_id   uuid not null references public.workspaces(id) on delete cascade,
  recebimento_id uuid not null references public.recebimentos(id) on delete cascade,
  parcela_id     bigint not null references public.obra_recebimento_parcelas(id) on delete restrict,
  valor          numeric(12,2) not null check (valor > 0),
  created_at     timestamptz not null default now()
);
create index if not exists idx_rec_parcela_aloc_rec on public.recebimento_parcela_alocacoes (recebimento_id);
create index if not exists idx_rec_parcela_aloc_parcela on public.recebimento_parcela_alocacoes (parcela_id);

alter table public.recebimentos
  add column if not exists parcela_id bigint references public.obra_recebimento_parcelas(id) on delete set null;

alter table public.obra_recebimento_parcelas enable row level security;
alter table public.recebimento_parcela_alocacoes enable row level security;

drop policy if exists "parcelas_select" on public.obra_recebimento_parcelas;
create policy "parcelas_select" on public.obra_recebimento_parcelas
  for select to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('financeiro', 'visualizar'));
drop policy if exists "parcelas_insert" on public.obra_recebimento_parcelas;
create policy "parcelas_insert" on public.obra_recebimento_parcelas
  for insert to authenticated
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('financeiro', 'criar'));
drop policy if exists "parcelas_update" on public.obra_recebimento_parcelas;
create policy "parcelas_update" on public.obra_recebimento_parcelas
  for update to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('financeiro', 'editar'))
  with check (workspace_id = public.get_my_workspace_id() and public.has_permission('financeiro', 'editar'));
drop policy if exists "parcelas_delete" on public.obra_recebimento_parcelas;
create policy "parcelas_delete" on public.obra_recebimento_parcelas
  for delete to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('financeiro', 'excluir'));

-- Alocações só se leem; quem grava é o gatilho do adiantamento (e apaga o cascade)
drop policy if exists "alocacoes_select" on public.recebimento_parcela_alocacoes;
create policy "alocacoes_select" on public.recebimento_parcela_alocacoes
  for select to authenticated
  using (workspace_id = public.get_my_workspace_id() and public.has_permission('financeiro', 'visualizar'));

-- ── 4. Gatilhos das parcelas ──────────────────────────────────────────────

create or replace function public.trg_parcela_antes()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws   uuid;
  v_pago numeric;
begin
  if tg_op = 'INSERT' then
    select o.workspace_id into v_ws from public.obras o where o.id = new.obra_id;
    if v_ws is null then
      raise exception 'Obra não encontrada.';
    end if;
    new.workspace_id := v_ws;
  else
    if new.obra_id <> old.obra_id then
      raise exception 'A parcela não pode trocar de obra.';
    end if;
    new.workspace_id := old.workspace_id;
    select coalesce(sum(a.valor), 0) into v_pago
      from public.recebimento_parcela_alocacoes a where a.parcela_id = old.id;
    if new.valor < v_pago - 0.005 then
      raise exception '%', 'A parcela já recebeu ' || public.fn_fmt_brl(v_pago) || '; o valor não pode ser menor que isso.';
    end if;
  end if;
  return new;
end;
$$;

create or replace function public.trg_parcela_excluir()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (select 1 from public.recebimento_parcela_alocacoes a where a.parcela_id = old.id) then
    raise exception 'Esta parcela tem pagamento vinculado; exclua o adiantamento antes.';
  end if;
  return old;
end;
$$;

drop trigger if exists parcelas_antes on public.obra_recebimento_parcelas;
create trigger parcelas_antes
  before insert or update on public.obra_recebimento_parcelas
  for each row execute function public.trg_parcela_antes();

drop trigger if exists parcelas_excluir on public.obra_recebimento_parcelas;
create trigger parcelas_excluir
  before delete on public.obra_recebimento_parcelas
  for each row execute function public.trg_parcela_excluir();

-- ── 5. Alocação do adiantamento nas parcelas ──────────────────────────────

-- Distribui um adiantamento (recursos próprios) pelas parcelas em aberto: primeiro a parcela escolhida,
-- depois as demais por vencimento. p_validar = true recusa quando passa do saldo total em aberto.
create or replace function public.fn_alocar_recebimento(p_rec uuid, p_validar boolean)
returns numeric
language plpgsql
security definer
set search_path = public
as $$
declare
  v_r           public.recebimentos%rowtype;
  v_n           int;
  v_saldo_total numeric;
  v_resto       numeric;
  v_aloc        numeric;
  v_alocado     numeric := 0;
  v_p           record;
begin
  select * into v_r from public.recebimentos where id = p_rec;
  if not found or v_r.origem_tipo <> 'recursos_proprios' then
    return 0;
  end if;
  if v_r.parcela_id is not null
     and not exists (select 1 from public.obra_recebimento_parcelas p where p.id = v_r.parcela_id and p.obra_id = v_r.obra_id) then
    raise exception 'A parcela escolhida não é desta obra.';
  end if;

  select count(*), coalesce(sum(x.saldo), 0) into v_n, v_saldo_total
    from (select p.valor - coalesce((select sum(a.valor) from public.recebimento_parcela_alocacoes a where a.parcela_id = p.id), 0) as saldo
            from public.obra_recebimento_parcelas p
           where p.obra_id = v_r.obra_id) x;
  if v_n = 0 then
    return 0;                                              -- sem plano: o adiantamento fica solto
  end if;
  if p_validar and v_r.valor > v_saldo_total + 0.005 then
    raise exception '%', 'O saldo total a receber do cliente é ' || public.fn_fmt_brl(v_saldo_total) || '.';
  end if;

  v_resto := v_r.valor;
  for v_p in
    select par.id, par.valor - coalesce(al.pago, 0) as saldo
      from public.obra_recebimento_parcelas par
      left join lateral (select sum(a.valor) as pago from public.recebimento_parcela_alocacoes a where a.parcela_id = par.id) al on true
     where par.obra_id = v_r.obra_id
       and par.valor - coalesce(al.pago, 0) > 0.005
     order by coalesce(par.id = v_r.parcela_id, false) desc, par.vencimento, par.id
  loop
    exit when v_resto <= 0.005;
    v_aloc := least(v_resto, v_p.saldo);
    insert into public.recebimento_parcela_alocacoes (workspace_id, recebimento_id, parcela_id, valor)
    values (v_r.workspace_id, v_r.id, v_p.id, v_aloc);
    v_resto   := v_resto - v_aloc;
    v_alocado := v_alocado + v_aloc;
  end loop;
  return v_alocado;
end;
$$;

revoke all on function public.fn_alocar_recebimento(uuid, boolean) from public, anon, authenticated;

create or replace function public.trg_recebimento_aloca()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.origem_tipo = 'recursos_proprios' then
    perform public.fn_alocar_recebimento(new.id, true);
  end if;
  return null;
end;
$$;

-- a parcela escolhida não muda depois (para trocar: exclui o adiantamento e registra de novo)
create or replace function public.trg_recebimento_parcela_nao_editar()
returns trigger
language plpgsql
as $$
begin
  if new.parcela_id is not null and new.parcela_id is distinct from old.parcela_id then
    raise exception 'Para mudar a parcela, exclua o adiantamento e registre de novo.';
  end if;
  return new;
end;
$$;

drop trigger if exists recebimentos_aloca_parcelas on public.recebimentos;
create trigger recebimentos_aloca_parcelas
  after insert on public.recebimentos
  for each row execute function public.trg_recebimento_aloca();

drop trigger if exists recebimentos_parcela_nao_editar on public.recebimentos;
create trigger recebimentos_parcela_nao_editar
  before update on public.recebimentos
  for each row execute function public.trg_recebimento_parcela_nao_editar();

-- Parcela em aberto mais antiga da obra (a tela sugere esta ao registrar um adiantamento)
create or replace function public.fn_parcela_aberta_mais_antiga(p_obra uuid)
returns bigint
language sql
stable
as $$
  select p.id
    from public.obra_recebimento_parcelas p
   where p.obra_id = p_obra
     and p.valor - coalesce((select sum(a.valor) from public.recebimento_parcela_alocacoes a where a.parcela_id = p.id), 0) > 0.005
   order by p.vencimento, p.id
   limit 1;
$$;

-- Refaz a divisão de todos os adiantamentos da obra (por data), por exemplo depois de criar o plano
create or replace function public.fn_realocar_recebimentos_obra(p_obra uuid)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ws uuid;
  r    record;
  n    int := 0;
begin
  select o.workspace_id into v_ws from public.obras o where o.id = p_obra;
  if v_ws is null or v_ws is distinct from public.get_my_workspace_id() then
    raise exception 'Obra não encontrada.';
  end if;
  if not public.has_permission('financeiro', 'editar') then
    raise exception 'Sem permissão para alterar recebimentos.';
  end if;
  delete from public.recebimento_parcela_alocacoes
   where recebimento_id in (select r2.id from public.recebimentos r2 where r2.obra_id = p_obra);
  for r in select x.id from public.recebimentos x
            where x.obra_id = p_obra and x.origem_tipo = 'recursos_proprios'
            order by x.data, x.created_at, x.id loop
    perform public.fn_alocar_recebimento(r.id, false);
    n := n + 1;
  end loop;
  return n;
end;
$$;

-- Gera entrada + parcelas mensais a partir dos recursos próprios da obra.
-- Entrada em % OU em valor (não os dois). A última parcela absorve o arredondamento.
create or replace function public.fn_gerar_parcelas_recursos_proprios(
  p_obra          uuid,
  p_entrada_pct   numeric default null,
  p_entrada_valor numeric default null,
  p_entrada_data  date    default null,
  p_n_parcelas    int     default 0,
  p_primeira_data date    default null
)
returns int
language plpgsql
set search_path = public
as $$
declare
  v_total   numeric;
  v_entrada numeric := 0;
  v_resto   numeric;
  v_base    numeric;
  v_acum    numeric := 0;
  v_val     numeric;
  i         int;
  n         int := 0;
begin
  select o.recursos_proprios into v_total from public.obras o where o.id = p_obra;
  if not found then
    raise exception 'Obra não encontrada.';
  end if;
  if coalesce(v_total, 0) <= 0 then
    raise exception 'Informe os recursos próprios da obra antes de gerar as parcelas.';
  end if;
  if p_entrada_pct is not null and p_entrada_valor is not null then
    raise exception 'Informe a entrada em %% ou em valor, não os dois.';
  end if;
  if p_entrada_pct is not null and (p_entrada_pct < 0 or p_entrada_pct > 100) then
    raise exception 'A entrada em %% precisa ficar entre 0 e 100.';
  end if;
  v_entrada := round(coalesce(p_entrada_valor, v_total * coalesce(p_entrada_pct, 0) / 100), 2);
  if v_entrada < 0 or v_entrada > v_total + 0.005 then
    raise exception 'A entrada não pode ser maior que os recursos próprios.';
  end if;
  if v_entrada > 0 and p_entrada_data is null then
    raise exception 'Informe a data da entrada.';
  end if;
  v_resto := v_total - v_entrada;
  if v_resto > 0.005 and coalesce(p_n_parcelas, 0) < 1 then
    raise exception 'Informe o número de parcelas do restante.';
  end if;
  if v_resto > 0.005 and p_primeira_data is null then
    raise exception 'Informe a data da 1ª parcela.';
  end if;
  if exists (select 1 from public.recebimento_parcela_alocacoes a
               join public.obra_recebimento_parcelas p on p.id = a.parcela_id
              where p.obra_id = p_obra) then
    raise exception 'Já há pagamento vinculado às parcelas; edite as parcelas uma a uma.';
  end if;

  delete from public.obra_recebimento_parcelas where obra_id = p_obra;

  if v_entrada > 0 then
    insert into public.obra_recebimento_parcelas (obra_id, tipo, vencimento, valor)
    values (p_obra, 'entrada', p_entrada_data, v_entrada);
    n := n + 1;
  end if;
  if v_resto > 0.005 then
    v_base := round(v_resto / p_n_parcelas, 2);
    for i in 1 .. p_n_parcelas loop
      v_val := case when i < p_n_parcelas then v_base else round(v_resto - v_acum, 2) end;
      v_acum := v_acum + v_val;
      insert into public.obra_recebimento_parcelas (obra_id, tipo, vencimento, valor)
      values (p_obra, 'parcela', (p_primeira_data + ((i - 1) * interval '1 month'))::date, v_val);
      n := n + 1;
    end loop;
  end if;

  perform public.fn_realocar_recebimentos_obra(p_obra);   -- adiantamentos já registrados passam a quitar o plano
  return n;
end;
$$;

-- ── 6. Views das parcelas ─────────────────────────────────────────────────

create or replace view public.vw_obra_parcelas with (security_invoker = true) as
select p.workspace_id,
       p.obra_id,
       p.id                                                                          as parcela_id,
       (row_number() over (partition by p.obra_id order by p.vencimento, p.id))::int as numero,
       p.tipo,
       p.vencimento,
       p.valor,
       coalesce(a.pago, 0)                                                           as pago,
       p.valor - coalesce(a.pago, 0)                                                 as saldo,
       case when p.valor - coalesce(a.pago, 0) <= 0.005 then 'paga'
            when p.vencimento < public.hoje_br()          then 'atrasada'
            when coalesce(a.pago, 0) > 0                  then 'parcial'
            else 'a_vencer' end                                                      as status,
       case when p.valor - coalesce(a.pago, 0) > 0.005 and p.vencimento < public.hoje_br()
            then public.hoje_br() - p.vencimento else 0 end                          as dias_atraso,
       (coalesce(a.pago, 0) > 0 and p.valor - coalesce(a.pago, 0) > 0.005)           as com_pagamento_parcial
  from public.obra_recebimento_parcelas p
  left join lateral (
    select sum(x.valor) as pago from public.recebimento_parcela_alocacoes x where x.parcela_id = p.id
  ) a on true;

-- Uma linha por obra: o que falta receber do cliente e o aviso de soma do plano
create or replace view public.vw_obra_parcelas_resumo with (security_invoker = true) as
select o.workspace_id,
       o.id                                                          as obra_id,
       o.recursos_proprios,
       pc.qtd                                                        as qtd_parcelas,
       pc.soma                                                       as soma_parcelas,
       case when pc.qtd > 0 and o.recursos_proprios is not null
            then round(pc.soma - o.recursos_proprios, 2) end         as diferenca_plano,
       rp.recebido                                                   as recebido_cliente,
       case when o.recursos_proprios is not null
            then greatest(o.recursos_proprios - rp.recebido, 0) end  as a_receber_cliente,
       pc.qtd_atrasadas,
       pc.valor_atrasado,
       pc.proximo_vencimento
  from public.obras o
 cross join lateral (
   select count(*)::int                                                              as qtd,
          coalesce(sum(v.valor), 0)                                                  as soma,
          (count(*) filter (where v.status = 'atrasada'))::int                       as qtd_atrasadas,
          coalesce(sum(v.saldo) filter (where v.status = 'atrasada'), 0)             as valor_atrasado,
          min(v.vencimento) filter (where v.saldo > 0.005)                           as proximo_vencimento
     from public.vw_obra_parcelas v where v.obra_id = o.id
 ) pc
 cross join lateral (
   select coalesce(sum(r.valor), 0) as recebido
     from public.recebimentos r where r.obra_id = o.id and r.origem_tipo = 'recursos_proprios'
 ) rp
 where o.workspace_id is not null;

-- ── 7. Cronograma: entrada pela execução, lote, repasse ao dono, terreno e parcelas ──

drop view if exists public.vw_obra_cronograma_resumo;
drop view if exists public.vw_obra_cronograma_calc;
drop view if exists public.vw_obra_cronograma_base;

-- Parâmetros e totais da obra (uma linha por obra)
create view public.vw_obra_cronograma_base with (security_invoker = true) as
select o.workspace_id,
       o.id                                                       as obra_id,
       o.cliente,
       o.valor_venda,
       -- venda = financiado + entrada do cliente + subsídio: diferença para mais ou para menos é só aviso
       ff.soma_fontes,
       case when o.valor_venda is not null then round(o.valor_venda - ff.soma_fontes, 2) end as diferenca_venda,
       o.lote_da_concretize,
       o.valor_lote,
       o.valor_pago_dono_lote,
       lt.lote_efetivo,
       (not o.lote_da_concretize and coalesce(o.valor_lote, 0) > 0 and o.valor_pago_dono_lote is null) as lote_pago_nao_informado,
       bl.base                                                    as base_lucro,
       (coalesce(o.lucro_previsto_pct, 0) = 0)                    as lucro_vazio,
       round(bl.base * coalesce(o.lucro_previsto_pct, 0) / 100, 2) as lucro_previsto,
       round(bl.base - bl.base * coalesce(o.lucro_previsto_pct, 0) / 100, 2) as custo_maximo,
       ci.soma                                                    as soma_incidencias,
       (ci.qtd = 0)                                               as composicao_vazia,
       case when ci.qtd > 0 then round(
              (bl.base - bl.base * coalesce(o.lucro_previsto_pct, 0) / 100) * ci.soma / 100, 2) end as custo_orcado,
       o.cronograma_atraso_meses::int                             as atraso,
       o.cronograma_modo                                          as modo,
       coalesce(case when jsonb_typeof(o.cronograma_financeiro) = 'array'
                     then jsonb_array_length(o.cronograma_financeiro) end, 0) as qtd_meses,
       m.ref_inicio,
       m.origem,
       ve.valor_execucao,
       ve.faltando                                                as execucao_faltando,
       case when o.lote_da_concretize and coalesce(o.valor_lote, 0) > 0 and ve.pct_terreno is not null
            then round(o.valor_lote * ve.pct_terreno / 100, 2) end as entrada_terreno,
       lt.repasse                                                 as repasse_dono_lote,
       o.data_repasse_dono_lote,
       rpg.pago                                                   as repasse_dono_lote_pago,
       case when lt.repasse is not null then greatest(lt.repasse - rpg.pago, 0) end as a_pagar_dono_lote,
       (coalesce(lt.repasse, 0) > 0 and o.data_repasse_dono_lote is null)             as repasse_sem_mes,
       (coalesce(lt.repasse, 0) > 0 and o.data_repasse_dono_lote is not null and m.ref_inicio is null) as repasse_sem_calendario,
       pr.qtd                                                     as qtd_parcelas,
       pr.soma                                                    as soma_parcelas,
       o.recursos_proprios,
       (pr.qtd > 0 and m.ref_inicio is null)                      as parcelas_sem_calendario,
       (o.lote_da_concretize and coalesce(o.valor_lote, 0) > 0 and m.ref_inicio is null) as terreno_sem_calendario
  from public.obras o
  left join public.vw_obra_valor_execucao ve on ve.obra_id = o.id
 cross join lateral (
   select coalesce(o.valor_financiamento, 0) + coalesce(o.recursos_proprios, 0) + coalesce(o.valor_subsidio, 0) as soma_fontes
 ) ff
 cross join lateral (
   -- lote de terceiro: vale o valor pago ao dono; em branco, o terreno da PCI.
   -- repasse ao dono = o que passa do que a Caixa paga (% do terreno da PCI); em branco se o % não está em Configurações.
   select case when o.lote_da_concretize then 0
               else coalesce(o.valor_pago_dono_lote, o.valor_lote, 0) end as lote_efetivo,
          case when o.lote_da_concretize then null
               when ve.pct_terreno is null then null
               else greatest(coalesce(o.valor_pago_dono_lote, o.valor_lote, 0)
                             - coalesce(o.valor_lote, 0) * ve.pct_terreno / 100, 0) end as repasse
 ) lt
 cross join lateral (
   select coalesce(o.valor_venda, 0) - lt.lote_efetivo as base
 ) bl
 cross join lateral (
   select count(*)::int as qtd,
          coalesce(sum((e.v->>'incidenciaPct')::numeric), 0) as soma
     from jsonb_array_elements(case when jsonb_typeof(o.composicao_custos) = 'array'
                                    then o.composicao_custos else '[]'::jsonb end) e(v)
 ) ci
 cross join lateral (
   -- data_assinatura é TEXT no banco (migration 006): só vale se estiver no formato AAAA-MM-DD
   select case when a.d is not null
               then (date_trunc('month', a.d::timestamp) + interval '1 month')::date
               when x.d is not null then date_trunc('month', x.d::timestamp)::date end as ref_inicio,
          case when a.d is not null then 'assinatura'
               when x.d is not null then 'execucao' end              as origem
     from (select case when btrim(o.data_assinatura) ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
                       then btrim(o.data_assinatura)::date end as d) a,
          (select min((h.entrou_em at time zone 'America/Fortaleza')::date) as d
             from public.obra_etapa_historico h
            where h.obra_id = o.id and h.etapa = 'execucao' and h.data_confirmada) x
 ) m
 cross join lateral (
   select count(*)::int as qtd, coalesce(sum(p.valor), 0) as soma
     from public.obra_recebimento_parcelas p where p.obra_id = o.id
 ) pr
 cross join lateral (
   -- repasse ao dono já pago: saídas pagas na categoria própria, rateadas para a obra
   select coalesce(sum(v.valor), 0) as pago
     from public.vw_lancamento_obra v
     join public.categorias c on c.id = v.categoria_id
    where v.obra_id = o.id and v.tipo = 'saida' and v.status = 'pago'
      and c.nome = 'Repasse terreno ao proprietário'
 ) rpg
 where o.workspace_id is not null;

-- Mês a mês: % do mês e acumulado, entradas (Caixa, terreno, cliente), saídas (obra, repasse ao dono do lote),
-- saldo do mês e acumulado. A grade vai de antes do mês 1 (terreno, entrada do cliente, repasse) até depois do
-- último mês (atraso e parcelas).
create view public.vw_obra_cronograma_calc with (security_invoker = true) as
with base as (
  select * from public.vw_obra_cronograma_base where qtd_meses > 0
),
elem as (
  select o.id as obra_id, e.ord::int as idx,
         e.v->>'pctMes' as pm,
         (e.v->>'pctAcumulado')::numeric as acum
    from public.obras o,
         jsonb_array_elements(o.cronograma_financeiro) with ordinality e(v, ord)
   where jsonb_typeof(o.cronograma_financeiro) = 'array'
),
pm as (
  select obra_id, idx,
         -- formato antigo (só pctAcumulado): lê a diferença para o mês anterior
         coalesce(pm::numeric,
                  greatest(coalesce(acum, 0) - coalesce(lag(acum) over (partition by obra_id order by idx), 0), 0)) as pct_mes
    from elem
),
parc as (
  -- parcelas do plano de recebimento, posicionadas pelo mês do vencimento (só com calendário)
  select b.obra_id,
         ((extract(year from p.vencimento)::int - extract(year from b.ref_inicio)::int) * 12
           + extract(month from p.vencimento)::int - extract(month from b.ref_inicio)::int + 1) as idx,
         sum(p.valor) as valor
    from base b
    join public.obra_recebimento_parcelas p on p.obra_id = b.obra_id
   where b.ref_inicio is not null
   group by 1, 2
),
rep as (
  -- repasse ao dono do lote, no mês da data informada (só com calendário e data)
  select b.obra_id,
         ((extract(year from b.data_repasse_dono_lote)::int - extract(year from b.ref_inicio)::int) * 12
           + extract(month from b.data_repasse_dono_lote)::int - extract(month from b.ref_inicio)::int + 1) as idx,
         b.repasse_dono_lote as valor
    from base b
   where b.ref_inicio is not null and b.data_repasse_dono_lote is not null and coalesce(b.repasse_dono_lote, 0) > 0
),
faixa as (
  select b.*,
         (select r.idx from rep r where r.obra_id = b.obra_id)                               as rep_idx,
         least(1,
               case when b.entrada_terreno is not null and b.ref_inicio is not null then 0 end,
               (select min(x.idx) from parc x where x.obra_id = b.obra_id),
               (select r.idx from rep r where r.obra_id = b.obra_id))                        as idx_ini,
         greatest(b.qtd_meses + b.atraso,
                  (select max(x.idx) from parc x where x.obra_id = b.obra_id),
                  (select r.idx from rep r where r.obra_id = b.obra_id))                     as idx_fim
    from base b
),
linhas as (
  select f.workspace_id, f.obra_id, g.idx as mes_idx,
         case when f.ref_inicio is not null
              then (f.ref_inicio + ((g.idx - 1) * interval '1 month'))::date end as mes_ref,
         (g.idx < 1 or g.idx > f.qtd_meses)                          as so_recebe,
         coalesce(p.pct_mes, 0)                                      as pct_mes,
         case when f.custo_orcado is not null
              then round(coalesce(p.pct_mes, 0) * f.custo_orcado / 100, 2) end as saida_obra_prevista,
         case when g.idx = f.rep_idx then f.repasse_dono_lote else 0 end          as saida_repasse_lote_prevista,
         case when f.valor_execucao is not null
              then round(coalesce(pe.pct_mes, 0) * f.valor_execucao / 100, 2) end as entrada_caixa_prevista,
         case when g.idx = 0 and f.entrada_terreno is not null
              then f.entrada_terreno else 0 end                      as entrada_terreno_prevista,
         coalesce(pc.valor, 0)                                       as entrada_cliente_prevista
    from faixa f
   cross join lateral generate_series(f.idx_ini, f.idx_fim) g(idx)
    left join pm p   on p.obra_id = f.obra_id and p.idx = g.idx
    left join pm pe  on pe.obra_id = f.obra_id and pe.idx = g.idx - f.atraso
    left join parc pc on pc.obra_id = f.obra_id and pc.idx = g.idx
),
tot as (
  select l.*,
         case when l.entrada_caixa_prevista is not null
              then l.entrada_caixa_prevista + l.entrada_terreno_prevista + l.entrada_cliente_prevista end as entrada_prevista,
         case when l.saida_obra_prevista is not null
              then l.saida_obra_prevista + l.saida_repasse_lote_prevista end as saida_prevista
    from linhas l
)
select t.workspace_id, t.obra_id, t.mes_idx, t.mes_ref, t.so_recebe, t.pct_mes,
       sum(t.pct_mes) over w                                         as pct_acumulado,
       t.entrada_caixa_prevista,
       t.entrada_terreno_prevista,
       t.entrada_cliente_prevista,
       t.entrada_prevista,
       t.saida_obra_prevista,
       t.saida_repasse_lote_prevista,
       t.saida_prevista,
       t.entrada_prevista - t.saida_prevista                         as saldo_mes,
       sum(t.entrada_prevista - t.saida_prevista) over w             as saldo_acumulado
  from tot t
window w as (partition by t.obra_id order by t.mes_idx);

-- Indicadores da obra: capital de giro, mês mais apertado e lucro no fim (saldo final da grade de meses)
create view public.vw_obra_cronograma_resumo with (security_invoker = true) as
select b.workspace_id, b.obra_id, b.cliente, b.valor_venda,
       b.soma_fontes, b.diferenca_venda,
       b.lote_da_concretize, b.valor_lote, b.valor_pago_dono_lote, b.lote_efetivo, b.lote_pago_nao_informado,
       b.base_lucro,
       b.lucro_vazio, b.lucro_previsto, b.custo_maximo,
       b.soma_incidencias, b.composicao_vazia, b.custo_orcado,
       b.atraso, b.modo, b.qtd_meses, b.ref_inicio, b.origem,
       b.valor_execucao, b.execucao_faltando, b.entrada_terreno,
       b.repasse_dono_lote, b.data_repasse_dono_lote, b.repasse_dono_lote_pago, b.a_pagar_dono_lote,
       b.repasse_sem_mes, b.repasse_sem_calendario,
       b.recursos_proprios, b.qtd_parcelas, b.soma_parcelas,
       b.parcelas_sem_calendario, b.terreno_sem_calendario,
       s.soma_pct_meses,
       case when s.tem_saldo then greatest(-s.min_saldo, 0) end      as capital_giro,
       s.mes_apertado_idx,
       s.mes_apertado_ref,
       s.lucro_fim
  from public.vw_obra_cronograma_base b
  left join lateral (
    select sum(c.pct_mes) filter (where not c.so_recebe)                         as soma_pct_meses,
           bool_or(c.saldo_acumulado is not null)                                as tem_saldo,
           min(c.saldo_acumulado)                                                as min_saldo,
           (array_agg(c.mes_idx order by c.saldo_acumulado asc, c.mes_idx asc))[1] as mes_apertado_idx,
           (array_agg(c.mes_ref order by c.saldo_acumulado asc, c.mes_idx asc))[1] as mes_apertado_ref,
           (array_agg(c.saldo_acumulado order by c.mes_idx desc))[1]             as lucro_fim
      from public.vw_obra_cronograma_calc c
     where c.obra_id = b.obra_id
  ) s on true;

-- ── 8. Financeiro: parcelas atrasadas (colunas novas no fim) ──────────────

create or replace view public.vw_financeiro_pendencias with (security_invoker = true) as
select x.workspace_id,
       count(*) filter (where x.sem_categoria)                           as sem_categoria_qtd,
       coalesce(sum(x.valor) filter (where x.sem_categoria), 0)          as sem_categoria_valor,
       count(*) filter (where x.sem_obra)                                as sem_obra_qtd,
       coalesce(sum(x.valor) filter (where x.sem_obra), 0)               as sem_obra_valor,
       (select count(*) from public.vw_medicoes_liberadas_sem_repasse v
         where v.workspace_id = x.workspace_id)                          as liberadas_sem_repasse_qtd,
       (select coalesce(sum(v.a_receber), 0) from public.vw_medicoes_liberadas_sem_repasse v
         where v.workspace_id = x.workspace_id)                          as liberadas_sem_repasse_valor,
       (select count(*) from public.vw_obra_parcelas v
         where v.workspace_id = x.workspace_id and v.status = 'atrasada') as parcelas_atrasadas_qtd,
       (select coalesce(sum(v.saldo), 0) from public.vw_obra_parcelas v
         where v.workspace_id = x.workspace_id and v.status = 'atrasada') as parcelas_atrasadas_valor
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

-- ── Conferência (é o resultado que aparece ao rodar) ──────────────────────
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha), com os dados de 29/12/2026:
--   tabelas = 2, colunas_novas = 4 (obras: lote_da_concretize, valor_pago_dono_lote, data_repasse_dono_lote;
--   recebimentos: parcela_id), funcoes = 5, gatilhos = 5, views = 5, categoria_repasse_lote = 1 (fora da DRE),
--   obras_lote_concretize = 0, parcelas = 0, alocacoes = 0

select w.nome as workspace,
       (select count(*) from information_schema.tables
         where table_schema = 'public'
           and table_name in ('obra_recebimento_parcelas', 'recebimento_parcela_alocacoes'))        as tabelas,
       (select count(*) from information_schema.columns
         where table_schema = 'public'
           and ((table_name = 'obras' and column_name in ('lote_da_concretize', 'valor_pago_dono_lote', 'data_repasse_dono_lote'))
             or (table_name = 'recebimentos' and column_name = 'parcela_id')))                       as colunas_novas,
       (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
         where n.nspname = 'public'
           and p.proname in ('fn_fmt_brl', 'fn_parcela_aberta_mais_antiga', 'fn_alocar_recebimento',
                             'fn_realocar_recebimentos_obra', 'fn_gerar_parcelas_recursos_proprios')) as funcoes,
       (select count(*) from pg_trigger t
         where not t.tgisinternal
           and t.tgname in ('parcelas_antes', 'parcelas_excluir', 'recebimentos_aloca_parcelas',
                            'recebimentos_parcela_nao_editar', 'trg_obra_validar_cronograma'))      as gatilhos,
       (select count(*) from information_schema.views
         where table_schema = 'public'
           and table_name in ('vw_obra_parcelas', 'vw_obra_parcelas_resumo', 'vw_obra_cronograma_base',
                              'vw_obra_cronograma_calc', 'vw_obra_cronograma_resumo'))              as views,
       (select count(*) from public.categorias c where c.workspace_id = w.id and c.nome = 'Repasse terreno ao proprietário'
           and c.tipo = 'saida' and c.grupo_dre = 'movimentacao_financeira')                         as categoria_repasse_lote,
       (select count(*) from public.obras o where o.workspace_id = w.id and o.lote_da_concretize)   as obras_lote_concretize,
       (select count(*) from public.obra_recebimento_parcelas p where p.workspace_id = w.id)        as parcelas,
       (select count(*) from public.recebimento_parcela_alocacoes a where a.workspace_id = w.id)    as alocacoes
  from public.workspaces w
 where w.nome = 'CONCRETIZE ENGENHARIA';

-- ── ROLLBACK (comentado) ──────────────────────────────────────────────────
-- Recrie vw_financeiro_pendencias (070) e as 3 views do cronograma (073); depois:
-- drop view if exists public.vw_obra_parcelas_resumo, public.vw_obra_parcelas;
-- drop trigger if exists recebimentos_aloca_parcelas on public.recebimentos;
-- drop trigger if exists recebimentos_parcela_nao_editar on public.recebimentos;
-- drop function if exists public.trg_recebimento_aloca(), public.trg_recebimento_parcela_nao_editar();
-- drop function if exists public.fn_gerar_parcelas_recursos_proprios(uuid, numeric, numeric, date, int, date);
-- drop function if exists public.fn_realocar_recebimentos_obra(uuid), public.fn_parcela_aberta_mais_antiga(uuid);
-- drop function if exists public.fn_alocar_recebimento(uuid, boolean), public.fn_fmt_brl(numeric);
-- alter table public.recebimentos drop column if exists parcela_id;
-- drop table if exists public.recebimento_parcela_alocacoes, public.obra_recebimento_parcelas;
-- drop function if exists public.trg_parcela_antes(), public.trg_parcela_excluir();
-- drop trigger if exists workspaces_seed_categorias_lote on public.workspaces;
-- drop function if exists public.trigger_seed_categorias_lote(), public.seed_categorias_lote(uuid);
-- delete from public.categorias where nome = 'Repasse terreno ao proprietário' and not exists (select 1 from public.lancamentos l where l.categoria_id = categorias.id);
-- alter table public.obras drop column if exists lote_da_concretize, drop column if exists valor_pago_dono_lote, drop column if exists data_repasse_dono_lote;
