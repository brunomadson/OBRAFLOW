-- 078: M06f — DRE por mês, nos regimes de caixa e de competência, da empresa toda ou de uma obra
--
-- Decisões de 30/12/2026 (Bruno):
--  * fn_dre(ini, fim, obra_id, regime) funciona dos dois jeitos:
--      - SEM obra (obra_id nulo): DRE GERAL da empresa: todas as obras + despesas administrativas, operacionais,
--        comerciais, impostos e custo geral (inclusive lançamentos sem obra rateada);
--      - COM obra: só o que está rateado para aquela obra (valor rateado).
--    e nos dois regimes:
--      - 'caixa': lançamentos PAGOS, pela data de pagamento;
--      - 'competencia': custos e despesas pela data de competência, INCLUINDO os ainda a pagar. A receita é a
--        reconhecida pelo avanço físico: base do lucro (venda − lote) × % liberado de cada medição, no mês da
--        data de liberação. Entradas de caixa (repasses e adiantamentos) não são receita aqui.
--  * Só financeiro de OBRAS (lançamentos de Serviços técnicos ficam de fora). Movimentação financeira (aporte,
--    empréstimo, repasse do terreno ao dono) fica fora da DRE.
--  * A função já devolve as linhas prontas (categorias, grupos, subtotais e margem), por mês e no total
--    (mes nulo = total do período). A margem só aparece com receita > 0 e dentro de ±100%.
--  * "Sem categoria" sempre aparece quando houver valor.
--  * fn_dre_avisos: avisos do período, com a lista das obras:
--      - caixa: obras com custo pago no período e NENHUMA entrada registrada até o fim do período;
--      - competência: obras com custo no período e NENHUMA medição liberada cadastrada até o fim do período
--        (a receita de competência está incompleta);
--      - caixa: total liberado pela Caixa e ainda não repassado (medições liberadas sem repasse).
--
-- Cria: fn_dre, fn_dre_avisos. Não altera dados. Idempotente.

create or replace function public.fn_dre(
  p_ini    date,
  p_fim    date,
  p_obra   uuid default null,
  p_regime text default 'caixa'
)
returns table (
  ordem        int,
  linha        text,
  tipo         text,        -- categoria | grupo | subtotal | percentual
  grupo_dre    text,
  categoria_id int,
  rotulo       text,
  mes          date,        -- primeiro dia do mês; nulo = total do período
  valor        numeric
)
language plpgsql
stable
set search_path = public
as $$
#variable_conflict use_column
declare
  v_ws uuid := public.get_my_workspace_id();
