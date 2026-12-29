-- 071: M04c — Valor de execução: obra em TERRENO PRÓPRIO tem terreno 0 de verdade
--
-- Decisão de 28/12/2026 (Bruno): quando o cliente já tem o terreno (modalidade "Terreno próprio", construção
-- sem aquisição de terreno), o terreno vale 0 DE VERDADE: valor de execução = financiado + subsídio, e a
-- previsão da medição deve funcionar. Até a 070, a view desligava o cálculo sempre que valor_lote era 0.
--
-- Regra nova (por obras.modalidade):
--   * "Terreno próprio":                 terreno em branco ou 0 é válido (abatimento 0);
--   * "Aquisição de terreno e Construção" (e qualquer outra, ou modalidade em branco):
--                                        o terreno da PCI (obras.valor_lote) é obrigatório (> 0).
--   * Modalidade em branco com terreno em branco: a lista "faltando" também pede a modalidade
--     (pode ser terreno próprio).
--   * Valor financiado continua obrigatório (> 0), subsídio em branco continua desligando (0 vale) e o
--     % do terreno financiado em branco continua desligando. Nenhum número escondido.
--
-- Só recria a view vw_obra_valor_execucao (as 11 colunas de antes ficam iguais e na mesma ordem; entram
-- 2 no fim: terreno_proprio e modalidade). Não altera dados.
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada.

create or replace view public.vw_obra_valor_execucao with (security_invoker = true) as
select o.workspace_id,
       o.id                       as obra_id,
       o.valor_financiamento      as financiado,
       o.valor_lote               as terreno_pci,
       c.pct                      as pct_terreno,
       o.valor_subsidio           as subsidio,
       o.valor_construcao_pci,
       x.completo                 as calculo_completo,
       case when x.completo then round(coalesce(o.valor_lote, 0) * c.pct / 100, 2) end as abatimento_terreno,
       case when x.completo
            then round(o.valor_financiamento - coalesce(o.valor_lote, 0) * c.pct / 100 + o.valor_subsidio, 2) end as valor_execucao,
       array_remove(array[
         case when coalesce(o.valor_financiamento, 0) <= 0 then 'valor financiado' end,
         case when not p.proprio and coalesce(o.valor_lote, 0) <= 0 then 'valor do terreno (PCI)' end,
         case when btrim(coalesce(o.modalidade, '')) = '' and coalesce(o.valor_lote, 0) <= 0
              then 'modalidade (terreno próprio ou com aquisição)' end,
         case when o.valor_subsidio is null then 'subsídio (pode ser 0)' end,
         case when c.pct is null then '% do terreno financiado (Configurações)' end
       ], null)                   as faltando,
       p.proprio                  as terreno_proprio,
       o.modalidade
  from public.obras o
 cross join lateral (select public.cfg('pct_terreno_financiado') as pct) c
 cross join lateral (select public.fn_norm_texto(o.modalidade) like 'terreno proprio%' as proprio) p
 cross join lateral (
   select (coalesce(o.valor_financiamento, 0) > 0
           and (p.proprio or coalesce(o.valor_lote, 0) > 0)
           and o.valor_subsidio is not null
           and c.pct is not null) as completo
 ) x
 where o.workspace_id is not null;

-- ── Conferência (é o resultado que aparece ao rodar) ──────────────────────
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha), com os dados de 28/12/2026:
--   colunas_view = 13, obras_terreno_proprio = 2, em_execucao_terreno_proprio = 1,
--   em_execucao_com_calculo_completo = 0 (até você preencher o Valor Financiado)

select w.nome as workspace,
       (select count(*) from information_schema.columns
         where table_schema = 'public' and table_name = 'vw_obra_valor_execucao')                            as colunas_view,
       (select count(*) from public.vw_obra_valor_execucao e
         where e.workspace_id = w.id and e.terreno_proprio)                                                   as obras_terreno_proprio,
       (select count(*) from public.vw_obra_valor_execucao e join public.obras o on o.id = e.obra_id
         where e.workspace_id = w.id and o.etapa = 'execucao' and e.terreno_proprio)                          as em_execucao_terreno_proprio,
       (select count(*) from public.vw_obra_valor_execucao e join public.obras o on o.id = e.obra_id
         where e.workspace_id = w.id and o.etapa = 'execucao' and e.calculo_completo)                         as em_execucao_com_calculo_completo
  from public.workspaces w
 where w.nome = 'CONCRETIZE ENGENHARIA';

-- ── ROLLBACK (comentado) ──────────────────────────────────────────────────
-- Volte a definição da view da migration 069 (create or replace view public.vw_obra_valor_execucao ...);
-- as duas colunas novas (terreno_proprio, modalidade) saem junto, o que exige drop view e recriar:
-- drop view if exists public.vw_medicao_saldo cascade;  -- (recriar também a 070, seção de views)
