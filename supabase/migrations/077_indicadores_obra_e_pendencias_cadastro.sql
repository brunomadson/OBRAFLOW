-- 077: M06e — Indicadores financeiros da obra e pendências de cadastro
--
-- Decisões de 30/12/2026 (Bruno):
--  1. Custo realizado da obra = saídas PAGAS rateadas para aquela obra nas categorias do grupo "custo da obra":
--     material, mão de obra, projetos e taxas, INSS de obra. NENHUMA categoria é alterada: "Comissão corretor" e
--     "Comissão de Indicação" continuam como DESPESA COMERCIAL e, por isso, não entram no custo realizado da obra
--     (na DRE da obra, a comissão rateada para ela aparece em despesas comerciais e reduz o resultado da obra).
--     Despesas gerais (administrativas, comerciais, impostos da empresa, INSS folha, custo geral) e o repasse ao dono
--     do lote também ficam fora do custo da obra.
--  2. Resultado projetado no fim = base do lucro (venda − lote) − o maior entre custo orçado e custo realizado.
--  3. Alertas de divergência de custo e de atraso de cronograma só valem com pp_divergencia_custo e
--     pp_atraso_cronograma preenchidos em Configurações (hoje em branco = desligados).
--  4. Pendências de cadastro por obra (para quem vai preencher os dados em janeiro/2027): lista do que falta.
--
-- Cria: vw_obra_financeiro, vw_obra_pendencias_cadastro.
-- Não altera dados nem categorias.
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada.

-- ── 1. Indicadores financeiros da obra ────────────────────────────────────

create or replace view public.vw_obra_financeiro with (security_invoker = true) as
select o.workspace_id,
       o.id                                                          as obra_id,
       o.cliente,
       o.etapa,
       b.valor_venda,
       b.base_lucro,
       b.custo_orcado,
       cr.custo_realizado,
       case when b.custo_orcado > 0 then round(cr.custo_realizado / b.custo_orcado * 100, 2) end as pct_custo,
       coalesce(ms.pct_liberado_acum, 0)                             as pct_fisico,
       case when b.custo_orcado > 0
            then round(cr.custo_realizado / b.custo_orcado * 100 - coalesce(ms.pct_liberado_acum, 0), 2) end as divergencia,
       public.cfg('pp_divergencia_custo')                            as limite_divergencia,
       case when public.cfg('pp_divergencia_custo') is not null and b.custo_orcado > 0
            then (cr.custo_realizado / b.custo_orcado * 100 - coalesce(ms.pct_liberado_acum, 0))
                 > public.cfg('pp_divergencia_custo') end            as alerta_divergencia,
       rec.receita_recebida,
       coalesce(ms.a_receber_total, 0)                               as a_receber_caixa,
       ps.a_receber_cliente,
       pv.entrada_prevista_ate_hoje,
       pv.saida_prevista_ate_hoje,
       pv.pct_previsto_ate_hoje,
       case when pv.pct_previsto_ate_hoje is not null
            then round(pv.pct_previsto_ate_hoje - coalesce(ms.pct_liberado_acum, 0), 2) end as atraso_cronograma,
       public.cfg('pp_atraso_cronograma')                            as limite_atraso,
       case when public.cfg('pp_atraso_cronograma') is not null and pv.pct_previsto_ate_hoje is not null
            then (pv.pct_previsto_ate_hoje - coalesce(ms.pct_liberado_acum, 0))
                 > public.cfg('pp_atraso_cronograma') end            as alerta_atraso,
       case when b.valor_venda is not null
            then b.base_lucro - greatest(coalesce(b.custo_orcado, 0), cr.custo_realizado) end as resultado_projetado
  from public.obras o
  join public.vw_obra_cronograma_base b on b.obra_id = o.id
  left join public.vw_obra_medicao_resumo ms on ms.obra_id = o.id
  left join public.vw_obra_parcelas_resumo ps on ps.obra_id = o.id
 cross join lateral (
   -- só custo da obra (material, mão de obra, projetos, INSS de obra), pago e rateado para a obra
   select coalesce(sum(v.valor), 0) as custo_realizado
     from public.vw_lancamento_obra v
     join public.categorias c on c.id = v.categoria_id
    where v.obra_id = o.id and v.tipo = 'saida' and v.status = 'pago' and c.grupo_dre = 'custo_obra'
 ) cr
 cross join lateral (
   -- entradas pagas da obra: repasses de medição e adiantamentos do cliente
   select coalesce(sum(v.valor), 0) as receita_recebida
     from public.vw_lancamento_obra v
     join public.categorias c on c.id = v.categoria_id
    where v.obra_id = o.id and v.tipo = 'entrada' and v.status = 'pago' and c.grupo_dre = 'receita_obra'
 ) rec
 cross join lateral (
   -- previsto no cronograma até o mês atual (em branco quando a obra não tem calendário)
   select case when bool_or(c.mes_ref is not null)
               then sum(c.entrada_prevista) filter (where c.mes_ref <= date_trunc('month', public.hoje_br())::date) end as entrada_prevista_ate_hoje,
          case when bool_or(c.mes_ref is not null)
               then sum(c.saida_prevista) filter (where c.mes_ref <= date_trunc('month', public.hoje_br())::date) end   as saida_prevista_ate_hoje,
          case when bool_or(c.mes_ref is not null)
               then coalesce((array_agg(c.pct_acumulado order by c.mes_idx desc)
                               filter (where c.mes_ref <= date_trunc('month', public.hoje_br())::date))[1], 0) end      as pct_previsto_ate_hoje
     from public.vw_obra_cronograma_calc c
    where c.obra_id = o.id
 ) pv
 where o.workspace_id is not null;

