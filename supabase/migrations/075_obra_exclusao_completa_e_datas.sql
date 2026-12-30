-- 075: M06c — Excluir obra com pagamentos, aviso de soma da venda e data de assinatura em dois formatos
--
-- Decisões de 30/12/2026 (Bruno):
--  1. Excluir obra que tem adiantamentos, repasses ou parcelas: a tela AVISA o que existe e só exclui se o Bruno
--     confirmar; confirmado, o banco apaga junto recebimentos (e o lançamento de cada um), alocações e parcelas.
--     * a trava "parcela com pagamento" continua valendo para excluir a parcela SOZINHA; excluindo a obra, não;
--     * lançamentos MANUAIS ligados à obra continuam bloqueando a exclusão (decisão de antes, CLAUDE.md): a tela
--       mostra a quantidade e pede para remover ou desvincular antes. Os lançamentos que nasceram dos
--       adiantamentos/repasses saem junto com o recebimento (já era assim desde a 070);
--     * fn_resumo_exclusao_obra(obra) devolve o que existe, para a tela montar o aviso.
--  2. diferenca_venda (venda − financiado − recursos próprios − subsídio): só calcula com TUDO preenchido
--     (0 vale; em branco não). Com algum em branco, a diferença fica em branco e venda_falta_preencher diz quais.
--  3. data_assinatura é TEXT: o banco entende AAAA-MM-DD e DD/MM/AAAA (fn_data_texto). Hoje nenhuma tela grava
--     essa data (a ficha ganha o campo na mesma entrega, com tipo "date", que grava AAAA-MM-DD) e nenhuma obra
--     tem valor. Gravou DD/MM/AAAA, o gatilho converte para AAAA-MM-DD; texto que não for data fica como está
--     e a view avisa (data_assinatura_invalida) em vez de ignorar. O gatilho nunca recusa o salvar da obra.
--
-- Cria: fn_data_texto, fn_resumo_exclusao_obra, trg_obra_normaliza_data_assinatura, trg_obra_antes_excluir.
-- Recria: trg_parcela_excluir (ignora quando a obra está sendo excluída), FK alocações → parcela (cascade),
--         vw_obra_cronograma_base e vw_obra_cronograma_resumo (colunas novas no fim).
-- Não altera dados das obras.
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada.

-- ── 1. Excluir obra com pagamentos ────────────────────────────────────────

-- A alocação some junto com a parcela (a trava abaixo continua protegendo a exclusão da parcela sozinha)
do $$
begin
  if exists (select 1 from pg_constraint
              where conrelid = 'public.recebimento_parcela_alocacoes'::regclass
                and confrelid = 'public.obra_recebimento_parcelas'::regclass
                and contype = 'f' and confdeltype <> 'c') then
    alter table public.recebimento_parcela_alocacoes
      drop constraint recebimento_parcela_alocacoes_parcela_id_fkey;
    alter table public.recebimento_parcela_alocacoes
      add constraint recebimento_parcela_alocacoes_parcela_id_fkey
      foreign key (parcela_id) references public.obra_recebimento_parcelas(id) on delete cascade;
  end if;
end;
$$;

create or replace function public.trg_parcela_excluir()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- a obra está sendo excluída (a linha dela já não é visível aqui): apaga tudo junto
  if not exists (select 1 from public.obras o where o.id = old.obra_id) then
    return old;
  end if;
  if exists (select 1 from public.recebimento_parcela_alocacoes a where a.parcela_id = old.id) then
    raise exception 'Esta parcela tem pagamento vinculado; exclua o adiantamento antes.';
  end if;
  return old;
end;
$$;

-- Excluir a obra: os recebimentos saem PRIMEIRO. Cada um apaga o seu lançamento (gatilho da 070); sem isso, a
-- checagem do vínculo lancamentos.obra_id dispara antes do cascade e recusa a exclusão.
create or replace function public.trg_obra_antes_excluir()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  delete from public.recebimentos where obra_id = old.id;   -- alocações saem junto (cascade); parcelas saem com a obra
  return old;
end;
$$;

