-- 073: M06a — Cronograma físico-financeiro: "% do mês", atraso de recebimento, modo e cálculo no banco
--
-- Decisões de 29/12/2026 (Bruno):
--  * O cronograma e a composição de custos continuam como JSON em obras (cronograma_financeiro e
--    composicao_custos). Nenhuma tabela nova. O item do cronograma passa a ter {mes, pctMes, pctAcumulado}:
--    pctMes é o que o usuário digita ("% do mês"); pctAcumulado passa a ser CALCULADO (soma dos pctMes) e
--    continua gravado para o Financeiro, o PDF e as notificações não quebrarem.
--  * Mês 1 do cronograma: o mês seguinte à data_assinatura; se vazia, o mês da entrada em Execução
--    CONFIRMADA (obra_etapa_historico.data_confirmada); se também faltar, o cronograma fica só "mês 1, 2, 3…".
--    Não usa data_inicio.
--  * Atraso de recebimento por obra (0, 1 ou 2 meses; padrão 1): a medição só cai depois de um mês de obra.
--    Entrada do cliente e sobra do valor do lote NÃO entram na previsão: quando acontecerem, são registradas
--    como adiantamento do cliente (recebimentos) e entram só no realizado.
--  * Sem composição de custos, a saída prevista fica em branco (nada de número escondido); lucro previsto em
--    branco usa 0 e a view avisa (lucro_vazio).
--  * pp_atraso_cronograma nasce em BRANCO em Configurações (alerta desligado até o Bruno preencher).
--  * TRAVA DE SOMA 100% (tolerância 0,05 p.p., que aceita os 100,02% da Ana Clara):
--      - só valida quando composicao_custos ou cronograma_financeiro MUDAM (OLD x NEW). Salvar outro campo da obra
--        (aba Editar) nunca é recusado, mesmo com a composição antiga fora de 100%;
--      - o cronograma só é validado/recalculado quando todos os itens já vêm em "% do mês" (pctMes). Gravação no
--        formato antigo (só pctAcumulado, tela antiga) passa sem validação até a tela nova entrar.
--    Mensagens: "A composição soma 98,5%; precisa fechar 100%." / "Os meses do cronograma somam 90%; precisam fechar 100%."
--
-- Cria: obras.cronograma_atraso_meses, obras.cronograma_modo, config pp_atraso_cronograma,
--       fn_cronograma_regra, fn_cronograma_normalizar, fn_cronograma_gerar, trg_obra_validar_cronograma,
--       vw_obra_cronograma_base, vw_obra_cronograma_calc, vw_obra_cronograma_resumo.
-- Converte os cronogramas atuais (todos iguais = já era "% do mês"; crescentes = acumulado → mensal;
-- com queda = só pode ser mensal). A conferência lista as obras convertidas.
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada (na 2ª vez a lista de convertidas vem vazia).

-- ── 1. Colunas novas ──────────────────────────────────────────────────────

alter table public.obras
  add column if not exists cronograma_atraso_meses smallint not null default 1,
  add column if not exists cronograma_modo text not null default 'linear';

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'obras_cronograma_atraso_check') then
    alter table public.obras add constraint obras_cronograma_atraso_check
      check (cronograma_atraso_meses between 0 and 2);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'obras_cronograma_modo_check') then
    alter table public.obras add constraint obras_cronograma_modo_check
      check (cronograma_modo in ('linear', 's', 'manual'));
  end if;
end;
$$;

-- ── 2. Configuração pp_atraso_cronograma (em branco) ──────────────────────

