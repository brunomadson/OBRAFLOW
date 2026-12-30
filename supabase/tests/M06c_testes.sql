-- Testes da M06c (migration 075): excluir obra com pagamentos, aviso de soma da venda e data de assinatura em
-- dois formatos.
-- Rodar no SQL Editor DEPOIS de aplicar a 074 e a 075.
--
-- NÃO GRAVA NADA: tudo roda dentro de um bloco que termina num erro de
-- propósito ("TESTES M06c OK ..."), o que desfaz tudo. Se algum teste falhar, o
-- erro começa com "FALHOU". O resultado aparece como mensagem de erro.
-- Só usa obras "TESTE NÃO USAR" criadas aqui dentro; nenhuma obra real é tocada.
-- (Num RAISE sem argumentos o % literal precisa ser escrito %%.)

do $$
declare
  v_ws    uuid;
  v_user  uuid;
  o1 uuid;  o2 uuid;  o3 uuid;  o4 uuid;  o5 uuid;
  pa bigint;
  r       jsonb;
  x       record;
  n       int;
  relato  text := '';
begin
  select w.id, w.owner_id into v_ws, v_user from public.workspaces w order by w.created_at limit 1;
  if v_user is null then
    raise exception 'FALHOU: o workspace não tem owner_id; informe um usuário no teste.';
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_user::text, true);

  -- T1: excluir obra com adiantamento e parcela paga apaga recebimentos, lançamento do repasse, alocações e parcelas
  insert into public.obras (workspace_id, cliente, etapa, recursos_proprios)
  values (v_ws, 'TESTE NÃO USAR M06c exclusao', 'execucao', 3000) returning id into o1;
  perform public.fn_gerar_parcelas_recursos_proprios(o1, 50, null, public.hoje_br() + 1, 2, public.hoje_br() + 30);   -- 1.500 + 750 + 750
  insert into public.recebimentos (obra_id, origem_tipo, valor, data) values (o1, 'recursos_proprios', 2000, public.hoje_br());
  r := public.fn_resumo_exclusao_obra(o1);
  if (r->>'adiantamentos_qtd')::int <> 1 or (r->>'adiantamentos_valor')::numeric <> 2000
     or (r->>'parcelas_qtd')::int <> 3 or (r->>'parcelas_com_pagamento')::int <> 2
     or (r->>'lancamentos_repasse_qtd')::int <> 1 or (r->>'lancamentos_bloqueiam_qtd')::int <> 0
     or (r->>'repasses_medicao_qtd')::int <> 0 or (r->>'medicoes_qtd')::int <> 0 then
    raise exception 'FALHOU T1: resumo da exclusão (veio %)', r;
  end if;
  delete from public.obras where id = o1;
  if exists (select 1 from public.obras where id = o1)
     or exists (select 1 from public.obra_recebimento_parcelas where obra_id = o1)
     or exists (select 1 from public.recebimentos where obra_id = o1)
     or exists (select 1 from public.lancamentos where obra_id = o1)
     or exists (select 1 from public.recebimento_parcela_alocacoes a where a.workspace_id = v_ws
                 and not exists (select 1 from public.recebimentos rr where rr.id = a.recebimento_id)) then
    raise exception 'FALHOU T1: excluir a obra deveria apagar recebimentos, lançamento do repasse, alocações e parcelas';
  end if;
  relato := relato || 'T1 ok; ';

  -- T2: a trava "parcela com pagamento" continua valendo para excluir a parcela SOZINHA
  insert into public.obras (workspace_id, cliente, etapa, recursos_proprios)
  values (v_ws, 'TESTE NÃO USAR M06c parcela sozinha', 'execucao', 1000) returning id into o2;
  insert into public.obra_recebimento_parcelas (obra_id, tipo, vencimento, valor) values (o2, 'parcela', public.hoje_br() + 10, 1000) returning id into pa;
  insert into public.recebimentos (obra_id, origem_tipo, valor, data) values (o2, 'recursos_proprios', 400, public.hoje_br());
  begin
    delete from public.obra_recebimento_parcelas where id = pa;
    raise exception 'FALHOU T2: excluir a parcela com pagamento deveria ser recusado';
  exception when others then
    if sqlerrm <> 'Esta parcela tem pagamento vinculado; exclua o adiantamento antes.' then raise; end if;
  end;
  delete from public.obras where id = o2;               -- já a obra inteira sai
  if exists (select 1 from public.obra_recebimento_parcelas where id = pa) then
    raise exception 'FALHOU T2: a parcela deveria sair junto com a obra';
  end if;
  relato := relato || 'T2 ok; ';

  -- T3: lançamento MANUAL ligado à obra continua bloqueando a exclusão (e o resumo avisa quantos)
  insert into public.obras (workspace_id, cliente, etapa) values (v_ws, 'TESTE NÃO USAR M06c lancamento', 'execucao') returning id into o3;
  insert into public.lancamentos (workspace_id, tipo, categoria, grupo, descricao, valor, data, data_confirmacao, status_pagamento, obra_id)
  values (v_ws, 'saida', 'Material de construção', 'Custo Obra', 'Teste M06c', 100, public.hoje_br(), now(), 'pago', o3);
  r := public.fn_resumo_exclusao_obra(o3);
  if (r->>'lancamentos_bloqueiam_qtd')::int <> 1 then
    raise exception 'FALHOU T3: o resumo deveria contar 1 lançamento que bloqueia (veio %)', r;
  end if;
  begin
    delete from public.obras where id = o3;
    raise exception 'FALHOU T3: obra com lançamento manual não pode ser excluída';
  exception when foreign_key_violation then null;
  end;
  if not exists (select 1 from public.obras where id = o3) then
    raise exception 'FALHOU T3: a obra deveria continuar existindo';
  end if;
  relato := relato || 'T3 ok; ';

  -- T4: diferença da venda só com tudo preenchido (0 vale; em branco não)
  insert into public.obras (workspace_id, cliente, etapa, valor_venda, valor_financiamento, recursos_proprios, valor_subsidio)
  values (v_ws, 'TESTE NÃO USAR M06c venda', 'projeto', 100000, null, null, null) returning id into o4;   -- nulos de propósito (o padrão do banco para subsídio é 0)
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o4;
  if x.diferenca_venda is not null or x.soma_fontes is not null
     or not (x.venda_falta_preencher @> array['valor financiado', 'recursos próprios', 'subsídio']) then
    raise exception 'FALHOU T4: com financiado, recursos próprios e subsídio em branco não calcula e diz o que falta (deu %)', x.venda_falta_preencher;
  end if;
  update public.obras set valor_financiamento = 100000, recursos_proprios = 0, valor_subsidio = 0 where id = o4;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o4;
  if x.diferenca_venda <> 0 or cardinality(x.venda_falta_preencher) <> 0 then
    raise exception 'FALHOU T4: 100.000 = 100.000 + 0 + 0 deveria dar diferença 0 (0 vale como preenchido)';
  end if;
  update public.obras set valor_financiamento = 90000 where id = o4;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o4;
  if x.diferenca_venda <> 10000 then raise exception 'FALHOU T4: venda 100.000 contra fontes 90.000 deveria dar +10.000 (deu %)', x.diferenca_venda; end if;
  update public.obras set recursos_proprios = 20000 where id = o4;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o4;
  if x.diferenca_venda <> -10000 then raise exception 'FALHOU T4: fontes 110.000 contra venda 100.000 deveria dar -10.000 (deu %)', x.diferenca_venda; end if;
  update public.obras set recursos_proprios = null where id = o4;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o4;
  if x.diferenca_venda is not null or x.venda_falta_preencher <> array['recursos próprios'] then
    raise exception 'FALHOU T4: recursos próprios em branco volta a não calcular (falta: %)', x.venda_falta_preencher;
  end if;
  relato := relato || 'T4 ok; ';

  -- T5: data de assinatura nos dois formatos
  if public.fn_data_texto('2026-05-15') <> date '2026-05-15' or public.fn_data_texto('15/05/2026') <> date '2026-05-15'
     or public.fn_data_texto(' 15/05/2026 ') <> date '2026-05-15' then
    raise exception 'FALHOU T5: fn_data_texto deveria ler AAAA-MM-DD e DD/MM/AAAA';
  end if;
  if public.fn_data_texto('31/02/2026') is not null or public.fn_data_texto('2026-02-31') is not null
     or public.fn_data_texto('abc') is not null or public.fn_data_texto('') is not null or public.fn_data_texto(null) is not null
     or public.fn_data_texto('1/5/2026') is not null then
    raise exception 'FALHOU T5: data impossível, texto solto e vazio deveriam dar nulo';
  end if;
  insert into public.obras (workspace_id, cliente, etapa, data_assinatura)
  values (v_ws, 'TESTE NÃO USAR M06c data', 'projeto', '15/05/2026') returning id into o5;
  if (select data_assinatura from public.obras where id = o5) <> '2026-05-15' then
    raise exception 'FALHOU T5: gravar 15/05/2026 deveria guardar 2026-05-15 (guardou %)', (select data_assinatura from public.obras where id = o5);
  end if;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o5;
  if x.ref_inicio is distinct from date '2026-06-01' or x.origem <> 'assinatura' or x.data_assinatura_invalida is not false then
    raise exception 'FALHOU T5: assinatura 15/05/2026 deveria dar mês 1 = jun/26 (deu % / % / %)', x.ref_inicio, x.origem, x.data_assinatura_invalida;
  end if;
  update public.obras set data_assinatura = 'abc' where id = o5;                       -- nunca recusa o salvar
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o5;
  if (select data_assinatura from public.obras where id = o5) <> 'abc' or x.data_assinatura_invalida is not true or x.ref_inicio is not null then
    raise exception 'FALHOU T5: texto que não é data fica como está e a view avisa (data_assinatura_invalida)';
  end if;
  update public.obras set data_assinatura = '31/02/2026' where id = o5;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o5;
  if x.data_assinatura_invalida is not true then raise exception 'FALHOU T5: 31/02/2026 deveria ser inválida'; end if;
  update public.obras set data_assinatura = '   ' where id = o5;
  select * into x from public.vw_obra_cronograma_resumo where obra_id = o5;
  if (select data_assinatura from public.obras where id = o5) is not null or x.data_assinatura_invalida is not false then
    raise exception 'FALHOU T5: em branco vira nulo e não é inválida';
  end if;
  update public.obras set data_assinatura = '2026-08-31' where id = o5;
  if (select data_assinatura from public.obras where id = o5) <> '2026-08-31' then
    raise exception 'FALHOU T5: AAAA-MM-DD continua igual';
  end if;
  relato := relato || 'T5 ok; ';

  raise exception 'TESTES M06c OK (nada foi gravado): %', relato;
end;
$$;
