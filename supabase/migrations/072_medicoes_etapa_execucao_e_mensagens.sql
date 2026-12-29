-- 072: M04d — Ajustes depois do teste local da M04
--
-- Decisões de 28/12/2026 (Bruno):
--  1. Medição só pode ser CRIADA com a obra em Execução ou Entregue (não dá para medir o que ainda não está
--     sendo executado). O banco recusa nas etapas anteriores, mesmo gravação direta. Medições que já existem em
--     obras de etapa anterior (obra que voltou de etapa) ficam como estão; editar e mudar o status continuam valendo.
--  2. A mensagem do limite de 100% mostrava "60.%": agora mostra "60%" (e "12,5%" quando tem casas decimais).
--  3. Terreno próprio é reconhecido por qualquer modalidade que CONTENHA "terreno próprio"
--     (antes só as que começavam assim; hoje só 2 obras eram reconhecidas).
--
-- Cria: fn_fmt_pct(numeric)
-- Recria: trg_medicao_antes() (gatilho da 069: agora com a regra da Execução e a mensagem formatada),
--         vw_obra_valor_execucao (mesmas 13 colunas; muda só o reconhecimento de terreno próprio).
-- Não altera dados.
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada.

-- ── 1. Formata percentual para mensagens: 60 → "60", 12.5 → "12,5" ─────────
create or replace function public.fn_fmt_pct(p_valor numeric)
returns text
language sql
immutable
as $$
  select replace(rtrim(to_char(round(coalesce(p_valor, 0), 2), 'FM990.99'), '.'), '.', ',');
$$;

-- ── 2. Gatilho da medição: só cria em Execução + mensagens formatadas ──────
create or replace function public.trg_medicao_antes()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_soma numeric;
  v_etapa text;
begin
  -- só cria medição com a obra em Execução ou Entregue (UPDATE não é afetado)
  if tg_op = 'INSERT' then
    select o.etapa into v_etapa from public.obras o where o.id = new.obra_id;
    if v_etapa is null or v_etapa not in ('execucao', 'entregue') then
      raise exception 'Só dá para criar medição com a obra em Execução ou Entregue.';
    end if;
  end if;

  -- tela antiga grava 'paga'
  if new.status = 'paga' then
    new.status := 'liberada';
  end if;

  -- "repassada" nasce só dos repasses (gatilho da 070 liga esta chave)
  if new.status = 'repassada'
     and (tg_op = 'INSERT' or old.status is distinct from 'repassada')
     and coalesce(current_setting('obraflow.repasse_auto', true), '') <> '1' then
    raise exception 'O status "Repassada" é automático: registre o repasse do cliente.';
  end if;

  -- limite de 100% por obra
  select coalesce(sum(m.pct_liberada), 0) into v_soma
    from public.medicoes m
   where m.obra_id = new.obra_id and m.id <> new.id and m.status in ('liberada', 'repassada');

  if new.status in ('liberada', 'repassada') and coalesce(new.pct_liberada, 0) > 0 then
    if v_soma + new.pct_liberada > 100.0001 then
      raise exception '%', 'A obra já tem ' || public.fn_fmt_pct(v_soma) || '% liberado; o máximo para esta medição é '
        || public.fn_fmt_pct(greatest(100 - v_soma, 0)) || '%.';
    end if;
  elsif new.status in ('solicitada', 'laudo_emitido') and coalesce(new.pct_solicitada, 0) > 0 then
    if v_soma + new.pct_solicitada > 100.0001 then
      raise exception '%', 'A obra já tem ' || public.fn_fmt_pct(v_soma) || '% liberado; o máximo para solicitar é '
        || public.fn_fmt_pct(greatest(100 - v_soma, 0)) || '%.';
    end if;
  end if;
  return new;
end;
$$;

-- ── 3. Valor de execução: terreno próprio = modalidade que CONTÉM "terreno próprio" ──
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
 cross join lateral (select public.fn_norm_texto(o.modalidade) like '%terreno proprio%' as proprio) p
 cross join lateral (
   select (coalesce(o.valor_financiamento, 0) > 0
           and (p.proprio or coalesce(o.valor_lote, 0) > 0)
           and o.valor_subsidio is not null
           and c.pct is not null) as completo
 ) x
 where o.workspace_id is not null;

-- ── Conferência (é o resultado que aparece ao rodar) ──────────────────────
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha), com os dados de 28/12/2026:
--   fmt_60 = 60, fmt_12_5 = 12,5, colunas_view = 13, gatilho_ok = true,
--   obras_terreno_proprio >= obras_terreno_proprio_antes (que hoje é 2)

select w.nome as workspace,
       public.fn_fmt_pct(60)                                                                 as fmt_60,
       public.fn_fmt_pct(12.5)                                                               as fmt_12_5,
       (select count(*) from information_schema.columns
         where table_schema = 'public' and table_name = 'vw_obra_valor_execucao')            as colunas_view,
       (select pg_get_functiondef('public.trg_medicao_antes()'::regprocedure)
                like '%Só dá para criar medição com a obra em Execução ou Entregue%')                    as gatilho_ok,
       (select count(*) from public.vw_obra_valor_execucao e
         where e.workspace_id = w.id and e.terreno_proprio)                                  as obras_terreno_proprio,
       (select count(*) from public.obras o
         where o.workspace_id = w.id and public.fn_norm_texto(o.modalidade) like 'terreno proprio%') as obras_terreno_proprio_antes
  from public.workspaces w
 where w.nome = 'CONCRETIZE ENGENHARIA';

-- ── ROLLBACK (comentado) ──────────────────────────────────────────────────
-- Recrie trg_medicao_antes() e vw_obra_valor_execucao com as definições das migrations 069 e 071;
-- drop function if exists public.fn_fmt_pct(numeric);