create or replace function public.seed_cronograma_padrao(p_workspace_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.configuracoes (workspace_id, chave, valor, descricao) values
    (p_workspace_id, 'pp_atraso_cronograma', null,
     'Obra com % físico atrás do previsto no cronograma em mais de X pontos percentuais gera alerta (em branco = desligado)')
  on conflict (workspace_id, chave) do nothing;
end;
$$;

revoke all on function public.seed_cronograma_padrao(uuid) from public, anon, authenticated;

create or replace function public.trigger_seed_cronograma_padrao()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.seed_cronograma_padrao(new.id);
  return new;
end;
$$;

revoke all on function public.trigger_seed_cronograma_padrao() from public, anon, authenticated;

drop trigger if exists workspaces_seed_cronograma on public.workspaces;
create trigger workspaces_seed_cronograma
  after insert on public.workspaces
  for each row execute function public.trigger_seed_cronograma_padrao();

do $$
declare
  v_ws record;
begin
  for v_ws in select id from public.workspaces loop
    perform public.seed_cronograma_padrao(v_ws.id);
  end loop;
end;
$$;

-- ── 3. Funções do cronograma ──────────────────────────────────────────────

-- Como o cronograma atual deve ser lido:
--   vazio | ja_mensal (todos com pctMes) | igual_vira_mensal (valores iguais) |
--   acumulado_convertido (crescentes) | queda_vira_mensal (tem queda: acumulado não cai, então era mensal)
create or replace function public.fn_cronograma_regra(p_json jsonb)
returns text
language plpgsql
immutable
as $$
declare
  v_n       int;
  v_com     int;
  v_min     numeric;
  v_max     numeric;
  v_ant     numeric := null;
  v_cresce  boolean := true;
  v_val     numeric;
  r         record;
begin
  if p_json is null or jsonb_typeof(p_json) <> 'array' or jsonb_array_length(p_json) = 0 then
    return 'vazio';
  end if;
  v_n := jsonb_array_length(p_json);
  select count(*) into v_com from jsonb_array_elements(p_json) e(v) where e.v->>'pctMes' is not null;
  if v_com = v_n then
    return 'ja_mensal';
  end if;
  for r in select e.v, e.ord from jsonb_array_elements(p_json) with ordinality e(v, ord) order by e.ord loop
    v_val := coalesce((r.v->>'pctAcumulado')::numeric, 0);
    v_min := least(coalesce(v_min, v_val), v_val);
    v_max := greatest(coalesce(v_max, v_val), v_val);
    if v_ant is not null and v_val < v_ant then v_cresce := false; end if;
    v_ant := v_val;
  end loop;
  if v_n >= 2 and v_min = v_max then return 'igual_vira_mensal'; end if;
  if v_cresce then return 'acumulado_convertido'; end if;
  return 'queda_vira_mensal';
end;
$$;

-- Devolve o cronograma no formato novo: [{mes, pctMes, pctAcumulado}] (pctAcumulado = soma dos pctMes)
create or replace function public.fn_cronograma_normalizar(p_json jsonb)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_regra text := public.fn_cronograma_regra(p_json);
  v_out   jsonb := '[]'::jsonb;
  v_acum  numeric := 0;
  v_ant   numeric := 0;
  v_pct   numeric;
  v_val   numeric;
  r       record;
begin
  if v_regra = 'vazio' then
    return coalesce(p_json, '[]'::jsonb);
  end if;
  for r in select e.v, e.ord from jsonb_array_elements(p_json) with ordinality e(v, ord) order by e.ord loop
    v_val := coalesce((r.v->>'pctAcumulado')::numeric, 0);
    v_pct := case v_regra
               when 'ja_mensal'            then coalesce((r.v->>'pctMes')::numeric, 0)
               when 'acumulado_convertido' then v_val - v_ant
               else v_val                                   -- igual_vira_mensal, queda_vira_mensal
             end;
    v_ant  := v_val;
    v_acum := v_acum + v_pct;
    v_out  := v_out || jsonb_build_array(jsonb_build_object(
                'mes', r.ord, 'pctMes', round(v_pct, 2), 'pctAcumulado', round(v_acum, 2)));
  end loop;
  return v_out;
end;
$$;

-- % do mês para n meses: 'linear' = 100/n; 's' (curva S) = pesos sen(π·(i+0,5)/n) normalizados;
-- 'manual' devolve o linear como ponto de partida. 2 casas; o último mês absorve a diferença (soma = 100).
create or replace function public.fn_cronograma_gerar(p_n int, p_modo text default 'linear')
returns numeric[]
language plpgsql
immutable
as $$
declare
  v_pesos numeric[] := '{}';
  v_soma  numeric := 0;
  v_out   numeric[] := '{}';
  v_acum  numeric := 0;
  v_peso  numeric;
  v_pct   numeric;
  i       int;
begin
  if p_n is null or p_n < 1 then
    return '{}';
  end if;
  for i in 0 .. p_n - 1 loop
    v_peso  := case when p_modo = 's' then sin(pi() * (i + 0.5) / p_n)::numeric else 1 end;
    v_pesos := v_pesos || v_peso;
    v_soma  := v_soma + v_peso;
  end loop;
  for i in 1 .. p_n loop
    if i < p_n then
      v_pct  := round(100 * v_pesos[i] / v_soma, 2);
      v_acum := v_acum + v_pct;
    else
      v_pct := round(100 - v_acum, 2);
    end if;
    v_out := v_out || v_pct;
  end loop;
  return v_out;
end;
$$;

-- ── 4. Converte os cronogramas atuais (antes de ligar a trava) ────────────

drop table if exists _m06_convertidas;
create temp table _m06_convertidas (
  obra_id uuid, cliente text, regra text, antes text, depois text, soma numeric
);

with alvo as (
  select o.id, o.cliente, o.cronograma_financeiro as antes,
         public.fn_cronograma_regra(o.cronograma_financeiro) as regra
    from public.obras o
   where jsonb_typeof(o.cronograma_financeiro) = 'array'
     and jsonb_array_length(o.cronograma_financeiro) > 0
     and public.fn_cronograma_regra(o.cronograma_financeiro) <> 'ja_mensal'
),
upd as (
  update public.obras o
     set cronograma_financeiro = public.fn_cronograma_normalizar(a.antes)
    from alvo a
   where o.id = a.id
  returning o.id, o.cronograma_financeiro as depois
)
insert into _m06_convertidas
select a.id, a.cliente, a.regra,
       (select string_agg(e.v->>'pctAcumulado', ',' order by e.ord) from jsonb_array_elements(a.antes) with ordinality e(v, ord)),
       (select string_agg(e.v->>'pctMes', ',' order by e.ord) from jsonb_array_elements(u.depois) with ordinality e(v, ord)),
       (select sum((e.v->>'pctMes')::numeric) from jsonb_array_elements(u.depois) e(v))
  from upd u
  join alvo a on a.id = u.id;

-- ── 5. Trava de soma 100% (só quando composição ou cronograma MUDAM) ──────

create or replace function public.trg_obra_validar_cronograma()
returns trigger
language plpgsql
as $$
declare
  v_soma numeric;
  v_n    int;
  v_com  int;
begin
  -- Composição de custos: incidências somam 100% (tolerância 0,05)
  if (tg_op = 'INSERT' or new.composicao_custos is distinct from old.composicao_custos)
     and jsonb_typeof(new.composicao_custos) = 'array'
     and jsonb_array_length(new.composicao_custos) > 0 then
    select coalesce(sum(coalesce((e.v->>'incidenciaPct')::numeric, 0)), 0) into v_soma
      from jsonb_array_elements(new.composicao_custos) e(v);
    if abs(v_soma - 100) > 0.05 then
      raise exception '%', 'A composição soma ' || public.fn_fmt_pct(v_soma) || '%; precisa fechar 100%.';
    end if;
  end if;

  -- Cronograma: % do mês soma 100% (tolerância 0,05) e % acumulado é recalculado.
  -- Só quando todos os itens já vêm em "% do mês"; o formato antigo (só pctAcumulado) passa sem validação.
  if (tg_op = 'INSERT' or new.cronograma_financeiro is distinct from old.cronograma_financeiro)
     and jsonb_typeof(new.cronograma_financeiro) = 'array'
     and jsonb_array_length(new.cronograma_financeiro) > 0 then
    v_n := jsonb_array_length(new.cronograma_financeiro);
    select count(*) into v_com from jsonb_array_elements(new.cronograma_financeiro) e(v) where e.v->>'pctMes' is not null;
    if v_com = v_n then
      select coalesce(sum((e.v->>'pctMes')::numeric), 0) into v_soma
        from jsonb_array_elements(new.cronograma_financeiro) e(v);
      if abs(v_soma - 100) > 0.05 then
        raise exception '%', 'Os meses do cronograma somam ' || public.fn_fmt_pct(v_soma) || '%; precisam fechar 100%.';
      end if;
      new.cronograma_financeiro := public.fn_cronograma_normalizar(new.cronograma_financeiro);
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_obra_validar_cronograma on public.obras;
create trigger trg_obra_validar_cronograma
  before insert or update of composicao_custos, cronograma_financeiro on public.obras
  for each row execute function public.trg_obra_validar_cronograma();

-- ── 6. Views ──────────────────────────────────────────────────────────────

-- Parâmetros e totais da obra (uma linha por obra)
create or replace view public.vw_obra_cronograma_base with (security_invoker = true) as
select o.workspace_id,
       o.id                                                       as obra_id,
       o.cliente,
       o.valor_venda,
       (coalesce(o.lucro_previsto_pct, 0) = 0)                    as lucro_vazio,
       round(coalesce(o.valor_venda, 0) * coalesce(o.lucro_previsto_pct, 0) / 100, 2) as lucro_previsto,
       round(coalesce(o.valor_venda, 0) - coalesce(o.valor_venda, 0) * coalesce(o.lucro_previsto_pct, 0) / 100, 2) as custo_maximo,
       ci.soma                                                    as soma_incidencias,
       (ci.qtd = 0)                                               as composicao_vazia,
       case when ci.qtd > 0 then round(
              (coalesce(o.valor_venda, 0) - coalesce(o.valor_venda, 0) * coalesce(o.lucro_previsto_pct, 0) / 100)
              * ci.soma / 100, 2) end                             as custo_orcado,
       o.cronograma_atraso_meses::int                             as atraso,
       o.cronograma_modo                                          as modo,
       coalesce(case when jsonb_typeof(o.cronograma_financeiro) = 'array'
                     then jsonb_array_length(o.cronograma_financeiro) end, 0) as qtd_meses,
       m.ref_inicio,
       m.origem
  from public.obras o
 cross join lateral (
   select count(*)::int as qtd,
          coalesce(sum((e.v->>'incidenciaPct')::numeric), 0) as soma
     from jsonb_array_elements(case when jsonb_typeof(o.composicao_custos) = 'array'
                                    then o.composicao_custos else '[]'::jsonb end) e(v)
 ) ci
 cross join lateral (
   -- data_assinatura é TEXT no banco (migration 006): só vale se estiver no formato AAAA-MM-DD
   select case when a.d is not null
               then (date_trunc('month', a.d::timestamp) + interval '1 month')::date
               when x.d is not null then date_trunc('month', x.d::timestamp)::date end as ref_inicio,
          case when a.d is not null then 'assinatura'
               when x.d is not null then 'execucao' end              as origem
     from (select case when btrim(o.data_assinatura) ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
                       then btrim(o.data_assinatura)::date end as d) a,
          (select min((h.entrou_em at time zone 'America/Fortaleza')::date) as d
             from public.obra_etapa_historico h
            where h.obra_id = o.id and h.etapa = 'execucao' and h.data_confirmada) x
 ) m
 where o.workspace_id is not null;

-- Mês a mês: % do mês e acumulado, entrada e saída previstas, saldo do mês e acumulado.
-- Os meses extras do atraso ("só recebe") entram no fim.
create or replace view public.vw_obra_cronograma_calc with (security_invoker = true) as
with base as (
  select * from public.vw_obra_cronograma_base where qtd_meses > 0
),
elem as (
  select o.id as obra_id, e.ord::int as idx,
         e.v->>'pctMes' as pm,
         (e.v->>'pctAcumulado')::numeric as acum
    from public.obras o,
         jsonb_array_elements(o.cronograma_financeiro) with ordinality e(v, ord)
   where jsonb_typeof(o.cronograma_financeiro) = 'array'
),
pm as (
  select obra_id, idx,
         -- formato antigo (só pctAcumulado): lê a diferença para o mês anterior
         coalesce(pm::numeric,
                  greatest(coalesce(acum, 0) - coalesce(lag(acum) over (partition by obra_id order by idx), 0), 0)) as pct_mes
    from elem
),
linhas as (
  select b.workspace_id, b.obra_id, g.idx as mes_idx,
         case when b.ref_inicio is not null
              then (b.ref_inicio + ((g.idx - 1) * interval '1 month'))::date end as mes_ref,
         (g.idx > b.qtd_meses)                                       as so_recebe,
         coalesce(p.pct_mes, 0)                                      as pct_mes,
         case when b.custo_orcado is not null
              then round(coalesce(p.pct_mes, 0) * b.custo_orcado / 100, 2) end as saida_prevista,
         case when b.valor_venda is not null
              then round(coalesce(pe.pct_mes, 0) * b.valor_venda / 100, 2) end as entrada_prevista
    from base b
   cross join lateral generate_series(1, b.qtd_meses + b.atraso) g(idx)
    left join pm p  on p.obra_id = b.obra_id and p.idx = g.idx
    left join pm pe on pe.obra_id = b.obra_id and pe.idx = g.idx - b.atraso
)
select l.workspace_id, l.obra_id, l.mes_idx, l.mes_ref, l.so_recebe, l.pct_mes,
       sum(l.pct_mes) over w                                         as pct_acumulado,
       l.entrada_prevista,
       l.saida_prevista,
       l.entrada_prevista - l.saida_prevista                         as saldo_mes,
       sum(l.entrada_prevista - l.saida_prevista) over w             as saldo_acumulado
  from linhas l
window w as (partition by l.obra_id order by l.mes_idx);

-- Indicadores da obra: capital de giro, mês mais apertado e lucro no fim
create or replace view public.vw_obra_cronograma_resumo with (security_invoker = true) as
select b.workspace_id, b.obra_id, b.cliente, b.valor_venda,
       b.lucro_vazio, b.lucro_previsto, b.custo_maximo,
       b.soma_incidencias, b.composicao_vazia, b.custo_orcado,
       b.atraso, b.modo, b.qtd_meses, b.ref_inicio, b.origem,
       s.soma_pct_meses,
       case when s.tem_saldo then greatest(-s.min_saldo, 0) end      as capital_giro,
       s.mes_apertado_idx,
       s.mes_apertado_ref,
       s.lucro_fim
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
-- Esperado para a CONCRETIZE ENGENHARIA (1 linha), com os dados de 29/12/2026:
--   colunas_novas = 2, config_em_branco = 1, funcoes = 3, gatilho = true, views = 3,
--   obras_com_cronograma = 1, convertidas = 1,
--   lista_convertidas = Ana Clara [igual_vira_mensal]: acumulado 20,20,20,20,20 → mensal 20.00,20.00,20.00,20.00,20.00 (soma 100.00%)
--   (rodando de novo, convertidas = 0 e a lista vem "(nenhuma)")

select w.nome as workspace,
       (select count(*) from information_schema.columns
         where table_schema = 'public' and table_name = 'obras'
           and column_name in ('cronograma_atraso_meses', 'cronograma_modo'))                   as colunas_novas,
       (select count(*) from public.configuracoes c
         where c.workspace_id = w.id and c.chave = 'pp_atraso_cronograma' and c.valor is null)  as config_em_branco,
       (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
         where n.nspname = 'public'
           and p.proname in ('fn_cronograma_regra', 'fn_cronograma_normalizar', 'fn_cronograma_gerar')) as funcoes,
       exists (select 1 from pg_trigger t where t.tgname = 'trg_obra_validar_cronograma' and not t.tgisinternal) as gatilho,
       (select count(*) from information_schema.views
         where table_schema = 'public'
           and table_name in ('vw_obra_cronograma_base', 'vw_obra_cronograma_calc', 'vw_obra_cronograma_resumo')) as views,
       (select count(*) from public.obras o
         where o.workspace_id = w.id and jsonb_typeof(o.cronograma_financeiro) = 'array'
           and jsonb_array_length(o.cronograma_financeiro) > 0)                                 as obras_com_cronograma,
       (select count(*) from _m06_convertidas c join public.obras o on o.id = c.obra_id
         where o.workspace_id = w.id)                                                           as convertidas,
       coalesce((select string_agg(c.cliente || ' [' || c.regra || ']: acumulado ' || c.antes
                                   || ' → mensal ' || c.depois || ' (soma ' || c.soma || '%)', ' ; ')
                   from _m06_convertidas c join public.obras o on o.id = c.obra_id
                  where o.workspace_id = w.id), '(nenhuma)')                                    as lista_convertidas
  from public.workspaces w
 where w.nome = 'CONCRETIZE ENGENHARIA';

-- ── ROLLBACK (comentado) ──────────────────────────────────────────────────
-- drop view if exists public.vw_obra_cronograma_resumo, public.vw_obra_cronograma_calc, public.vw_obra_cronograma_base;
-- drop trigger if exists trg_obra_validar_cronograma on public.obras;
-- drop function if exists public.trg_obra_validar_cronograma();
-- drop function if exists public.fn_cronograma_gerar(int, text), public.fn_cronograma_normalizar(jsonb), public.fn_cronograma_regra(jsonb);
-- drop trigger if exists workspaces_seed_cronograma on public.workspaces;
-- drop function if exists public.trigger_seed_cronograma_padrao(), public.seed_cronograma_padrao(uuid);
-- delete from public.configuracoes where chave = 'pp_atraso_cronograma';
-- alter table public.obras drop column if exists cronograma_atraso_meses, drop column if exists cronograma_modo;
-- (a conversão do JSON não é desfeita aqui: o backup pre-073 guarda o formato antigo)
