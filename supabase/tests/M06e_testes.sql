-- Testes da M06e (migration 078): DRE por mês, nos regimes de caixa e de competência, da empresa toda e de uma obra.
-- Rodar no SQL Editor DEPOIS de aplicar a 077 e a 078.
--
-- NÃO GRAVA NADA: tudo roda dentro de um bloco que termina num erro de
-- propósito ("TESTES M06e OK ..."), o que desfaz tudo. Se algum teste falhar, o
-- erro começa com "FALHOU". O resultado aparece como mensagem de erro.
-- Os lançamentos de teste são de 2020 (o sistema não tem nada nesse período) e as obras são "TESTE NÃO USAR".
-- No fim, o teste confere o 4º tri/2026 com os dados REAIS contra a soma direta dos lançamentos (nada é gravado).
-- (Num RAISE sem argumentos o % literal precisa ser escrito %%.)

do $$
declare
  v_ws    uuid;
  v_user  uuid;
  oa uuid;  ob uuid;
  v_dir   numeric;
  v_fn    numeric;
  n       int;
  relato  text := '';
begin
  select w.id, w.owner_id into v_ws, v_user from public.workspaces w order by w.created_at limit 1;
  if v_user is null then
    raise exception 'FALHOU: o workspace não tem owner_id; informe um usuário no teste.';
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_user::text, true);

  -- Fixtures (2020): obra A tem entrada, custos e uma medição liberada; obra B só tem custo
  insert into public.obras (workspace_id, cliente, etapa, valor_venda, valor_lote)
  values (v_ws, 'TESTE NÃO USAR M06e A', 'execucao', 100000, 0) returning id into oa;
  insert into public.obras (workspace_id, cliente, etapa, valor_venda, valor_lote)
  values (v_ws, 'TESTE NÃO USAR M06e B', 'execucao', 50000, 0) returning id into ob;
  insert into public.lancamentos (workspace_id, tipo, categoria, grupo, descricao, valor, data, status_pagamento, obra_id) values
    (v_ws, 'entrada', 'Adiantamento cliente',          'Receita Obras',  'm06e a1',   10000, '2020-01-10', 'pago',     oa),
    (v_ws, 'saida',   'Material de construção',        'Custo Obra',     'm06e a2',    4000, '2020-01-15', 'pago',     oa),
    (v_ws, 'saida',   'Comissão corretor',             'Comercial',      'm06e a3',     500, '2020-01-20', 'pago',     oa),   -- despesa comercial rateada para a obra A
    (v_ws, 'saida',   'Material de construção',        'Custo Obra',     'm06e a4',    2000, '2020-02-05', 'pendente', oa),   -- a pagar: só na competência
    (v_ws, 'saida',   'Repasse terreno ao proprietário','Capital',       'm06e a5',    1000, '2020-01-25', 'pago',     oa),   -- fora da DRE
    (v_ws, 'saida',   'Mão de obra',                   'Custo Obra',     'm06e b1',     700, '2020-02-20', 'pago',     ob);
  insert into public.lancamentos (workspace_id, tipo, categoria, grupo, descricao, valor, data, status_pagamento) values
    (v_ws, 'entrada', 'Aporte sócio',                  'Capital',        'm06e g0',    9999, '2020-01-05', 'pago'),          -- movimentação financeira: fora
    (v_ws, 'saida',   'Aluguel',                       'Administrativo', 'm06e g1',     300, '2020-01-12', 'pago'),          -- custo geral
    (v_ws, 'saida',   'DAS / Simples Nacional',        'Impostos',       'm06e g2',     200, '2020-02-10', 'pago'),
    (v_ws, 'saida',   'Outros',                        'Outros',         'm06e g3',      50, '2020-03-03', 'pago');          -- cai em Sem categoria
  insert into public.medicoes (obra_id, nome, status, pct_solicitada, pct_liberada, valor_liberado, data_liberacao)
  values (oa, 'PLS 01', 'liberada', 30, 30, 30000, date '2020-02-10');

  -- ── CAIXA, empresa toda ──
  create temp table _cx on commit drop as select * from public.fn_dre(date '2020-01-01', date '2020-03-31', null, 'caixa');
  -- T1: totais do período
  if (select valor from _cx where linha = 'receita_obra' and tipo = 'grupo' and mes is null) <> 10000
     or (select valor from _cx where linha = 'custo_obra' and tipo = 'grupo' and mes is null) <> -4700
     or (select valor from _cx where linha = 'lucro_bruto' and mes is null) <> 5300
     or (select valor from _cx where linha = 'despesa_administrativa' and tipo = 'grupo' and mes is null) <> -300
     or (select valor from _cx where linha = 'despesa_comercial' and tipo = 'grupo' and mes is null) <> -500
     or (select valor from _cx where linha = 'resultado_operacional' and mes is null) <> 4500
     or (select valor from _cx where linha = 'impostos' and tipo = 'grupo' and mes is null) <> -200
     or (select valor from _cx where linha = 'sem_categoria' and tipo = 'grupo' and mes is null) <> -50
     or (select valor from _cx where linha = 'resultado_liquido' and mes is null) <> 4250 then
    raise exception 'FALHOU T1: caixa geral: receita 10.000, custo das obras -4.700 (material 4.000 + mão de obra 700), lucro bruto 5.300, administrativo -300, comercial -500, operacional 4.500, impostos -200, sem categoria -50, líquido 4.250';
  end if;
  if (select valor from _cx where linha = 'margem' and mes is null) <> 42.5 then
    raise exception 'FALHOU T1: margem 4.250 / 10.000 = 42,5%%';
  end if;
  relato := relato || 'T1 ok; ';

  -- T2: a comissão do corretor é despesa comercial (não custo das obras) e o repasse do lote e o aporte ficam fora
  if (select valor from _cx where linha = 'despesa_comercial' and tipo = 'categoria' and rotulo = 'Comissão corretor' and mes is null) <> -500
     or exists (select 1 from _cx where linha = 'custo_obra' and tipo = 'categoria' and rotulo = 'Comissão corretor') then
    raise exception 'FALHOU T2: a comissão do corretor deveria estar em despesas comerciais (-500), não em custo das obras';
  end if;
  if exists (select 1 from _cx where rotulo ilike '%Repasse terreno%' or rotulo ilike '%Aporte%' or grupo_dre = 'movimentacao_financeira') then
    raise exception 'FALHOU T2: repasse do terreno e aporte do sócio ficam fora da DRE';
  end if;
  relato := relato || 'T2 ok; ';

  -- T3: por mês (janeiro, fevereiro, março); margem só com receita
  if (select count(distinct mes) from _cx where mes is not null) <> 3 then
    raise exception 'FALHOU T3: o período de jan a mar deveria ter 3 colunas de mês';
  end if;
  if (select valor from _cx where linha = 'resultado_liquido' and mes = date '2020-01-01') <> 5200
     or (select valor from _cx where linha = 'resultado_liquido' and mes = date '2020-02-01') <> -900
     or (select valor from _cx where linha = 'resultado_liquido' and mes = date '2020-03-01') <> -50 then
    raise exception 'FALHOU T3: líquido por mês: jan 5.200, fev -900 (custo 700 + imposto 200), mar -50';
  end if;
  if (select valor from _cx where linha = 'margem' and mes = date '2020-02-01') is not null
     or (select valor from _cx where linha = 'margem' and mes = date '2020-03-01') is not null then
    raise exception 'FALHOU T3: sem receita no mês, a margem fica em branco';
  end if;
  if (select valor from _cx where linha = 'sem_categoria' and tipo = 'grupo' and mes = date '2020-03-01') <> -50 then
    raise exception 'FALHOU T3: "Sem categoria" aparece quando tem valor';
  end if;
  relato := relato || 'T3 ok; ';

  -- ── CAIXA, só a obra A ──
  create temp table _cxa on commit drop as select * from public.fn_dre(date '2020-01-01', date '2020-03-31', oa, 'caixa');
  if (select valor from _cxa where linha = 'receita_obra' and tipo = 'grupo' and mes is null) <> 10000
     or (select valor from _cxa where linha = 'custo_obra' and tipo = 'grupo' and mes is null) <> -4000
     or (select valor from _cxa where linha = 'despesa_comercial' and tipo = 'grupo' and mes is null) <> -500
     or (select valor from _cxa where linha = 'resultado_liquido' and mes is null) <> 5500
     or (select valor from _cxa where linha = 'despesa_administrativa' and tipo = 'grupo' and mes is null) <> 0
     or (select valor from _cxa where linha = 'impostos' and tipo = 'grupo' and mes is null) <> 0 then
    raise exception 'FALHOU T4: caixa da obra A: receita 10.000, custo -4.000 (sem os 700 da obra B, sem o repasse do lote), a comissão rateada de 500 em despesas comerciais (reduz o resultado da obra), líquido 5.500, sem despesa geral nem imposto';
  end if;
  relato := relato || 'T4 ok; ';

  -- ── COMPETÊNCIA, empresa toda ──
  create temp table _cp on commit drop as select * from public.fn_dre(date '2020-01-01', date '2020-03-31', null, 'competencia');
  if (select valor from _cp where linha = 'receita_obra' and tipo = 'grupo' and mes is null) <> 30000
     or (select valor from _cp where linha = 'receita_obra' and tipo = 'grupo' and mes = date '2020-02-01') <> 30000
     or (select valor from _cp where linha = 'receita_obra' and tipo = 'grupo' and mes = date '2020-01-01') <> 0 then
    raise exception 'FALHOU T5: receita de competência = base do lucro 100.000 x 30%% liberados em fevereiro = 30.000 (o adiantamento de 10.000 não é receita)';
  end if;
  if (select valor from _cp where linha = 'custo_obra' and tipo = 'grupo' and mes is null) <> -6700
     or (select valor from _cp where linha = 'despesa_comercial' and tipo = 'grupo' and mes is null) <> -500
     or (select valor from _cp where linha = 'lucro_bruto' and mes is null) <> 23300
     or (select valor from _cp where linha = 'resultado_operacional' and mes is null) <> 22500
     or (select valor from _cp where linha = 'resultado_liquido' and mes is null) <> 22250 then
    raise exception 'FALHOU T5: competência geral: custo -6.700 (inclui os 2.000 a pagar), comercial -500, lucro bruto 23.300, operacional 22.500, líquido 22.250';
  end if;
  if (select valor from _cp where linha = 'margem' and mes is null) <> 74.17 then
    raise exception 'FALHOU T5: margem 22.250 / 30.000 = 74,17%%';
  end if;
  if exists (select 1 from _cp where rotulo ilike '%Adiantamento%' or rotulo ilike '%Repasse terreno%' or rotulo ilike '%Aporte%') then
    raise exception 'FALHOU T5: adiantamento, repasse do lote e aporte não entram na competência';
  end if;
  relato := relato || 'T5 ok; ';

  -- ── COMPETÊNCIA, só a obra A ──
  create temp table _cpa on commit drop as select * from public.fn_dre(date '2020-01-01', date '2020-03-31', oa, 'competencia');
  if (select valor from _cpa where linha = 'receita_obra' and tipo = 'grupo' and mes is null) <> 30000
     or (select valor from _cpa where linha = 'custo_obra' and tipo = 'grupo' and mes is null) <> -6000
     or (select valor from _cpa where linha = 'despesa_comercial' and tipo = 'grupo' and mes is null) <> -500
     or (select valor from _cpa where linha = 'resultado_liquido' and mes is null) <> 23500 then
    raise exception 'FALHOU T6: competência da obra A: receita 30.000, custo -6.000, comissão -500 em despesas comerciais, líquido 23.500';
  end if;
  relato := relato || 'T6 ok; ';

  -- ── Avisos ──
  -- caixa: a obra B tem custo pago e nenhuma entrada; a A tem entrada. Liberado e não repassado aparece.
  if not exists (select 1 from public.fn_dre_avisos(date '2020-01-01', date '2020-03-31', null, 'caixa') a where a.tipo = 'obra_sem_entrada' and a.obra_id = ob and a.valor = 700)
     or exists (select 1 from public.fn_dre_avisos(date '2020-01-01', date '2020-03-31', null, 'caixa') a where a.tipo = 'obra_sem_entrada' and a.obra_id = oa) then
    raise exception 'FALHOU T7: aviso do caixa: a obra B (custo pago 700, sem entrada) entra na lista; a obra A não';
  end if;
  if (select a.valor from public.fn_dre_avisos(date '2020-01-01', date '2020-03-31', null, 'caixa') a where a.tipo = 'medicoes_sem_repasse') < 30000 then
    raise exception 'FALHOU T7: aviso de liberado e não repassado deveria incluir os 30.000 da medição de teste';
  end if;
  -- competência: a obra B tem custo e nenhuma medição liberada; a A tem medição
  if not exists (select 1 from public.fn_dre_avisos(date '2020-01-01', date '2020-03-31', null, 'competencia') a where a.tipo = 'obra_sem_medicao' and a.obra_id = ob and a.valor = 700)
     or exists (select 1 from public.fn_dre_avisos(date '2020-01-01', date '2020-03-31', null, 'competencia') a where a.tipo = 'obra_sem_medicao' and a.obra_id = oa) then
    raise exception 'FALHOU T7: aviso da competência: a obra B (custo 700, sem medição liberada) entra na lista; a obra A não';
  end if;
  -- com filtro de obra, só ela
  if (select count(*) from public.fn_dre_avisos(date '2020-01-01', date '2020-03-31', oa, 'caixa') a where a.tipo = 'obra_sem_entrada') <> 0 then
    raise exception 'FALHOU T7: filtrando a obra A não há aviso de obra sem entrada';
  end if;
  relato := relato || 'T7 ok; ';

  -- ── Validações ──
  begin
    perform * from public.fn_dre(date '2020-01-01', date '2020-03-31', null, 'outro');
    raise exception 'FALHOU T8: regime inválido deveria ser recusado';
  exception when others then
    if sqlerrm <> 'Regime inválido: use caixa ou competencia.' then raise; end if;
  end;
  begin
    perform * from public.fn_dre(date '2020-03-31', date '2020-01-01', null, 'caixa');
    raise exception 'FALHOU T8: período invertido deveria ser recusado';
  exception when others then
    if sqlerrm <> 'Período inválido.' then raise; end if;
  end;
  relato := relato || 'T8 ok; ';

  -- ── Dados REAIS: o 4º tri/2026 no caixa, empresa toda, contra a soma direta dos lançamentos pagos ──
  select coalesce(sum(l.valor * case when l.tipo = 'saida' then -1 else 1 end), 0) into v_dir
    from public.lancamentos l
    left join public.categorias c on c.id = l.categoria_id
   where l.workspace_id = v_ws and l.servico_id is null and l.status_pagamento = 'pago'
     and l.data_pagamento between date '2026-10-01' and date '2026-12-31'
     and coalesce(c.grupo_dre, 'sem_categoria') not in ('movimentacao_financeira', 'receita_servico');
  select d.valor into v_fn from public.fn_dre(date '2026-10-01', date '2026-12-31', null, 'caixa') d
   where d.linha = 'resultado_liquido' and d.mes is null;
  if v_fn is distinct from v_dir then
    raise exception 'FALHOU T9: resultado líquido do 4º tri/2026 (caixa): a função deu % e a soma direta deu %', v_fn, v_dir;
  end if;
  relato := relato || 'T9 ok (4º tri/2026 caixa = ' || v_fn || '); ';

  raise exception 'TESTES M06e OK (nada foi gravado): %', relato;
end;
$$;
