-- Testes da M03 (migration 067): documentos — catálogo, validade e avisos.
-- Rodar no SQL Editor DEPOIS de aplicar a 067.
--
-- NÃO GRAVA NADA: tudo roda dentro de um bloco que termina num erro de
-- propósito ("TESTES M03 OK ..."), o que desfaz tudo. Se algum teste falhar, o
-- erro começa com "FALHOU". O resultado aparece como mensagem de erro.
--
-- Usa o dono do primeiro workspace como usuário. Cria leads, uma obra e documentos
-- de teste dentro do bloco (somem no rollback). Nenhum arquivo real é tocado.

do $$
declare
  v_ws    uuid;
  v_user  uuid;
  l1 uuid; l2 uuid; l3 uuid; o1 uuid;
  d1 uuid; d2 uuid;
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

  -- T1: catálogo padrão
  select count(*) into n from public.documento_grupos where workspace_id = v_ws;
  if n <> 5 then raise exception 'FALHOU T1: esperava 5 grupos, achei %', n; end if;
  select count(*) into n from public.documento_tipos where workspace_id = v_ws;
  if n <> 32 then raise exception 'FALHOU T1: esperava 32 tipos, achei %', n; end if;
  select count(*) into n from public.documento_tipos where workspace_id = v_ws and not obrigatorio;
  if n <> 2 then raise exception 'FALHOU T1: esperava 2 opcionais (Projeto complementar e Uso e ocupação), achei %', n; end if;
  select count(*) into n from public.documento_tipos
   where workspace_id = v_ws and validade_dias is not null and validade_dias = 30 and slug in ('inteiro_teor', 'situacao_juridica');
  if n <> 2 then raise exception 'FALHOU T1: só Inteiro teor e Certidão de ônus vencem (30 dias)'; end if;
  select count(*) into n from public.documento_tipos where workspace_id = v_ws and validade_dias is not null;
  if n <> 2 then raise exception 'FALHOU T1: esperava só 2 tipos com validade, achei %', n; end if;
  select count(*) into n from public.documento_tipos
   where workspace_id = v_ws and exigido_primeira_medicao and slug in ('alvara', 'cno', 'scpo');
  if n <> 3 then raise exception 'FALHOU T1: Alvará, CNO e SCPO deveriam ser exigidos na 1ª medição, achei %', n; end if;
  if (select valor from public.configuracoes where workspace_id = v_ws and chave = 'docs_lembrete_primeira_medicao_dias') is distinct from 7 then
    raise exception 'FALHOU T1: o intervalo do lembrete deveria vir com 7 dias';
  end if;
  relato := relato || 'T1 ok; ';

  -- T2: lead só enxerga os documentos pessoais; cônjuge/dependente/FGTS entram conforme o cadastro
  insert into public.leads (workspace_id, nome, etapa, cidade) values (v_ws, 'LEAD TESTE M03', 'leads', 'Cidade Teste')
  returning id into l1;
  select count(*) into n from public.fn_docs_situacao(l1);
  if n <> 5 then raise exception 'FALHOU T2: lead simples deveria ter 5 documentos pessoais, achei %', n; end if;
  if exists (select 1 from public.fn_docs_situacao(l1) where grupo_slug <> 'pessoal') then
    raise exception 'FALHOU T2: lead enxergou documento que não é pessoal';
  end if;
  update public.leads set com_conjuge = true, dependente = true, tipo_renda = 'CLT' where id = l1;
  select count(*) into n from public.fn_docs_situacao(l1);
  if n <> 12 then raise exception 'FALHOU T2: com cônjuge, dependente e CLT esperava 12, achei %', n; end if;
  relato := relato || 'T2 ok; ';

  -- T3: aviso do lead só ao entrar em Documentação; nunca trava (apenas devolve a lista)
  select count(*) into n from public.fn_docs_faltantes(l1, null, 'leads');
  if n <> 0 then raise exception 'FALHOU T3: antes de Documentação não deveria avisar, avisou %', n; end if;
  select count(*) into n from public.fn_docs_faltantes(l1, null, 'documentacao');
  if n <> 12 then raise exception 'FALHOU T3: ao entrar em Documentação esperava 12 faltando, achei %', n; end if;
  insert into public.documentos (workspace_id, lead_id, secao, tipo_doc, nome_arquivo, storage_path)
  values (v_ws, l1, 'pessoal', 'cnh_rg', 'rg.pdf', 'teste/rg.pdf') returning id into d1;
  if (select tipo_id from public.documentos where id = d1) is null then
    raise exception 'FALHOU T3: o documento enviado não foi ligado ao tipo (tipo_id)';
  end if;
  insert into public.documentos (workspace_id, lead_id, secao, tipo_doc, nome_arquivo, storage_path)
  values (v_ws, l1, 'conjuge', 'cnh_rg', 'rg_conj.pdf', 'teste/rg_conj.pdf');
  select count(*) into n from public.fn_docs_faltantes(l1, null, 'documentacao');
  if n <> 10 then raise exception 'FALHOU T3: depois de 2 documentos esperava 10 faltando, achei %', n; end if;
  if not exists (select 1 from public.fn_docs_faltantes(l1, null, 'documentacao') where secao = 'conjuge' and nome = 'Carteira de Trabalho Digital') then
    raise exception 'FALHOU T3: faltou a CTPS do cônjuge na lista';
  end if;
  update public.documentos set ativo = false where id = d1;
  select count(*) into n from public.fn_docs_faltantes(l1, null, 'documentacao');
  if n <> 11 then raise exception 'FALHOU T3: documento removido deveria voltar a faltar (11), achei %', n; end if;
  update public.documentos set ativo = true where id = d1;
  relato := relato || 'T3 ok; ';

  -- T4: a obra enxerga os mesmos documentos do lead de origem e a falta continua como pendência
  insert into public.obras (workspace_id, cliente, cidade, lead_id, com_conjuge, dependente, tipo_renda)
  values (v_ws, 'OBRA TESTE M03', 'Cidade Teste', l1, true, true, 'CLT') returning id into o1;
  if (select etapa from public.obras where id = o1) <> 'projeto' then raise exception 'FALHOU T4: obra deveria nascer em projeto'; end if;
  select * into x from public.fn_docs_situacao(null, o1) where secao = 'pessoal' and slug = 'cnh_rg';
  if x.situacao is distinct from 'enviado' then raise exception 'FALHOU T4: o RG enviado no lead deveria aparecer enviado na obra, veio %', x.situacao; end if;
  select count(*) into n from public.fn_docs_faltantes(null, o1, 'projeto') where secao in ('pessoal', 'conjuge', 'dependente_1');
  if n <> 10 then raise exception 'FALHOU T4: a falta dos pessoais deveria seguir como pendência na obra (10), achei %', n; end if;
  relato := relato || 'T4 ok; ';

  -- T5: Inteiro teor é obrigatório desde Projeto (pendência desde a criação); Projeto arquitetônico só em Licenças
  if not exists (select 1 from public.fn_docs_faltantes(null, o1, null) where nome = 'Inteiro Teor do Lote' and situacao = 'faltando') then
    raise exception 'FALHOU T5: o Inteiro teor deveria ser pendência desde a criação da obra';
  end if;
  if exists (select 1 from public.fn_docs_faltantes(null, o1, 'projeto') where nome = 'Projeto Arquitetônico') then
    raise exception 'FALHOU T5: Projeto arquitetônico não deveria avisar em Projeto';
  end if;
  if not exists (select 1 from public.fn_docs_faltantes(null, o1, 'licencas') where nome = 'Projeto Arquitetônico') then
    raise exception 'FALHOU T5: Projeto arquitetônico deveria avisar ao entrar em Licenças';
  end if;
  select count(*) into n from public.fn_docs_faltantes(null, o1, 'eng_caixa')
   where nome in ('ART', 'PCI', 'Projeto Legal Aprovado', 'Memorial Descritivo', 'Situação Jurídica / Certidão de Ônus');
  if n <> 5 then raise exception 'FALHOU T5: ao entrar em Eng. Caixa esperava 5 documentos de engenharia, achei %', n; end if;
  if exists (select 1 from public.fn_docs_faltantes(null, o1, 'licencas') where nome in ('ART', 'PCI')) then
    raise exception 'FALHOU T5: ART e PCI não deveriam avisar antes de Eng. Caixa';
  end if;
  relato := relato || 'T5 ok; ';

  -- T6: validade conta da emissão; dá para informar o vencimento direto; vencido conta como faltando
  insert into public.documentos (workspace_id, obra_id, secao, tipo_doc, nome_arquivo, storage_path, emitido_em)
  values (v_ws, o1, 'engenharia', 'inteiro_teor', 'it.pdf', 'teste/it.pdf', public.hoje_br() - 40) returning id into d1;
  if (select vence_em from public.documentos where id = d1) is distinct from public.hoje_br() - 10 then
    raise exception 'FALHOU T6: vencimento deveria ser emissão + 30 dias';
  end if;
  select * into x from public.fn_docs_situacao(null, o1) where slug = 'inteiro_teor';
  if x.situacao <> 'vencido' then raise exception 'FALHOU T6: emitido há 40 dias deveria estar vencido, veio %', x.situacao; end if;
  if not exists (select 1 from public.fn_docs_faltantes(null, o1, 'eng_caixa') where nome = 'Inteiro Teor do Lote' and situacao = 'vencido') then
    raise exception 'FALHOU T6: vencido deveria constar como faltando na lista de faltantes';
  end if;
  update public.documentos set emitido_em = public.hoje_br() - 5 where id = d1;
  if (select vence_em from public.documentos where id = d1) is distinct from public.hoje_br() + 25 then
    raise exception 'FALHOU T6: trocar a emissão deveria recalcular o vencimento';
  end if;
  select * into x from public.fn_docs_situacao(null, o1) where slug = 'inteiro_teor';
  if x.situacao <> 'enviado' then raise exception 'FALHOU T6: emitido há 5 dias deveria estar enviado, veio %', x.situacao; end if;
  update public.documentos set emitido_em = null, vence_em = public.hoje_br() - 1 where id = d1;
  select * into x from public.fn_docs_situacao(null, o1) where slug = 'inteiro_teor';
  if x.situacao <> 'vencido' then raise exception 'FALHOU T6: vencimento informado no passado deveria estar vencido'; end if;
  update public.documentos set vence_em = public.hoje_br() + 10 where id = d1;
  select * into x from public.fn_docs_situacao(null, o1) where slug = 'inteiro_teor';
  if x.situacao <> 'enviado' then raise exception 'FALHOU T6: vencimento informado no futuro deveria estar enviado'; end if;
  ok := false;
  begin update public.documentos set emitido_em = public.hoje_br(), vence_em = public.hoje_br() - 3 where id = d1; exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T6: aceitou vencimento anterior à emissão'; end if;
  ok := false;
  begin update public.documentos set emitido_em = public.hoje_br() + 1 where id = d1; exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T6: aceitou emissão no futuro'; end if;
  relato := relato || 'T6 ok; ';

  -- T7: opcionais nunca avisam; CND IPTU/ITBI, CNO e SCPO ficam sem aviso por enquanto
  if exists (select 1 from public.fn_docs_faltantes(null, o1, 'entregue')
              where nome in ('Projeto Complementar', 'Uso e Ocupação do Solo', 'CND IPTU', 'CND ITBI', 'CNO', 'SCPO')) then
    raise exception 'FALHOU T7: opcionais e documentos sem etapa de aviso não deveriam avisar';
  end if;
  relato := relato || 'T7 ok; ';

  -- T8: Alvará só avisa ao chegar em Contrato (e fica marcado para a 1ª medição)
  if exists (select 1 from public.fn_docs_faltantes(null, o1, 'conformidade') where nome = 'Alvará de Construção') then
    raise exception 'FALHOU T8: Alvará não deveria avisar antes de Contrato';
  end if;
  if not exists (select 1 from public.fn_docs_faltantes(null, o1, 'contrato') where nome = 'Alvará de Construção') then
    raise exception 'FALHOU T8: Alvará deveria avisar ao chegar em Contrato';
  end if;
  if not (select exigido_primeira_medicao from public.fn_docs_situacao(null, o1) where slug = 'alvara') then
    raise exception 'FALHOU T8: Alvará deveria estar marcado para a 1ª medição';
  end if;
  relato := relato || 'T8 ok; ';

  -- T9: documentos por município (Declaração só em São Domingos; Inscrição só em Trizidela)
  update public.obras set cidade = 'São Domingos do Maranhão' where id = o1;
  if not exists (select 1 from public.fn_docs_faltantes(null, o1, 'conformidade') where nome = 'Declaração de Construção')
     or exists (select 1 from public.fn_docs_faltantes(null, o1, 'conformidade') where nome = 'Inscrição Imobiliária') then
    raise exception 'FALHOU T9: em São Domingos só a Declaração de construção deveria avisar';
  end if;
  update public.obras set cidade = 'Trizidela do Vale' where id = o1;
  if exists (select 1 from public.fn_docs_faltantes(null, o1, 'conformidade') where nome = 'Declaração de Construção')
     or not exists (select 1 from public.fn_docs_faltantes(null, o1, 'conformidade') where nome = 'Inscrição Imobiliária') then
    raise exception 'FALHOU T9: em Trizidela só a Inscrição imobiliária deveria avisar';
  end if;
  update public.obras set cidade = 'Outra Cidade' where id = o1;
  if exists (select 1 from public.fn_docs_situacao(null, o1) where slug in ('declaracao_construcao', 'inscricao_imobiliaria')) then
    raise exception 'FALHOU T9: em outro município nenhum dos dois deveria existir';
  end if;
  relato := relato || 'T9 ok; ';

  -- T10: Entrega (termos) avisa ao entrar em Entregue
  select count(*) into n from public.fn_docs_faltantes(null, o1, 'entregue') where nome in ('Termo de Recebimento', 'Termo de Vistoria');
  if n <> 2 then raise exception 'FALHOU T10: esperava os 2 termos ao entrar em Entregue, achei %', n; end if;
  if exists (select 1 from public.fn_docs_faltantes(null, o1, 'execucao') where nome like 'Termo%') then
    raise exception 'FALHOU T10: os termos não deveriam avisar antes de Entregue';
  end if;
  relato := relato || 'T10 ok; ';

  -- T11: documento NUNCA trava: a obra muda de etapa sem nenhum documento
  perform public.fn_mudar_etapa_obra(o1, 'eng_caixa');
  perform public.fn_mudar_etapa_obra(o1, 'execucao');
  if (select etapa from public.obras where id = o1) <> 'execucao' then
    raise exception 'FALHOU T11: a obra deveria ter avançado mesmo sem documentos';
  end if;
  relato := relato || 'T11 ok; ';

  -- T12: contrato assinado e registro: lembrete só nos primeiros 30 dias depois de entrar em Execução
  select * into x from public.fn_docs_situacao(null, o1) where slug = 'contrato_assinado';
  if not (x.aviso_agora and x.alerta_ativo and x.situacao = 'faltando') then
    raise exception 'FALHOU T12: recém-chegada em Execução, o lembrete do contrato deveria estar ativo';
  end if;
  update public.obra_etapa_historico set entrou_em = now() - interval '40 days'
   where obra_id = o1 and etapa = 'execucao';
  select * into x from public.fn_docs_situacao(null, o1) where slug = 'contrato_assinado';
  if x.alerta_ativo or not x.aviso_agora then
    raise exception 'FALHOU T12: passados 40 dias o lembrete deveria encerrar, mas a pendência continua (alerta_ativo=%, aviso_agora=%)', x.alerta_ativo, x.aviso_agora;
  end if;
  update public.documento_tipos set aviso_prazo_dias = 60 where workspace_id = v_ws and slug = 'contrato_assinado';
  select * into x from public.fn_docs_situacao(null, o1) where slug = 'contrato_assinado';
  if not x.alerta_ativo then raise exception 'FALHOU T12: com prazo editado para 60 dias o lembrete deveria voltar'; end if;
  relato := relato || 'T12 ok; ';

  -- T13: listas de pendências (obra e lead); lead enviado para Obras não aparece na lista de leads
  if not exists (select 1 from public.vw_docs_pendencias_obras where obra_id = o1 and nome = 'Inteiro Teor do Lote' or obra_id = o1 and nome = 'Contrato Assinado') then
    raise exception 'FALHOU T13: a obra deveria constar na lista de pendências';
  end if;
  insert into public.leads (workspace_id, nome, etapa) values (v_ws, 'LEAD TESTE M03 B', 'documentacao') returning id into l2;
  select count(*) into n from public.vw_docs_pendencias_leads where lead_id = l2;
  if n <> 5 then raise exception 'FALHOU T13: lead em Documentação deveria ter 5 pendências, achei %', n; end if;
  insert into public.leads (workspace_id, nome, etapa) values (v_ws, 'LEAD TESTE M03 C', 'simulacao') returning id into l3;
  select count(*) into n from public.vw_docs_pendencias_leads where lead_id = l3;
  if n <> 0 then raise exception 'FALHOU T13: lead em Simulação não deveria ter pendências, achei %', n; end if;
  update public.leads set enviado_para_obras = true where id = l2;
  select count(*) into n from public.vw_docs_pendencias_leads where lead_id = l2;
  if n <> 0 then raise exception 'FALHOU T13: lead já enviado para Obras não deveria aparecer na lista de leads'; end if;
  relato := relato || 'T13 ok; ';

  -- T14: documentos de serviço e órfãos não são tocados pelo gatilho
  d1 := null;
  begin
    insert into public.documentos (workspace_id, secao, tipo_doc, nome_arquivo, storage_path)
    values (v_ws, 'pessoal', 'cnh_rg', 'solto.pdf', 'teste/solto.pdf') returning id into d1;
  exception when others then d1 := null;     -- se o banco já recusa documento solto, melhor ainda
  end;
  if d1 is not null and (select tipo_id from public.documentos where id = d1) is not null then
    raise exception 'FALHOU T14: documento sem lead nem obra não deveria receber tipo';
  end if;
  relato := relato || 'T14 ok; ';

  -- T15: "Já tenho (está no Drive)": conta como enviado, registra quem/quando, anexa depois;
  --      documento que vence exige a data mesmo marcado assim
  insert into public.documentos (workspace_id, obra_id, secao, tipo_doc, nome_arquivo, storage_path, origem)
  values (v_ws, o1, 'engenharia', 'art', 'Já tenho (fora do sistema)', '', 'marcado') returning id into d2;
  select * into x from public.fn_docs_situacao(null, o1) where slug = 'art';
  if x.situacao <> 'enviado' or x.origem <> 'marcado' or x.tem_arquivo or x.marcado_em is null then
    raise exception 'FALHOU T15: "já tenho" deveria contar como enviado, sem arquivo e com a data da marcação (%, %, %)', x.situacao, x.origem, x.tem_arquivo;
  end if;
  if (select marcado_por from public.documentos where id = d2) is null then
    raise exception 'FALHOU T15: não registrou quem marcou';
  end if;
  if exists (select 1 from public.fn_docs_faltantes(null, o1, 'eng_caixa') where nome = 'ART') then
    raise exception 'FALHOU T15: "já tenho" não deveria constar como faltando';
  end if;
  ok := false;
  begin
    insert into public.documentos (workspace_id, obra_id, secao, tipo_doc, nome_arquivo, storage_path, origem)
    values (v_ws, o1, 'engenharia', 'situacao_juridica', 'Já tenho', '', 'marcado');
  exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU T15: aceitou "já tenho" de documento que vence sem data de emissão'; end if;
  insert into public.documentos (workspace_id, obra_id, secao, tipo_doc, nome_arquivo, storage_path, origem, emitido_em)
  values (v_ws, o1, 'engenharia', 'situacao_juridica', 'Já tenho', '', 'marcado', public.hoje_br() - 3);
  select * into x from public.fn_docs_situacao(null, o1) where slug = 'situacao_juridica';
  if x.situacao <> 'enviado' or x.vence_em is distinct from public.hoje_br() + 27 then
    raise exception 'FALHOU T15: "já tenho" com emissão deveria vencer em 27 dias (%, %)', x.situacao, x.vence_em;
  end if;
  update public.documentos set origem = 'upload', storage_path = 'teste/art.pdf', nome_arquivo = 'art.pdf' where id = d2;
  select * into x from public.fn_docs_situacao(null, o1) where slug = 'art';
  if not x.tem_arquivo or x.origem <> 'upload' or x.marcado_em is null then
    raise exception 'FALHOU T15: depois de anexar deveria ter arquivo e manter quem/quando marcou';
  end if;
  relato := relato || 'T15 ok; ';

  -- T16: CNO, SCPO e Alvará faltando com a obra em Execução: lembrete semanal a partir da entrada em
  --      Execução, até a 1ª medição ser solicitada (obra está em Execução desde há 40 dias — veja T12)
  select * into x from public.fn_docs_situacao(null, o1) where slug = 'cno';
  if not (x.lembrete_semanal and x.alerta_ativo and x.situacao = 'faltando') then
    raise exception 'FALHOU T16: CNO faltando em Execução deveria ter lembrete semanal';
  end if;
  if x.ultimo_lembrete is distinct from public.hoje_br() - 5 or x.proximo_lembrete is distinct from public.hoje_br() + 2 then
    raise exception 'FALHOU T16: lembretes a cada 7 dias desde há 40 dias deveriam ser hoje-5 e hoje+2 (%, %)', x.ultimo_lembrete, x.proximo_lembrete;
  end if;
  select count(*) into n from public.fn_docs_situacao(null, o1) where lembrete_semanal;
  if n <> 3 then raise exception 'FALHOU T16: CNO, SCPO e Alvará deveriam ter lembrete, achei %', n; end if;
  if exists (select 1 from public.fn_docs_situacao(null, o1) where lembrete_semanal and slug not in ('cno', 'scpo', 'alvara')) then
    raise exception 'FALHOU T16: lembrete semanal só vale para CNO, SCPO e Alvará';
  end if;
  insert into public.documentos (workspace_id, obra_id, secao, tipo_doc, nome_arquivo, storage_path, origem)
  values (v_ws, o1, 'engenharia', 'cno', 'Já tenho', '', 'marcado');
  if (select lembrete_semanal from public.fn_docs_situacao(null, o1) where slug = 'cno') then
    raise exception 'FALHOU T16: CNO marcado como "já tenho" não deveria mais lembrar';
  end if;
  if not exists (select 1 from public.vw_docs_pendencias_obras where obra_id = o1 and nome = 'SCPO' and lembrete_semanal) then
    raise exception 'FALHOU T16: o SCPO deveria constar na lista de pendências pelo lembrete semanal';
  end if;
  update public.configuracoes set valor = null where workspace_id = v_ws and chave = 'docs_lembrete_primeira_medicao_dias';
  if exists (select 1 from public.fn_docs_situacao(null, o1) where lembrete_semanal) then
    raise exception 'FALHOU T16: com o intervalo em branco o lembrete deveria ficar desligado';
  end if;
  update public.configuracoes set valor = 7 where workspace_id = v_ws and chave = 'docs_lembrete_primeira_medicao_dias';
  ok := true;
  begin
    insert into public.medicoes (obra_id, numero_medicao, valor, status) values (o1, 1, 1000, 'solicitada');
  exception when others then ok := false; end;
  if ok and exists (select 1 from public.fn_docs_situacao(null, o1) where lembrete_semanal) then
    raise exception 'FALHOU T16: com a 1ª medição solicitada o lembrete deveria parar';
  end if;
  relato := relato || 'T16 ok' || case when ok then '' else ' (sem a parte da medição: tabela exige outros campos)' end || '; ';

  -- T17: a função de situação nunca devolve caminho nem link do arquivo e é security definer
  if (select pg_get_function_result(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'public' and p.proname = 'fn_docs_situacao') ~* '(storage_path|link|documento_id|nome_arquivo)' then
    raise exception 'FALHOU T17: a função de situação não pode devolver caminho/link/id de arquivo';
  end if;
  if not (select p.prosecdef from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname = 'fn_docs_situacao') then
    raise exception 'FALHOU T17: fn_docs_situacao deveria ser security definer';
  end if;
  relato := relato || 'T17 ok; ';

  -- T18: obra já Entregue não gera pendência nem alerta (a situação continua visível)
  perform public.fn_mudar_etapa_obra(o1, 'entregue', null, null, false, public.hoje_br());
  if exists (select 1 from public.fn_docs_faltantes(null, o1, null)) then
    raise exception 'FALHOU T18: obra entregue não deveria ter documentos faltantes para aviso';
  end if;
  if exists (select 1 from public.fn_docs_situacao(null, o1) where aviso_agora or alerta_ativo or lembrete_semanal) then
    raise exception 'FALHOU T18: obra entregue não deveria gerar aviso nem alerta nem lembrete';
  end if;
  select * into x from public.fn_docs_situacao(null, o1) where slug = 'termo_recebimento';
  if x.situacao <> 'faltando' then raise exception 'FALHOU T18: a ficha deveria seguir mostrando o termo como faltando'; end if;
  if exists (select 1 from public.vw_docs_pendencias_obras where obra_id = o1) then
    raise exception 'FALHOU T18: obra entregue não deveria constar na lista de pendências';
  end if;
  relato := relato || 'T18 ok; ';

  raise exception 'TESTES M03 OK (nada foi gravado): %', relato;
end;
$$;