drop trigger if exists obras_antes_excluir on public.obras;
create trigger obras_antes_excluir
  before delete on public.obras
  for each row execute function public.trg_obra_antes_excluir();

-- O que existe ligado à obra, para a tela avisar antes de excluir
create or replace function public.fn_resumo_exclusao_obra(p_obra uuid)
returns jsonb
language sql
stable
as $$
  select jsonb_build_object(
    'adiantamentos_qtd',       (select count(*) from public.recebimentos r where r.obra_id = p_obra and r.origem_tipo = 'recursos_proprios'),
    'adiantamentos_valor',     (select coalesce(sum(r.valor), 0) from public.recebimentos r where r.obra_id = p_obra and r.origem_tipo = 'recursos_proprios'),
    'repasses_medicao_qtd',    (select count(*) from public.recebimentos r where r.obra_id = p_obra and r.origem_tipo = 'medicao'),
    'repasses_medicao_valor',  (select coalesce(sum(r.valor), 0) from public.recebimentos r where r.obra_id = p_obra and r.origem_tipo = 'medicao'),
    'parcelas_qtd',            (select count(*) from public.obra_recebimento_parcelas p where p.obra_id = p_obra),
    'parcelas_com_pagamento',  (select count(distinct a.parcela_id) from public.recebimento_parcela_alocacoes a
                                  join public.obra_recebimento_parcelas p on p.id = a.parcela_id where p.obra_id = p_obra),
    'medicoes_qtd',            (select count(*) from public.medicoes m where m.obra_id = p_obra),
    -- nascidos dos repasses/adiantamentos: saem junto com o recebimento
    'lancamentos_repasse_qtd', (select count(distinct l.id) from public.lancamentos l
                                 where l.origem = 'repasse'
                                   and (l.obra_id = p_obra or exists (select 1 from public.lancamento_obras r where r.lancamento_id = l.id and r.obra_id = p_obra))),
    -- manuais (e comissões): bloqueiam a exclusão até o Bruno remover ou desvincular
    'lancamentos_bloqueiam_qtd', (select count(distinct l.id) from public.lancamentos l
                                   where l.origem <> 'repasse'
                                     and (l.obra_id = p_obra or exists (select 1 from public.lancamento_obras r where r.lancamento_id = l.id and r.obra_id = p_obra)))
  );
$$;

-- ── 2. Data de assinatura (TEXT): aceita AAAA-MM-DD e DD/MM/AAAA ──────────

create or replace function public.fn_data_texto(p text)
returns date
language plpgsql
immutable
as $$
declare
  t text := btrim(coalesce(p, ''));
begin
  if t ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
    return t::date;
  elsif t ~ '^[0-9]{2}/[0-9]{2}/[0-9]{4}$' then
    return make_date(substr(t, 7, 4)::int, substr(t, 4, 2)::int, substr(t, 1, 2)::int);
  end if;
  return null;
exception when others then
  return null;                                             -- data impossível, ex.: 31/02/2026
end;
$$;

-- Grava sempre AAAA-MM-DD quando o texto é uma data reconhecida; em branco vira null; o resto fica como veio
create or replace function public.trg_obra_normaliza_data_assinatura()
returns trigger
language plpgsql
as $$
declare
  v_d date;
begin
  if new.data_assinatura is null then
    return new;
  end if;
  if btrim(new.data_assinatura) = '' then
    new.data_assinatura := null;
    return new;
  end if;
  v_d := public.fn_data_texto(new.data_assinatura);
  if v_d is not null then
    new.data_assinatura := to_char(v_d, 'YYYY-MM-DD');
  end if;
  return new;
end;
$$;

drop trigger if exists obras_normaliza_data_assinatura on public.obras;
create trigger obras_normaliza_data_assinatura
  before insert or update of data_assinatura on public.obras
  for each row execute function public.trg_obra_normaliza_data_assinatura();

