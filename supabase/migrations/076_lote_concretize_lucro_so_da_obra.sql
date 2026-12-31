-- 076: M06d — Lucro da obra é só da construção, também quando o lote é da Concretize
--
-- Decisão de 30/12/2026 (Bruno): mesmo quando o lote é da Concretize, o lucro da obra é só da construção. O lote
-- foi comprado antes; receber o valor dele é recuperar um investimento, não lucro da obra.
--  * Base de lucro, custo máximo, custo orçado e lucro previsto = venda − valor do lote, SEMPRE:
--      - lote de terceiro: valor pago ao dono do lote (em branco, o terreno da PCI), como na 074;
--      - lote da Concretize: o terreno da PCI (antes a base era a venda inteira).
--  * Lote da Concretize: o terreno continua entrando no FLUXO DE CAIXA (a parte que a Caixa financia, na assinatura,
--    e a parte do cliente, nas parcelas do plano), mas fica fora do lucro da obra.
--  * O cronograma passa a ter dois números separados:
--      - saldo_final_caixa  = tudo que entra e sai na grade de meses, inclusive o terreno;
--      - lucro_fim          = LUCRO DA OBRA = saldo_final_caixa − o que a grade recebeu pelo lote
--                             (entrada do terreno + a parte do cliente, até completar o valor do lote).
--    Só conta o que está na grade (o que está sem mês fica nos avisos), como antes. Lote de terceiro: lucro_fim
--    = saldo_final_caixa (o repasse ao dono já sai como saída).
--  * Colunas novas no fim de vw_obra_cronograma_resumo: saldo_final_caixa, lote_recuperado_na_grade.
--
-- Recria: vw_obra_cronograma_base (só a regra do lote_efetivo) e vw_obra_cronograma_resumo (lucro_fim novo + 2 colunas).
-- Não altera dados. Idempotente: pode ser executada mais de uma vez sem duplicar nada.

