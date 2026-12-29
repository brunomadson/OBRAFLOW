-- Testes da M04c (migration 071): valor de execução em obra de TERRENO PRÓPRIO.
-- Rodar no SQL Editor DEPOIS de aplicar a 071.
--
-- NÃO GRAVA NADA: tudo roda dentro de um bloco que termina num erro de
-- propósito ("TESTES M04c OK ..."), o que desfaz tudo. Se algum teste falhar, o
-- erro começa com "FALHOU". O resultado aparece como mensagem de erro.

do $$
declare
  v_ws    uuid;
  v_user  uuid;
  o1 uuid;
  x       record;
  relato  text := '';
begin
  select w.id, w.owner_id into v_ws, v_user from public.workspaces w order by w.created_at limit 1;
  if v_user is null then
    raise exception 'FALHOU: o workspace não tem owner_id; informe um usuário no teste.';
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_user::text, true);

  -- T1: aquisição de terreno + construção: terreno é obrigatório (> 0); com ele, o cálculo de sempre
  insert into public.obras (workspace_id, cliente, etapa, modalidade, valor_financiamento, valor_lote, valor_subsidio)
  values (v_ws, 'OBRA TESTE M04c', 'execucao', 'Aquisição de terreno e Construção', 160000, 0, 2000) returning id into o1;
  select * into x from public.vw_obra_valor_execucao where obra_id = o1;
  if x.calculo_completo or x.valor_execucao is not null or x.terreno_proprio
     or not ('valor do terreno (PCI)' = any (x.faltando)) then
    raise exception 'FALHOU T1: aquisição de terreno com terreno 0 deveria desligar o cálculo e pedir o terreno';
  end if;
  update public.obras set valor_lote = 40000 where id = o1;
  select * into x from public.vw_obra_valor_execucao where obra_id = o1;
  if x.valor_execucao is distinct from 130000 or not x.calculo_completo then
    raise exception 'FALHOU T1: com terreno 40.000 deveria dar 130.000 (deu %)', x.valor_execucao;
  end if;
  relato := relato || 'T1 ok; ';

  -- T2: terreno próprio: terreno 0 (ou em branco) é válido: execução = financiado + subsídio
  update public.obras set modalidade = 'Terreno próprio', valor_lote = 0 where id = o1;
  select * into x from public.vw_obra_valor_execucao where obra_id = o1;
  if x.valor_execucao is distinct from 162000 or x.abatimento_terreno is distinct from 0
     or not x.terreno_proprio or not x.calculo_completo or cardinality(x.faltando) <> 0 then
    raise exception 'FALHOU T2: terreno próprio 160.000 + 2.000 deveria dar 162.000 (deu %, abatimento %)', x.valor_execucao, x.abatimento_terreno;
  end if;
  if public.fn_valor_esperado(o1, 30) is distinct from 48600 then
    raise exception 'FALHOU T2: 30%% de 162.000 deveria ser 48.600, deu %', public.fn_valor_esperado(o1, 30);
  end if;
  update public.obras set valor_lote = null where id = o1;
  select * into x from public.vw_obra_valor_execucao where obra_id = o1;
  if x.valor_execucao is distinct from 162000 then
    raise exception 'FALHOU T2: terreno em branco em terreno próprio também deveria dar 162.000';
  end if;
  -- escrita da modalidade com acento e maiúscula diferentes
  update public.obras set modalidade = 'TERRENO PRÓPRIO' where id = o1;
  if not (select terreno_proprio from public.vw_obra_valor_execucao where obra_id = o1) then
    raise exception 'FALHOU T2: "TERRENO PRÓPRIO" (maiúscula e acento) deveria ser reconhecido';
  end if;
  relato := relato || 'T2 ok; ';

  -- T3: terreno próprio continua exigindo financiado, subsídio informado e % do terreno
  update public.obras set valor_financiamento = null where id = o1;
  select * into x from public.vw_obra_valor_execucao where obra_id = o1;
  if x.calculo_completo or not ('valor financiado' = any (x.faltando)) then
    raise exception 'FALHOU T3: terreno próprio sem financiado deveria desligar o cálculo';
  end if;
  update public.obras set valor_financiamento = 160000, valor_subsidio = null where id = o1;
  if (select calculo_completo from public.vw_obra_valor_execucao where obra_id = o1) then
    raise exception 'FALHOU T3: subsídio em branco deveria desligar o cálculo também em terreno próprio';
  end if;
  update public.obras set valor_subsidio = 2000 where id = o1;
  update public.configuracoes set valor = null where workspace_id = v_ws and chave = 'pct_terreno_financiado';
  if (select calculo_completo from public.vw_obra_valor_execucao where obra_id = o1) then
    raise exception 'FALHOU T3: %% do terreno em branco deveria desligar o cálculo';
  end if;
  update public.configuracoes set valor = 80 where workspace_id = v_ws and chave = 'pct_terreno_financiado';
  relato := relato || 'T3 ok; ';

  -- T4: modalidade em branco: com terreno > 0 calcula; sem terreno, pede o terreno E a modalidade
  update public.obras set modalidade = null, valor_lote = 40000 where id = o1;
  select * into x from public.vw_obra_valor_execucao where obra_id = o1;
  if x.valor_execucao is distinct from 130000 or x.terreno_proprio then
    raise exception 'FALHOU T4: modalidade em branco com terreno 40.000 deveria calcular 130.000 (deu %)', x.valor_execucao;
  end if;
  update public.obras set valor_lote = 0 where id = o1;
  select * into x from public.vw_obra_valor_execucao where obra_id = o1;
  if x.calculo_completo or not ('valor do terreno (PCI)' = any (x.faltando))
     or not ('modalidade (terreno próprio ou com aquisição)' = any (x.faltando)) then
    raise exception 'FALHOU T4: modalidade e terreno em branco deveriam pedir os dois (faltando: %)', x.faltando;
  end if;
  relato := relato || 'T4 ok; ';

  -- T5: a previsão e a conferência das medições passam a funcionar em terreno próprio
  update public.obras set modalidade = 'Terreno próprio' where id = o1;
  insert into public.medicoes (obra_id, nome, status) values (o1, 'PLS 01', 'a_solicitar');
  if (select valor_execucao from public.vw_medicao_saldo where obra_id = o1 limit 1) is distinct from 162000 then
    raise exception 'FALHOU T5: a view de saldo das medições deveria enxergar o valor de execução 162.000';
  end if;
  relato := relato || 'T5 ok; ';

  raise exception 'TESTES M04c OK (nada foi gravado): %', relato;
end;
$$;
