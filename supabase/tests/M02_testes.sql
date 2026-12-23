-- Testes da M02 (migrations 063 e 064). Rodar no SQL Editor DEPOIS de aplicar a 064.
--
-- NÃO GRAVA NADA: tudo roda dentro de um bloco que termina num erro de
-- propósito ("TESTES M02 OK ..."), o que desfaz tudo. Se algum teste falhar, o
-- erro começa com "FALHOU". O resultado aparece como mensagem de erro.
--
-- Usa o dono do primeiro workspace como usuário (precisa ter permissão em Obras
-- e no Comercial) e obras reais do workspace, que NÃO são alteradas (rollback).

do $$
declare
  v_ws    uuid;
  v_user  uuid;
  o1 uuid; o2 uuid; o3 uuid; o_ent uuid; o_m uuid; o14 uuid;
  q timestamptz; v_etapa_antes text; v_alvo text;
  m_pausa bigint; m_enc bigint; m_obra bigint;
  r       jsonb;
  n       int;
  ok      boolean;
  d       numeric;
  v_obra  public.obras%rowtype;
  relato  text := '';
begin
  select w.id, w.owner_id into v_ws, v_user from public.workspaces w order by w.created_at limit 1;
  if v_user is null then
    raise exception 'FALHOU: o workspace não tem owner_id; informe um usuário no teste.';
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_user::text, true);

  select id into o1 from public.obras where workspace_id = v_ws and etapa = 'projeto'
     and not pausada and not encerrada order by created_at, id limit 1;
  select id into o2 from public.obras where workspace_id = v_ws and etapa = 'execucao'
     and not pausada and not encerrada order by created_at, id limit 1;
  select id into o3 from public.obras where workspace_id = v_ws and etapa = 'licencas'
     and not pausada and not encerrada order by created_at, id limit 1;
  select id into o_ent from public.obras where workspace_id = v_ws and etapa = 'entregue' order by created_at, id limit 1;
  select id into m_pausa from public.motivos_retorno where workspace_id = v_ws and contexto = 'pausa' and nome = 'Pendência na Caixa';
  select id into m_enc   from public.motivos_retorno where workspace_id = v_ws and contexto = 'encerramento' and nome = 'Desistiu da compra';
  select id into m_obra  from public.motivos_retorno where workspace_id = v_ws and contexto = 'obra' and nome = 'Documentação pendente';
  if o1 is null or o2 is null or o_ent is null or m_pausa is null or m_enc is null or m_obra is null then
    raise exception 'FALHOU: faltam obras (projeto, execucao, entregue) ou motivos para o teste.';
  end if;
  if o3 is null then o3 := o1; end if;

  -- T0: as 4 obras de Stand By foram convertidas (1 pausada, 3 desistências); nenhuma ficou em stand_by
  select count(*) into n from public.obras where workspace_id = v_ws and etapa = 'stand_by';
  if n <> 0 then raise exception 'FALHOU T0: ainda há % obra(s) em stand_by', n; end if;
  select count(*) into n from public.obras where workspace_id = v_ws and pausada;
  if n < 1 then raise exception 'FALHOU T0: esperava ao menos 1 obra pausada (Maria Sibelle), achei %', n; end if;
  select count(*) into n from public.obras where workspace_id = v_ws and encerrada and encerramento_tipo = 'desistiu'
     and etapa_guardada is not null;
  if n < 3 then raise exception 'FALHOU T0: esperava ao menos 3 desistências com etapa guardada, achei %', n; end if;
  relato := relato || 'T0 ok; ';

  -- T1: pausar exige motivo
  ok := false;
  begin perform public.fn_pausar_obra(o1, null, 'x', null); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T1: pausou sem motivo'; end if;
  relato := relato || 'T1 ok; ';

  -- T2: pausar mantém a etapa, abre a pausa e não deixa pausar duas vezes
  r := public.fn_pausar_obra(o1, m_pausa, 'aguardando a Caixa', public.hoje_br() + 10);
  select * into v_obra from public.obras where id = o1;
  if v_obra.etapa <> 'projeto' or not v_obra.pausada or v_obra.pausada_desde is null
     or v_obra.motivo_pausa_id is distinct from m_pausa then
    raise exception 'FALHOU T2: estado da obra depois de pausar está errado';
  end if;
  select count(*) into n from public.obra_pausas where obra_id = o1 and fim is null and motivo_id = m_pausa;
  if n <> 1 then raise exception 'FALHOU T2: a pausa aberta não foi registrada em obra_pausas'; end if;
  ok := false;
  begin perform public.fn_pausar_obra(o1, m_pausa, null, null); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T2: pausou uma obra já pausada'; end if;
  relato := relato || 'T2 ok; ';

  -- T3: previsão no passado é recusada; prorrogar atualiza a obra e a pausa
  ok := false;
  begin perform public.fn_prorrogar_pausa(o1, public.hoje_br() - 1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T3: aceitou previsão no passado'; end if;
  perform public.fn_prorrogar_pausa(o1, public.hoje_br() + 30);
  select count(*) into n from public.obra_pausas where obra_id = o1 and fim is null and previsao_retomada = public.hoje_br() + 30;
  if n <> 1 then raise exception 'FALHOU T3: prorrogar não atualizou a pausa'; end if;
  relato := relato || 'T3 ok; ';

  -- T4: tempo na etapa desconta o tempo pausado (10 dias na etapa, 4 deles pausada = 6)
  update public.obra_etapa_historico set entrou_em = now() - interval '10 days' where obra_id = o1 and saiu_em is null;
  update public.obra_pausas set inicio = now() - interval '4 days' where obra_id = o1 and fim is null;
  select dias into d from public.vw_obra_tempo_etapa where obra_id = o1 and etapa = 'projeto';
  if d <> 6 then raise exception 'FALHOU T4: esperava 6 dias (10 - 4 de pausa), achei %', d; end if;
  if (select situacao from public.vw_obra_status where obra_id = o1) <> 'pausada' then
    raise exception 'FALHOU T4: a situação da obra pausada deveria ser "pausada"';
  end if;
  relato := relato || 'T4 ok; ';

  -- T5: retomar limpa os campos e fecha a pausa (que fica guardada)
  perform public.fn_retomar_obra(o1);
  select * into v_obra from public.obras where id = o1;
  if v_obra.pausada or v_obra.pausada_desde is not null or v_obra.motivo_pausa_id is not null
     or v_obra.previsao_retomada is not null then
    raise exception 'FALHOU T5: campos da pausa não foram limpos';
  end if;
  select count(*) into n from public.obra_pausas where obra_id = o1 and fim is not null and motivo_id = m_pausa;
  if n <> 1 then raise exception 'FALHOU T5: a pausa não foi fechada/guardada'; end if;
  ok := false;
  begin perform public.fn_retomar_obra(o1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T5: retomou uma obra que não estava pausada'; end if;
  relato := relato || 'T5 ok; ';

  -- T6: botão antigo "Stand By" (grava etapa = stand_by) vira pausa na mesma etapa
  update public.obras set etapa = 'stand_by' where id = o2;
  select * into v_obra from public.obras where id = o2;
  if v_obra.etapa <> 'execucao' or not v_obra.pausada then
    raise exception 'FALHOU T6: o Stand By antigo deveria virar pausa em execucao (etapa=%, pausada=%)', v_obra.etapa, v_obra.pausada;
  end if;
  perform public.fn_retomar_obra(o2);
  relato := relato || 'T6 ok; ';

  -- T7: mudar etapa por função: voltar (retorno, com motivo) e avançar; só 1 passagem aberta
  r := public.fn_mudar_etapa_obra(o2, 'conformidade', m_obra, 'faltou um documento');
  if r->>'direcao' <> 'retorno' then raise exception 'FALHOU T7: voltar de execucao para conformidade deveria ser retorno, veio %', r->>'direcao'; end if;
  select count(*) into n from public.obra_etapa_historico where obra_id = o2 and etapa = 'conformidade'
     and direcao = 'retorno' and motivo_id = m_obra and observacao = 'faltou um documento' and saiu_em is null;
  if n <> 1 then raise exception 'FALHOU T7: a passagem de retorno não guardou motivo/observação'; end if;
  r := public.fn_mudar_etapa_obra(o2, 'execucao');
  if r->>'direcao' <> 'avanco' then raise exception 'FALHOU T7: o avanço deveria ser avanco'; end if;
  select count(*) into n from public.obra_etapa_historico where obra_id = o2 and saiu_em is null;
  if n <> 1 then raise exception 'FALHOU T7: deveria haver exatamente 1 passagem aberta, achei %', n; end if;
  ok := false;
  begin perform public.fn_mudar_etapa_obra(o2, 'etapa_que_nao_existe'); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T7: aceitou uma etapa que não existe'; end if;
  relato := relato || 'T7 ok; ';

  -- T8: quem ainda grava a etapa direto (telas antigas) também gera histórico
  update public.obras set etapa = 'contrato' where id = o3 and etapa <> 'contrato';
  if o3 <> o1 then
    select count(*) into n from public.obra_etapa_historico where obra_id = o3 and etapa = 'contrato' and saiu_em is null;
    if n <> 1 then raise exception 'FALHOU T8: mudança direta de etapa não gerou histórico'; end if;
  end if;
  relato := relato || 'T8 ok; ';

  -- T9: Entregue exige a data da entrega (não futura, não anterior ao início da obra);
  --     tela antiga gravando a etapa direto deixa a data em BRANCO; sair de Entregue limpa a data
  update public.obras set data_entrega = null, data_inicio = public.hoje_br() - 30 where id = o2;
  ok := false;
  begin perform public.fn_mudar_etapa_obra(o2, 'entregue'); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T9: mudou para Entregue sem informar a data da entrega'; end if;
  ok := false;
  begin perform public.fn_mudar_etapa_obra(o2, 'entregue', null, null, false, public.hoje_br() + 1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T9: aceitou data de entrega futura'; end if;
  ok := false;
  begin perform public.fn_mudar_etapa_obra(o2, 'entregue', null, null, false, public.hoje_br() - 31); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T9: aceitou data de entrega anterior à data de início da obra'; end if;
  ok := false;
  begin perform public.fn_mudar_etapa_obra(o2, 'conformidade', null, null, false, public.hoje_br()); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T9: aceitou data de entrega em etapa que não é Entregue'; end if;
  perform public.fn_mudar_etapa_obra(o2, 'entregue', null, null, false, public.hoje_br() - 3);
  if (select data_entrega from public.obras where id = o2) is distinct from public.hoje_br() - 3 then
    raise exception 'FALHOU T9: data_entrega deveria ser a informada (hoje - 3)';
  end if;
  perform public.fn_mudar_etapa_obra(o2, 'execucao');
  if (select data_entrega from public.obras where id = o2) is not null then
    raise exception 'FALHOU T9: sair de Entregue deveria limpar a data de entrega';
  end if;
  update public.obras set etapa = 'entregue' where id = o2;          -- tela antiga: grava direto
  if (select data_entrega from public.obras where id = o2) is not null then
    raise exception 'FALHOU T9: a tela antiga não deveria receber data de entrega automática';
  end if;
  if not exists (select 1 from public.vw_obra_cadastro_incompleto where obra_id = o2 and 'data de entrega' = any(faltando)) then
    raise exception 'FALHOU T9: a obra sem data de entrega deveria estar na lista de pendências';
  end if;
  relato := relato || 'T9 ok; ';

  -- T10: encerrar. Cancelado não tem lembrete; lembrete só 3/6/12 meses; entregue não encerra
  ok := false;
  begin perform public.fn_encerrar_obra(o1, 'cancelado', m_enc, null, 6); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T10: aceitou lembrete em obra cancelada'; end if;
  ok := false;
  begin perform public.fn_encerrar_obra(o1, 'desistiu', m_enc, null, 5); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T10: aceitou lembrete de 5 meses'; end if;
  ok := false;
  begin perform public.fn_encerrar_obra(o1, 'desistiu', null, null, 6); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T10: encerrou sem motivo'; end if;
  ok := false;
  begin perform public.fn_encerrar_obra(o_ent, 'desistiu', m_enc, null, 6); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T10: encerrou uma obra entregue'; end if;
  perform public.fn_pausar_obra(o1, m_pausa, null, null);
  perform public.fn_encerrar_obra(o1, 'desistiu', m_enc, 'detalhe de teste', 6);
  select * into v_obra from public.obras where id = o1;
  if not v_obra.encerrada or v_obra.encerramento_tipo <> 'desistiu' or v_obra.etapa_guardada <> v_obra.etapa
     or v_obra.pausada or v_obra.encerrada_em is null
     or v_obra.lembrar_em is distinct from (public.hoje_br() + interval '6 months')::date then
    raise exception 'FALHOU T10: estado da obra depois de encerrar está errado';
  end if;
  select count(*) into n from public.obra_pausas where obra_id = o1 and fim is null;
  if n <> 0 then raise exception 'FALHOU T10: encerrar deveria fechar a pausa aberta'; end if;
  ok := false;
  begin perform public.fn_mudar_etapa_obra(o1, 'licencas'); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T10: mudou a etapa de uma obra encerrada'; end if;
  if (select situacao from public.vw_obra_status where obra_id = o1) <> 'encerrada' then
    raise exception 'FALHOU T10: a situação deveria ser "encerrada"';
  end if;
  select count(*) into n from public.vw_encerradas_por_motivo where motivo = 'Desistiu da compra' and tipo = 'desistiu';
  if n < 1 then raise exception 'FALHOU T10: a obra não apareceu em "perdidos por motivo"'; end if;
  relato := relato || 'T10 ok; ';

  -- T11: reativar exige CPF, abre lead em Simulação, copia o cadastro e é idempotente
  update public.obras set cpf = null where id = o1;
  ok := false;
  begin perform public.fn_reativar_obra(o1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T11: reativou sem CPF'; end if;
  update public.obras set cpf = '123.456.789-00', telefone = '(99) 99999-0000' where id = o1;
  r := public.fn_reativar_obra(o1);
  select count(*) into n from public.leads l join public.obras o on o.id = o1
   where l.id = (r->>'lead_id')::uuid and l.etapa = 'simulacao' and l.cpf = '123.456.789-00'
     and l.nome = o.cliente and l.telefone = '(99) 99999-0000' and l.workspace_id = v_ws
     and l.cliente_id is not distinct from o.cliente_id;
  if n <> 1 then raise exception 'FALHOU T11: o lead novo não foi criado em Simulação com o cadastro copiado'; end if;
  select count(*) into n from public.lead_log where lead_id = (r->>'lead_id')::uuid and etapa = 'simulacao';
  if n <> 1 then raise exception 'FALHOU T11: faltou o log do lead novo'; end if;
  if (select reativado_lead_id from public.obras where id = o1) is distinct from (r->>'lead_id')::uuid then
    raise exception 'FALHOU T11: a obra não aponta para o lead novo';
  end if;
  if not (public.fn_reativar_obra(o1)->>'ja_reativada')::boolean then
    raise exception 'FALHOU T11: reativar de novo deveria devolver o mesmo lead';
  end if;
  select count(*) into n from public.historico where obra_id = o1 and acao like 'reativou%';
  if n <> 1 then raise exception 'FALHOU T11: o histórico da reativação não foi registrado'; end if;
  relato := relato || 'T11 ok; ';

  -- T12: o botão antigo não consegue pausar obra encerrada; views respondem
  update public.obras set etapa = 'stand_by' where id = o1;
  if (select pausada from public.obras where id = o1) then
    raise exception 'FALHOU T12: obra encerrada não pode virar pausada';
  end if;
  perform 1 from public.vw_etapas_stats limit 1;
  perform 1 from public.vw_obra_status limit 1;
  relato := relato || 'T12 ok; ';

  -- T13: retomar uma obra pausada SEM linha em obra_pausas (como a Maria Sibelle, convertida
  --      antes de o gatilho existir) funciona. Usa a obra real, se existir; senão simula.
  select id into o_m from public.obras
   where workspace_id = v_ws and pausada
     and not exists (select 1 from public.obra_pausas p where p.obra_id = obras.id)
   order by created_at, id limit 1;
  if o_m is null then
    select id into o_m from public.obras
     where workspace_id = v_ws and not pausada and not encerrada and id not in (o1, o2, o3, o_ent)
       and etapa <> 'entregue' order by created_at, id limit 1;
    update public.obras set pausada = true where id = o_m;
    delete from public.obra_pausas where obra_id = o_m;
  end if;
  select count(*) into n from public.obra_pausas where obra_id = o_m;
  if n <> 0 then raise exception 'FALHOU T13: a obra de teste deveria estar sem linha em obra_pausas'; end if;
  perform public.fn_retomar_obra(o_m);
  if (select pausada from public.obras where id = o_m) then
    raise exception 'FALHOU T13: não conseguiu retomar a obra pausada sem linha em obra_pausas';
  end if;
  relato := relato || 'T13 ok; ';

  -- T14: "aconteceu em outro dia?" vira o início da passagem no histórico
  select id into o14 from public.obras
   where workspace_id = v_ws and not pausada and not encerrada and etapa not in ('entregue')
     and id not in (o1, o2, o_m) order by created_at, id limit 1;
  select etapa into v_etapa_antes from public.obras where id = o14;
  v_alvo := case when v_etapa_antes = 'projeto' then 'licencas' else 'projeto' end;
  update public.obra_etapa_historico set entrou_em = now() - interval '10 days' where obra_id = o14 and saiu_em is null;
  ok := false;
  begin perform public.fn_mudar_etapa_obra(o14, v_alvo, null, null, false, null, public.hoje_br() + 1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T14: aceitou data futura em "aconteceu em"'; end if;
  ok := false;
  begin perform public.fn_mudar_etapa_obra(o14, v_alvo, null, null, false, null, public.hoje_br() - 20); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T14: aceitou data anterior à entrada na etapa atual'; end if;
  perform public.fn_mudar_etapa_obra(o14, v_alvo, null, null, false, null, public.hoje_br() - 3);
  select entrou_em into q from public.obra_etapa_historico where obra_id = o14 and saiu_em is null;
  if (q at time zone 'America/Fortaleza')::date is distinct from public.hoje_br() - 3 then
    raise exception 'FALHOU T14: a nova passagem deveria começar em hoje - 3, começou em %', q;
  end if;
  select count(*) into n from public.obra_etapa_historico
   where obra_id = o14 and etapa = v_etapa_antes and saiu_em = q;
  if n <> 1 then raise exception 'FALHOU T14: a passagem anterior deveria terminar no mesmo instante'; end if;
  relato := relato || 'T14 ok; ';

  -- T15: pausar "desde quando" e encerrar "quando aconteceu": padrão hoje, sem data futura
  update public.obras set pausada = false where id = o_m;
  ok := false;
  begin perform public.fn_pausar_obra(o_m, m_pausa, null, null, public.hoje_br() + 1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T15: aceitou início de pausa no futuro'; end if;
  perform public.fn_pausar_obra(o_m, m_pausa, null, null, public.hoje_br() - 2);
  if (select (pausada_desde at time zone 'America/Fortaleza')::date from public.obras where id = o_m) is distinct from public.hoje_br() - 2 then
    raise exception 'FALHOU T15: pausada_desde deveria ser hoje - 2';
  end if;
  if (select (inicio at time zone 'America/Fortaleza')::date from public.obra_pausas where obra_id = o_m and fim is null) is distinct from public.hoje_br() - 2 then
    raise exception 'FALHOU T15: a pausa registrada deveria começar em hoje - 2';
  end if;
  ok := false;
  begin perform public.fn_encerrar_obra(o_m, 'desistiu', m_enc, null, null, public.hoje_br() + 1); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T15: aceitou encerramento no futuro'; end if;
  perform public.fn_encerrar_obra(o_m, 'cancelado', m_enc, null, null, public.hoje_br() - 4);
  if (select (encerrada_em at time zone 'America/Fortaleza')::date from public.obras where id = o_m) is distinct from public.hoje_br() - 4 then
    raise exception 'FALHOU T15: encerrada_em deveria ser hoje - 4';
  end if;
  relato := relato || 'T15 ok; ';

  raise exception 'TESTES M02 OK (nada foi gravado): %', relato;
end;
$$;
