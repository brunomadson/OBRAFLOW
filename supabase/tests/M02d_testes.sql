-- Testes da M02d (migration 066): processo anterior, registro de criação do lead e lembretes.
-- Rodar no SQL Editor DEPOIS de aplicar a 066.
--
-- NÃO GRAVA NADA: tudo roda dentro de um bloco que termina num erro de
-- propósito ("TESTES M02d OK ..."), o que desfaz tudo. Se algum teste falhar, o
-- erro começa com "FALHOU". O resultado aparece como mensagem de erro.
--
-- Usa o dono do primeiro workspace como usuário. Cria um lead e uma obra de teste
-- dentro do bloco (somem no rollback).

do $$
declare
  v_ws    uuid;
  v_user  uuid;
  l1 uuid; l2 uuid; o1 uuid; l_ob uuid;
  m_enc   bigint;
  r       jsonb;
  n       int;
  relato  text := '';
begin
  select w.id, w.owner_id into v_ws, v_user from public.workspaces w order by w.created_at limit 1;
  if v_user is null then
    raise exception 'FALHOU: o workspace não tem owner_id; informe um usuário no teste.';
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_user::text, true);

  select id into m_enc from public.motivos_retorno where workspace_id = v_ws and contexto = 'encerramento' and ativo order by id limit 1;
  if m_enc is null then raise exception 'FALHOU: falta motivo de encerramento para o teste.'; end if;

  -- T1: todo lead criado grava "criou o Lead." (uma vez)
  insert into public.leads (workspace_id, nome, cpf, telefone, cidade, etapa)
  values (v_ws, 'LEAD TESTE M02d', '111.222.333-44', '(99) 99999-1111', 'Cidade Teste', 'reuniao')
  returning id into l1;
  select count(*) into n from public.historico where lead_id = l1 and tipo = 'lead' and acao = 'criou o Lead.';
  if n <> 1 then raise exception 'FALHOU T1: esperava 1 registro "criou o Lead.", achei %', n; end if;
  relato := relato || 'T1 ok; ';

  -- T2: reativar lead grava o vínculo com o processo anterior e o lead novo também tem "criou o Lead."
  perform public.fn_encerrar_lead(l1, 'desistiu', m_enc, null, 3);
  r := public.fn_reativar_lead(l1);
  l2 := (r->>'lead_id')::uuid;
  if (select lead_anterior_id from public.leads where id = l2) is distinct from l1 then
    raise exception 'FALHOU T2: o lead novo não aponta para o lead antigo (lead_anterior_id)';
  end if;
  if (select obra_anterior_id from public.leads where id = l2) is not null then
    raise exception 'FALHOU T2: obra_anterior_id deveria ficar vazio num lead reativado a partir de lead';
  end if;
  select count(*) into n from public.historico where lead_id = l2 and tipo = 'lead' and acao = 'criou o Lead.';
  if n <> 1 then raise exception 'FALHOU T2: o lead reativado deveria ter 1 "criou o Lead.", achei %', n; end if;
  select count(*) into n from public.historico where lead_id = l2 and acao like 'lead reaberto%';
  if n <> 1 then raise exception 'FALHOU T2: faltou o registro "lead reaberto"'; end if;
  relato := relato || 'T2 ok; ';

  -- T3: reativar obra grava obra_anterior_id no lead novo
  insert into public.obras (workspace_id, cliente, cpf) values (v_ws, 'OBRA TESTE M02d', '555.666.777-88') returning id into o1;
  perform public.fn_encerrar_obra(o1, 'desistiu', m_enc, null, 3);
  r := public.fn_reativar_obra(o1);
  l_ob := (r->>'lead_id')::uuid;
  if (select obra_anterior_id from public.leads where id = l_ob) is distinct from o1 then
    raise exception 'FALHOU T3: o lead novo não aponta para a obra antiga (obra_anterior_id)';
  end if;
  if (select lead_anterior_id from public.leads where id = l_ob) is not null then
    raise exception 'FALHOU T3: lead_anterior_id deveria ficar vazio num lead reativado a partir de obra';
  end if;
  select count(*) into n from public.historico where lead_id = l_ob and tipo = 'lead' and acao = 'criou o Lead.';
  if n <> 1 then raise exception 'FALHOU T3: o lead reativado da obra deveria ter 1 "criou o Lead.", achei %', n; end if;
  relato := relato || 'T3 ok; ';

  -- T4: lembrete "tentar de novo": só quem NÃO foi reativado e já chegou na data
  --     (l1 e o1 já foram reativados; cria um lead e uma obra encerrados que não foram)
  update public.leads set lembrar_em = public.hoje_br() - 1 where id = l1;          -- reativado: não entra
  update public.obras set lembrar_em = public.hoje_br() - 1 where id = o1;          -- reativada: não entra
  select count(*) into n from public.vw_lembretes_tentar_de_novo where registro_id in (l1, o1);
  if n <> 0 then raise exception 'FALHOU T4: lembrete apareceu para quem já foi reativado'; end if;
  insert into public.leads (workspace_id, nome, cpf, etapa) values (v_ws, 'LEAD TESTE M02d B', '999.888.777-66', 'leads') returning id into l1;
  perform public.fn_encerrar_lead(l1, 'desistiu', m_enc, null, 3);
  select count(*) into n from public.vw_lembretes_tentar_de_novo where registro_id = l1;
  if n <> 0 then raise exception 'FALHOU T4: lembrete apareceu antes da data'; end if;
  update public.leads set lembrar_em = public.hoje_br() - 1 where id = l1;
  select count(*) into n from public.vw_lembretes_tentar_de_novo where registro_id = l1 and origem = 'lead';
  if n <> 1 then raise exception 'FALHOU T4: o lembrete deveria aparecer na data, achei %', n; end if;
  perform public.fn_reativar_lead(l1);
  select count(*) into n from public.vw_lembretes_tentar_de_novo where registro_id = l1;
  if n <> 0 then raise exception 'FALHOU T4: o lembrete deveria sumir depois de reativar'; end if;
  relato := relato || 'T4 ok; ';

  -- T5: nenhum lead do workspace ficou sem o registro de criação
  select count(*) into n from public.leads l
   where l.workspace_id = v_ws
     and not exists (select 1 from public.historico h where h.lead_id = l.id and h.tipo = 'lead' and h.acao = 'criou o Lead.');
  if n <> 0 then raise exception 'FALHOU T5: % lead(s) sem o registro "criou o Lead."', n; end if;
  relato := relato || 'T5 ok; ';

  raise exception 'TESTES M02d OK (nada foi gravado): %', relato;
end;
$$;