-- Converte o que já existe (hoje nenhuma obra tem data de assinatura; fica pronto se tiver)
update public.obras
   set data_assinatura = to_char(public.fn_data_texto(data_assinatura), 'YYYY-MM-DD')
 where data_assinatura is not null
   and public.fn_data_texto(data_assinatura) is not null
   and data_assinatura <> to_char(public.fn_data_texto(data_assinatura), 'YYYY-MM-DD');

-- ── 3. Views do cronograma: soma da venda só com tudo preenchido + data inválida ──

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
   -- lote de terceiro: vale o valor pago ao dono; em branco, o terreno da PCI.
   -- repasse ao dono = o que passa do que a Caixa paga (% do terreno da PCI); em branco se o % não está em Configurações.
   select case when o.lote_da_concretize then 0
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
       s.lucro_fim,
       b.venda_falta_preencher,
       b.data_assinatura_invalida
  from public.vw_obra_cronograma_base b
  left join lateral (
    select sum(c.pct_mes) filter (where not c.so_recebe)                         as soma_pct_meses,
           bool_or(c.saldo_acumulado is not null)                                as tem_saldo,
           min(c.saldo_acumulado)                                                as min_saldo,
           (array_agg(c.mes_idx order by c.saldo_acumulado asc, c.mes_idx asc))[1] as mes_apertado_idx,
           (array_agg(c.mes_ref order by c.saldo_acumulado asc, c.mes_idx asc))[1] as mes_apertado_ref,
           (array_agg(c.saldo_acumulado order by c.mes_idx desc))[1]             as lucro_fim
      from public.vw_obra_cronograma_calc c
     where c.obra_id = b.obra_id
  ) s on true;

-- ── Conferência (é o resultado que aparece ao rodar) ──────────────────────
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha), com os dados de 30/12/2026:
--   funcoes = 2, gatilhos = 3 (obras_normaliza_data_assinatura, obras_antes_excluir e parcelas_excluir),
--   alocacao_apaga_com_parcela = true, colunas_novas_nas_views = 2,
--   obras_com_assinatura = 0, obras_assinatura_invalida = 0

select w.nome as workspace,
       (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
         where n.nspname = 'public' and p.proname in ('fn_data_texto', 'fn_resumo_exclusao_obra'))    as funcoes,
       (select count(*) from pg_trigger t
         where not t.tgisinternal and t.tgname in ('obras_normaliza_data_assinatura', 'obras_antes_excluir', 'parcelas_excluir')) as gatilhos,
       exists (select 1 from pg_constraint c
                where c.conrelid = 'public.recebimento_parcela_alocacoes'::regclass
                  and c.confrelid = 'public.obra_recebimento_parcelas'::regclass
                  and c.contype = 'f' and c.confdeltype = 'c')                                       as alocacao_apaga_com_parcela,
       (select count(*) from information_schema.columns
         where table_schema = 'public' and table_name = 'vw_obra_cronograma_resumo'
           and column_name in ('venda_falta_preencher', 'data_assinatura_invalida'))                  as colunas_novas_nas_views,
       (select count(*) from public.obras o
         where o.workspace_id = w.id and btrim(coalesce(o.data_assinatura, '')) <> '')                as obras_com_assinatura,
       (select count(*) from public.obras o
         where o.workspace_id = w.id and btrim(coalesce(o.data_assinatura, '')) <> ''
           and public.fn_data_texto(o.data_assinatura) is null)                                       as obras_assinatura_invalida
  from public.workspaces w
 where w.nome = 'CONCRETIZE ENGENHARIA';

-- ── ROLLBACK (comentado) ──────────────────────────────────────────────────
-- Recrie vw_obra_cronograma_base/resumo (074) e trg_parcela_excluir (074); depois:
-- drop trigger if exists obras_antes_excluir on public.obras;
-- drop function if exists public.trg_obra_antes_excluir();
-- drop trigger if exists obras_normaliza_data_assinatura on public.obras;
-- drop function if exists public.trg_obra_normaliza_data_assinatura(), public.fn_data_texto(text);
-- drop function if exists public.fn_resumo_exclusao_obra(uuid);
-- (a FK das alocações pode continuar em cascade: a trava da parcela sozinha é feita pelo gatilho)
