-- Testes da M06a (migration 073): cronograma em "% do mês", atraso de recebimento, trava de soma 100% e views.
-- Rodar no SQL Editor DEPOIS de aplicar a 073.
--
-- NÃO GRAVA NADA: tudo roda dentro de um bloco que termina num erro de
-- propósito ("TESTES M06a OK ..."), o que desfaz tudo. Se algum teste falhar, o
-- erro começa com "FALHOU". O resultado aparece como mensagem de erro.
-- Só usa a obra "TESTE NÃO USAR" criada aqui dentro; nenhuma obra real é tocada.
-- (Num RAISE sem argumentos o % literal precisa ser escrito %%.)

do $$
declare
  v_ws    uuid;
  v_user  uuid;
  o1 uuid;
  x       record;
  n       int;
  arr     numeric[];
  j       jsonb;
  relato  text := '';
begin
  select w.id, w.owner_id into v_ws, v_user from public.workspaces w order by w.created_at limit 1;
  if v_user is null then
    raise exception 'FALHOU: o workspace não tem owner_id; informe um usuário no teste.';
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_user::text, true);

  -- T1: caso da Ana Clara (venda 162.000, lucro 20%, 5 meses de 20%, atraso 1, incidências 100,02%)
  insert into public.obras (workspace_id, cliente, etapa, valor_venda, lucro_previsto_pct, data_assinatura,
                            composicao_custos, cronograma_financeiro)
  values (v_ws, 'TESTE NÃO USAR M06a', 'execucao', 162000, 20, '2026-05-15',
          '[{"item":"A","incidenciaPct":50},{"item":"B","incidenciaPct":30},{"item":"C","incidenciaPct":20.02}]',
          '[{"mes":1,"pctMes":20},{"mes":2,"pctMes":20},{"mes":3,"pctMes":20},{"mes":4,"pctMes":20},{"mes":5,"pctMes":20}]')
  returning id into o1;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o1;
  if x.custo_maximo is distinct from 129600 or x.lucro_previsto is distinct from 32400 then
    raise exception 'FALHOU T1: lucro/custo máximo deveriam ser 32.400 / 129.600 (deu % / %)', x.lucro_previsto, x.custo_maximo;
  end if;
  if abs(x.custo_orcado - 129625.92) > 0.05 then
    raise exception 'FALHOU T1: custo orçado deveria ser ~129.626 (deu %)', x.custo_orcado;
  end if;
  if abs(x.capital_giro - 25925) > 1 or x.mes_apertado_ref is distinct from date '2026-06-01' or x.mes_apertado_idx <> 1 then
    raise exception 'FALHOU T1: capital de giro deveria ser ~25.925 em jun/26 (deu % em % / mês %)', x.capital_giro, x.mes_apertado_ref, x.mes_apertado_idx;
  end if;
  if abs(x.lucro_fim - 32374) > 1 then
    raise exception 'FALHOU T1: lucro no fim deveria ser ~32.374 (deu %)', x.lucro_fim;
  end if;
  if x.origem <> 'assinatura' or x.ref_inicio is distinct from date '2026-06-01' or x.qtd_meses <> 5 then
    raise exception 'FALHOU T1: mês 1 deveria ser jun/26 pela assinatura (deu % / %)', x.ref_inicio, x.origem;
  end if;
  select count(*) into n from public.vw_obra_cronograma_calc where obra_id = o1;
  if n <> 6 then raise exception 'FALHOU T1: 5 meses + 1 de atraso = 6 linhas (deu %)', n; end if;
  relato := relato || 'T1 ok; ';

  -- T2: 5 meses de 20% geram saída em TODOS os 5 meses; entradas de jul a nov; sem saída no mês extra
  if exists (select 1 from public.vw_obra_cronograma_calc where obra_id = o1 and not so_recebe and coalesce(saida_prevista, 0) <= 0) then
    raise exception 'FALHOU T2: todos os 5 meses deveriam ter saída prevista';
  end if;
  select * into x from public.vw_obra_cronograma_calc where obra_id = o1 and mes_idx = 1;
  if x.entrada_prevista <> 0 or x.pct_acumulado <> 20 then
    raise exception 'FALHOU T2: mês 1 não recebe nada e acumula 20%% (deu % / %)', x.entrada_prevista, x.pct_acumulado;
  end if;
  select * into x from public.vw_obra_cronograma_calc where obra_id = o1 and mes_idx = 6;
  if x.entrada_prevista <> 32400 or x.saida_prevista <> 0 or x.so_recebe is not true
     or x.mes_ref is distinct from date '2026-11-01' or x.pct_acumulado <> 100 then
    raise exception 'FALHOU T2: mês 6 (nov/26) só recebe 32.400 (deu entrada % saída % ref %)', x.entrada_prevista, x.saida_prevista, x.mes_ref;
  end if;
  relato := relato || 'T2 ok; ';

  -- T3: atraso 0 e 2 (e o limite do cadastro)
  update public.obras set cronograma_atraso_meses = 0 where id = o1;
  select count(*) into n from public.vw_obra_cronograma_calc where obra_id = o1;
  select entrada_prevista into x from public.vw_obra_cronograma_calc where obra_id = o1 and mes_idx = 1;
  if n <> 5 or x.entrada_prevista <> 32400 then
    raise exception 'FALHOU T3: sem atraso são 5 linhas e a entrada já cai no mês 1 (deu % linhas, entrada %)', n, x.entrada_prevista;
  end if;
  update public.obras set cronograma_atraso_meses = 2 where id = o1;
  select count(*) into n from public.vw_obra_cronograma_calc where obra_id = o1;
  if n <> 7 then raise exception 'FALHOU T3: atraso 2 deveria dar 7 linhas (deu %)', n; end if;
  begin
    update public.obras set cronograma_atraso_meses = 3 where id = o1;
    raise exception 'FALHOU T3: atraso 3 deveria ser recusado';
  exception when check_violation then null;
  end;
  begin
    update public.obras set cronograma_modo = 'x' where id = o1;
    raise exception 'FALHOU T3: modo "x" deveria ser recusado';
  exception when check_violation then null;
  end;
  update public.obras set cronograma_atraso_meses = 1 where id = o1;
  relato := relato || 'T3 ok; ';

  -- T4: a trava recusa composição fora de 100% (ao MUDAR a composição) e diz quanto está somando
  begin
    update public.obras set composicao_custos = '[{"item":"A","incidenciaPct":98.5}]' where id = o1;
    raise exception 'FALHOU T4: composição de 98,5%% deveria ser recusada';
  exception when others then
    if sqlerrm <> 'A composição soma 98,5%; precisa fechar 100%.' then raise; end if;
  end;
  update public.obras set composicao_custos = '[{"item":"A","incidenciaPct":99.97},{"item":"B","incidenciaPct":0.06}]' where id = o1;  -- 100,03: dentro da tolerância
  relato := relato || 'T4 ok; ';

  -- T5: a trava recusa cronograma que não soma 100% (formato novo) e diz quanto está somando
  begin
    update public.obras set cronograma_financeiro = '[{"mes":1,"pctMes":50},{"mes":2,"pctMes":40}]' where id = o1;
    raise exception 'FALHOU T5: meses somando 90%% deveriam ser recusados';
  exception when others then
    if sqlerrm <> 'Os meses do cronograma somam 90%; precisam fechar 100%.' then raise; end if;
  end;
  update public.obras set cronograma_financeiro = '[{"mes":1,"pctMes":60},{"mes":2,"pctMes":40}]' where id = o1;
  select cronograma_financeiro into j from public.obras where id = o1;
  if (j->0->>'pctAcumulado')::numeric <> 60 or (j->1->>'pctAcumulado')::numeric <> 100 then
    raise exception 'FALHOU T5: o %% acumulado deveria ser recalculado (60 e 100), veio %', j;
  end if;
  relato := relato || 'T5 ok; ';

  -- T6: IMPORTANTE — salvar OUTRO campo de uma obra com composição fora de 100% tem que funcionar
  alter table public.obras disable trigger trg_obra_validar_cronograma;
  update public.obras set composicao_custos = '[{"item":"A","incidenciaPct":98.5}]' where id = o1;   -- composição "antiga" torta
  alter table public.obras enable trigger trg_obra_validar_cronograma;
  update public.obras set cidade = 'CIDADE TESTE', valor_subsidio = null where id = o1;              -- outro campo: não pode recusar
  if (select cidade from public.obras where id = o1) <> 'CIDADE TESTE' then
    raise exception 'FALHOU T6: salvar outro campo deveria funcionar';
  end if;
  -- o salvar da aba Editar manda a obra inteira, com a composição/cronograma iguais: também não pode recusar
  update public.obras o set composicao_custos = o.composicao_custos, cronograma_financeiro = o.cronograma_financeiro,
                            cliente = 'TESTE NÃO USAR M06a (editada)' where o.id = o1;
  if (select cliente from public.obras where id = o1) <> 'TESTE NÃO USAR M06a (editada)' then
    raise exception 'FALHOU T6: salvar a obra inteira com a composição igual deveria funcionar';
  end if;
  -- e a trava continua valendo quando a composição de fato muda
  begin
    update public.obras set composicao_custos = '[{"item":"A","incidenciaPct":97}]' where id = o1;
    raise exception 'FALHOU T6: mudar a composição para 97%% deveria ser recusado';
  exception when others then
    if sqlerrm <> 'A composição soma 97%; precisa fechar 100%.' then raise; end if;
  end;
  relato := relato || 'T6 ok; ';

  -- T7: gravação no formato antigo (só pctAcumulado) passa sem validação e a view lê a diferença
  update public.obras set composicao_custos = '[{"item":"A","incidenciaPct":100}]',
                          cronograma_financeiro = '[{"mes":1,"pctAcumulado":30},{"mes":2,"pctAcumulado":70}]' where id = o1;
  select pct_mes into x from public.vw_obra_cronograma_calc where obra_id = o1 and mes_idx = 2;
  if x.pct_mes <> 40 then raise exception 'FALHOU T7: formato antigo 30→70 deveria ler 40%% no mês 2 (deu %)', x.pct_mes; end if;
  relato := relato || 'T7 ok; ';

  -- T8: conversão do cronograma atual
  if public.fn_cronograma_regra('[{"mes":1,"pctAcumulado":20},{"mes":2,"pctAcumulado":20},{"mes":3,"pctAcumulado":20}]') <> 'igual_vira_mensal'
     or public.fn_cronograma_regra('[{"mes":1,"pctAcumulado":10},{"mes":2,"pctAcumulado":30},{"mes":3,"pctAcumulado":60}]') <> 'acumulado_convertido'
     or public.fn_cronograma_regra('[{"mes":1,"pctAcumulado":30},{"mes":2,"pctAcumulado":10},{"mes":3,"pctAcumulado":60}]') <> 'queda_vira_mensal'
     or public.fn_cronograma_regra('[{"mes":1,"pctMes":50},{"mes":2,"pctMes":50}]') <> 'ja_mensal'
     or public.fn_cronograma_regra('[]') <> 'vazio' then
    raise exception 'FALHOU T8: regras de conversão erradas';
  end if;
  j := public.fn_cronograma_normalizar('[{"mes":1,"pctAcumulado":10},{"mes":2,"pctAcumulado":30},{"mes":3,"pctAcumulado":60}]');
  if (j->0->>'pctMes')::numeric <> 10 or (j->1->>'pctMes')::numeric <> 20 or (j->2->>'pctMes')::numeric <> 30
     or (j->2->>'pctAcumulado')::numeric <> 60 then
    raise exception 'FALHOU T8: acumulado 10/30/60 deveria virar mensal 10/20/30 (veio %)', j;
  end if;
  j := public.fn_cronograma_normalizar('[{"mes":1,"pctAcumulado":20},{"mes":2,"pctAcumulado":20},{"mes":3,"pctAcumulado":20},{"mes":4,"pctAcumulado":20},{"mes":5,"pctAcumulado":20}]');
  if (j->4->>'pctMes')::numeric <> 20 or (j->4->>'pctAcumulado')::numeric <> 100 then
    raise exception 'FALHOU T8: 20,20,20,20,20 deveria virar mensal 20 por mês e acumular 100 (veio %)', j;
  end if;
  j := public.fn_cronograma_normalizar('[{"mes":1,"pctAcumulado":30},{"mes":2,"pctAcumulado":10},{"mes":3,"pctAcumulado":60}]');
  if (j->0->>'pctMes')::numeric <> 30 or (j->1->>'pctMes')::numeric <> 10 or (j->2->>'pctMes')::numeric <> 60 then
    raise exception 'FALHOU T8: sequência com queda deveria ser lida como mensal (veio %)', j;
  end if;
  relato := relato || 'T8 ok; ';

  -- T9: gerador Linear e Curva S (soma sempre 100, o último mês absorve a diferença)
  arr := public.fn_cronograma_gerar(3, 'linear');
  if arr <> array[33.33, 33.33, 33.34]::numeric[] then raise exception 'FALHOU T9: linear 3 meses deveria ser 33,33/33,33/33,34 (deu %)', arr; end if;
  arr := public.fn_cronograma_gerar(5, 'linear');
  if arr <> array[20, 20, 20, 20, 20]::numeric[] then raise exception 'FALHOU T9: linear 5 meses deveria ser 20 cada (deu %)', arr; end if;
  for n in 1 .. 12 loop
    if (select sum(v) from unnest(public.fn_cronograma_gerar(n, 's')) v) <> 100
       or (select sum(v) from unnest(public.fn_cronograma_gerar(n, 'linear')) v) <> 100 then
      raise exception 'FALHOU T9: a soma de % meses deveria ser 100', n;
    end if;
  end loop;
  arr := public.fn_cronograma_gerar(7, 's');
  if not (arr[4] > arr[1] and arr[4] > arr[7] and arr[4] >= arr[3] and arr[4] >= arr[5]) then
    raise exception 'FALHOU T9: a curva S de 7 meses deveria ser maior no meio (deu %)', arr;
  end if;
  relato := relato || 'T9 ok; ';

  -- T10: mês 1 pela entrada em Execução CONFIRMADA (sem assinatura) e sem data nenhuma
  -- (a obra criada em Execução já nasce com uma linha de histórico; o teste mexe nela)
  update public.obras set data_assinatura = null where id = o1;
  update public.obra_etapa_historico set data_confirmada = false where obra_id = o1;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o1;
  if x.ref_inicio is not null or x.origem is not null then
    raise exception 'FALHOU T10: sem assinatura e sem Execução confirmada o cronograma fica sem calendário (deu % / %)', x.ref_inicio, x.origem;
  end if;
  update public.obra_etapa_historico set data_confirmada = true, entrou_em = timestamptz '2026-07-20 12:00:00+00'
   where obra_id = o1 and etapa = 'execucao';
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o1;
  if x.ref_inicio is distinct from date '2026-07-01' or x.origem <> 'execucao' then
    raise exception 'FALHOU T10: Execução confirmada em 20/07 deveria dar mês 1 = jul/26 (deu % / %)', x.ref_inicio, x.origem;
  end if;
  update public.obras set data_assinatura = '2026-08-31' where id = o1;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o1;
  if x.ref_inicio is distinct from date '2026-09-01' or x.origem <> 'assinatura' then
    raise exception 'FALHOU T10: a assinatura tem prioridade (31/08 → mês 1 = set/26; deu % / %)', x.ref_inicio, x.origem;
  end if;
  relato := relato || 'T10 ok; ';

  -- T11: sem lucro previsto avisa (e usa 0); sem composição a saída fica em branco
  update public.obras set lucro_previsto_pct = null, composicao_custos = '[]' where id = o1;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o1;
  if x.lucro_vazio is not true or x.custo_maximo <> 162000 or x.composicao_vazia is not true
     or x.custo_orcado is not null or x.capital_giro is not null then
    raise exception 'FALHOU T11: sem lucro avisa (custo máximo = venda) e sem composição não inventa saída (deu lucro_vazio %, custo orçado %, giro %)',
      x.lucro_vazio, x.custo_orcado, x.capital_giro;
  end if;
  if exists (select 1 from public.vw_obra_cronograma_calc where obra_id = o1 and saida_prevista is not null) then
    raise exception 'FALHOU T11: sem composição a saída prevista deveria ficar em branco';
  end if;
  relato := relato || 'T11 ok; ';

  raise exception 'TESTES M06a OK (nada foi gravado): %', relato;
end;
$$;
