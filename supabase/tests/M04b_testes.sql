-- Testes da M04b (migration 070): repasses, "A solicitar" calculado e início da Execução.
-- Rodar no SQL Editor DEPOIS de aplicar a 069 e a 070.
--
-- NÃO GRAVA NADA: tudo roda dentro de um bloco que termina num erro de
-- propósito ("TESTES M04b OK ..."), o que desfaz tudo. Se algum teste falhar, o
-- erro começa com "FALHOU". O resultado aparece como mensagem de erro.

do $$
declare
  v_ws    uuid;
  v_user  uuid;
  o1 uuid; o2 uuid;
  md1 uuid; md2 uuid; mdx uuid;
  r1 uuid; r2 uuid; r3 uuid; r4 uuid;
  l1 uuid; l2 uuid;
  m_voltar bigint;
  n       int;
  s       numeric;
  ok      boolean;
  x       record;
  relato  text := '';
begin
  select w.id, w.owner_id into v_ws, v_user from public.workspaces w order by w.created_at limit 1;
  if v_user is null then
    raise exception 'FALHOU: o workspace não tem owner_id; informe um usuário no teste.';
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_user::text, true);
  select id into m_voltar from public.motivos_retorno where workspace_id = v_ws and contexto = 'medicao' and nome = 'Divergência no PLS';

  -- preparação: obra com valores e uma medição de 30% liberada com R$ 39.000
  insert into public.obras (workspace_id, cliente, etapa, valor_financiamento, valor_lote, valor_subsidio)
  values (v_ws, 'OBRA TESTE M04b', 'execucao', 160000, 40000, 2000) returning id into o1;
  insert into public.medicoes (obra_id, nome, status) values (o1, 'PLS 01', 'a_solicitar') returning id into md1;
  perform public.fn_mudar_status_medicao(md1, 'solicitada', null, null, jsonb_build_object('pct_solicitada', 30));
  perform public.fn_mudar_status_medicao(md1, 'laudo_emitido');
  perform public.fn_mudar_status_medicao(md1, 'liberada', null, null,
    jsonb_build_object('pct_liberada', 30, 'valor_liberado', 39000, 'data_liberacao', public.hoje_br() - 2));

  -- T1: repasse parcial: o banco cria o lançamento de entrada (pago, data do repasse, 100% na obra)
  insert into public.recebimentos (obra_id, origem_tipo, medicao_id, valor, data, forma_pagamento)
  values (o1, 'medicao', md1, 20000, public.hoje_br() - 1, 'pix') returning id into r1;
  select lancamento_id into l1 from public.recebimentos where id = r1;
  select * into x from public.lancamentos where id = l1;
  if x.tipo <> 'entrada' or x.valor <> 20000 or x.status_pagamento <> 'pago' or x.categoria <> 'Medição Caixa'
     or x.origem <> 'repasse' or x.origem_id is distinct from r1 or x.data_pagamento is distinct from public.hoje_br() - 1 then
    raise exception 'FALHOU T1: lançamento do repasse errado (tipo %, valor %, status %, categoria %, origem %)', x.tipo, x.valor, x.status_pagamento, x.categoria, x.origem;
  end if;
  select coalesce(sum(valor), 0) into s from public.lancamento_obras where lancamento_id = l1 and obra_id = o1;
  select count(*) into n from public.lancamento_obras where lancamento_id = l1;
  if s <> 20000 or n <> 1 then raise exception 'FALHOU T1: o rateio deveria ser 100%% na obra (soma %, linhas %)', s, n; end if;
  if (select status from public.medicoes where id = md1) <> 'liberada' then
    raise exception 'FALHOU T1: repasse parcial deveria manter a medição "liberada"';
  end if;
  relato := relato || 'T1 ok; ';

  -- T2: saldo, previsão, liberadas sem repasse e pendências do financeiro
  select * into x from public.vw_medicao_saldo where medicao_id = md1;
  if x.repassado <> 20000 or x.a_receber <> 19000 or x.valor_esperado is distinct from 39000 or x.valor_execucao is distinct from 130000 then
    raise exception 'FALHOU T2: saldo errado (repassado %, a receber %, esperado %)', x.repassado, x.a_receber, x.valor_esperado;
  end if;
  if not exists (select 1 from public.vw_medicoes_liberadas_sem_repasse where medicao_id = md1 and a_receber = 19000) then
    raise exception 'FALHOU T2: a medição deveria estar em "liberadas sem repasse"';
  end if;
  if exists (select 1 from public.vw_financeiro_pendencias where workspace_id = v_ws and liberadas_sem_repasse_valor < 19000) then
    raise exception 'FALHOU T2: o financeiro deveria somar os R$ 19.000 liberados sem repasse';
  end if;
  select * into x from public.vw_obra_medicao_resumo where obra_id = o1;
  if x.pct_liberado_acum <> 30 or x.saldo_a_medir <> 70 or x.valor_liberado_total <> 39000 or x.repassado_total <> 20000 or x.a_receber_total <> 19000 then
    raise exception 'FALHOU T2: resumo da obra errado (%, %, %)', x.pct_liberado_acum, x.saldo_a_medir, x.a_receber_total;
  end if;
  relato := relato || 'T2 ok; ';

  -- T3: repasse maior que o liberado e repasse de medição que não está liberada são recusados
  ok := false;
  begin
    insert into public.recebimentos (obra_id, origem_tipo, medicao_id, valor, data) values (o1, 'medicao', md1, 20000, public.hoje_br());
  exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T3: aceitou repasse maior que o liberado'; end if;
  insert into public.medicoes (obra_id, nome, status) values (o1, 'PLS 02', 'a_solicitar') returning id into md2;
  ok := false;
  begin
    insert into public.recebimentos (obra_id, origem_tipo, medicao_id, valor, data) values (o1, 'medicao', md2, 100, public.hoje_br());
  exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T3: aceitou repasse de medição que não está liberada'; end if;
  relato := relato || 'T3 ok; ';

  -- T4: repasse completo leva a medição a "repassada" (automático, com histórico)
  insert into public.recebimentos (obra_id, origem_tipo, medicao_id, valor, data, forma_pagamento)
  values (o1, 'medicao', md1, 19000, public.hoje_br(), 'pix') returning id into r2;
  select lancamento_id into l2 from public.recebimentos where id = r2;
  if (select status from public.medicoes where id = md1) <> 'repassada' then
    raise exception 'FALHOU T4: com os R$ 39.000 repassados a medição deveria estar "repassada"';
  end if;
  if not exists (select 1 from public.medicao_status_historico where medicao_id = md1 and de = 'liberada' and para = 'repassada') then
    raise exception 'FALHOU T4: o histórico deveria registrar liberada -> repassada';
  end if;
  if exists (select 1 from public.vw_medicoes_liberadas_sem_repasse where medicao_id = md1) then
    raise exception 'FALHOU T4: medição repassada não deveria estar em "liberadas sem repasse"';
  end if;
  relato := relato || 'T4 ok; ';

  -- T5: voltar uma medição com repasse é recusado; excluir o repasse devolve o status e apaga o lançamento
  ok := false;
  begin perform public.fn_mudar_status_medicao(md1, 'laudo_emitido', m_voltar); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T5: voltou o status de uma medição que já tem repasse'; end if;
  delete from public.recebimentos where id = r2;
  if (select status from public.medicoes where id = md1) <> 'liberada' then
    raise exception 'FALHOU T5: excluir o repasse deveria devolver a medição para "liberada"';
  end if;
  if exists (select 1 from public.lancamentos where id = l2) then
    raise exception 'FALHOU T5: o lançamento do repasse excluído deveria ter sido apagado';
  end if;
  relato := relato || 'T5 ok; ';

  -- T6: repasse não se edita; compatibilidade com a tela antiga (já manda o lançamento: não duplica)
  ok := false;
  begin update public.recebimentos set valor = 1 where id = r1; exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T6: aceitou editar o valor de um repasse'; end if;
  select count(*) into n from public.lancamentos where obra_id = o1;
  insert into public.lancamentos (workspace_id, tipo, categoria, grupo, descricao, valor, data, status_pagamento, obra_id)
  values (v_ws, 'entrada', 'Medição Caixa', 'Receita Obras', 'repasse pela tela antiga', 1000, public.hoje_br(), 'pago', o1)
  returning id into l2;
  insert into public.recebimentos (obra_id, origem_tipo, medicao_id, lancamento_id, valor, data)
  values (o1, 'medicao', md1, l2, 1000, public.hoje_br()) returning id into r3;
  if (select count(*) from public.lancamentos where obra_id = o1) <> n + 1 then
    raise exception 'FALHOU T6: a tela antiga já cria o lançamento; o banco não pode criar outro';
  end if;
  if (select origem from public.lancamentos where id = l2) <> 'repasse' then
    raise exception 'FALHOU T6: o lançamento da tela antiga deveria ser marcado como repasse';
  end if;
  delete from public.recebimentos where id = r3;
  relato := relato || 'T6 ok; ';

  -- T7: adiantamento do cliente (recursos próprios) gera "Adiantamento cliente" e não mexe em medição
  insert into public.recebimentos (obra_id, origem_tipo, valor, data)
  values (o1, 'recursos_proprios', 5000, public.hoje_br()) returning id into r4;
  select * into x from public.lancamentos where id = (select lancamento_id from public.recebimentos where id = r4);
  if x.categoria <> 'Adiantamento cliente' or x.valor <> 5000 or x.status_pagamento <> 'pago' then
    raise exception 'FALHOU T7: adiantamento deveria gerar lançamento "Adiantamento cliente" pago de 5.000';
  end if;
  relato := relato || 'T7 ok; ';

  -- T8: início da Execução: entrada vinda do lote importado NÃO gera alerta; vai para "confirmar"
  insert into public.obras (workspace_id, cliente) values (v_ws, 'OBRA TESTE M04b EXECUCAO') returning id into o2;
  perform public.fn_mudar_etapa_obra(o2, 'execucao');
  if exists (select 1 from public.vw_medicoes_a_solicitar where obra_id = o2) then
    raise exception 'FALHOU T8: obra que acabou de entrar em Execução não deveria estar em "a solicitar"';
  end if;
  update public.obra_etapa_historico set entrou_em = now() - interval '40 days', data_confirmada = false
   where obra_id = o2 and etapa = 'execucao' and saiu_em is null;
  if exists (select 1 from public.vw_medicoes_a_solicitar where obra_id = o2) then
    raise exception 'FALHOU T8: data não confirmada não pode gerar alerta de "a solicitar"';
  end if;
  if not exists (select 1 from public.vw_execucao_data_a_confirmar where obra_id = o2) then
    raise exception 'FALHOU T8: a obra deveria estar na lista "confirmar data de início da Execução"';
  end if;
  ok := false;
  begin perform public.fn_confirmar_inicio_execucao(o2, public.hoje_br() + 1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T8: aceitou data futura ao confirmar o início da Execução'; end if;
  perform public.fn_confirmar_inicio_execucao(o2, public.hoje_br() - 40);
  if exists (select 1 from public.vw_execucao_data_a_confirmar where obra_id = o2) then
    raise exception 'FALHOU T8: depois de confirmar, a obra deveria sair da lista';
  end if;
  select * into x from public.vw_medicoes_a_solicitar where obra_id = o2;
  if x.motivo is distinct from '40 dias em execução, nenhuma medição' or x.tipo <> 'automatica' then
    raise exception 'FALHOU T8: com a data confirmada deveria alertar "40 dias em execução, nenhuma medição" (veio %)', x.motivo;
  end if;
  relato := relato || 'T8 ok; ';

  -- T9: outras regras do "a solicitar": medição recente tira o alerta; pausada não alerta; prazo em branco desliga
  insert into public.medicoes (obra_id, nome, status, data_envio_caixa) values (o2, 'PLS 01', 'solicitada', public.hoje_br() - 10) returning id into mdx;
  if exists (select 1 from public.vw_medicoes_a_solicitar where obra_id = o2) then
    raise exception 'FALHOU T9: última medição há 10 dias não deveria alertar (limite 30)';
  end if;
  update public.medicoes set data_envio_caixa = public.hoje_br() - 45 where id = mdx;
  select * into x from public.vw_medicoes_a_solicitar where obra_id = o2;
  if x.motivo is distinct from 'última medição há 45 dias' then
    raise exception 'FALHOU T9: deveria alertar "última medição há 45 dias" (veio %)', x.motivo;
  end if;
  update public.obras set pausada = true where id = o2;
  if exists (select 1 from public.vw_medicoes_a_solicitar where obra_id = o2) then
    raise exception 'FALHOU T9: obra pausada não deveria alertar';
  end if;
  update public.obras set pausada = false where id = o2;
  relato := relato || 'T9 ok; ';

  -- T10: contagem por status e medição gravada como "a solicitar"
  insert into public.medicoes (obra_id, nome, status) values (o1, 'PLS 05', 'a_solicitar');
  if not exists (select 1 from public.vw_medicoes_a_solicitar where obra_id = o1 and tipo = 'gravada') then
    raise exception 'FALHOU T10: medição gravada como "a solicitar" deveria aparecer na lista';
  end if;
  select coalesce(sum(qtd), 0) into s from public.fn_medicoes_por_status(public.hoje_br() - 30, public.hoje_br() + 1) where status = 'solicitada';
  if s < 1 then raise exception 'FALHOU T10: a contagem deveria ter ao menos 1 solicitada'; end if;
  select coalesce(sum(qtd), 0) into s from public.fn_medicoes_por_status(public.hoje_br() - 30, public.hoje_br() + 1) where status = 'a_solicitar';
  if s < 1 then raise exception 'FALHOU T10: a contagem deveria ter ao menos 1 "a solicitar"'; end if;
  relato := relato || 'T10 ok; ';

  raise exception 'TESTES M04b OK (nada foi gravado): %', relato;
end;
$$;
