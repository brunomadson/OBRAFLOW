-- Testes da M06d (migration 077): indicadores financeiros da obra (sem a comissão do corretor no custo da obra) e
-- pendências de cadastro.
-- Rodar no SQL Editor DEPOIS de aplicar a 077.
--
-- NÃO GRAVA NADA: tudo roda dentro de um bloco que termina num erro de
-- propósito ("TESTES M06d OK ..."), o que desfaz tudo. Se algum teste falhar, o
-- erro começa com "FALHOU". O resultado aparece como mensagem de erro.
-- Só usa obras "TESTE NÃO USAR" criadas aqui dentro; nenhuma obra real é tocada.
-- (Num RAISE sem argumentos o % literal precisa ser escrito %%.)

do $$
declare
  v_ws    uuid;
  v_user  uuid;
  o1 uuid;  o2 uuid;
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

  -- T1: nenhuma categoria foi alterada: as comissões continuam como despesa comercial
  if (select count(*) from public.categorias c
       where c.workspace_id = v_ws and c.tipo = 'saida' and c.nome in ('Comissão corretor', 'Comissão de Indicação')
         and c.grupo_dre = 'despesa_comercial') <> 2 then
    raise exception 'FALHOU T1: "Comissão corretor" e "Comissão de Indicação" deveriam continuar em despesa_comercial';
  end if;
  relato := relato || 'T1 ok; ';

  -- T2: custo realizado só com custo da obra (material, mão de obra), pago e rateado para a obra; a comissão fica de fora
  insert into public.obras (workspace_id, cliente, etapa, modalidade, cidade, valor_venda, valor_financiamento, recursos_proprios,
                            valor_subsidio, lucro_previsto_pct, data_assinatura, composicao_custos, cronograma_financeiro)
  values (v_ws, 'TESTE NÃO USAR M06d obra', 'execucao', 'Terreno próprio', 'Pedreiras', 100000, 100000, 8000,
          0, 20, '2026-05-15',
          '[{"item":"A","incidenciaPct":100}]',
          '[{"mes":1,"pctMes":20},{"mes":2,"pctMes":20},{"mes":3,"pctMes":20},{"mes":4,"pctMes":20},{"mes":5,"pctMes":20}]')
  returning id into o1;
  insert into public.lancamentos (workspace_id, tipo, categoria, grupo, descricao, valor, data, status_pagamento, obra_id) values
    (v_ws, 'saida', 'Material de construção',          'Custo Obra',     'm06d material',  1000, '2026-06-10', 'pago',     o1),
    (v_ws, 'saida', 'Comissão corretor',               'Comercial',      'm06d comissão',   200, '2026-06-11', 'pago',     o1),   -- despesa comercial: fora do custo da obra
    (v_ws, 'saida', 'Mão de obra',                     'Custo Obra',     'm06d mão de obra',300, '2026-06-12', 'pago',     o1),
    (v_ws, 'saida', 'DAS / Simples Nacional',          'Impostos',       'm06d imposto',    100, '2026-06-13', 'pago',     o1),   -- imposto: fora
    (v_ws, 'saida', 'Aluguel',                         'Administrativo', 'm06d aluguel',     50, '2026-06-14', 'pago',     o1),   -- administrativo: fora
    (v_ws, 'saida', 'Repasse terreno ao proprietário', 'Capital',        'm06d repasse',    400, '2026-06-15', 'pago',     o1),   -- passagem de dinheiro: fora
    (v_ws, 'saida', 'Material de construção',          'Custo Obra',     'm06d a pagar',    999, '2026-06-16', 'pendente', o1);   -- não pago: fora
  select * into x from public.vw_obra_financeiro where obra_id = o1;
  if x.custo_realizado <> 1300 then
    raise exception 'FALHOU T2: custo realizado deveria ser 1.300 = material 1.000 + mão de obra 300 (a comissão de 200 não entra) (deu %)', x.custo_realizado;
  end if;
  if x.base_lucro <> 100000 or x.custo_orcado <> 80000 or abs(x.pct_custo - 1.625) > 0.01 then
    raise exception 'FALHOU T2: base 100.000, custo orçado 80.000 e %% custo 1,625 (deu % / % / %)', x.base_lucro, x.custo_orcado, x.pct_custo;
  end if;
  relato := relato || 'T2 ok; ';

  -- T3: % físico, divergência e alerta (só liga com a configuração preenchida)
  insert into public.medicoes (obra_id, nome, status, pct_solicitada, pct_liberada, valor_liberado, data_liberacao)
  values (o1, 'PLS 01', 'liberada', 30, 30, 30000, date '2026-06-20');
  select * into x from public.vw_obra_financeiro where obra_id = o1;
  if x.pct_fisico <> 30 or abs(x.divergencia - (-28.375)) > 0.01 then
    raise exception 'FALHOU T3: %% físico 30 e divergência -28,375 (deu % / %)', x.pct_fisico, x.divergencia;
  end if;
  if x.alerta_divergencia is not null or x.limite_divergencia is not null then
    raise exception 'FALHOU T3: com pp_divergencia_custo em branco o alerta fica desligado (null)';
  end if;
  update public.configuracoes set valor = -30 where workspace_id = v_ws and chave = 'pp_divergencia_custo';
  if (select alerta_divergencia from public.vw_obra_financeiro where obra_id = o1) is not true then
    raise exception 'FALHOU T3: divergência -28,375 acima do limite -30 deveria alertar';
  end if;
  update public.configuracoes set valor = 0 where workspace_id = v_ws and chave = 'pp_divergencia_custo';
  if (select alerta_divergencia from public.vw_obra_financeiro where obra_id = o1) is not false then
    raise exception 'FALHOU T3: divergência -28,375 abaixo do limite 0 não alerta';
  end if;
  update public.configuracoes set valor = null where workspace_id = v_ws and chave = 'pp_divergencia_custo';
  relato := relato || 'T3 ok; ';

  -- T4: receita recebida (adiantamento do cliente), a receber da Caixa e a receber do cliente
  insert into public.recebimentos (obra_id, origem_tipo, valor, data) values (o1, 'recursos_proprios', 5000, date '2026-06-05');
  select * into x from public.vw_obra_financeiro where obra_id = o1;
  if x.receita_recebida <> 5000 then raise exception 'FALHOU T4: o adiantamento de 5.000 conta como receita recebida (deu %)', x.receita_recebida; end if;
  if x.a_receber_caixa <> 30000 then raise exception 'FALHOU T4: medição liberada de 30.000 sem repasse = a receber da Caixa 30.000 (deu %)', x.a_receber_caixa; end if;
  if x.a_receber_cliente <> 3000 then raise exception 'FALHOU T4: recursos próprios 8.000 − adiantamento 5.000 = 3.000 (deu %)', x.a_receber_cliente; end if;
  relato := relato || 'T4 ok; ';

  -- T5: previsto até hoje, atraso de cronograma e resultado projetado
  select * into x from public.vw_obra_financeiro where obra_id = o1;
  if x.entrada_prevista_ate_hoje <> 100000 or x.saida_prevista_ate_hoje <> 80000 or x.pct_previsto_ate_hoje <> 100 then
    raise exception 'FALHOU T5: previsto até hoje: entradas 100.000, saídas 80.000 e 100%% (deu % / % / %)',
      x.entrada_prevista_ate_hoje, x.saida_prevista_ate_hoje, x.pct_previsto_ate_hoje;
  end if;
  if x.atraso_cronograma <> 70 or x.alerta_atraso is not null then
    raise exception 'FALHOU T5: atraso de cronograma 70 (100 previsto − 30 físico) e alerta desligado com a configuração em branco (deu % / %)', x.atraso_cronograma, x.alerta_atraso;
  end if;
  update public.configuracoes set valor = 20 where workspace_id = v_ws and chave = 'pp_atraso_cronograma';
  if (select alerta_atraso from public.vw_obra_financeiro where obra_id = o1) is not true then
    raise exception 'FALHOU T5: atraso 70 acima do limite 20 deveria alertar';
  end if;
  update public.configuracoes set valor = null where workspace_id = v_ws and chave = 'pp_atraso_cronograma';
  if x.resultado_projetado <> 20000 then
    raise exception 'FALHOU T5: resultado projetado = base 100.000 − maior entre orçado 80.000 e realizado 1.300 = 20.000 (deu %)', x.resultado_projetado;
  end if;
  relato := relato || 'T5 ok; ';

  -- T6: obra sem calendário não inventa previsto
  insert into public.obras (workspace_id, cliente, etapa, valor_venda, valor_financiamento, recursos_proprios, valor_subsidio, lucro_previsto_pct)
  values (v_ws, 'TESTE NÃO USAR M06d vazia', 'execucao', null, null, null, null, null) returning id into o2;
  select * into x from public.vw_obra_financeiro where obra_id = o2;
  if x.entrada_prevista_ate_hoje is not null or x.saida_prevista_ate_hoje is not null or x.pct_previsto_ate_hoje is not null
     or x.atraso_cronograma is not null or x.resultado_projetado is not null or x.pct_custo is not null then
    raise exception 'FALHOU T6: obra sem cronograma, sem calendário e sem valores fica com os indicadores em branco';
  end if;
  relato := relato || 'T6 ok; ';

  -- T7: pendências de cadastro
  update public.obra_etapa_historico set data_confirmada = false where obra_id = o2;
  select * into x from public.vw_obra_pendencias_cadastro where obra_id = o2;
  if not (x.faltando @> array['cidade', 'modalidade', 'valor de venda', 'valor financiado', 'recursos próprios', 'subsídio',
                              'valor do terreno (PCI)', 'data de assinatura', 'data de início da Execução confirmada',
                              'lucro previsto', 'composição de custos', 'cronograma', 'medições', 'recebimentos']) then
    raise exception 'FALHOU T7: a obra vazia em Execução deveria listar tudo o que falta (veio %)', x.faltando;
  end if;
  if x.qtd_pendencias <> cardinality(x.faltando) or x.qtd_pendencias < 14 then
    raise exception 'FALHOU T7: contagem de pendências (%)', x.qtd_pendencias;
  end if;
  select * into x from public.vw_obra_pendencias_cadastro where obra_id = o1;
  if x.qtd_pendencias <> 0 then
    raise exception 'FALHOU T7: a obra completa não deveria ter pendências (veio %)', x.faltando;
  end if;
  -- obra em fase inicial só cobra o básico (não cobra medição, recebimento, cronograma)
  update public.obras set etapa = 'projeto' where id = o2;
  select * into x from public.vw_obra_pendencias_cadastro where obra_id = o2;
  if x.faltando @> array['medições'] or x.faltando @> array['recebimentos'] or x.faltando @> array['cronograma']
     or x.faltando @> array['data de assinatura'] or not (x.faltando @> array['cidade', 'valor de venda']) then
    raise exception 'FALHOU T7: em Projeto só cobra o básico, sem medições, recebimentos, cronograma nem data de assinatura (veio %)', x.faltando;
  end if;
  relato := relato || 'T7 ok; ';

  raise exception 'TESTES M06d OK (nada foi gravado): %', relato;
end;
$$;
