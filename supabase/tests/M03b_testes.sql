-- Testes da M03b (migration 068): criar tipo de documento novo; apagar só se não estiver em uso.
-- Rodar no SQL Editor DEPOIS de aplicar a 068.
--
-- NÃO GRAVA NADA: tudo roda dentro de um bloco que termina num erro de
-- propósito ("TESTES M03b OK ..."), o que desfaz tudo. Se algum teste falhar, o
-- erro começa com "FALHOU". O resultado aparece como mensagem de erro.

do $$
declare
  v_ws    uuid;
  v_user  uuid;
  l1 uuid; o1 uuid;
  t1 bigint; t2 bigint;
  n       int;
  ok      boolean;
  x       record;
  relato  text := '';
begin
  select w.id, w.owner_id into v_ws, v_user from public.workspaces w order by w.created_at limit 1;
  if v_user is null then
    raise exception 'FALHOU: o workspace não tem owner_id; informe um usuário no teste.';
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_user::text, true);

  -- T1: tipo novo, criado como a tela cria (nome, grupo, validade, etapa de aviso, município)
  insert into public.documento_tipos
    (workspace_id, grupo_slug, secao, slug, nome, ordem, obrigatorio, validade_dias, aviso_etapa_obra, somente_municipios)
  values (v_ws, 'engenharia', 'engenharia', 'teste_licenca_m03b', 'Licença de Teste', 99, true, 60, 'licencas', array['cidade teste'])
  returning id into t1;
  insert into public.documento_tipos
    (workspace_id, grupo_slug, secao, slug, nome, ordem, obrigatorio)
  values (v_ws, 'engenharia', 'engenharia', 'teste_sem_uso_m03b', 'Sem Uso de Teste', 100, false)
  returning id into t2;
  relato := relato || 'T1 ok; ';

  -- T2: o tipo novo aparece nas fichas e respeita município, validade e etapa de aviso
  insert into public.obras (workspace_id, cliente, cidade) values (v_ws, 'OBRA TESTE M03b', 'Cidade Teste') returning id into o1;
  select * into x from public.fn_docs_situacao(null, o1) where slug = 'teste_licenca_m03b';
  if x.nome is null or x.situacao <> 'faltando' or x.validade_dias <> 60 then
    raise exception 'FALHOU T2: o tipo novo deveria aparecer na obra de Cidade Teste, faltando e com 60 dias';
  end if;
  if not exists (select 1 from public.fn_docs_faltantes(null, o1, 'licencas') where nome = 'Licença de Teste') then
    raise exception 'FALHOU T2: deveria avisar ao entrar em Licenças';
  end if;
  update public.obras set cidade = 'Outra Cidade' where id = o1;
  if exists (select 1 from public.fn_docs_situacao(null, o1) where slug = 'teste_licenca_m03b') then
    raise exception 'FALHOU T2: o tipo só vale para o município configurado';
  end if;
  update public.obras set cidade = 'Cidade Teste' where id = o1;
  if exists (select 1 from public.fn_docs_faltantes(null, o1, 'entregue') where nome = 'Sem Uso de Teste') then
    raise exception 'FALHOU T2: tipo opcional não deveria avisar';
  end if;
  relato := relato || 'T2 ok; ';

  -- T3: o documento novo é ligado ao tipo novo e o tipo passa a estar "em uso"
  if public.fn_tipo_documento_em_uso(t1) then raise exception 'FALHOU T3: tipo sem documento não deveria estar em uso'; end if;
  insert into public.documentos (workspace_id, obra_id, secao, tipo_doc, nome_arquivo, storage_path, origem, emitido_em)
  values (v_ws, o1, 'engenharia', 'teste_licenca_m03b', 'Já tenho', '', 'marcado', public.hoje_br() - 5);
  select * into x from public.fn_docs_situacao(null, o1) where slug = 'teste_licenca_m03b';
  if x.situacao <> 'enviado' or x.vence_em is distinct from public.hoje_br() + 55 then
    raise exception 'FALHOU T3: tipo novo com validade de 60 dias emitido há 5 dias deveria vencer em 55 dias (%, %)', x.situacao, x.vence_em;
  end if;
  if not public.fn_tipo_documento_em_uso(t1) then raise exception 'FALHOU T3: tipo com documento deveria estar em uso'; end if;
  relato := relato || 'T3 ok; ';

  -- T4: tipo em uso NÃO pode ser apagado (só desativado); tipo sem uso pode
  ok := false;
  begin delete from public.documento_tipos where id = t1; exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T4: apagou um tipo que já tem documento'; end if;
  update public.documento_tipos set ativo = false where id = t1;
  if exists (select 1 from public.fn_docs_situacao(null, o1) where slug = 'teste_licenca_m03b') then
    raise exception 'FALHOU T4: tipo desativado não deveria aparecer na ficha';
  end if;
  delete from public.documento_tipos where id = t2;
  select count(*) into n from public.documento_tipos where id = t2;
  if n <> 0 then raise exception 'FALHOU T4: não apagou o tipo sem uso'; end if;
  relato := relato || 'T4 ok; ';

  -- T5: documento removido (ativo = false) também conta como "em uso" (o histórico fica íntegro)
  update public.documentos set ativo = false where tipo_id = t1;
  if not public.fn_tipo_documento_em_uso(t1) then raise exception 'FALHOU T5: documento removido também deveria contar como em uso'; end if;
  ok := false;
  begin delete from public.documento_tipos where id = t1; exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T5: apagou um tipo cujo documento foi removido'; end if;
  relato := relato || 'T5 ok; ';

  -- T6: nome repetido no mesmo grupo (mesma seção + código) é recusado
  ok := false;
  begin
    insert into public.documento_tipos (workspace_id, grupo_slug, secao, slug, nome, ordem)
    values (v_ws, 'engenharia', 'engenharia', 'art', 'ART de novo', 101);
  exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T6: aceitou código repetido na mesma seção'; end if;
  relato := relato || 'T6 ok; ';

  raise exception 'TESTES M03b OK (nada foi gravado): %', relato;
end;
$$;