-- ── 2. Pendências de cadastro por obra ────────────────────────────────────
-- O que falta preencher em cada obra (não encerrada). Itens que só fazem sentido a partir de certa etapa só
-- aparecem a partir dela (ex.: medições só cobram de obra em Execução ou Entregue).

create or replace view public.vw_obra_pendencias_cadastro with (security_invoker = true) as
select o.workspace_id,
       o.id                                                          as obra_id,
       o.cliente,
       o.etapa,
       o.pausada,
       f.faltando,
       cardinality(f.faltando)                                       as qtd_pendencias
  from public.obras o
  join public.vw_obra_cronograma_base b on b.obra_id = o.id
 cross join lateral (
   select (o.etapa in ('execucao', 'entregue')) as em_obra,
          (o.etapa in ('contrato', 'execucao', 'entregue')) as de_contrato_em_diante
 ) e
 cross join lateral (
   select array_remove(array[
     case when btrim(coalesce(o.cidade, '')) = '' then 'cidade' end,
     case when btrim(coalesce(o.modalidade, '')) = '' then 'modalidade' end,
     case when o.valor_venda is null then 'valor de venda' end,
     case when o.valor_financiamento is null then 'valor financiado' end,
     case when o.recursos_proprios is null then 'recursos próprios' end,
     case when o.valor_subsidio is null then 'subsídio' end,
     case when 'valor do terreno (PCI)' = any (b.execucao_faltando) then 'valor do terreno (PCI)' end,
     case when e.de_contrato_em_diante and public.fn_data_texto(o.data_assinatura) is null then 'data de assinatura' end,
     case when e.em_obra and not exists (select 1 from public.obra_etapa_historico h
                                          where h.obra_id = o.id and h.etapa = 'execucao' and h.data_confirmada)
          then 'data de início da Execução confirmada' end,
     case when e.em_obra and b.lucro_vazio then 'lucro previsto' end,
     case when e.em_obra and b.composicao_vazia then 'composição de custos' end,
     case when e.em_obra and b.qtd_meses = 0 then 'cronograma' end,
     case when e.em_obra and not exists (select 1 from public.medicoes m where m.obra_id = o.id) then 'medições' end,
     case when e.em_obra and not exists (
            select 1 from public.vw_lancamento_obra v
              join public.categorias c on c.id = v.categoria_id
             where v.obra_id = o.id and v.tipo = 'entrada' and c.grupo_dre = 'receita_obra')
          then 'recebimentos' end
   ], null) as faltando
 ) f
 where o.workspace_id is not null
   and not coalesce(o.encerrada, false);

-- ── Conferência (é o resultado que aparece ao rodar) ──────────────────────
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha), com os dados de 30/12/2026:
--   comissao_corretor_comercial = 1 e comissao_indicacao_comercial = 1 (as categorias NÃO mudaram),
--   views = 2, obras_na_vw_financeiro = 59 (igual a obras)

select w.nome as workspace,
       (select count(*) from public.categorias c
         where c.workspace_id = w.id and c.nome = 'Comissão corretor' and c.tipo = 'saida' and c.grupo_dre = 'despesa_comercial')    as comissao_corretor_comercial,
       (select count(*) from public.categorias c
         where c.workspace_id = w.id and c.nome = 'Comissão de Indicação' and c.tipo = 'saida' and c.grupo_dre = 'despesa_comercial') as comissao_indicacao_comercial,
       (select count(*) from information_schema.views
         where table_schema = 'public' and table_name in ('vw_obra_financeiro', 'vw_obra_pendencias_cadastro'))                      as views,
       (select count(*) from public.vw_obra_financeiro f where f.workspace_id = w.id)                                                as obras_na_vw_financeiro,
       (select count(*) from public.obras o where o.workspace_id = w.id)                                                             as obras
  from public.workspaces w
 where w.nome = 'CONCRETIZE ENGENHARIA';

-- ── ROLLBACK (comentado) ──────────────────────────────────────────────────
-- drop view if exists public.vw_obra_pendencias_cadastro, public.vw_obra_financeiro;