create or replace view public.vw_obra_cronograma_base with (security_invoker = true) as
select o.workspace_id,
       o.id                                                       as obra_id,
       o.cliente,
       o.valor_venda,
       -- venda = financiado + entrada do cliente + subsídio: só compara com tudo preenchido (0 vale, em branco não)
       ff.soma_fontes,
       case when ff.soma_fontes is not null and o.valor_venda is not null
            then round(o.valor_venda - ff.soma_fontes, 2) end    as diferenca_venda,
       o.lote_da_concretize,
       o.valor_lote,
       o.valor_pago_dono_lote,
       lt.lote_efetivo,
       (not o.lote_da_concretize and coalesce(o.valor_lote, 0) > 0 and o.valor_pago_dono_lote is null) as lote_pago_nao_informado,
       bl.base                                                    as base_lucro,
       (coalesce(o.lucro_previsto_pct, 0) = 0)                    as lucro_vazio,
       round(bl.base * coalesce(o.lucro_previsto_pct, 0) / 100, 2) as lucro_previsto,
       round(bl.base - bl.base * coalesce(o.lucro_previsto_pct, 0) / 100, 2) as custo_maximo,
       ci.soma                                                    as soma_incidencias,
       (ci.qtd = 0)                                               as composicao_vazia,
       case when ci.qtd > 0 then round(
              (bl.base - bl.base * coalesce(o.lucro_previsto_pct, 0) / 100) * ci.soma / 100, 2) end as custo_orcado,
       o.cronograma_atraso_meses::int                             as atraso,
       o.cronograma_modo                                          as modo,
       coalesce(case when jsonb_typeof(o.cronograma_financeiro) = 'array'
                     then jsonb_array_length(o.cronograma_financeiro) end, 0) as qtd_meses,
       m.ref_inicio,
       m.origem,
       ve.valor_execucao,
       ve.faltando                                                as execucao_faltando,
       case when o.lote_da_concretize and coalesce(o.valor_lote, 0) > 0 and ve.pct_terreno is not null
            then round(o.valor_lote * ve.pct_terreno / 100, 2) end as entrada_terreno,
       lt.repasse                                                 as repasse_dono_lote,
       o.data_repasse_dono_lote,
       rpg.pago                                                   as repasse_dono_lote_pago,
       case when lt.repasse is not null then greatest(lt.repasse - rpg.pago, 0) end as a_pagar_dono_lote,
       (coalesce(lt.repasse, 0) > 0 and o.data_repasse_dono_lote is null)             as repasse_sem_mes,
       (coalesce(lt.repasse, 0) > 0 and o.data_repasse_dono_lote is not null and m.ref_inicio is null) as repasse_sem_calendario,
       pr.qtd                                                     as qtd_parcelas,
       pr.soma                                                    as soma_parcelas,
       o.recursos_proprios,
       (pr.qtd > 0 and m.ref_inicio is null)                      as parcelas_sem_calendario,
       (o.lote_da_concretize and coalesce(o.valor_lote, 0) > 0 and m.ref_inicio is null) as terreno_sem_calendario,
       -- novas (no fim): o que falta preencher para comparar a venda, e data de assinatura que não é data
       array_remove(array[
         case when o.valor_venda          is null then 'valor de venda' end,
         case when o.valor_financiamento  is null then 'valor financiado' end,
         case when o.recursos_proprios    is null then 'recursos próprios' end,
         case when o.valor_subsidio       is null then 'subsídio' end
       ], null)                                                   as venda_falta_preencher,
       (btrim(coalesce(o.data_assinatura, '')) <> '' and public.fn_data_texto(o.data_assinatura) is null) as data_assinatura_invalida
  from public.obras o
  left join public.vw_obra_valor_execucao ve on ve.obra_id = o.id
 cross join lateral (
   select case when o.valor_financiamento is not null and o.recursos_proprios is not null and o.valor_subsidio is not null
               then o.valor_financiamento + o.recursos_proprios + o.valor_subsidio end as soma_fontes
 ) ff
 cross join lateral (
   -- o lucro da obra é só da construção: sai da venda o valor do lote, SEMPRE.
   -- lote de terceiro: vale o valor pago ao dono; em branco, o terreno da PCI. Lote da Concretize: o terreno da PCI.
   -- repasse ao dono = o que passa do que a Caixa paga (% do terreno da PCI); em branco se o % não está em Configurações.
   select case when o.lote_da_concretize then coalesce(o.valor_lote, 0)
               else coalesce(o.valor_pago_dono_lote, o.valor_lote, 0) end as lote_efetivo,
          case when o.lote_da_concretize then null
               when ve.pct_terreno is null then null
               else greatest(coalesce(o.valor_pago_dono_lote, o.valor_lote, 0)
                             - coalesce(o.valor_lote, 0) * ve.pct_terreno / 100, 0) end as repasse
 ) lt
 cross join lateral (
   select coalesce(o.valor_venda, 0) - lt.lote_efetivo as base
 ) bl
 cross join lateral (
   select count(*)::int as qtd,
          coalesce(sum((e.v->>'incidenciaPct')::numeric), 0) as soma
     from jsonb_array_elements(case when jsonb_typeof(o.composicao_custos) = 'array'
                                    then o.composicao_custos else '[]'::jsonb end) e(v)
 ) ci
 cross join lateral (
   -- data_assinatura é TEXT no banco (migration 006): vale AAAA-MM-DD ou DD/MM/AAAA
   select case when a.d is not null
               then (date_trunc('month', a.d::timestamp) + interval '1 month')::date
               when x.d is not null then date_trunc('month', x.d::timestamp)::date end as ref_inicio,
          case when a.d is not null then 'assinatura'
               when x.d is not null then 'execucao' end              as origem
     from (select public.fn_data_texto(o.data_assinatura) as d) a,
          (select min((h.entrou_em at time zone 'America/Fortaleza')::date) as d
             from public.obra_etapa_historico h
            where h.obra_id = o.id and h.etapa = 'execucao' and h.data_confirmada) x
 ) m
 cross join lateral (
   select count(*)::int as qtd, coalesce(sum(p.valor), 0) as soma
     from public.obra_recebimento_parcelas p where p.obra_id = o.id
 ) pr
 cross join lateral (
   -- repasse ao dono já pago: saídas pagas na categoria própria, rateadas para a obra
   select coalesce(sum(v.valor), 0) as pago
     from public.vw_lancamento_obra v
     join public.categorias c on c.id = v.categoria_id
    where v.obra_id = o.id and v.tipo = 'saida' and v.status = 'pago'
      and c.nome = 'Repasse terreno ao proprietário'
 ) rpg
 where o.workspace_id is not null;

