-- Testes da M04a (migration 069): fluxo de status das medições e valor de execução.
-- Rodar no SQL Editor DEPOIS de aplicar a 069.
--
-- NÃO GRAVA NADA: tudo roda dentro de um bloco que termina num erro de
-- propósito ("TESTES M04a OK ..."), o que desfaz tudo. Se algum teste falhar, o
-- erro começa com "FALHOU". O resultado aparece como mensagem de erro.
--
-- Usa o dono do primeiro workspace como usuário. Cria obras e medições de teste
-- dentro do bloco (somem no rollback).

do $$
declare
  v_ws    uuid;
  v_user  uuid;
  o1 uuid; o2 uuid;
  md1 uuid; md2 uuid; md3 uuid; md4 uuid;
  m_voltar bigint; m_outro bigint;
  r       jsonb;
  n       int;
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
  select id into m_outro  from public.motivos_retorno where workspace_id = v_ws and contexto = 'medicao' and nome = 'Outro';
  if m_voltar is null or m_outro is null then
    raise exception 'FALHOU: faltam os motivos de medição para o teste.';
  end if;

  -- T1: valor de execução = financiado - 80% do terreno + subsídio (exemplo do Bruno)
  if public.cfg('pct_terreno_financiado') is distinct from 80 then
    raise exception 'FALHOU T1: o %% do terreno financiado deveria vir com 80';
  end if;
  insert into public.obras (workspace_id, cliente, etapa, valor_financiamento, valor_lote, valor_subsidio)
  values (v_ws, 'OBRA TESTE M04a', 'execucao', 160000, 40000, 2000) returning id into o1;
  select * into x from public.vw_obra_valor_execucao where obra_id = o1;
  if x.valor_execucao is distinct from 130000 or x.abatimento_terreno is distinct from 32000
     or not x.calculo_completo or cardinality(x.faltando) <> 0 then
    raise exception 'FALHOU T1: 160.000 - 32.000 + 2.000 deveria dar 130.000 (deu %, abatimento %)', x.valor_execucao, x.abatimento_terreno;
  end if;
  if public.fn_valor_esperado(o1, 30) is distinct from 39000 then
    raise exception 'FALHOU T1: 30%% de 130.000 deveria ser 39.000, deu %', public.fn_valor_esperado(o1, 30);
  end if;
  update public.obras set valor_subsidio = 0 where id = o1;
  select * into x from public.vw_obra_valor_execucao where obra_id = o1;
  if x.valor_execucao is distinct from 128000 or public.fn_valor_esperado(o1, 30) is distinct from 38400 then
    raise exception 'FALHOU T1: sem subsídio deveria dar 128.000 e 38.400 (deu %, %)', x.valor_execucao, public.fn_valor_esperado(o1, 30);
  end if;
  update public.obras set valor_subsidio = null where id = o1;
  select * into x from public.vw_obra_valor_execucao where obra_id = o1;
  if x.valor_execucao is not null or x.calculo_completo or not ('subsídio (pode ser 0)' = any (x.faltando))
     or public.fn_valor_esperado(o1, 30) is not null then
    raise exception 'FALHOU T1: subsídio em branco deveria desligar a previsão e dizer o que falta';
  end if;
  update public.obras set valor_subsidio = 2000, valor_financiamento = 0 where id = o1;
  select * into x from public.vw_obra_valor_execucao where obra_id = o1;
  if x.calculo_completo or not ('valor financiado' = any (x.faltando)) then
    raise exception 'FALHOU T1: financiado 0 deveria contar como em branco';
  end if;
  update public.obras set valor_financiamento = 160000 where id = o1;
  update public.configuracoes set valor = null where workspace_id = v_ws and chave = 'pct_terreno_financiado';
  if (select valor_execucao from public.vw_obra_valor_execucao where obra_id = o1) is not null then
    raise exception 'FALHOU T1: com o %% do terreno em branco a previsão deveria ficar desligada';
  end if;
  update public.configuracoes set valor = 80 where workspace_id = v_ws and chave = 'pct_terreno_financiado';
  if (select valor_execucao from public.vw_obra_valor_execucao where obra_id = o1) is distinct from 130000 then
    raise exception 'FALHOU T1: voltou a 80 e deveria dar 130.000 de novo';
  end if;
  relato := relato || 'T1 ok; ';

  -- T2: solicitar; histórico; 1ª medição avisa Alvará, CNO e SCPO (só aviso); a 2ª não avisa
  insert into public.medicoes (obra_id, nome, status) values (o1, 'PLS 01', 'a_solicitar') returning id into md1;
  r := public.fn_mudar_status_medicao(md1, 'solicitada', null, null, jsonb_build_object('pct_solicitada', 30));
  if jsonb_array_length(r->'avisos'->'documentos') <> 3 then
    raise exception 'FALHOU T2: a 1ª medição deveria avisar 3 documentos (Alvará, CNO, SCPO), avisou %', coalesce(jsonb_array_length(r->'avisos'->'documentos'), 0);
  end if;
  if (select string_agg(d->>'nome', ', ' order by d->>'nome') from jsonb_array_elements(r->'avisos'->'documentos') d)
       is distinct from 'Alvará de Construção, CNO, SCPO' then
    raise exception 'FALHOU T2: os documentos avisados deveriam ser Alvará, CNO e SCPO';
  end if;
  select * into x from public.medicoes where id = md1;
  if x.status <> 'solicitada' or x.pct_solicitada <> 30 or x.data_envio_caixa is distinct from public.hoje_br() then
    raise exception 'FALHOU T2: a medição deveria estar solicitada, 30%%, enviada hoje';
  end if;
  insert into public.medicoes (obra_id, nome, status) values (o1, 'PLS 02', 'a_solicitar') returning id into md2;
  r := public.fn_mudar_status_medicao(md2, 'solicitada', null, null, jsonb_build_object('pct_solicitada', 30));
  if r->'avisos' ? 'documentos' then
    raise exception 'FALHOU T2: só a 1ª medição da obra avisa os documentos';
  end if;
  select count(*) into n from public.medicao_status_historico where medicao_id = md1;
  if n <> 2 then raise exception 'FALHOU T2: esperava 2 linhas de histórico (criada e solicitada), achei %', n; end if;
  relato := relato || 'T2 ok; ';

  -- T3: laudo e liberação (campos obrigatórios) e o aviso de valor (esperado x informado)
  perform public.fn_mudar_status_medicao(md1, 'laudo_emitido', null, null, jsonb_build_object('numero_laudo', 'L-123'));
  select * into x from public.medicoes where id = md1;
  if x.numero_laudo <> 'L-123' or x.data_laudo is distinct from public.hoje_br() then
    raise exception 'FALHOU T3: laudo deveria guardar o número e a data de hoje';
  end if;
  ok := false;
  begin perform public.fn_mudar_status_medicao(md1, 'liberada', null, null, '{}'::jsonb); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T3: liberou sem informar %% liberado, valor e data'; end if;
  ok := false;
  begin perform public.fn_mudar_status_medicao(md1, 'liberada', null, null,
          jsonb_build_object('pct_liberada', 30, 'valor_liberado', 40000, 'data_liberacao', public.hoje_br() + 1)); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T3: aceitou data de liberação futura'; end if;
  r := public.fn_mudar_status_medicao(md1, 'liberada', null, null,
         jsonb_build_object('pct_liberada', 30, 'valor_liberado', 40000, 'data_liberacao', public.hoje_br()));
  if (r->'avisos'->'valor'->>'esperado')::numeric <> 39000 or (r->'avisos'->'valor'->>'informado')::numeric <> 40000 then
    raise exception 'FALHOU T3: 40.000 contra 39.000 esperado (2,56%%) deveria avisar com os dois valores: %', r->'avisos';
  end if;
  perform public.fn_mudar_status_medicao(md2, 'laudo_emitido');
  r := public.fn_mudar_status_medicao(md2, 'liberada', null, null,
         jsonb_build_object('pct_liberada', 30, 'valor_liberado', 39500, 'data_liberacao', public.hoje_br()));
  if r->'avisos' ? 'valor' then
    raise exception 'FALHOU T3: 39.500 contra 39.000 (1,28%%) não deveria avisar';
  end if;
  relato := relato || 'T3 ok; ';

  -- T4: limite de 100% por obra (bloqueia), também para quem grava direto
  insert into public.medicoes (obra_id, nome, status) values (o1, 'PLS 03', 'a_solicitar') returning id into md3;
  ok := false;
  begin perform public.fn_mudar_status_medicao(md3, 'solicitada', null, null, jsonb_build_object('pct_solicitada', 50)); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T4: 60%% liberado + 50%% solicitado passa de 100%% e deveria bloquear'; end if;
  perform public.fn_mudar_status_medicao(md3, 'solicitada', null, null, jsonb_build_object('pct_solicitada', 40));
  ok := false;
  begin update public.medicoes set status = 'liberada', pct_liberada = 45, valor_liberado = 1, data_liberacao = public.hoje_br() where id = md3; exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T4: gravar direto 60%% + 45%% liberado deveria bloquear'; end if;
  relato := relato || 'T4 ok; ';

  -- T5: voltar pede motivo ("Outro" exige observação), guarda no histórico e limpa a liberação
  ok := false;
  begin perform public.fn_mudar_status_medicao(md2, 'solicitada'); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T5: voltou sem motivo'; end if;
  ok := false;
  begin perform public.fn_mudar_status_medicao(md2, 'solicitada', m_outro, null); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T5: "Outro" sem observação deveria recusar'; end if;
  perform public.fn_mudar_status_medicao(md2, 'solicitada', m_voltar, 'Caixa pediu ajuste');
  select * into x from public.medicoes where id = md2;
  if x.status <> 'solicitada' or x.valor_liberado is not null or x.pct_liberada is not null or x.data_liberacao is not null then
    raise exception 'FALHOU T5: voltar de liberada deveria limpar %% liberado, valor e data';
  end if;
  if not exists (select 1 from public.medicao_status_historico
                  where medicao_id = md2 and de = 'liberada' and para = 'solicitada'
                    and motivo_id = m_voltar and observacao = 'Caixa pediu ajuste') then
    raise exception 'FALHOU T5: o histórico deveria guardar o motivo e a observação';
  end if;
  relato := relato || 'T5 ok; ';

  -- T6: "repassada" nunca à mão
  ok := false;
  begin perform public.fn_mudar_status_medicao(md1, 'repassada'); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T6: a função aceitou "repassada" à mão'; end if;
  ok := false;
  begin update public.medicoes set status = 'repassada' where id = md1; exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T6: gravar "repassada" direto deveria ser recusado'; end if;
  relato := relato || 'T6 ok; ';

  -- T7: tela antiga grava 'paga' (vira 'liberada'); status fora da lista é recusado
  update public.medicoes set status = 'paga', pct_liberada = 30, valor_liberado = 39500, data_liberacao = public.hoje_br() where id = md2;
  if (select status from public.medicoes where id = md2) <> 'liberada' then
    raise exception 'FALHOU T7: "paga" gravado pela tela antiga deveria virar "liberada"';
  end if;
  ok := false;
  begin update public.medicoes set status = 'qualquer_coisa' where id = md3; exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T7: aceitou um status fora da lista'; end if;
  relato := relato || 'T7 ok; ';

  -- T8: obra sem valores: previsão desligada, liberar não avisa nada de valor
  insert into public.obras (workspace_id, cliente, etapa) values (v_ws, 'OBRA TESTE M04a SEM VALORES', 'execucao') returning id into o2;
  insert into public.medicoes (obra_id, nome, status) values (o2, 'PLS 01', 'a_solicitar') returning id into md4;
  perform public.fn_mudar_status_medicao(md4, 'solicitada', null, null, jsonb_build_object('pct_solicitada', 10));
  r := public.fn_mudar_status_medicao(md4, 'liberada', null, null,
         jsonb_build_object('pct_liberada', 10, 'valor_liberado', 5000, 'data_liberacao', public.hoje_br()));
  if r->'avisos' ? 'valor' then raise exception 'FALHOU T8: sem valores na obra não deveria haver conferência'; end if;
  relato := relato || 'T8 ok; ';

  -- T9: dados migrados: nenhuma medição "paga" sobrou e as de teste do MOISÉS foram apagadas
  select count(*) into n from public.medicoes where status = 'paga';
  if n <> 0 then raise exception 'FALHOU T9: ainda há % medição(ões) "paga"', n; end if;
  select count(*) into n from public.medicoes m join public.obras o on o.id = m.obra_id
   where o.workspace_id = v_ws and upper(btrim(o.cliente)) = 'MOISÉS';
  if n <> 0 then raise exception 'FALHOU T9: as medições de teste do MOISÉS deveriam ter sido apagadas, achei %', n; end if;
  relato := relato || 'T9 ok; ';

  raise exception 'TESTES M04a OK (nada foi gravado): %', relato;
end;
$$;
