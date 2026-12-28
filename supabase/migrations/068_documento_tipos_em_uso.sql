-- 068: M03b — Tipo de documento em uso: desativar em vez de apagar
--
-- Decisão de 28/12/2026 (Bruno): dá para CRIAR tipos de documento pela tela (Configurações › Documentos).
-- Tipo que já tem documento (arquivo, "já tenho" ou link, ativo ou removido) NÃO pode ser apagado: só
-- desativado. O banco garante isso (gatilho), não só a tela.
--
--   fn_tipo_documento_em_uso(tipo)   diz se o tipo já tem documento (security definer: vale mesmo para
--                                    quem não tem permissão de ver documentos; limitada ao workspace)
--   trg_tipo_documento_em_uso        recusa apagar um tipo em uso, com mensagem em português
--
-- Esta migration não altera nenhum dado existente.
-- Idempotente: pode ser executada mais de uma vez sem duplicar nada.

create or replace function public.fn_tipo_documento_em_uso(p_tipo_id bigint)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_ws uuid := public.get_my_workspace_id();
  v_t  public.documento_tipos%rowtype;
begin
  if v_ws is null then
    return true;                       -- sem workspace: por segurança, considera em uso
  end if;
  select * into v_t from public.documento_tipos where id = p_tipo_id and workspace_id = v_ws;
  if not found then
    return false;
  end if;
  return exists (
    select 1 from public.documentos d
     where d.workspace_id = v_t.workspace_id
       and (d.tipo_id = v_t.id
            or (d.tipo_id is null and d.secao = v_t.secao and d.tipo_doc = v_t.slug))
  );
end;
$$;

revoke all on function public.fn_tipo_documento_em_uso(bigint) from public, anon;
grant execute on function public.fn_tipo_documento_em_uso(bigint) to authenticated, service_role;

create or replace function public.trg_tipo_documento_em_uso()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (
    select 1 from public.documentos d
     where d.workspace_id = old.workspace_id
       and (d.tipo_id = old.id
            or (d.tipo_id is null and d.secao = old.secao and d.tipo_doc = old.slug))
  ) then
    raise exception 'Este documento já tem arquivos ou marcações "já tenho": desative em vez de apagar.';
  end if;
  return old;
end;
$$;

drop trigger if exists documento_tipos_antes_de_apagar on public.documento_tipos;
create trigger documento_tipos_antes_de_apagar
  before delete on public.documento_tipos
  for each row execute function public.trg_tipo_documento_em_uso();

-- ── Conferência (é o resultado que aparece ao rodar) ──────────────────────
-- Esperado: funcao = true, gatilho = true, tipos_em_uso = 0 (ainda não há documentos da Concretize)

select exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                where n.nspname = 'public' and p.proname = 'fn_tipo_documento_em_uso') as funcao,
       exists (select 1 from pg_trigger where tgname = 'documento_tipos_antes_de_apagar') as gatilho,
       (select count(*) from public.documento_tipos t
         join public.workspaces w on w.id = t.workspace_id and w.nome = 'CONCRETIZE ENGENHARIA'
        where exists (select 1 from public.documentos d
                       where d.workspace_id = t.workspace_id
                         and (d.tipo_id = t.id or (d.tipo_id is null and d.secao = t.secao and d.tipo_doc = t.slug)))) as tipos_em_uso;

-- ── ROLLBACK (comentado) ──────────────────────────────────────────────────
-- drop trigger if exists documento_tipos_antes_de_apagar on public.documento_tipos;
-- drop function if exists public.trg_tipo_documento_em_uso();
-- drop function if exists public.fn_tipo_documento_em_uso(bigint);