create or replace view public.vw_obra_cronograma_resumo with (security_invoker = true) as
select b.workspace_id, b.obra_id, b.cliente, b.valor_venda,
       b.soma_fontes, b.diferenca_venda,
       b.lote_da_concretize, b.valor_lote, b.valor_pago_dono_lote, b.lote_efetivo, b.lote_pago_nao_informado,
       b.base_lucro,
       b.lucro_vazio, b.lucro_previsto, b.custo_maximo,
       b.soma_incidencias, b.composicao_vazia, b.custo_orcado,
       b.atraso, b.modo, b.qtd_meses, b.ref_inicio, b.origem,
       b.valor_execucao, b.execucao_faltando, b.entrada_terreno,
       b.repasse_dono_lote, b.data_repasse_dono_lote, b.repasse_dono_lote_pago, b.a_pagar_dono_lote,
       b.repasse_sem_mes, b.repasse_sem_calendario,
       b.recursos_proprios, b.qtd_parcelas, b.soma_parcelas,
       b.parcelas_sem_calendario, b.terreno_sem_calendario,
       s.soma_pct_meses,
       case when s.tem_saldo then greatest(-s.min_saldo, 0) end      as capital_giro,
       s.mes_apertado_idx,
       s.mes_apertado_ref,
       -- LUCRO DA OBRA: o saldo final de caixa sem o que a grade recebeu pelo lote
       case when s.saldo_final is not null then s.saldo_final - lr.recuperado end as lucro_fim,
       b.venda_falta_preencher,
       b.data_assinatura_invalida,
       s.saldo_final                                                 as saldo_final_caixa,
       lr.recuperado                                                 as lote_recuperado_na_grade
  from public.vw_obra_cronograma_base b
  left join lateral (
    select sum(c.pct_mes) filter (where not c.so_recebe)                         as soma_pct_meses,
           bool_or(c.saldo_acumulado is not null)                                as tem_saldo,
           min(c.saldo_acumulado)                                                as min_saldo,
           (array_agg(c.mes_idx order by c.saldo_acumulado asc, c.mes_idx asc))[1] as mes_apertado_idx,
           (array_agg(c.mes_ref order by c.saldo_acumulado asc, c.mes_idx asc))[1] as mes_apertado_ref,
           (array_agg(c.saldo_acumulado order by c.mes_idx desc))[1]             as saldo_final,
           coalesce(sum(c.entrada_terreno_prevista), 0)                          as soma_terreno,
           coalesce(sum(c.entrada_cliente_prevista), 0)                          as soma_cliente
      from public.vw_obra_cronograma_calc c
     where c.obra_id = b.obra_id
  ) s on true
 cross join lateral (
   -- lote da Concretize: o que entrou pelo lote = entrada do terreno + a parte do cliente (até completar o valor do lote)
   select case when b.lote_da_concretize and coalesce(b.valor_lote, 0) > 0
               then coalesce(s.soma_terreno, 0)
                    + least(coalesce(s.soma_cliente, 0), greatest(b.valor_lote - coalesce(s.soma_terreno, 0), 0))
               else 0 end as recuperado
 ) lr;

-- ── Conferência (é o resultado que aparece ao rodar) ──────────────────────
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha), com os dados de 30/12/2026:
--   colunas_novas = 2 (saldo_final_caixa e lote_recuperado_na_grade), obras_lote_concretize = 0

select w.nome as workspace,
       (select count(*) from information_schema.columns
         where table_schema = 'public' and table_name = 'vw_obra_cronograma_resumo'
           and column_name in ('saldo_final_caixa', 'lote_recuperado_na_grade'))                  as colunas_novas,
       (select count(*) from public.obras o where o.workspace_id = w.id and o.lote_da_concretize) as obras_lote_concretize
  from public.workspaces w
 where w.nome = 'CONCRETIZE ENGENHARIA';

-- ── ROLLBACK (comentado) ──────────────────────────────────────────────────
-- Recrie vw_obra_cronograma_base e vw_obra_cronograma_resumo com as definições da migration 075.