begin
  if p_regime not in ('caixa', 'competencia') then
    raise exception 'Regime inválido: use caixa ou competencia.';
  end if;
  if p_ini is null or p_fim is null or p_fim < p_ini then
    raise exception 'Período inválido.';
  end if;
  if v_ws is null then
    raise exception 'Workspace não encontrado.';
  end if;

  return query
  with meses as (
    select generate_series(date_trunc('month', p_ini)::date, date_trunc('month', p_fim)::date, interval '1 month')::date as mes
  ),
  fonte as (
    -- CAIXA, empresa toda: lançamentos de obras pagos no período
    select date_trunc('month', l.data_pagamento)::date as mes,
           coalesce(c.grupo_dre, 'sem_categoria')       as grupo,
           c.id                                          as cat_id,
           coalesce(c.nome, 'Sem categoria')             as rotulo,
           l.valor * case when l.tipo = 'saida' then -1 else 1 end as valor
      from public.lancamentos l
      left join public.categorias c on c.id = l.categoria_id
     where p_regime = 'caixa' and p_obra is null
       and l.workspace_id = v_ws and l.servico_id is null
       and l.status_pagamento = 'pago'
       and l.data_pagamento between p_ini and p_fim
    union all
    -- CAIXA, uma obra: valor rateado para ela
    select date_trunc('month', v.data_pagamento)::date,
           coalesce(c.grupo_dre, 'sem_categoria'), c.id, coalesce(c.nome, 'Sem categoria'),
           v.valor_assinado
      from public.vw_lancamento_obra v
      left join public.categorias c on c.id = v.categoria_id
     where p_regime = 'caixa' and p_obra is not null
       and v.workspace_id = v_ws and v.obra_id = p_obra
       and v.status = 'pago'
       and v.data_pagamento between p_ini and p_fim
    union all
    -- COMPETÊNCIA, empresa toda: custos e despesas (pagos ou não) pela data de competência; receita de caixa fica de fora
    select date_trunc('month', coalesce(l.data_competencia, l.data))::date,
           coalesce(c.grupo_dre, 'sem_categoria'), c.id, coalesce(c.nome, 'Sem categoria'),
           l.valor * case when l.tipo = 'saida' then -1 else 1 end
      from public.lancamentos l
      left join public.categorias c on c.id = l.categoria_id
     where p_regime = 'competencia' and p_obra is null
       and l.workspace_id = v_ws and l.servico_id is null
       and coalesce(c.grupo_dre, 'sem_categoria') <> 'receita_obra'
       and coalesce(l.data_competencia, l.data) between p_ini and p_fim
    union all
    -- COMPETÊNCIA, uma obra
    select date_trunc('month', coalesce(v.data_competencia, v.data))::date,
           coalesce(c.grupo_dre, 'sem_categoria'), c.id, coalesce(c.nome, 'Sem categoria'),
           v.valor_assinado
      from public.vw_lancamento_obra v
      left join public.categorias c on c.id = v.categoria_id
     where p_regime = 'competencia' and p_obra is not null
       and v.workspace_id = v_ws and v.obra_id = p_obra
       and coalesce(c.grupo_dre, 'sem_categoria') <> 'receita_obra'
       and coalesce(v.data_competencia, v.data) between p_ini and p_fim
    union all
    -- COMPETÊNCIA: receita reconhecida pelo avanço físico (base do lucro × % liberado, no mês da liberação)
    select date_trunc('month', m.data_liberacao)::date,
           'receita_obra', null::int, 'Receita reconhecida (avanço físico)',
           round(b.base_lucro * m.pct_liberada / 100, 2)
      from public.medicoes m
      join public.vw_obra_cronograma_base b on b.obra_id = m.obra_id
     where p_regime = 'competencia'
       and b.workspace_id = v_ws
       and (p_obra is null or m.obra_id = p_obra)
       and m.status in ('liberada', 'repassada') and m.pct_liberada is not null
       and m.data_liberacao between p_ini and p_fim
  ),
  fonte_f as (
    select * from fonte where grupo not in ('movimentacao_financeira', 'receita_servico')
  ),
  periodos as (
    select mes from meses
    union all
    select null::date
  ),
  cat as (
    select f.mes, f.grupo, f.cat_id, f.rotulo, sum(f.valor) as valor from fonte_f f group by 1, 2, 3, 4
    union all
    select null::date, f.grupo, f.cat_id, f.rotulo, sum(f.valor) from fonte_f f group by 2, 3, 4
  ),
  grupos(ordem, chave, rotulo) as (
    values (10, 'receita_obra',           'Receita das obras'),
           (20, 'custo_obra',             '(−) Custo das obras'),
           (40, 'despesa_administrativa', '(−) Administrativo'),
           (41, 'despesa_operacional',    '(−) Operacional'),
           (42, 'despesa_comercial',      '(−) Comercial'),
           (60, 'impostos',               '(−) Impostos'),
           (70, 'nao_operacional',        '± Não operacional'),
           (80, 'sem_categoria',          'Sem categoria')
  ),
  g as (
    select p.mes, gr.ordem, gr.chave, gr.rotulo,
           coalesce((select sum(ca.valor) from cat ca where ca.grupo = gr.chave and ca.mes is not distinct from p.mes), 0) as valor
      from periodos p cross join grupos gr
  ),
  sub as (
    select g.mes,
           sum(g.valor) filter (where g.chave in ('receita_obra', 'custo_obra'))                                                       as lucro_bruto,
           sum(g.valor) filter (where g.chave in ('receita_obra', 'custo_obra', 'despesa_administrativa', 'despesa_operacional', 'despesa_comercial')) as resultado_operacional,
           sum(g.valor)                                                                                                                 as resultado_liquido,
           sum(g.valor) filter (where g.chave = 'receita_obra')                                                                          as receita
      from g group by g.mes
  )
  -- categorias (ordem do grupo + 1)
  select gr.ordem + 1, gr.chave, 'categoria'::text, ca.grupo, ca.cat_id, ca.rotulo, ca.mes, ca.valor
    from cat ca join grupos gr on gr.chave = ca.grupo
  union all
  -- grupos
  select g.ordem, g.chave, 'grupo'::text, g.chave, null::int, g.rotulo, g.mes, g.valor from g
  union all
  select 30, 'lucro_bruto', 'subtotal', null, null, 'Lucro bruto', s.mes, s.lucro_bruto from sub s
  union all
  select 50, 'resultado_operacional', 'subtotal', null, null, 'Resultado operacional', s.mes, s.resultado_operacional from sub s
  union all
  select 90, 'resultado_liquido', 'subtotal', null, null, 'Resultado líquido', s.mes, s.resultado_liquido from sub s
  union all
  -- margem sobre a receita: só com receita > 0 e dentro de ±100%
  select 95, 'margem', 'percentual', null, null, 'Margem sobre a receita (%)', s.mes,
         case when s.receita > 0 and abs(s.resultado_liquido / s.receita * 100) <= 100
              then round(s.resultado_liquido / s.receita * 100, 2) end
    from sub s
  order by 1, 7 nulls last, 6;
