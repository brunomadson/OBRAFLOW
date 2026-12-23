-- Testes da M05 (migration 062). Rodar no SQL Editor DEPOIS de aplicar a 062.
--
-- NÃO GRAVA NADA: tudo roda dentro de um bloco que termina num erro de
-- propósito ("TESTES M05 OK ..."), o que desfaz tudo. Se algum teste falhar, o
-- erro começa com "FALHOU". O resultado aparece como mensagem de erro.
--
-- Usa o dono do primeiro workspace como usuário (precisa ter permissão no
-- Financeiro) e as 3 primeiras obras desse workspace.

do $$
declare
  v_ws   uuid;
  v_user uuid;
  o1 uuid; o2 uuid; o3 uuid;
  v_mat  int;   -- categoria Material de construção
  v_mdo  int;   -- categoria Mão de obra
  v_sem  int;   -- Sem categoria (saída)
  r      jsonb;
  a      numeric[];
  n      int;
  s      numeric;
  lid    uuid;
  ok     boolean;
  relato text := '';
begin
  select w.id, w.owner_id into v_ws, v_user from public.workspaces w order by w.created_at limit 1;
  if v_user is null then
    raise exception 'FALHOU: o workspace não tem owner_id; informe um usuário no teste.';
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_user::text, true);

  select id into o1 from public.obras where workspace_id = v_ws order by created_at, id offset 0 limit 1;
  select id into o2 from public.obras where workspace_id = v_ws order by created_at, id offset 1 limit 1;
  select id into o3 from public.obras where workspace_id = v_ws order by created_at, id offset 2 limit 1;
  select id into v_mat from public.categorias where workspace_id = v_ws and tipo = 'saida' and nome = 'Material de construção';
  select id into v_mdo from public.categorias where workspace_id = v_ws and tipo = 'saida' and nome = 'Mão de obra';
  select id into v_sem from public.categorias where workspace_id = v_ws and tipo = 'saida' and pendente;
  if o3 is null or v_mat is null or v_mdo is null then
    raise exception 'FALHOU: faltam obras ou categorias para o teste.';
  end if;

  -- T1: R$ 1.000 em 3 partes iguais = 333,33 / 333,33 / 333,34
  select array_agg(x.valor order by x.o) into a
    from public.fn_calcular_rateio(1000, 'iguais',
         jsonb_build_array(jsonb_build_object('obra_id', o1), jsonb_build_object('obra_id', o2), jsonb_build_object('obra_id', o3)))
         with ordinality as x(obra_id, percentual, valor, o);
  if a is distinct from array[333.33, 333.33, 333.34]::numeric[] then
    raise exception 'FALHOU T1 (partes iguais): %', a;
  end if;
  relato := relato || 'T1 ok; ';

  -- T2: percentuais que não somam 100 são recusados
  ok := false;
  begin
    perform * from public.fn_calcular_rateio(1000, 'percentual',
      jsonb_build_array(jsonb_build_object('obra_id', o1, 'percentual', 50), jsonb_build_object('obra_id', o2, 'percentual', 30)));
  exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T2: aceitou percentuais que somam 80'; end if;
  relato := relato || 'T2 ok; ';

  -- T3: soma dos valores diferente do total é recusada
  ok := false;
  begin
    perform public.fn_salvar_lancamento(jsonb_build_object(
      'tipo', 'saida', 'categoria_id', v_mat, 'descricao', 'teste', 'valor', 1000, 'data', '2026-12-01',
      'rateio', jsonb_build_object('modo', 'valor', 'itens', jsonb_build_array(
         jsonb_build_object('obra_id', o1, 'valor', 600), jsonb_build_object('obra_id', o2, 'valor', 300)))));
  exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T3: aceitou rateio por valor que soma 900 de 1000'; end if;
  relato := relato || 'T3 ok; ';

  -- T4: custo geral (obra nula) entra no rateio e não conta para nenhuma obra
  r := public.fn_salvar_lancamento(jsonb_build_object(
    'tipo', 'saida', 'categoria_id', v_mat, 'descricao', 'teste custo geral', 'valor', 250, 'data', '2026-12-01',
    'rateio', jsonb_build_object('modo', 'unico', 'itens', jsonb_build_array(jsonb_build_object('obra_id', null)))));
  lid := (r->'ids'->>0)::uuid;
  select count(*) into n from public.lancamento_obras where lancamento_id = lid and obra_id is null;
  if n <> 1 then raise exception 'FALHOU T4: custo geral sem linha de obra nula'; end if;
  select count(*) into n from public.vw_lancamento_obra where lancamento_id = lid and obra_id is not null;
  if n <> 0 then raise exception 'FALHOU T4: custo geral apareceu em alguma obra'; end if;
  relato := relato || 'T4 ok; ';

  -- T5: R$ 3.000 em 3 parcelas e 3 obras (50/30/20) = 3 lançamentos de R$ 1.000, rateio 500/300/200
  r := public.fn_salvar_lancamento(jsonb_build_object(
    'tipo', 'saida', 'categoria_id', v_mat, 'descricao', 'teste parcelado', 'valor', 3000, 'data', '2026-12-01',
    'parcelas', jsonb_build_array(
       jsonb_build_object('vencimento', '2026-12-10', 'valor', 1000),
       jsonb_build_object('vencimento', '2027-01-10', 'valor', 1000),
       jsonb_build_object('vencimento', '2027-02-10', 'valor', 1000)),
    'rateio', jsonb_build_object('modo', 'percentual', 'itens', jsonb_build_array(
       jsonb_build_object('obra_id', o1, 'percentual', 50),
       jsonb_build_object('obra_id', o2, 'percentual', 30),
       jsonb_build_object('obra_id', o3, 'percentual', 20)))));
  if jsonb_array_length(r->'ids') <> 3 then raise exception 'FALHOU T5: não criou 3 parcelas'; end if;
  select count(*) into n from public.lancamento_obras
   where lancamento_id in (select (e)::uuid from jsonb_array_elements_text(r->'ids') e) and valor in (500, 300, 200);
  if n <> 9 then raise exception 'FALHOU T5: esperava 9 linhas 500/300/200, achei %', n; end if;
  select sum(valor) into s from public.vw_lancamento_obra
   where obra_id = o1 and lancamento_id in (select (e)::uuid from jsonb_array_elements_text(r->'ids') e);
  if s <> 1500 then raise exception 'FALHOU T5: obra 1 deveria ter 1500, tem %', s; end if;
  relato := relato || 'T5 ok; ';

  -- T6: editar "esta e as seguintes" muda só a parcela 2 em diante
  perform public.fn_salvar_lancamento(jsonb_build_object(
    'id', (r->'ids'->>1), 'escopo', 'esta_e_seguintes',
    'tipo', 'saida', 'categoria_id', v_mdo, 'descricao', 'teste parcelado', 'valor', 1000,
    'data', '2027-01-10', 'data_vencimento', '2027-01-10'));
  select count(*) into n from public.lancamentos
   where parcelamento_id = (r->>'parcelamento_id')::uuid and categoria_id = v_mdo;
  if n <> 2 then raise exception 'FALHOU T6: deveria alterar 2 parcelas, alterou %', n; end if;
  select count(*) into n from public.lancamentos
   where parcelamento_id = (r->>'parcelamento_id')::uuid and categoria_id = v_mat and parcela_num = 1;
  if n <> 1 then raise exception 'FALHOU T6: a parcela 1 não deveria mudar'; end if;
  relato := relato || 'T6 ok; ';

  -- T7: o banco recusa rateio que não soma o valor (mesmo sem passar pela função)
  ok := false;
  begin
    update public.lancamento_obras set valor = 1
     where id = (select min(id) from public.lancamento_obras where lancamento_id = (r->'ids'->>0)::uuid);
    set constraints all immediate;
  exception when check_violation then ok := true; end;
  if not ok then raise exception 'FALHOU T7: o banco aceitou rateio que não soma'; end if;
  set constraints all deferred;
  relato := relato || 'T7 ok; ';

  -- T8: compatibilidade com a tela antiga (grava só texto e obra_id)
  insert into public.lancamentos (workspace_id, tipo, categoria, grupo, descricao, valor, data, status_pagamento, obra_id)
  values (v_ws, 'saida', 'Material de construção', 'Custo Obra', 'teste tela antiga', 200, '2026-12-02', 'pago', o1)
  returning id into lid;
  if (select categoria_id from public.lancamentos where id = lid) is distinct from v_mat then
    raise exception 'FALHOU T8: categoria_id não foi preenchida pela tela antiga';
  end if;
  if (select data_pagamento from public.lancamentos where id = lid) is distinct from date '2026-12-02' then
    raise exception 'FALHOU T8: data_pagamento não foi preenchida';
  end if;
  select count(*) into n from public.lancamento_obras where lancamento_id = lid and obra_id = o1 and percentual = 100;
  if n <> 1 then raise exception 'FALHOU T8: rateio 100%% não foi criado'; end if;
  insert into public.lancamentos (workspace_id, tipo, categoria, grupo, descricao, valor, data, status_pagamento)
  values (v_ws, 'saida', 'Outros', 'Outros', 'teste outros', 50, '2026-12-02', 'pendente')
  returning id into lid;
  if (select categoria_id from public.lancamentos where id = lid) is distinct from v_sem then
    raise exception 'FALHOU T8: "Outros" deveria cair em Sem categoria';
  end if;
  relato := relato || 'T8 ok; ';

  -- T8b: data de pagamento = data digitada (inclusive quando "Pagar" é clicado logo depois)
  insert into public.lancamentos (workspace_id, tipo, categoria, grupo, descricao, valor, data, status_pagamento)
  values (v_ws, 'saida', 'Mão de obra', 'Custo Obra', 'teste pagar', 80, '2026-11-20', 'pendente')
  returning id into lid;
  update public.lancamentos set status_pagamento = 'pago', data_confirmacao = now() where id = lid;
  if (select data_pagamento from public.lancamentos where id = lid) is distinct from date '2026-11-20' then
    raise exception 'FALHOU T8b: data_pagamento deveria ser a data digitada (20/11/2026), veio %',
      (select data_pagamento from public.lancamentos where id = lid);
  end if;
  relato := relato || 'T8b ok; ';

  -- T10: regras de categoria
  --   renomear atualiza o texto dos lançamentos; excluir com lançamento é recusado;
  --   "Sem categoria" não pode ser renomeada, desativada nem excluída;
  --   desativar uma categoria comum é permitido.
  update public.categorias set nome = 'MO renomeada teste' where id = v_mdo;
  if (select categoria from public.lancamentos where id = lid) is distinct from 'MO renomeada teste' then
    raise exception 'FALHOU T10: renomear a categoria não atualizou o texto do lançamento';
  end if;
  ok := false;
  begin delete from public.categorias where id = v_mdo; exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T10: excluiu categoria que tem lançamentos'; end if;
  ok := false;
  begin update public.categorias set nome = 'x' where id = v_sem; exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T10: renomeou a categoria "Sem categoria"'; end if;
  ok := false;
  begin update public.categorias set ativo = false where id = v_sem; exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T10: desativou a categoria "Sem categoria"'; end if;
  ok := false;
  begin delete from public.categorias where id = v_sem; exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T10: excluiu a categoria "Sem categoria"'; end if;
  update public.categorias set ativo = false where id = v_mat;
  ok := false;
  begin
    perform public.fn_salvar_lancamento(jsonb_build_object(
      'tipo', 'saida', 'categoria_id', v_mat, 'descricao', 'teste desativada', 'valor', 10, 'data', '2026-12-01'));
  exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T10: aceitou lançamento novo em categoria desativada'; end if;
  update public.categorias set ativo = true where id = v_mat;
  relato := relato || 'T10 ok; ';

  -- T11: aporte/empréstimo (grupo Capital) sem obra viram custo geral, não pendência
  insert into public.lancamentos (workspace_id, tipo, categoria, grupo, descricao, valor, data, status_pagamento)
  values (v_ws, 'entrada', 'Aporte sócio', 'Capital', 'teste aporte', 1000, '2026-12-03', 'pago')
  returning id into lid;
  select count(*) into n from public.lancamento_obras where lancamento_id = lid and obra_id is null and valor = 1000;
  if n <> 1 then raise exception 'FALHOU T11: aporte sem obra deveria virar custo geral (linha com obra nula)'; end if;
  if (select c.grupo_dre from public.lancamentos l join public.categorias c on c.id = l.categoria_id where l.id = lid)
       is distinct from 'movimentacao_financeira' then
    raise exception 'FALHOU T11: Aporte sócio deveria estar no grupo movimentacao_financeira';
  end if;
  relato := relato || 'T11 ok; ';

  -- T9: excluir todas as parcelas
  r := public.fn_excluir_lancamento((select id from public.lancamentos where descricao like 'teste parcelado%' order by parcela_num limit 1), 'todas');
  if (r->>'excluidos')::int <> 3 then raise exception 'FALHOU T9: deveria excluir 3, excluiu %', r->>'excluidos'; end if;
  relato := relato || 'T9 ok; ';

  raise exception 'TESTES M05 OK (nada foi gravado): %', relato;
end;
$$;
