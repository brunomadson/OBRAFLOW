-- Testes da M06b (migration 074): plano de recebimento dos recursos próprios, alocação dos adiantamentos,
-- lote da Concretize e cronograma pela entrada da Caixa.
-- Rodar no SQL Editor DEPOIS de aplicar a 074.
--
-- NÃO GRAVA NADA: tudo roda dentro de um bloco que termina num erro de
-- propósito ("TESTES M06b OK ..."), o que desfaz tudo. Se algum teste falhar, o
-- erro começa com "FALHOU". O resultado aparece como mensagem de erro.
-- Só usa obras "TESTE NÃO USAR" criadas aqui dentro; nenhuma obra real é tocada.
-- Pressupõe % do terreno financiado = 80 em Configurações (padrão) e a categoria "Adiantamento cliente".
-- (Num RAISE sem argumentos o % literal precisa ser escrito %%.)

do $$
declare
  v_ws    uuid;
  v_user  uuid;
  o1 uuid;  o2 uuid;  o3 uuid;  o4 uuid;  o5 uuid;
  r1 uuid;  r2 uuid;  r3 uuid;
  pa bigint; pb bigint; pc bigint; pd bigint;
  x       record;
  n       int;
  q0      int;
  v0      numeric;
  relato  text := '';
begin
  select w.id, w.owner_id into v_ws, v_user from public.workspaces w order by w.created_at limit 1;
  if v_user is null then
    raise exception 'FALHOU: o workspace não tem owner_id; informe um usuário no teste.';
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_user::text, true);

  -- Baseline do total de parcelas atrasadas no Financeiro (antes de criar qualquer parcela de teste)
  select coalesce(max(parcelas_atrasadas_qtd), 0), coalesce(max(parcelas_atrasadas_valor), 0) into q0, v0
    from public.vw_financeiro_pendencias where workspace_id = v_ws;

  -- T1: o formatador de dinheiro e o gerador de parcelas (entrada 50% + 4 parcelas; última absorve a diferença)
  if public.fn_fmt_brl(2200) <> 'R$ 2.200,00' or public.fn_fmt_brl(1234567.8) <> 'R$ 1.234.567,80' or public.fn_fmt_brl(0) <> 'R$ 0,00' then
    raise exception 'FALHOU T1: formatação de dinheiro (deu % / %)', public.fn_fmt_brl(2200), public.fn_fmt_brl(1234567.8);
  end if;
  insert into public.obras (workspace_id, cliente, etapa, recursos_proprios)
  values (v_ws, 'TESTE NÃO USAR M06b gerador', 'execucao', 10000) returning id into o3;
  n := public.fn_gerar_parcelas_recursos_proprios(o3, 50, null, date '2026-06-15', 4, date '2026-07-10');
  if n <> 5 then raise exception 'FALHOU T1: deveria gerar 5 linhas (deu %)', n; end if;
  select * into x from public.vw_obra_parcelas_resumo where obra_id = o3;
  if x.qtd_parcelas <> 5 or x.soma_parcelas <> 10000 or x.diferenca_plano <> 0 then
    raise exception 'FALHOU T1: a soma do plano deveria fechar 10.000 (deu % / dif %)', x.soma_parcelas, x.diferenca_plano;
  end if;
  if (select valor from public.vw_obra_parcelas where obra_id = o3 and numero = 1) <> 5000
     or (select tipo from public.vw_obra_parcelas where obra_id = o3 and numero = 1) <> 'entrada'
     or (select vencimento from public.vw_obra_parcelas where obra_id = o3 and numero = 2) <> date '2026-07-10'
     or (select vencimento from public.vw_obra_parcelas where obra_id = o3 and numero = 5) <> date '2026-10-10'
     or (select count(*) from public.vw_obra_parcelas where obra_id = o3 and valor = 1250) <> 4 then
    raise exception 'FALHOU T1: entrada 5.000 em 15/06 e 4 parcelas de 1.250 de 10/07 a 10/10';
  end if;
  -- restante dividido em 3 sem entrada: 3.333,33 / 3.333,33 / 3.333,34, dia 31 respeitando o fim do mês
  n := public.fn_gerar_parcelas_recursos_proprios(o3, null, 0, null, 3, date '2027-01-31');
  if n <> 3 or (select string_agg(valor::text, '/' order by numero) from public.vw_obra_parcelas where obra_id = o3) <> '3333.33/3333.33/3333.34'
     or (select string_agg(vencimento::text, '/' order by numero) from public.vw_obra_parcelas where obra_id = o3) <> '2027-01-31/2027-02-28/2027-03-31' then
    raise exception 'FALHOU T1: 3 parcelas deveriam ser 3.333,33 / 3.333,33 / 3.333,34 em 31/01, 28/02 e 31/03';
  end if;
  begin
    perform public.fn_gerar_parcelas_recursos_proprios(o3, 50, 100, date '2026-06-15', 2, date '2026-07-10');
    raise exception 'FALHOU T1: % e valor juntos deveriam ser recusados', '%';
  exception when others then
    if sqlerrm not like 'Informe a entrada em %' then raise; end if;
  end;
  relato := relato || 'T1 ok; ';

  -- T2: obra com 3 parcelas (A vencida, B daqui a 10 dias, C daqui a 40) e status
  insert into public.obras (workspace_id, cliente, etapa, recursos_proprios)
  values (v_ws, 'TESTE NÃO USAR M06b parcelas', 'execucao', 3000) returning id into o1;
  insert into public.obra_recebimento_parcelas (obra_id, tipo, vencimento, valor) values (o1, 'parcela', public.hoje_br() - 10, 1000) returning id into pa;
  insert into public.obra_recebimento_parcelas (obra_id, tipo, vencimento, valor) values (o1, 'parcela', public.hoje_br() + 10, 1000) returning id into pb;
  insert into public.obra_recebimento_parcelas (obra_id, tipo, vencimento, valor) values (o1, 'parcela', public.hoje_br() + 40, 1000) returning id into pc;
  if (select status from public.vw_obra_parcelas where parcela_id = pa) <> 'atrasada'
     or (select dias_atraso from public.vw_obra_parcelas where parcela_id = pa) <> 10
     or (select status from public.vw_obra_parcelas where parcela_id = pb) <> 'a_vencer'
     or (select status from public.vw_obra_parcelas where parcela_id = pc) <> 'a_vencer' then
    raise exception 'FALHOU T2: A deveria estar atrasada (10 dias) e B e C a vencer';
  end if;
  if public.fn_parcela_aberta_mais_antiga(o1) <> pa then
    raise exception 'FALHOU T2: a parcela em aberto mais antiga deveria ser a A';
  end if;
  select * into x from public.vw_obra_parcelas_resumo where obra_id = o1;
  if x.qtd_atrasadas <> 1 or x.valor_atrasado <> 1000 or x.a_receber_cliente <> 3000 or x.diferenca_plano <> 0 then
    raise exception 'FALHOU T2: resumo (atrasadas %, valor %, a receber %)', x.qtd_atrasadas, x.valor_atrasado, x.a_receber_cliente;
  end if;
  if (select parcelas_atrasadas_qtd from public.vw_financeiro_pendencias where workspace_id = v_ws) <> q0 + 1
     or (select parcelas_atrasadas_valor from public.vw_financeiro_pendencias where workspace_id = v_ws) <> v0 + 1000 then
    raise exception 'FALHOU T2: o Financeiro deveria somar 1 parcela atrasada de R$ 1.000';
  end if;
  relato := relato || 'T2 ok; ';

  -- T3: um pagamento de 1.500 quita A e abate 500 de B; outro de 800 escolhe a C
  insert into public.recebimentos (obra_id, origem_tipo, valor, data) values (o1, 'recursos_proprios', 1500, public.hoje_br()) returning id into r1;
  if (select count(*) from public.recebimento_parcela_alocacoes where recebimento_id = r1) <> 2
     or (select status from public.vw_obra_parcelas where parcela_id = pa) <> 'paga'
     or (select status from public.vw_obra_parcelas where parcela_id = pb) <> 'parcial'
     or (select pago from public.vw_obra_parcelas where parcela_id = pb) <> 500 then
    raise exception 'FALHOU T3: 1.500 deveria quitar A (1.000) e abater 500 de B (parcial)';
  end if;
  insert into public.recebimentos (obra_id, origem_tipo, valor, data, parcela_id) values (o1, 'recursos_proprios', 800, public.hoje_br(), pc) returning id into r2;
  if (select count(*) from public.recebimento_parcela_alocacoes where recebimento_id = r2) <> 1
     or (select pago from public.vw_obra_parcelas where parcela_id = pc) <> 800
     or (select status from public.vw_obra_parcelas where parcela_id = pc) <> 'parcial' then
    raise exception 'FALHOU T3: 800 escolhendo a C deveria ficar só na C (parcial)';
  end if;
  select * into x from public.vw_obra_parcelas_resumo where obra_id = o1;
  if x.recebido_cliente <> 2300 or x.a_receber_cliente <> 700 or x.qtd_atrasadas <> 0 then
    raise exception 'FALHOU T3: recebido 2.300 / a receber 700 / sem atrasadas (deu % / % / %)', x.recebido_cliente, x.a_receber_cliente, x.qtd_atrasadas;
  end if;
  relato := relato || 'T3 ok; ';

  -- T4: excluir o pagamento de 1.500 reabre as DUAS parcelas que ele abateu
  delete from public.recebimentos where id = r1;
  if (select status from public.vw_obra_parcelas where parcela_id = pa) <> 'atrasada'
     or (select saldo from public.vw_obra_parcelas where parcela_id = pa) <> 1000
     or (select status from public.vw_obra_parcelas where parcela_id = pb) <> 'a_vencer'
     or (select saldo from public.vw_obra_parcelas where parcela_id = pb) <> 1000
     or (select pago from public.vw_obra_parcelas where parcela_id = pc) <> 800 then
    raise exception 'FALHOU T4: excluir o pagamento deveria reabrir A (atrasada) e B (a vencer) e manter os 800 da C';
  end if;
  if (select count(*) from public.recebimento_parcela_alocacoes where recebimento_id = r1) <> 0 then
    raise exception 'FALHOU T4: as alocações do pagamento excluído deveriam sumir';
  end if;
  relato := relato || 'T4 ok; ';

  -- T5: pagamento acima do saldo total em aberto (A 1.000 + B 1.000 + C 200 = 2.200) é recusado; o exato quita tudo
  begin
    insert into public.recebimentos (obra_id, origem_tipo, valor, data) values (o1, 'recursos_proprios', 2300, public.hoje_br());
    raise exception 'FALHOU T5: 2.300 acima do saldo total deveria ser recusado';
  exception when others then
    if sqlerrm <> 'O saldo total a receber do cliente é R$ 2.200,00.' then raise; end if;
  end;
  if (select count(*) from public.recebimentos where obra_id = o1) <> 1 then
    raise exception 'FALHOU T5: o pagamento recusado não pode ficar gravado (nem o lançamento)';
  end if;
  insert into public.recebimentos (obra_id, origem_tipo, valor, data) values (o1, 'recursos_proprios', 2200, public.hoje_br()) returning id into r3;
  if exists (select 1 from public.vw_obra_parcelas where obra_id = o1 and status <> 'paga') then
    raise exception 'FALHOU T5: 2.200 deveria quitar todas as parcelas';
  end if;
  if (select a_receber_cliente from public.vw_obra_parcelas_resumo where obra_id = o1) <> 0 then
    raise exception 'FALHOU T5: nada a receber depois de quitar tudo';
  end if;
  relato := relato || 'T5 ok; ';

  -- T6: proteções das parcelas e do adiantamento
  begin
    update public.obra_recebimento_parcelas set valor = 500 where id = pa;
    raise exception 'FALHOU T6: baixar o valor abaixo do já recebido deveria ser recusado';
  exception when others then
    if sqlerrm <> 'A parcela já recebeu R$ 1.000,00; o valor não pode ser menor que isso.' then raise; end if;
  end;
  begin
    delete from public.obra_recebimento_parcelas where id = pa;
    raise exception 'FALHOU T6: excluir parcela com pagamento deveria ser recusado';
  exception when others then
    if sqlerrm <> 'Esta parcela tem pagamento vinculado; exclua o adiantamento antes.' then raise; end if;
  end;
  begin
    update public.recebimentos set parcela_id = pa where id = r2;
    raise exception 'FALHOU T6: trocar a parcela de um adiantamento deveria ser recusado';
  exception when others then
    if sqlerrm <> 'Para mudar a parcela, exclua o adiantamento e registre de novo.' then raise; end if;
  end;
  update public.obra_recebimento_parcelas set vencimento = public.hoje_br() + 5 where id = pa;        -- data pode mudar
  insert into public.obra_recebimento_parcelas (obra_id, tipo, vencimento, valor) values (o1, 'parcela', public.hoje_br() + 90, 100) returning id into pd;
  delete from public.obra_recebimento_parcelas where id = pd;                                          -- sem pagamento: exclui
  -- soma do plano diferente dos recursos próprios: só aviso
  insert into public.obra_recebimento_parcelas (obra_id, tipo, vencimento, valor) values (o1, 'parcela', public.hoje_br() + 60, 250);
  if (select diferenca_plano from public.vw_obra_parcelas_resumo where obra_id = o1) <> 250 then
    raise exception 'FALHOU T6: o plano com 3.250 para 3.000 de recursos próprios deveria dar diferença de 250';
  end if;
  relato := relato || 'T6 ok; ';

  -- T7: sem plano o adiantamento fica solto; criar o plano depois quita com o que já foi recebido
  insert into public.obras (workspace_id, cliente, etapa, recursos_proprios)
  values (v_ws, 'TESTE NÃO USAR M06b sem plano', 'execucao', 1000) returning id into o2;
  insert into public.recebimentos (obra_id, origem_tipo, valor, data) values (o2, 'recursos_proprios', 400, public.hoje_br());
  select * into x from public.vw_obra_parcelas_resumo where obra_id = o2;
  if x.qtd_parcelas <> 0 or x.a_receber_cliente <> 600 or x.recebido_cliente <> 400 then
    raise exception 'FALHOU T7: sem plano deveria mostrar só "a receber 600" (deu % / %)', x.qtd_parcelas, x.a_receber_cliente;
  end if;
  if (select count(*) from public.recebimento_parcela_alocacoes a join public.recebimentos r on r.id = a.recebimento_id where r.obra_id = o2) <> 0 then
    raise exception 'FALHOU T7: sem plano não há alocação';
  end if;
  perform public.fn_gerar_parcelas_recursos_proprios(o2, 0, null, null, 2, public.hoje_br() + 30);
  if (select pago from public.vw_obra_parcelas where obra_id = o2 and numero = 1) <> 400 then
    raise exception 'FALHOU T7: depois de gerar o plano, os 400 já recebidos deveriam abater a 1ª parcela';
  end if;
  relato := relato || 'T7 ok; ';

  -- T8: cronograma pela execução. Lote de terceiros (NÃO): base = venda − terreno
  insert into public.obras (workspace_id, cliente, etapa, modalidade, valor_venda, valor_lote, valor_financiamento, valor_subsidio,
                            lucro_previsto_pct, data_assinatura, recursos_proprios, composicao_custos, cronograma_financeiro)
  values (v_ws, 'TESTE NÃO USAR M06b cronograma', 'execucao', 'Aquisição de terreno e Construção', 162000, 40000, 160000, 2000,
          20, '2026-05-15', 10000,
          '[{"item":"A","incidenciaPct":50},{"item":"B","incidenciaPct":30},{"item":"C","incidenciaPct":20.02}]',
          '[{"mes":1,"pctMes":20},{"mes":2,"pctMes":20},{"mes":3,"pctMes":20},{"mes":4,"pctMes":20},{"mes":5,"pctMes":20}]')
  returning id into o4;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o4;
  if x.lote_da_concretize is not false or x.base_lucro <> 122000 or x.lucro_previsto <> 24400 or x.custo_maximo <> 97600 then
    raise exception 'FALHOU T8: lote NÃO: base 122.000, lucro 24.400, custo máximo 97.600 (deu % / % / %)', x.base_lucro, x.lucro_previsto, x.custo_maximo;
  end if;
  if abs(x.custo_orcado - 97619.52) > 0.05 or x.valor_execucao <> 130000 or x.entrada_terreno is not null then
    raise exception 'FALHOU T8: custo orçado ~97.619,52, execução 130.000 e sem entrada de terreno (deu % / % / %)', x.custo_orcado, x.valor_execucao, x.entrada_terreno;
  end if;
  if abs(x.capital_giro - 19524) > 1 or x.mes_apertado_idx <> 1 or x.mes_apertado_ref is distinct from date '2026-06-01' then
    raise exception 'FALHOU T8: capital de giro ~19.524 em jun/26 (deu % em mês % / %)', x.capital_giro, x.mes_apertado_idx, x.mes_apertado_ref;
  end if;
  if abs(x.lucro_fim - 32380.5) > 1 then
    raise exception 'FALHOU T8: lucro no fim ~32.380,50 (deu %)', x.lucro_fim;
  end if;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o4;
  if x.lote_pago_nao_informado is not true or x.lote_efetivo <> 40000 or x.repasse_dono_lote <> 8000
     or x.repasse_sem_mes is not true or x.diferenca_venda <> -10000 then
    raise exception 'FALHOU T8: sem valor pago ao dono usa a PCI (40.000) e avisa; repasse 8.000 sem mês; venda 162.000 contra fontes 172.000 = -10.000 (deu % / % / % / %)',
      x.lote_pago_nao_informado, x.lote_efetivo, x.repasse_dono_lote, x.diferenca_venda;
  end if;
  select * into x from public.vw_obra_cronograma_calc where obra_id = o4 and mes_idx = 2;
  if x.entrada_caixa_prevista <> 26000 or x.entrada_prevista <> 26000 then
    raise exception 'FALHOU T8: a entrada da Caixa do mês 2 deveria ser 20%% de 130.000 = 26.000 (deu %)', x.entrada_caixa_prevista;
  end if;
  select count(*) into n from public.vw_obra_cronograma_calc where obra_id = o4;
  if n <> 6 then raise exception 'FALHOU T8: 5 meses + 1 de atraso = 6 linhas (deu %)', n; end if;
  relato := relato || 'T8 ok; ';

  -- T9: lote da Concretize (SIM): o lucro continua sendo só da construção (venda − lote), mas o terreno entra no caixa
  update public.obras set lote_da_concretize = true where id = o4;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o4;
  if x.base_lucro <> 122000 or x.lucro_previsto <> 24400 or x.custo_maximo <> 97600 or x.entrada_terreno <> 32000 then
    raise exception 'FALHOU T9: lote SIM: base 122.000 (venda − lote), lucro 24.400, custo máximo 97.600, entrada do terreno 32.000 (deu % / % / % / %)',
      x.base_lucro, x.lucro_previsto, x.custo_maximo, x.entrada_terreno;
  end if;
  select * into x from public.vw_obra_cronograma_calc where obra_id = o4 and mes_idx = 0;
  if not found or x.mes_ref is distinct from date '2026-05-01' or x.entrada_terreno_prevista <> 32000 or x.entrada_prevista <> 32000 or x.so_recebe is not true then
    raise exception 'FALHOU T9: a entrada do terreno (32.000) deveria cair no mês 0 = mai/26 (mês da assinatura)';
  end if;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o4;
  -- saldo final de caixa (com o terreno) e lucro da obra (sem o terreno) são números diferentes
  if x.capital_giro <> 0 or x.mes_apertado_idx <> 1 or abs(x.saldo_final_caixa - 64380.5) > 1
     or abs(x.lucro_fim - 32380.5) > 1 or x.lote_recuperado_na_grade <> 32000 then
    raise exception 'FALHOU T9: capital de giro 0, mês mais apertado 1, saldo final de caixa ~64.380 e lucro da obra ~32.380 (sem o terreno de 32.000) (deu % / % / % / % / %)',
      x.capital_giro, x.mes_apertado_idx, x.saldo_final_caixa, x.lucro_fim, x.lote_recuperado_na_grade;
  end if;
  select * into x from public.vw_obra_cronograma_calc where obra_id = o4 and mes_idx = 2;
  if abs(x.saida_obra_prevista - 19523.9) > 0.05 or x.saldo_mes <= 0 then
    raise exception 'FALHOU T9: com a base correta a saída da obra é ~19.524/mês e o saldo do mês 2 fica positivo (deu saída % / saldo %)', x.saida_obra_prevista, x.saldo_mes;
  end if;
  update public.obras set lote_da_concretize = false where id = o4;
  relato := relato || 'T9 ok; ';

  -- T10: valor de execução em branco desliga a entrada da Caixa e avisa o que falta
  update public.obras set valor_financiamento = null where id = o4;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o4;
  if x.valor_execucao is not null or not ('valor financiado' = any (x.execucao_faltando)) or x.capital_giro is not null or x.lucro_fim is not null then
    raise exception 'FALHOU T10: sem valor financiado a execução, o capital de giro e o lucro no fim ficam em branco e a view diz o que falta';
  end if;
  if exists (select 1 from public.vw_obra_cronograma_calc where obra_id = o4 and (entrada_caixa_prevista is not null or entrada_prevista is not null)) then
    raise exception 'FALHOU T10: a entrada da Caixa deveria ficar em branco';
  end if;
  update public.obras set valor_financiamento = 160000 where id = o4;
  relato := relato || 'T10 ok; ';

  -- T11: as parcelas entram no cronograma no mês do vencimento e a grade se estende
  perform public.fn_gerar_parcelas_recursos_proprios(o4, 50, null, date '2026-05-20', 4, date '2026-07-10');
  select * into x from public.vw_obra_cronograma_calc where obra_id = o4 and mes_idx = 0;
  if not found or x.entrada_cliente_prevista <> 5000 or x.entrada_prevista <> 5000 or x.mes_ref is distinct from date '2026-05-01' then
    raise exception 'FALHOU T11: a entrada de 5.000 (20/05) deveria cair no mês 0 = mai/26';
  end if;
  select * into x from public.vw_obra_cronograma_calc where obra_id = o4 and mes_idx = 2;
  if x.entrada_cliente_prevista <> 1250 or x.entrada_caixa_prevista <> 26000 or x.entrada_prevista <> 27250 then
    raise exception 'FALHOU T11: jul/26 deveria somar 26.000 da Caixa + 1.250 do cliente (deu % + %)', x.entrada_caixa_prevista, x.entrada_cliente_prevista;
  end if;
  insert into public.obra_recebimento_parcelas (obra_id, tipo, vencimento, valor) values (o4, 'parcela', date '2027-01-10', 100);
  select max(mes_idx) into n from public.vw_obra_cronograma_calc where obra_id = o4;
  if n <> 8 then raise exception 'FALHOU T11: uma parcela em jan/27 deveria estender a grade até o mês 8 (deu %)', n; end if;
  -- sem calendário: as parcelas não têm onde cair; a view avisa e a grade volta ao normal
  update public.obras set data_assinatura = null where id = o4;
  update public.obra_etapa_historico set data_confirmada = false where obra_id = o4;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o4;
  if x.parcelas_sem_calendario is not true then
    raise exception 'FALHOU T11: sem calendário deveria avisar parcelas_sem_calendario';
  end if;
  select count(*) into n from public.vw_obra_cronograma_calc where obra_id = o4;
  if n <> 6 or exists (select 1 from public.vw_obra_cronograma_calc where obra_id = o4 and entrada_cliente_prevista <> 0) then
    raise exception 'FALHOU T11: sem calendário a grade fica 1..6 e sem entrada do cliente (deu % linhas)', n;
  end if;
  relato := relato || 'T11 ok; ';

  -- T12: o salvar da aba Editar não é afetado: o campo novo é editável e a obra inteira pode ser regravada
  update public.obras o set cidade = 'CIDADE TESTE', lote_da_concretize = true,
                            composicao_custos = o.composicao_custos, cronograma_financeiro = o.cronograma_financeiro
   where o.id = o4;
  if (select lote_da_concretize from public.obras where id = o4) is not true then
    raise exception 'FALHOU T12: o campo "Lote é da Concretize?" deveria ser editável';
  end if;
  if (select lote_da_concretize from public.obras where id = o3) is not false then
    raise exception 'FALHOU T12: o padrão do campo deveria ser NÃO';
  end if;
  relato := relato || 'T12 ok; ';

  -- T13..T15: o exemplo do Bruno. Venda 170.000 = financiado 160.000 + entrada do cliente 8.000 + subsídio 2.000;
  -- terreno PCI 40.000 (Caixa paga 80% = 32.000); execução 130.000; assinatura 15/05/26;
  -- entrada do cliente de 8.000 e repasse ao dono em 20/05/26 (mês 0).
  if not exists (select 1 from public.categorias c
                  where c.workspace_id = v_ws and c.nome = 'Repasse terreno ao proprietário' and c.tipo = 'saida'
                    and c.grupo_dre = 'movimentacao_financeira') then
    raise exception 'FALHOU T13: a categoria "Repasse terreno ao proprietário" (fora da DRE) deveria existir';
  end if;
  insert into public.obras (workspace_id, cliente, etapa, modalidade, valor_venda, valor_lote, valor_financiamento, valor_subsidio,
                            recursos_proprios, lucro_previsto_pct, data_assinatura, data_repasse_dono_lote, valor_pago_dono_lote,
                            composicao_custos, cronograma_financeiro)
  values (v_ws, 'TESTE NÃO USAR M06b lote', 'execucao', 'Aquisição de terreno e Construção', 170000, 40000, 160000, 2000,
          8000, 20, '2026-05-15', '2026-05-20', 40000,
          '[{"item":"A","incidenciaPct":50},{"item":"B","incidenciaPct":30},{"item":"C","incidenciaPct":20.02}]',
          '[{"mes":1,"pctMes":20},{"mes":2,"pctMes":20},{"mes":3,"pctMes":20},{"mes":4,"pctMes":20},{"mes":5,"pctMes":20}]')
  returning id into o5;
  perform public.fn_gerar_parcelas_recursos_proprios(o5, 100, null, date '2026-05-20', 0, null);   -- entrada de 8.000

  -- T13: lote de terceiro, valor pago ao dono = 40.000 (= PCI): repasse de 8.000
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o5;
  if x.diferenca_venda <> 0 or x.lote_pago_nao_informado is not false or x.base_lucro <> 130000
     or x.lucro_previsto <> 26000 or x.custo_maximo <> 104000 or abs(x.custo_orcado - 104020.8) > 0.05
     or x.repasse_dono_lote <> 8000 or x.a_pagar_dono_lote <> 8000 or x.repasse_sem_mes is not false then
    raise exception 'FALHOU T13: base 130.000, lucro 26.000, custo máximo 104.000, repasse 8.000 e venda fechando (deu base % / repasse % / dif venda %)',
      x.base_lucro, x.repasse_dono_lote, x.diferenca_venda;
  end if;
  if abs(x.capital_giro - 20804.16) > 1 or x.mes_apertado_idx <> 1 or x.mes_apertado_ref is distinct from date '2026-06-01'
     or abs(x.lucro_fim - 25979.2) > 1 or abs(x.saldo_final_caixa - x.lucro_fim) > 0.005 or x.lote_recuperado_na_grade <> 0 then
    raise exception 'FALHOU T13: capital de giro ~20.804 em jun/26 e lucro no fim ~25.979 (deu % / mês % / %)', x.capital_giro, x.mes_apertado_idx, x.lucro_fim;
  end if;
  select * into x from public.vw_obra_cronograma_calc where obra_id = o5 and mes_idx = 0;
  if not found or x.entrada_cliente_prevista <> 8000 or x.saida_repasse_lote_prevista <> 8000 or x.saida_prevista <> 8000
     or x.saldo_mes <> 0 or x.mes_ref is distinct from date '2026-05-01' then
    raise exception 'FALHOU T13: em mai/26 entram 8.000 do cliente e saem 8.000 para o dono do lote (saldo 0)';
  end if;
  -- repasse ao dono pago no Financeiro: abate o "a pagar" (e a categoria é a própria)
  insert into public.lancamentos (workspace_id, tipo, categoria, grupo, descricao, valor, data, data_confirmacao, status_pagamento, obra_id)
  values (v_ws, 'saida', 'Repasse terreno ao proprietário', 'Capital', 'Repasse ao dono do lote', 3000, public.hoje_br(), now(), 'pago', o5);
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o5;
  if x.repasse_dono_lote_pago <> 3000 or x.a_pagar_dono_lote <> 5000 then
    raise exception 'FALHOU T13: depois de pagar 3.000 ao dono, "a pagar" deveria ser 5.000 (pago %, a pagar %)', x.repasse_dono_lote_pago, x.a_pagar_dono_lote;
  end if;
  -- sem data do repasse: sai da grade e aparece à parte
  update public.obras set data_repasse_dono_lote = null where id = o5;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o5;
  if x.repasse_sem_mes is not true or x.a_pagar_dono_lote <> 5000 then
    raise exception 'FALHOU T13: sem data o repasse aparece à parte (repasse_sem_mes) e continua "a pagar"';
  end if;
  if exists (select 1 from public.vw_obra_cronograma_calc where obra_id = o5 and saida_repasse_lote_prevista <> 0) then
    raise exception 'FALHOU T13: sem data o repasse não entra em nenhum mês da grade';
  end if;
  update public.obras set data_repasse_dono_lote = date '2026-05-20' where id = o5;
  -- valor pago ao dono em branco: usa a PCI e avisa (mesmos números do caso acima)
  update public.obras set valor_pago_dono_lote = null where id = o5;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o5;
  if x.lote_pago_nao_informado is not true or x.base_lucro <> 130000 or x.repasse_dono_lote <> 8000 then
    raise exception 'FALHOU T13: valor pago em branco deveria usar a PCI e avisar';
  end if;
  relato := relato || 'T13 ok; ';

  -- T14: lote de terceiro, valor pago ao dono = 32.000 (todo o valor que a Caixa paga): sem repasse nosso
  update public.obras set valor_pago_dono_lote = 32000 where id = o5;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o5;
  if x.base_lucro <> 138000 or x.lucro_previsto <> 27600 or x.custo_maximo <> 110400 or x.repasse_dono_lote <> 0
     or x.a_pagar_dono_lote <> 0 or x.repasse_sem_mes is not false then
    raise exception 'FALHOU T14: base 138.000, lucro 27.600, custo máximo 110.400 e sem repasse (deu base % / repasse %)', x.base_lucro, x.repasse_dono_lote;
  end if;
  if abs(x.capital_giro - 14084.42) > 1 or x.mes_apertado_idx <> 1 or abs(x.lucro_fim - 27577.9) > 1 then
    raise exception 'FALHOU T14: capital de giro ~14.084 no mês 1 e lucro no fim ~27.578 (deu % / mês % / %)', x.capital_giro, x.mes_apertado_idx, x.lucro_fim;
  end if;
  relato := relato || 'T14 ok; ';

  -- T15: lote da Concretize (SIM): lucro só da construção (venda − lote = 130.000); terreno entra na assinatura; sem repasse
  update public.obras set lote_da_concretize = true where id = o5;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o5;
  if x.base_lucro <> 130000 or x.lucro_previsto <> 26000 or x.custo_maximo <> 104000 or abs(x.custo_orcado - 104020.8) > 0.05
     or x.repasse_dono_lote is not null or x.entrada_terreno <> 32000 or x.lote_pago_nao_informado is not false then
    raise exception 'FALHOU T15: lote SIM: base 130.000, lucro 26.000, custo máximo 104.000, terreno 32.000 na assinatura, sem repasse (deu base % / terreno %)', x.base_lucro, x.entrada_terreno;
  end if;
  -- o mesmo lucro do lote de terceiro (25.979); o saldo final de caixa é maior porque inclui os 40.000 do lote
  if x.capital_giro <> 0 or x.mes_apertado_idx <> 1 or abs(x.lucro_fim - 25979.2) > 1
     or abs(x.saldo_final_caixa - 65979.2) > 1 or x.lote_recuperado_na_grade <> 40000 then
    raise exception 'FALHOU T15: capital de giro 0, mês mais apertado 1, lucro da obra ~25.979 e saldo final de caixa ~65.979 (deu % / mês % / lucro % / saldo %)',
      x.capital_giro, x.mes_apertado_idx, x.lucro_fim, x.saldo_final_caixa;
  end if;
  -- a saída da obra volta a 20.804/mês (menor que a entrada da Caixa de 26.000): saldo do mês positivo do mês 2 em diante
  if exists (select 1 from public.vw_obra_cronograma_calc where obra_id = o5 and mes_idx between 2 and 5
                and (abs(saida_obra_prevista - 20804.16) > 0.05 or saldo_mes <= 0)) then
    raise exception 'FALHOU T15: de jul a out a saída da obra é 20.804/mês e o saldo do mês é positivo';
  end if;
  select * into x from public.vw_obra_cronograma_calc where obra_id = o5 and mes_idx = 0;
  if x.entrada_terreno_prevista <> 32000 or x.entrada_cliente_prevista <> 8000 or x.entrada_prevista <> 40000 then
    raise exception 'FALHOU T15: em mai/26 entram 32.000 do terreno + 8.000 do cliente = 40.000 (no caixa, fora do lucro da obra)';
  end if;
  relato := relato || 'T15 ok; ';

  raise exception 'TESTES M06b OK (nada foi gravado): %', relato;
end;
$$;