end;
$$;

-- Avisos do período, com a lista das obras
create or replace function public.fn_dre_avisos(
  p_ini    date,
  p_fim    date,
  p_obra   uuid default null,
  p_regime text default 'caixa'
)
returns table (
  tipo     text,       -- obra_sem_entrada | obra_sem_medicao | medicoes_sem_repasse
  obra_id  uuid,
  cliente  text,
  valor    numeric
)
language plpgsql
stable
set search_path = public
as $$
#variable_conflict use_column
declare
  v_ws uuid := public.get_my_workspace_id();
begin
  if p_regime not in ('caixa', 'competencia') then
    raise exception 'Regime inválido: use caixa ou competencia.';
  end if;
  if p_ini is null or p_fim is null or p_fim < p_ini then
    raise exception 'Período inválido.';
  end if;

  if p_regime = 'caixa' then
    -- custo pago no período e nenhuma entrada registrada (até o fim do período)
    return query
    select 'obra_sem_entrada'::text, o.id, o.cliente, sum(v.valor)
      from public.vw_lancamento_obra v
      join public.categorias c on c.id = v.categoria_id
      join public.obras o on o.id = v.obra_id
     where v.workspace_id = v_ws and v.tipo = 'saida' and v.status = 'pago' and c.grupo_dre = 'custo_obra'
       and v.data_pagamento between p_ini and p_fim
       and (p_obra is null or v.obra_id = p_obra)
       and not exists (
         select 1 from public.vw_lancamento_obra e
           join public.categorias ce on ce.id = e.categoria_id
          where e.obra_id = o.id and e.tipo = 'entrada' and e.status = 'pago' and ce.grupo_dre = 'receita_obra'
            and e.data_pagamento <= p_fim)
     group by o.id, o.cliente
     order by o.cliente;

    -- liberado pela Caixa e ainda não repassado
    return query
    select 'medicoes_sem_repasse'::text, null::uuid, null::text, sum(r.a_receber)
      from public.vw_medicoes_liberadas_sem_repasse r
     where r.workspace_id = v_ws and (p_obra is null or r.obra_id = p_obra)
    having sum(r.a_receber) > 0;
  else
    -- custo no período e nenhuma medição liberada cadastrada (até o fim do período): receita de competência incompleta
    return query
    select 'obra_sem_medicao'::text, o.id, o.cliente, sum(v.valor)
      from public.vw_lancamento_obra v
      join public.categorias c on c.id = v.categoria_id
      join public.obras o on o.id = v.obra_id
     where v.workspace_id = v_ws and v.tipo = 'saida' and c.grupo_dre = 'custo_obra'
       and coalesce(v.data_competencia, v.data) between p_ini and p_fim
       and (p_obra is null or v.obra_id = p_obra)
       and not exists (
         select 1 from public.medicoes m
          where m.obra_id = o.id and m.status in ('liberada', 'repassada')
            and m.data_liberacao is not null and m.data_liberacao <= p_fim)
     group by o.id, o.cliente
     order by o.cliente;
  end if;
end;
$$;

-- ── Conferência (é o resultado que aparece ao rodar) ──────────────────────
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha): funcoes = 2.
-- (A fn_dre depende do usuário logado, então a conferência com os dados reais — resultado líquido do 4º tri/2026 contra a
--  soma direta dos lançamentos — está no teste M06e, que roda com o usuário do workspace.)

select w.nome as workspace,
       (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
         where n.nspname = 'public' and p.proname in ('fn_dre', 'fn_dre_avisos')) as funcoes
  from public.workspaces w
 where w.nome = 'CONCRETIZE ENGENHARIA';

-- ── ROLLBACK (comentado) ──────────────────────────────────────────────────
-- drop function if exists public.fn_dre_avisos(date, date, uuid, text), public.fn_dre(date, date, uuid, text);
