-- Testes da M04d (migration 072): medição só em Execução ou Entregue, mensagens de % formatadas, terreno próprio por "contém".
-- Rodar no SQL Editor DEPOIS de aplicar a 072.
--
-- NÃO GRAVA NADA: tudo roda dentro de um bloco que termina num erro de
-- propósito ("TESTES M04d OK ..."), o que desfaz tudo. Se algum teste falhar, o
-- erro começa com "FALHOU". O resultado aparece como mensagem de erro.
-- (Num RAISE sem argumentos o % literal precisa ser escrito %%.)

do $$
declare
  v_ws    uuid;
  v_user  uuid;
  o1 uuid;
  md1 uuid;
  et      text;
  x       record;
  msg     text;
  relato  text := '';
begin
  select w.id, w.owner_id into v_ws, v_user from public.workspaces w order by w.created_at limit 1;
  if v_user is null then
    raise exception 'FALHOU: o workspace não tem owner_id; informe um usuário no teste.';
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_user::text, true);

  -- T1: formatação de percentual
  if public.fn_fmt_pct(60) <> '60' or public.fn_fmt_pct(40) <> '40' or public.fn_fmt_pct(100) <> '100'
     or public.fn_fmt_pct(12.5) <> '12,5' or public.fn_fmt_pct(33.33) <> '33,33' or public.fn_fmt_pct(0) <> '0' then
    raise exception 'FALHOU T1: formatação (60=%, 12.5=%, 33.33=%, 0=%)',
      public.fn_fmt_pct(60), public.fn_fmt_pct(12.5), public.fn_fmt_pct(33.33), public.fn_fmt_pct(0);
  end if;
  relato := relato || 'T1 ok; ';

  -- T2: medição só nasce com a obra em Execução ou Entregue (gravação direta também é recusada)
  insert into public.obras (workspace_id, cliente, etapa, modalidade, valor_financiamento, valor_lote, valor_subsidio)
  values (v_ws, 'OBRA TESTE M04d', 'projeto', 'Construção em Terreno Próprio', 160000, 0, 2000) returning id into o1;
  begin
    insert into public.medicoes (obra_id, nome, status) values (o1, 'PLS 01', 'a_solicitar');
    raise exception 'FALHOU T2: deveria recusar medição em obra de etapa anterior';
  exception when others then
    if sqlerrm not like 'Só dá para criar medição com a obra em Execução ou Entregue.' then raise; end if;
  end;
  foreach et in array array['licencas', 'eng_caixa', 'conformidade', 'contrato'] loop
    update public.obras set etapa = et where id = o1;
    begin
      insert into public.medicoes (obra_id, nome, status) values (o1, 'PLS X', 'a_solicitar');
      raise exception 'FALHOU T2: deveria recusar medição na etapa %', et;
    exception when others then
      if sqlerrm not like 'Só dá para criar medição com a obra em Execução ou Entregue.' then raise; end if;
    end;
  end loop;
  update public.obras set etapa = 'execucao' where id = o1;
  insert into public.medicoes (obra_id, nome, status) values (o1, 'PLS 01', 'a_solicitar') returning id into md1;
  relato := relato || 'T2 ok; ';

  -- T2b: Entregue também pode criar medição (ex.: a de 100% depois da entrega)
  update public.obras set etapa = 'entregue' where id = o1;
  insert into public.medicoes (obra_id, nome, status) values (o1, 'PLS pós-entrega', 'a_solicitar');
  delete from public.medicoes where obra_id = o1 and nome = 'PLS pós-entrega';
  update public.obras set etapa = 'execucao' where id = o1;
  relato := relato || 'T2b ok; ';

  -- T3: medição que já existe continua editável quando a obra sai da Execução
  update public.obras set etapa = 'contrato' where id = o1;
  update public.medicoes set nome = 'PLS 01 (renomeada)' where id = md1;
  if (select nome from public.medicoes where id = md1) <> 'PLS 01 (renomeada)' then
    raise exception 'FALHOU T3: medição existente deveria poder ser editada';
  end if;
  update public.obras set etapa = 'execucao' where id = o1;
  relato := relato || 'T3 ok; ';

  -- T4: mensagem do limite de 100% sem "60.%"
  insert into public.medicoes (obra_id, nome, status, pct_solicitada, pct_liberada, valor_liberado, data_liberacao)
  values (o1, 'PLS 02', 'liberada', 60, 60, 1000, public.hoje_br());
  begin
    insert into public.medicoes (obra_id, nome, status, pct_solicitada, pct_liberada, valor_liberado, data_liberacao)
    values (o1, 'PLS 03', 'liberada', 50, 50, 1000, public.hoje_br());
    raise exception 'FALHOU T4: deveria recusar passar de 100%%';
  exception when others then
    msg := sqlerrm;
    if msg not like 'A obra já tem 60%% liberado; o máximo para esta medição é 40%%.' then
      raise exception 'FALHOU T4: mensagem inesperada: %', msg;
    end if;
  end;
  relato := relato || 'T4 ok; ';

  -- T5: terreno próprio reconhecido por "contém" (a modalidade de T2 é "Construção em Terreno Próprio")
  select * into x from public.vw_obra_valor_execucao where obra_id = o1;
  if not x.terreno_proprio or x.valor_execucao is distinct from 162000 then
    raise exception 'FALHOU T5: "Construção em Terreno Próprio" deveria ser terreno próprio (execução 162.000, deu %)', x.valor_execucao;
  end if;
  update public.obras set modalidade = 'Aquisição de terreno e Construção' where id = o1;
  select * into x from public.vw_obra_valor_execucao where obra_id = o1;
  if x.terreno_proprio then
    raise exception 'FALHOU T5: "Aquisição de terreno e Construção" não é terreno próprio';
  end if;
  relato := relato || 'T5 ok; ';

  raise exception 'TESTES M04d OK (nada foi gravado): %', relato;
end;
$$;
