-- Testes da M02c (migration 065): pausar/encerrar/reativar LEAD e data de início da obra.
-- Rodar no SQL Editor DEPOIS de aplicar a 065.
--
-- NÃO GRAVA NADA: tudo roda dentro de um bloco que termina num erro de
-- propósito ("TESTES M02c OK ..."), o que desfaz tudo. Se algum teste falhar, o
-- erro começa com "FALHOU". O resultado aparece como mensagem de erro.
--
-- Usa o dono do primeiro workspace como usuário (precisa ter permissão em Comercial
-- e em Obras). Cria um lead e uma obra de teste dentro do bloco (some no rollback).

do $$
declare
  v_ws    uuid;
  v_user  uuid;
  l1 uuid; l_env uuid; l_novo uuid; o_t uuid;
  m_pausa bigint; m_enc bigint;
  r       jsonb;
  n       int;
  ok      boolean;
  v_lead  public.leads%rowtype;
  q       timestamptz;
  relato  text := '';
begin
  select w.id, w.owner_id into v_ws, v_user from public.workspaces w order by w.created_at limit 1;
  if v_user is null then
    raise exception 'FALHOU: o workspace não tem owner_id; informe um usuário no teste.';
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_user::text, true);

  select id into m_pausa from public.motivos_retorno where workspace_id = v_ws and contexto = 'pausa' and ativo order by id limit 1;
  select id into m_enc   from public.motivos_retorno where workspace_id = v_ws and contexto = 'encerramento' and ativo order by id limit 1;
  if m_pausa is null or m_enc is null then
    raise exception 'FALHOU: faltam motivos de pausa/encerramento para o teste.';
  end if;

  -- lead de teste (ativo, em Reunião) e um lead já enviado para Obras
  insert into public.leads (workspace_id, nome, cpf, telefone, cidade, etapa)
  values (v_ws, 'LEAD TESTE M02c', '111.222.333-44', '(99) 99999-1111', 'Cidade Teste', 'reuniao')
  returning id into l1;
  insert into public.leads (workspace_id, nome, etapa, enviado_para_obras)
  values (v_ws, 'LEAD TESTE ENVIADO', 'aprovada', true)
  returning id into l_env;

  -- T1: pausar exige motivo; não pausa lead já enviado para Obras
  ok := false;
  begin perform public.fn_pausar_lead(l1, null, 'x', null); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T1: pausou sem motivo'; end if;
  ok := false;
  begin perform public.fn_pausar_lead(l_env, m_pausa, null, null); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T1: pausou um lead que já foi para Obras'; end if;
  relato := relato || 'T1 ok; ';

  -- T2: pausar mantém a etapa, grava motivo e "desde", registra no histórico e não pausa duas vezes
  perform public.fn_pausar_lead(l1, m_pausa, 'aguardando documentos', public.hoje_br() + 10, public.hoje_br() - 2);
  select * into v_lead from public.leads where id = l1;
  if v_lead.etapa <> 'reuniao' or not v_lead.pausada or v_lead.motivo_pausa_id is distinct from m_pausa
     or (v_lead.pausada_desde at time zone 'America/Fortaleza')::date is distinct from public.hoje_br() - 2 then
    raise exception 'FALHOU T2: estado do lead depois de pausar está errado';
  end if;
  select count(*) into n from public.historico where lead_id = l1 and acao like 'pausou o processo%';
  if n <> 1 then raise exception 'FALHOU T2: a pausa não foi para o histórico'; end if;
  ok := false;
  begin perform public.fn_pausar_lead(l1, m_pausa, null, null); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T2: pausou um lead já pausado'; end if;
  relato := relato || 'T2 ok; ';

  -- T3: início da pausa no futuro e previsão no passado são recusados; prorrogar atualiza
  perform public.fn_retomar_lead(l1);
  ok := false;
  begin perform public.fn_pausar_lead(l1, m_pausa, null, null, public.hoje_br() + 1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T3: aceitou início de pausa no futuro'; end if;
  ok := false;
  begin perform public.fn_pausar_lead(l1, m_pausa, null, public.hoje_br() - 1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T3: aceitou previsão no passado'; end if;
  perform public.fn_pausar_lead(l1, m_pausa, null, public.hoje_br() + 5);
  ok := false;
  begin perform public.fn_prorrogar_pausa_lead(l1, public.hoje_br() - 1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T3: prorrogou para o passado'; end if;
  perform public.fn_prorrogar_pausa_lead(l1, public.hoje_br() + 30);
  if (select previsao_retomada from public.leads where id = l1) is distinct from public.hoje_br() + 30 then
    raise exception 'FALHOU T3: prorrogar não atualizou a previsão';
  end if;
  relato := relato || 'T3 ok; ';

  -- T4: retomar limpa os campos da pausa e não retoma lead que não está pausado
  perform public.fn_retomar_lead(l1);
  select * into v_lead from public.leads where id = l1;
  if v_lead.pausada or v_lead.pausada_desde is not null or v_lead.motivo_pausa_id is not null
     or v_lead.previsao_retomada is not null or v_lead.detalhe_pausa is not null then
    raise exception 'FALHOU T4: campos da pausa não foram limpos';
  end if;
  ok := false;
  begin perform public.fn_retomar_lead(l1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T4: retomou um lead que não estava pausado'; end if;
  relato := relato || 'T4 ok; ';

  -- T5: encerrar. Cancelado sem lembrete; lembrete só 3/6/12; exige motivo; não encerra lead enviado
  ok := false;
  begin perform public.fn_encerrar_lead(l1, 'cancelado', m_enc, null, 6); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T5: aceitou lembrete em lead cancelado'; end if;
  ok := false;
  begin perform public.fn_encerrar_lead(l1, 'desistiu', m_enc, null, 5); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T5: aceitou lembrete de 5 meses'; end if;
  ok := false;
  begin perform public.fn_encerrar_lead(l1, 'desistiu', null, null, 6); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T5: encerrou sem motivo'; end if;
  ok := false;
  begin perform public.fn_encerrar_lead(l1, 'desistiu', m_enc, null, null, public.hoje_br() + 1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T5: aceitou encerramento no futuro'; end if;
  ok := false;
  begin perform public.fn_encerrar_lead(l_env, 'desistiu', m_enc, null, 6); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T5: encerrou um lead que já foi para Obras'; end if;
  perform public.fn_pausar_lead(l1, m_pausa, null, null);
  perform public.fn_encerrar_lead(l1, 'desistiu', m_enc, 'detalhe de teste', 6, public.hoje_br() - 4);
  select * into v_lead from public.leads where id = l1;
  if not v_lead.encerrada or v_lead.encerramento_tipo <> 'desistiu' or v_lead.etapa_guardada <> 'reuniao'
     or v_lead.pausada or v_lead.etapa <> 'reuniao'
     or (v_lead.encerrada_em at time zone 'America/Fortaleza')::date is distinct from public.hoje_br() - 4
     or v_lead.lembrar_em is distinct from (public.hoje_br() + interval '6 months')::date then
    raise exception 'FALHOU T5: estado do lead depois de encerrar está errado';
  end if;
  ok := false;
  begin perform public.fn_pausar_lead(l1, m_pausa, null, null); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T5: pausou um lead encerrado'; end if;
  ok := false;
  begin update public.leads set etapa = 'analise' where id = l1; exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T5: mudou a etapa de um lead encerrado'; end if;
  select count(*) into n from public.vw_leads_encerrados_por_motivo where tipo = 'desistiu' and leads >= 1;
  if n < 1 then raise exception 'FALHOU T5: o lead não apareceu em "perdidos por motivo"'; end if;
  relato := relato || 'T5 ok; ';

  -- T6: reativar exige CPF, abre lead novo em Simulação copiando o cadastro e é idempotente
  update public.leads set cpf = null where id = l1;
  ok := false;
  begin perform public.fn_reativar_lead(l1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T6: reativou sem CPF'; end if;
  update public.leads set cpf = '111.222.333-44' where id = l1;
  r := public.fn_reativar_lead(l1);
  l_novo := (r->>'lead_id')::uuid;
  select count(*) into n from public.leads
   where id = l_novo and etapa = 'simulacao' and cpf = '111.222.333-44' and nome = 'LEAD TESTE M02c'
     and telefone = '(99) 99999-1111' and workspace_id = v_ws and not encerrada and not pausada;
  if n <> 1 then raise exception 'FALHOU T6: o lead novo não foi criado em Simulação com o cadastro copiado'; end if;
  select count(*) into n from public.lead_log where lead_id = l_novo and etapa = 'simulacao';
  if n <> 1 then raise exception 'FALHOU T6: faltou o log do lead novo'; end if;
  if (select reativado_lead_id from public.leads where id = l1) is distinct from l_novo then
    raise exception 'FALHOU T6: o lead encerrado não aponta para o novo';
  end if;
  if not (public.fn_reativar_lead(l1)->>'ja_reativada')::boolean then
    raise exception 'FALHOU T6: reativar de novo deveria devolver o mesmo lead';
  end if;
  ok := false;
  begin perform public.fn_reativar_lead(l_novo); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T6: reativou um lead que não está encerrado'; end if;
  relato := relato || 'T6 ok; ';

  -- T7: obra criada sem informar a etapa nasce em Projeto
  insert into public.obras (workspace_id, cliente) values (v_ws, 'OBRA TESTE M02c') returning id into o_t;
  if (select etapa from public.obras where id = o_t) <> 'projeto' then
    raise exception 'FALHOU T7: obra nova deveria nascer em projeto, nasceu em %', (select etapa from public.obras where id = o_t);
  end if;
  relato := relato || 'T7 ok; ';

  -- T8: "aconteceu em" na etapa inicial: só na criação, passado ou hoje, vira o início da passagem
  ok := false;
  begin perform public.fn_definir_inicio_obra(o_t, public.hoje_br() + 1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T8: aceitou data futura'; end if;
  ok := false;
  begin perform public.fn_definir_inicio_obra(o_t, null); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T8: aceitou data em branco'; end if;
  perform public.fn_definir_inicio_obra(o_t, public.hoje_br() - 7);
  select entrou_em into q from public.obra_etapa_historico where obra_id = o_t and saiu_em is null;
  if (q at time zone 'America/Fortaleza')::date is distinct from public.hoje_br() - 7 then
    raise exception 'FALHOU T8: a passagem inicial deveria começar em hoje - 7, começou em %', q;
  end if;
  perform public.fn_mudar_etapa_obra(o_t, 'licencas');
  ok := false;
  begin perform public.fn_definir_inicio_obra(o_t, public.hoje_br() - 1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T8: aceitou mudar a data de início depois de a obra mudar de etapa'; end if;
  relato := relato || 'T8 ok; ';

  -- T9: a 065 não mexeu em nenhum lead existente (todos continuam ativos)
  select count(*) into n from public.leads
   where workspace_id = v_ws and (pausada or encerrada) and id not in (l1, l_env, l_novo);
  if n <> 0 then raise exception 'FALHOU T9: há % lead(s) existente(s) pausado(s)/encerrado(s) que não eram do teste', n; end if;
  relato := relato || 'T9 ok; ';

  raise exception 'TESTES M02c OK (nada foi gravado): %', relato;
end;
$$;
