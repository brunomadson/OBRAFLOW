# ObraFlow · Especificação de redesign (v4)

Frontend + backend (Supabase). Imagens em `docs/redesign/telas/`.

# Sumário

1. Como usar este documento
2. Prompt geral (cole primeiro no Claude Code)
3. Princípios que valem para o sistema inteiro (3.8: funções que não podem sumir)
4. Modelo de dados e migrations (M01 a M14)
5. Telas: imagem, explicação, lógica de cada card e botão, cálculos e prompt
   - 5.1 Tela Hoje (início do CEO)
   - 5.2 Comercial: visão geral e parceiros
   - 5.3 Comercial: propostas em andamento
   - 5.4 Obras: visão geral
   - 5.5 Obras: lista com novos cards
   - 5.6 Ficha da obra (etapas e documentos)
   - 5.7 Medições (liberação e repasse)
   - 5.8 Financeiro: visão geral
   - 5.9 Financeiro: lançamentos (com rateio)
   - 5.10 Novo lançamento com rateio entre obras
   - 5.11 DRE (caixa e competência)
   - 5.12 Cronograma físico-financeiro
   - 5.13 Financeiro da obra: fluxo de caixa
   - 5.14 Financeiro por obra (4 por linha)
   - 5.15 a 5.22 Serviços técnicos (módulo separado): funil, novo serviço com aviso de cliente já cadastrado, ficha e aditivos, orçamento, tarefas, financeiro do serviço, financeiro do módulo, equipe
   - 5.23 Pós-obra: chamados (kanban)
   - 5.24 Pós-obra: novo chamado (SDR)
   - 5.25 Pós-obra: chamado e conclusão
   - 5.26 Link da cliente: confirmar visita e assinar o termo
   - 5.27 Relatório semanal de obra (preenchimento e revisão)
   - 5.28 Relatório semanal no celular do estagiário (fotos, vídeos, sem internet)
   - 5.29 Relatório semanal: o que o cliente recebe
   - 5.30 Google Drive: a pasta do cliente acompanha a etapa
   - 5.31 Pausar, encerrar e reativar (substitui o Stand By)
6. Catálogo de insights e alertas (regras)
7. Ordem de implementação e checklist de testes
8. Glossário

<div class="note"><b>O que entrou na versão 4 (21/12/2026)</b>
<ul>
<li><b>Pós-obra</b>: nova página do menu.
<ul>
<li>Chamados com vários reparos e um responsável por reparo, abertos pelo SDR.</li>
<li>Agendamento e conclusão só com fotos e termo assinado.</li>
<li>Custos vão para a obra (5.23 a 5.25, M13).</li>
</ul></li>
<li><b>Link do cliente</b>: sem login.
<ul>
<li>Serve para confirmar a visita, assinar termos (inclusive os da entrega) e acompanhar a obra (5.26, M12).</li>
</ul></li>
<li><b>Relatório semanal de obra</b>, substituindo o Word.
<ul>
<li>% anterior automático, peso por etapa, variação, previsto × realizado e ligação com as medições.</li>
<li>Fotos e vídeos por etapa pelo celular, mesmo sem internet.</li>
<li>Mensagem pronta para o WhatsApp e página para o cliente (5.27 a 5.29, M14).</li>
</ul></li>
<li><b>Google Drive</b>.
<ul>
<li>A pasta do cliente muda de lugar sozinha conforme a etapa (2.0 - FINANCIAMENTO → 1. APROVADOS → 2. OBRA EM ANDAMENTO → 1. CASAS ENTREGUES).</li>
<li>As subpastas são numeradas de 01 a 07 na ordem do processo (5.30, M11).</li>
</ul></li>
<li><b>Documentos por município</b>.
<ul>
<li>Declaração de construção: obrigatória em São Domingos do Maranhão.</li>
<li>Inscrição imobiliária: obrigatória em Trizidela do Vale.</li>
<li>Novo grupo "6 · Entrega" com os termos de recebimento e vistoria (5.6, M11).</li>
</ul></li>
<li><b>Tela Hoje</b>: painéis Pós-obra, Relatórios semanais e Entrega (5.1).</li>
<li><b>Ficha da obra</b>: as abas são iguais em todas as telas da obra, com a nova aba Relatórios semanais.</li>
</ul></div>


# 1. Como usar este documento

Este documento descreve **o que muda**, **por que muda** e **como cada número é calculado** no ObraFlow. Ele foi escrito para ser entregue ao Claude Code em partes, uma de cada vez.

**Ordem recomendada**

1. Abra o projeto no VS Code com o Claude Code.
2. Cole o **Prompt geral** (capítulo 2). Ele pede que o Claude Code leia o projeto, as migrations e os tipos do Supabase **antes** de mudar qualquer coisa, e devolva um relatório de diferenças.
3. Execute as migrations **na ordem do capítulo 7** (M01 a M14, capítulo 4). Cada uma tem seu próprio prompt. Revise o SQL gerado antes de aplicar.
4. Depois do banco pronto, implemente as telas (capítulo 5), uma por vez, usando o prompt de cada tela.
5. Ao final de cada tela, rode os **critérios de aceite** listados nela.

**Convenções usadas**

- Nomes de tabelas e campos aqui são **sugestões**. O Claude Code deve mapear para os nomes que já existem no seu projeto e só criar o que faltar. Cada prompt diz isso explicitamente.
- `snake_case` para banco; valores em reais guardados em `numeric(14,2)`; percentuais guardados como `numeric(5,2)` de 0 a 100.
- "Agora" = foto do momento (ignora o período). "No período" = filtrado pelo seletor de período da tela.
- Os números que aparecem nas imagens são **ilustrativos** quando assim indicado no rodapé da tela. A lógica descrita é a que vale.

<div class="note"><b>Importante:</b> nenhuma tela deve calcular números sozinha no frontend. Todo número exibido vem de uma <b>view</b> ou <b>função</b> do Postgres. Assim o mesmo número é igual em todas as telas. Esse foi o problema central encontrado no sistema atual (ex.: "Valor liberado R$ 0" num card e "R$ 50.000 liberado" no card ao lado).</div>


<div class="note"><b>Decisões de 23/12/2026 (valem sobre o texto abaixo)</b>
<ul>
<li><b>Stand by</b> não é etapa: vira <b>Pausar</b>, <b>Encerrar</b> e <b>Reativar</b>, na obra e no lead (5.31, M02). "Apagar obra" continua separado, com a trava atual.</li>
<li><b>Etapas</b> continuam como texto (slug) com catálogo por slug, não por <code>etapa_id</code> numérico. Toda tabela nova tem <code>workspace_id</code> e RLS com <code>get_my_workspace_id()</code> e <code>has_permission()</code>.</li>
<li><b>Lançamentos sem obra</b> em Administrativo, Impostos, Marketing e Operacional são custo geral. "Custo Obra" sem obra e lançamentos sem categoria vão para pendências, que o usuário organiza no sistema.</li>
<li><b>Google Drive</b>: segue a árvore desta especificação (2.0 - FINANCIAMENTO › 1. APROVADOS FINANCIAMENTO › 2. OBRA EM ANDAMENTO › 1. CASAS ENTREGUES, mais 2.0 - FINANCIAMENTO / DESISTENTES E CANCELADOS) com subpastas 01 a 07 com espaço. Roda em <b>rotas de API do Next.js</b>, não em Edge Functions. Há uma chave "Drive ligado/desligado" em Configurações: desligado, os arquivos ficam no Supabase como pendentes e, ao ligar, a fila envia tudo. A árvore antiga <code>OBRAFLOW/…</code> do código sai.</li>
<li><b>CPF</b> é obrigatório quando o lead chega na etapa Simulação. A checagem de cliente já cadastrado usa telefone, nome, CPF, e-mail e <b>data de nascimento</b>, em leads, obras e serviços. No link do cliente (M12) a confirmação é pelos <b>5 primeiros dígitos do CPF</b>; cliente antigo sem CPF: o sistema pede o CPF antes de gerar o primeiro link.</li>
<li><b>Contrato assinado</b> não é o campo <code>enviado_para_obras</code>. A pasta do Drive vai para "2. OBRA EM ANDAMENTO" quando a obra passa da etapa Contrato para Execução; lead aprovado vai para "1. APROVADOS FINANCIAMENTO"; obra entregue vai para "1. CASAS ENTREGUES".</li>
<li><b>Recursos próprios</b> continua informado (com <code>composicao_inconsistente</code>). Composição de custos e cronograma saem do jsonb e viram tabelas.</li>
<li><b>Regra geral de dados:</b> o sistema nunca inventa nem preenche dados pessoais, motivos, datas ou valores de registros existentes. Criam-se campos, telas e listas de pendência; o usuário preenche.</li>
</ul></div>


# 2. Prompt geral

Cole este prompt primeiro. Ele não altera nada: apenas prepara o Claude Code e pede um diagnóstico.

```text
Você vai me ajudar a evoluir o ObraFlow, um sistema de gestão de clientes, processos e obras financiadas pela Caixa Econômica (programa habitacional). Stack: frontend do projeto atual + Supabase (Postgres, Auth, Storage, RLS).

CONTEXTO DO NEGÓCIO
- Fluxo comercial: Lead → Simulação → Reunião (opcional) → Documentação → Análise de crédito → Aprovada/Reprovada → Contrato assinado. Ao aprovar, o lead vira OBRA.
- Fluxo da obra: Projeto → Licenças → Eng. Caixa → Conformidade → Contrato → Execução → Entregue. "Stand by" NÃO é etapa: vira duas ações sobre a etapa atual, **Pausar** (o processo continua depois) e **Encerrar** (o cliente desistiu ou cancelou), além de **Reativar** (5.31).
- Etapas (comerciais e de obra) PODEM voltar (ex.: Eng. Caixa → Projeto por documentação). Nunca bloquear; registrar a transição com motivo opcional.
- Medições da Caixa: A solicitar → Solicitada → Laudo emitido → Liberada → Repassada. "Liberada" = a Caixa depositou na conta do CLIENTE. "Repassada" = o cliente transferiu para a EMPRESA. Só o repasse é receita da empresa. Um repasse pode ser parcial e acontecer em várias vezes.
- Um pagamento (lançamento) pode ser rateado entre várias obras, por percentual, valor ou partes iguais, ou ser custo geral do escritório.
- Pós-obra: depois de Entregue, o cliente pede manutenções (normalmente pelo WhatsApp). O SDR abre o chamado; o coordenador agenda; cada reparo tem seu responsável; o chamado só conclui com fotos do serviço e termo assinado pelo cliente.
- Relatório semanal de obra: o estagiário preenche no celular (% por etapa, fotos e vídeos), o engenheiro revisa e o cliente recebe pelo WhatsApp um link fixo da obra.
- O cliente NÃO tem login no sistema. Ele acessa links próprios (confirmar visita, assinar termo, acompanhar a obra) validados pelos 5 primeiros dígitos do CPF.
- Os arquivos terminam no Google Drive (integração já existente), na pasta do cliente, que muda de lugar conforme a etapa.

REGRAS DE TRABALHO
1. NÃO altere nada ainda. Primeiro leia: todas as migrations em supabase/migrations, os tipos gerados do Supabase, as queries/hooks que alimentam cada tela (Dashboard, Comercial, Obras, Medições, Financeiro, DRE, Lançamentos, Por obra) e os componentes de cards/gráficos.
2. Me devolva um RELATÓRIO com: (a) tabelas e campos existentes relevantes; (b) para cada migration M01–M14 que vou te passar, o que já existe, o que precisa ALTERAR e o que precisa CRIAR; (c) riscos de dados (registros que vão precisar de conversão, ex.: medições com status "Paga", obras em "Stand By", lançamentos sem categoria).
3. Princípio de fonte única: todo número exibido em tela vem de uma VIEW ou FUNCTION do Postgres. O frontend apenas exibe e filtra por período. Nada de somar/contar no componente.
4. Toda migration nova deve: ser idempotente quando possível (IF NOT EXISTS), ter migração de dados explícita para registros antigos, manter RLS habilitado com as mesmas políticas de acesso por empresa/usuário já usadas no projeto, e vir com um bloco de rollback comentado.
5. Use os nomes que JÁ EXISTEM no projeto. Os nomes que eu passar são sugestões; mapeie e me mostre o mapeamento.
6. Trabalhe em fases: banco (M01→M14) → telas, uma por vez. Ao fim de cada fase, rode os testes/critérios de aceite que eu enviar e me mostre o resultado.
7. Formatação: moeda pt-BR (R$ 1.234,56; em cards grandes R$ 1,2 mi / R$ 93 mil), datas dd/mm/aaaa, percentuais com no máximo 1 casa.
8. Estados vazios: nunca mostrar "R$ 0" sem contexto ou gráfico quebrado. Mostrar frase explicando + botão de ação.

9. PRESERVAÇÃO (regra mais importante): as imagens do documento mostram o que MUDA, não tudo o que existe. Nenhum botão, campo, aba, filtro, modal, relatório ou ação que exista hoje pode ser removido só porque não aparece na imagem. Antes de alterar cada tela, gere um INVENTÁRIO (todos os botões, campos, abas, filtros, ações e relatórios dela, com o arquivo/componente onde estão). Ao terminar, mostre o inventário antes × depois. Remoção só com minha aprovação explícita. A lista do capítulo 3.8 do documento é o mínimo que deve continuar existindo.

Comece pelo relatório do item 2 e pelo inventário completo de todas as telas. Não escreva código ainda.
```


# 3. Princípios que valem para o sistema inteiro

## 3.1 Fonte única de cada número
Cada número do sistema tem **uma** view ou função responsável. As telas consomem essas views. Se dois cards mostram "valor liberado", os dois leem `vw_medicao_saldo`. Isso elimina as divergências vistas hoje.

## 3.2 Período
- Toda tela principal (Comercial, Obras, Financeiro, DRE) tem um **seletor de período**: Mês, Trimestre, Ano, Personalizado (padrão: mês atual).
- Cada card diz o seu recorte no rótulo: "· dez", "· agora", "· 30 dias".
- Comparação com o período anterior é mostrada **em valor absoluto** ("nov: R$ 22.080 · −R$ 22.080"). Percentual de variação só aparece quando a base anterior for maior que zero **e** os dois valores tiverem o mesmo sinal. Caso contrário, mostra só a diferença em reais. Isso evita "−523%" e "+∞%".
- Comparar mês parcial: quando o período for o mês corrente, comparar com o mesmo intervalo de dias do mês anterior (1 a 15/12 contra 1 a 15/11).

## 3.3 Cores com significado
| Cor | Uso exclusivo |
|---|---|
| Vermelho | Atrasado, vencido, saída de dinheiro, resultado negativo |
| Âmbar / laranja | Em risco, atenção, a vencer, liberado sem repasse |
| Verde | Em dia, recebido, pago, concluído |
| Azul | Ação principal (botões), informação, em andamento |
| Cinza | Neutro: etapas do processo, sem dado, pausado |

Etapas do processo usam cinza neutro. Laranja deixa de ser a cor de "Execução", porque laranja significa alerta.

## 3.4 Estados vazios
Todo card ou gráfico sem dados mostra: uma frase do que significa ("Nenhuma conta vencendo nos próximos 7 dias") e, quando fizer sentido, um botão ("Lançar conta a pagar"). Um gráfico de pizza com total zero mostra o anel cinza e o texto "sem dados no período", nunca "clique R$1".

## 3.5 Histórico (auditoria)
Toda mudança de etapa, status de medição, repasse, rateio e edição de valor grava uma linha no histórico (quem, quando, de → para, motivo). O Histórico atual da ficha do cliente já faz isso; mantenha e estenda.

## 3.6 Números "calculados" x "informados"
- **Informados** pelo usuário: valores de venda, financiado, subsídio, percentuais liberados, valores pagos, datas.
- **Calculados** pelo banco: tudo o que é soma, média, contagem, saldo, percentual acumulado, dias em etapa, status derivado ("A solicitar", "Atrasada", "Em risco").
- Campos calculados **nunca** são editáveis na tela.

## 3.7 Configurações (tabela `configuracoes`)
Os limites usados pelas regras ficam numa tabela, editável em Configurações:

| Chave | Padrão | Uso |
|---|---|---|
| `dias_alerta_medicao` | 30 | Obra em execução sem medição há mais de X dias vira "A solicitar" |
| `dias_alerta_repasse` | 5 | Medição liberada sem repasse há mais de X dias gera alerta "cobrar cliente" |
| `dias_alerta_laudo` | 10 | Laudo emitido há X dias sem liberação gera alerta |
| `dias_lead_parado` | 7 | Lead sem movimentação há X dias aparece em "Leads parados" |
| `dias_arquivar_lead` | 60 | Lead parado há X dias é arquivado automaticamente (sai do kanban, continua nos relatórios) |
| `dias_risco_prazo` | 15 | Obra a menos de X dias da previsão com físico abaixo do esperado vira "Em risco" |
| `pp_divergencia_custo` | 10 | Custo realizado acima do físico em mais de X p.p. gera alerta |
| `limite_cards_kanban` | 20 | Cartões exibidos por coluna no pipeline antes do "ver todos" |
| `po_dias_sem_agendar` | 2 | Chamado de pós-obra em aberto há mais de X dias sem agendamento vira alerta vermelho |
| `po_horas_urgente` | 4 | Chamado urgente sem agendamento há X horas avisa o coordenador e o CEO de novo |
| `po_link_dias_validade` | 7 | Validade do link de confirmar visita e de assinar termo |
| `relatorio_prazo_semana` | sexta 18:00 | Obra em execução sem relatório da semana até esse horário entra no Hoje |
| `pp_salto_relatorio` | 30 | Etapa que subir mais que X p.p. numa semana pede conferência do engenheiro |
| `semanas_sem_avanco` | 3 | Etapa iniciada e não concluída sem avanço há X relatórios gera aviso |
| `pp_abaixo_previsto` | 3 | Obra com % geral abaixo do previsto no cronograma em mais de X p.p. aparece no Hoje |
| `pp_sugerir_medicao` | [definir] | Executado (relatório) − último % liberado pela Caixa acima de X p.p. sugere pedir medição |
| `video_max_segundos` | 120 | Duração máxima de vídeo no celular |
| `drive_tentativas` | 3 | Tentativas de envio ao Drive antes de marcar erro e avisar |
| `drive_ligado` | 0 | Chave "Drive ligado/desligado" (0 ou 1). Desligado, os arquivos ficam no Supabase como pendentes; ao ligar, a fila envia tudo |

**Decisão de 24/12/2026 sobre estes limites.** Os valores da coluna "Padrão" são só **sugestões** da especificação. As chaves de **regra de negócio** nascem **em branco** (`valor` aceita `null`) e o Bruno as preenche em Configurações › Prazos; **em branco = a regra/alerta fica desligado** (`cfg()` devolve `null` e a view ignora a regra). Nenhum número padrão escondido no código ou no banco substitui o branco. Só as chaves **técnicas** (`limite_cards_kanban`, `video_max_segundos`, `drive_tentativas`, `drive_ligado`) mantêm o valor da tabela. `dias_alerta_medicao`, `dias_alerta_laudo` e `dias_alerta_repasse` **não são chaves novas**: são os prazos que já existem em `config` (`pls_intervalo_dias`, `pagamento_apos_laudo_dias`, `recebimento_pendente_alerta_dias`), com o valor atual. O prazo (`meta_dias`) de cada etapa da obra também nasce em branco. A tela Configurações › Prazos mostra tudo num lugar só, sem o mesmo prazo em dois lugares.


## 3.8 Funções que já existem e não podem sumir

As imagens mostram o que muda. Tudo abaixo já existe no ObraFlow e **continua existindo**, mesmo quando não aparece numa imagem. O Claude Code completa esta lista com o inventário que ele mesmo gera (prompt geral, regra 9).

| Onde | Função existente | Observação |
|---|---|---|
| Financeiro · Lançamentos | **Gerar relatório** do filtro atual | Mantido (imagem 5.9) |
| Financeiro · Lançamentos | **Salvar filtro**; filtros de status, obra, categoria, forma de pagamento, conta, período, valor mín./máx., busca | Secundários vão para "Mais filtros" |
| Financeiro · Lançamentos | Editar / Excluir | Vão para o menu ⋯ |
| Novo lançamento | **Parcelar**: nº de parcelas, vencimento de cada parcela ("edite conforme o boleto"), valor por parcela, "Gerar N parcelas" | Passa a funcionar junto com o rateio (5.10) |
| Novo lançamento | **Visualizar relatório** do pagamento | Mantido no rodapé |
| Novo lançamento | Entrada/Saída, categoria, descrição, valor, data, forma de pagamento, status, vencimento, obra, conta (com "+"), observações | Campo obra vira o bloco de rateio |
| Financeiro da obra (Por obra → Ver detalhes) | Abas **Visão geral, Fluxo de caixa, Orçado × Realizado, Lançamentos, Recebimentos** e **Gerar relatório** | Fluxo de caixa redesenhado (5.13) |
| Financeiro da obra · Fluxo de caixa | Períodos Hoje / 7 dias / 30 dias / Personalizado | Mantidos; "Obra inteira" vira o padrão |
| Financeiro · Visão geral | Cards **Pagos (confirmados), A vencer, Vencidos** clicáveis com lista; **Vencimentos pendentes** em pizza clicável; fluxo mensal | Mantidos e corrigidos (5.8) |
| Financeiro · DRE | Grupos e categorias expansíveis | Mantidos (5.11) |
| Ficha da obra · Editar | Dados do cliente, renda bruta, aviso **"Financiado + Recursos próprios + Subsídio ≠ Valor de venda"**, **Lucro previsto (%), Lucro previsto (R$), Custo máximo permitido**, engenheiro, data de assinatura, previsão de término, observações | Base do cronograma (5.12). "Editar" vira botão; o formulário é o mesmo |
| Ficha da obra · Cronograma físico-financeiro | **Composição de custos** (itens com incidência % e custo proposto), **Cronograma mensal** com duração, **Salvar cronograma**, nota sobre Orçado × Realizado | Cálculo corrigido (5.12) |
| Ficha da obra | Abas Perfil, Medições, Documentos (upload por documento, documentos do dependente), **Histórico** (busca e filtros Comercial, Obras, Serviços técnicos, Documentos, Medições, Sistema) | Mantidas |
| Medições | Editar medição, **histórico de status**, **Excluir**, "+ Medição" | Status renomeados (M04) |
| Obras | Busca de cliente, filtros por etapa com contagem, **+ Nova obra** | Mantidos |
| Comercial | Pipeline (kanban), Propostas em andamento, + Novo lead, Geradores de negócio, Contratos fechados, Insights do período, períodos 7D a 360D | Mantidos |
| Serviços · Comercial | Kanban com etapas Novo lead → Concluído, cards com cliente, serviço, valor, indicação, responsável; "+ Novo serviço" | Card passa a ser a proposta (5.15) |
| Serviços · Novo serviço | Nome, CPF/CNPJ (preenche se já existir), telefone, e-mail, serviços do catálogo com valor, "+ Adicionar serviço", responsável, status de execução, indicador com "+", % de comissão, nota do parcelamento da comissão, observações | Aviso de duplicidade nos 4 campos (5.16) |
| Serviços · Ficha | Abas Geral, Orçamento, Tarefas, Cronograma, Financeiro, Arquivos, Histórico, Editar; **Gerar relatório** em todas; botão de avançar etapa; cards Valor da proposta e Comissão | Acrescenta Aditivos (5.17) |
| Serviços · Tarefas | Lista / Kanban, fases, checkboxes, "Carregar checklist padrão" | Carregamento único (5.19) |
| Serviços · Cronograma | Gantt com data de início e fim por tarefa | Mantido |
| Serviços · Financeiro do serviço | Cards, lista de entradas e saídas, marcar pago, excluir, **+ Novo lançamento** (Pagamento do cliente com parcelas / Outra despesa) | "Já lançado" vira "Saídas" (5.20) |
| Serviços · Equipe | Card por responsável com serviços atribuídos | Agrupado por proposta (5.22) |
| Serviços · Financeiro | Dashboard e Lançamentos, contas a receber/pagar clicáveis, fluxo mensal, pizza de parcelas vencendo, distribuição de saídas por grupo, + Novo lançamento | Corrigido e separado de Obras (5.21) |
| Linha de etapas (todas as fichas) | Modelo atual: círculos coloridos por etapa, ✓ nas concluídas, número na atual com destaque, data e hora abaixo | Mantido como padrão (5.0) |
| Geral | Alertas (contador), Serviços técnicos, Configurações, Sair | Alertas vira o sino. **Pós-obra** entra no menu entre Serviços técnicos e Configurações |
| Ficha da obra · abas (v4) | Resumo · Medições · Cronograma · **Relatórios semanais** · Documentos · Financeiro · Histórico, iguais em todas as telas da obra | Relatórios semanais é nova. Não existe aba "Entrega": os termos ficam em Documentos (grupo 6) |
| Relatório semanal (modelo em Word usado hoje) | Obra, endereço, data do levantamento; 17 etapas com % anterior, % atual e variação; serviços executados; serviços planejados; ocorrências | Tudo continua, agora no sistema (5.27). As fotos deixam de ir separadas no grupo |
| Integração com o Google Drive | Pastas 2.0 - FINANCIAMENTO › 1. APROVADOS FINANCIAMENTO › 2. OBRA EM ANDAMENTO › 1. CASAS ENTREGUES e a pasta de cada cliente com CONTRATO, DOCS PESSOAIS, ENGENHARIA E CONFORMIDADE, MEDIÇOES, PROJETOS | Estrutura mantida. O sistema passa a mover a pasta pela etapa e a numerar as subpastas (5.30). Nada é apagado |



# 4. Modelo de dados e migrations

## 4.1 Visão geral

| # | Migration | O que resolve |
|---|---|---|
| M01 | Configurações e catálogos | Limites das regras, etapas de obra e comerciais com ordem e meta, motivos de retorno |
| M02 | Obras: cadastro, pausa e histórico de etapas | Stand by vira pausa; tempo por etapa somando todas as passagens; "voltou Nx"; prazo e risco |
| M03 | Documentos da obra | Checklist por etapa, contador por grupo, validade, aviso ao avançar |
| M04 | Medições, liberação e repasse | Novos status, repasse parcial, "a receber dos clientes", receita automática |
| M05 | Financeiro: categorias, status, parcelas e rateio | Pagos / a vencer / vencidos, parcelamento + rateio entre obras, custo geral, pendências |
| M06 | Lucro previsto, composição de custos, cronograma e DRE | Corrige o cronograma (% do mês), custo orçado pelo lucro previsto, capital de giro, DRE caixa e competência |
| M07 | Comercial: origens, parceiros, histórico, conversão | Funil por histórico, ticket médio correto, parceiros e comissões, converter em obra |
| M08 | Alertas e insights | Sino, tela Hoje e "Insights do período" com regras explícitas |
| M09 | Segurança, índices e tipos | RLS, índices, tipos do Supabase, tarefas agendadas |
| M10 | Serviços técnicos (separado) | Cliente único com aviso de duplicidade, proposta com itens, aditivos, tarefas sem repetição, orçamento com margem, financeiro próprio |
| M11 | Documentos por município, arquivos e Google Drive (v4) | Declaração de construção e inscrição imobiliária por município; grupo Entrega; fila de arquivos celular → Supabase → Drive; pasta do cliente que muda de lugar pela etapa; subpastas numeradas |
| M12 | Links do cliente e assinaturas (v4) | Cliente sem login: link com token + 5 primeiros dígitos do CPF; confirmar visita, assinar termos, acompanhar a obra; mensagem pronta para o WhatsApp |
| M13 | Pós-obra (v4) | Chamados com vários reparos e responsáveis, garantia por tipo, agendamento, execução, conclusão com fotos e termo assinado, custos na obra |
| M14 | Relatório semanal de obra (v4) | % por etapa com anterior automático, peso, variação, previsto × realizado, fotos e vídeos por etapa, revisão, envio e "visto" |

**Como o Claude Code deve tratar cada migration**

1. Procurar no projeto a tabela equivalente (ex.: `obras` pode se chamar `clientes`, `projetos` ou `obras`).
2. Comparar campo a campo com a tabela "Proposta" e listar: **já existe** (mesmo significado), **existe com outro nome** (mapear), **falta** (criar), **existe com significado diferente** (alterar com migração de dados).
3. Escrever a migration nova (um arquivo por M), com migração de dados e rollback comentado.
4. Não apagar colunas antigas na mesma migration. Marcar como obsoletas e remover só depois que as telas novas estiverem no ar.


## M01 · Configurações e catálogos

**Objetivo.** Tirar das telas os números "mágicos" (30 dias, 7 dias...) e as listas fixas (etapas), e colocar no banco.

**O que procurar na migration antiga:** enum ou texto livre de etapa (ex.: `etapa text` com valores 'Projeto', 'Stand By'...); enum de etapas comerciais; qualquer tabela de configurações.

**Criar**

```sql
-- Limites usados pelas regras (editáveis em Configurações)
create table if not exists configuracoes (
  chave      text primary key,
  valor      numeric not null,
  descricao  text
);
insert into configuracoes (chave, valor, descricao) values
 ('dias_alerta_medicao',30,'Execução sem medição há mais de X dias = A solicitar'),
 ('dias_alerta_repasse',5,'Liberada sem repasse há X dias = cobrar cliente'),
 ('dias_alerta_laudo',10,'Laudo emitido há X dias sem liberação'),
 ('dias_lead_parado',7,'Lead sem movimentação'),
 ('dias_arquivar_lead',60,'Arquivar lead parado'),
 ('dias_risco_prazo',15,'Janela de risco antes da previsão de término'),
 ('pp_divergencia_custo',10,'Custo acima do físico (pontos percentuais)'),
 ('limite_cards_kanban',20,'Cartões por coluna no pipeline')
on conflict (chave) do nothing;

create or replace function cfg(p text) returns numeric
language sql stable as $$ select valor from configuracoes where chave = p $$;

-- Etapas da obra (Stand by NÃO entra aqui)
create table if not exists etapas_obra (
  id        smallint primary key,
  nome      text unique not null,
  ordem     smallint not null,
  meta_dias int,                 -- meta configurável por etapa
  final     boolean default false
);
insert into etapas_obra values
 (1,'Projeto',1,15,false),(2,'Licenças',2,10,false),(3,'Eng. Caixa',3,20,false),
 (4,'Conformidade',4,30,false),(5,'Contrato',5,20,false),(6,'Execução',6,120,false),
 (7,'Entregue',7,null,true)
on conflict (id) do nothing;   -- metas acima são sugestões: ajustar em Configurações

-- Etapas comerciais
create table if not exists etapas_comerciais (
  id       smallint primary key,
  nome     text unique not null,
  ordem    smallint not null,
  opcional boolean default false,       -- Reunião
  tipo     text not null check (tipo in ('andamento','ganho','perda'))
);
insert into etapas_comerciais values
 (1,'Lead',1,false,'andamento'),(2,'Simulação',2,false,'andamento'),
 (3,'Reunião',3,true,'andamento'),(4,'Documentação',4,false,'andamento'),
 (5,'Análise de crédito',5,false,'andamento'),(6,'Aprovada',6,false,'ganho'),
 (7,'Contrato assinado',7,false,'ganho'),(99,'Reprovada',99,false,'perda')
on conflict (id) do nothing;

-- Motivos para quando algo volta de etapa/status
create table if not exists motivos_retorno (
  id       serial primary key,
  contexto text not null check (contexto in ('obra','lead','medicao')),
  nome     text not null
);
insert into motivos_retorno (contexto,nome) values
 ('obra','Documentação pendente'),('obra','Exigência da Caixa'),('obra','Ajuste de projeto'),('obra','Outro'),
 ('lead','Cliente pediu nova reunião'),('lead','Documento reenviado'),('lead','Nova simulação'),('lead','Outro'),
 ('medicao','Vistoria refeita pela Caixa'),('medicao','Divergência no PLS'),('medicao','Documento pendente'),('medicao','Outro');
```

**Migração de dados:** nenhuma ainda (as tabelas que usam esses catálogos são alteradas em M02 e M07).

```text
[M01] Leia as migrations existentes e localize como etapas de obra, etapas comerciais e limites (dias) estão definidos hoje. Crie a migration M01 com: tabela configuracoes + função cfg(chave); catálogo etapas_obra (Projeto→Entregue, SEM Stand by, com ordem e meta_dias); catálogo etapas_comerciais (com flag opcional para Reunião e tipo andamento/ganho/perda); motivos_retorno por contexto (obra, lead, medicao). Use o SQL de referência do documento, adaptando nomes ao projeto. Se já existir enum de etapas, NÃO remova ainda: crie o catálogo e um mapeamento texto→id para usar na M02. Habilite RLS com leitura para usuários autenticados e escrita só para admin. Inclua rollback comentado. Mostre o SQL antes de aplicar.
```


## M02 · Obras: cadastro, pausa e histórico de etapas

**Objetivo.** (1) Stand by deixa de ser etapa e vira duas ações: **Pausar** (continua depois, na mesma etapa) e **Encerrar** (desistiu ou cancelou), com **Reativar** (imagem 5.31). (2) Toda passagem por etapa fica registrada, inclusive retornos. (3) O banco calcula dias na etapa, "voltou Nx", prazo e risco. (4) Cadastro incompleto vira uma lista de pendências.

**O que procurar na migration antiga:** tabela de obras/clientes; coluna de etapa (texto/enum); log de histórico (a aba Histórico já registra "moveu o cliente de Execução para Entregue": usar essa fonte para preencher o histórico novo).

**Alterar / criar em `obras`**

| Campo | Tipo | Regra |
|---|---|---|
| `etapa_id` | smallint → etapas_obra | substitui o texto atual |
| `pausada` | boolean default false | obra parada na etapa atual (substitui a etapa "Stand By") |
| `pausada_desde`, `motivo_pausa_id`, `detalhe_pausa`, `previsao_retomada` | timestamptz, fk `motivos_retorno` (contexto `pausa`), text, date | preenchidos ao pausar |
| `encerrada` | boolean default false | processo encerrado (desistiu ou cancelou); sai de contagens, funil e alertas |
| `encerrada_em`, `encerramento_tipo`, `motivo_encerramento_id`, `detalhe_encerramento` | timestamptz, text (`desistiu`/`cancelado`), fk `motivos_retorno` (contexto `encerramento`), text | preenchidos ao encerrar |
| `lembrar_em` | date | só para `desistiu`: 3 meses, 6 meses ou 1 ano a partir do encerramento; nulo = não lembrar |
| `etapa_guardada` | text | etapa em que a obra estava quando foi encerrada (fica no histórico; a coluna `etapa` não muda) |
| `reativada_em`, `reativado_lead_id` | timestamptz, uuid → leads | preenchidos ao reativar (aponta para o processo novo) |
| `valor_venda` | numeric(14,2) | informado |
| `valor_financiado` | numeric(14,2) | informado |
| `valor_subsidio` | numeric(14,2) | informado |
| `valor_fgts` | numeric(14,2) default 0 | informado (opcional) |
| `recursos_proprios` | gerado | `greatest(valor_venda − financiado − subsídio − fgts, 0)` |
| `composicao_inconsistente` | gerado | `financiado + subsídio + fgts > valor_venda` |
| `base_medicao` | numeric(14,2) | valor do contrato com a Caixa usado nos PLS; padrão = financiado + subsídio; editável |
| `data_assinatura`, `previsao_termino`, `data_entrega` | date | informados |
| `responsavel_id` | uuid → usuários | obrigatório em obras novas |
| `area_m2`, `com_muro`, `cidade` | numeric, boolean, text | cadastro |
| `lead_id` | uuid → leads | preenchido na conversão (M07) |

```sql
create table if not exists obra_etapa_historico (
  id          bigserial primary key,
  obra_id     uuid not null references obras(id) on delete cascade,
  etapa_id    smallint not null references etapas_obra(id),
  entrou_em   timestamptz not null default now(),
  saiu_em     timestamptz,
  direcao     text not null default 'avanco' check (direcao in ('inicio','avanco','retorno')),
  motivo_id   int references motivos_retorno(id),
  observacao  text,
  usuario_id  uuid default auth.uid()
);
create index on obra_etapa_historico (obra_id, entrou_em);

-- Mudar etapa SEMPRE por esta função (captura motivo e fecha a passagem anterior)
create or replace function fn_mudar_etapa_obra(p_obra uuid, p_etapa smallint,
  p_motivo int default null, p_obs text default null, p_forcar boolean default false)
returns jsonb language plpgsql security definer as $$
declare v_atual smallint; v_dir text; v_falta jsonb;
begin
  select etapa_id into v_atual from obras where id = p_obra for update;
  if v_atual = p_etapa then return jsonb_build_object('ok',true); end if;
  -- documentos obrigatórios faltando (M03): devolve aviso, só segue com p_forcar
  select coalesce(jsonb_agg(nome),'[]') into v_falta from fn_docs_faltantes(p_obra, v_atual);
  if jsonb_array_length(v_falta) > 0 and not p_forcar and
     (select ordem from etapas_obra where id=p_etapa) > (select ordem from etapas_obra where id=v_atual) then
    return jsonb_build_object('ok',false,'docs_faltando',v_falta);
  end if;
  v_dir := case when (select ordem from etapas_obra where id=p_etapa)
                   < (select ordem from etapas_obra where id=v_atual) then 'retorno' else 'avanco' end;
  update obra_etapa_historico set saiu_em = now() where obra_id = p_obra and saiu_em is null;
  insert into obra_etapa_historico (obra_id, etapa_id, direcao, motivo_id, observacao)
       values (p_obra, p_etapa, v_dir, p_motivo, p_obs);
  update obras set etapa_id = p_etapa,
         data_entrega = case when p_etapa = 7 then p_data_entrega else data_entrega end  -- informada pelo usuário; nunca current_date (decisão de 23/12/2026, migration 064)
   where id = p_obra;
  return jsonb_build_object('ok',true,'direcao',v_dir);
end $$;
```

**Pausar, encerrar e reativar** (decisão de 23/12/2026, imagem 5.31). O "Stand by" antigo misturava quem vai continuar e quem desistiu. O botão da obra (e o do lead) vira **"Pausar ou encerrar ▾"**.

| Ação | O que pede | O que faz |
|---|---|---|
| **Pausar** (`fn_pausar_obra(obra, motivo_id, detalhe, previsao_retomada)`) | Motivo (lista em Configurações; padrão: Problema na renda / crédito · Aguardando documento do cliente · Pendência na Caixa · Pedido do cliente · Outro), detalhe ("o que falta para continuar") e previsão para retomar | `pausada=true`, `pausada_desde=now()`, abre uma linha em `obra_pausas(obra_id, inicio, fim)` e grava no histórico geral. A obra **fica na etapa atual**. **O tempo pausado não conta** para a etapa nem como atraso (descontado em `vw_obra_tempo_etapa`). Na `previsao_retomada` aparece no Hoje "retomar ou prorrogar" |
| **Retomar** (`fn_retomar_obra(obra)`) | nada | `pausada=false`, fecha a linha de `obra_pausas` |
| **Encerrar** (`fn_encerrar_obra(obra, tipo, motivo_id, detalhe, lembrar_em)`) | **Tipo**: *Desistiu* ("pode voltar um dia"; escolhe **lembrar em** 3 meses / 6 meses / 1 ano / não lembrar) ou *Cancelado* (definitivo, sem lembrete). **Motivo** (lista em Configurações; padrão: Sem recurso para a entrada · Problema de renda / crédito · Desistiu da compra · Comprou com outra empresa · Cancelou a aprovação na Caixa · Outro) | `encerrada=true`, `etapa_guardada` = etapa atual, fecha qualquer pausa aberta, grava no histórico. **Sai de contagens, funil e alertas** e entra no relatório "perdidos por motivo" (`vw_encerradas_por_motivo`). Enfileira `mover_pasta` para `2.0 - FINANCIAMENTO / DESISTENTES E CANCELADOS` (M11). Na data de `lembrar_em`, o cliente aparece no Hoje e no Comercial como "tentar de novo" |
| **Reativar** (`fn_reativar_obra(obra)`) | nada (confirma) | **Abre um processo novo**: um lead na etapa **Simulação** para o mesmo cliente, com o cadastro já preenchido. O processo antigo **fica guardado** no histórico (com o motivo) e aponta para o novo (`reativado_lead_id`). A pasta do Drive volta para `2.0 - FINANCIAMENTO`. Não recadastra o cliente |
| **Apagar obra** | — | continua **separada**, no menu ⋯, só para cadastro errado, com a trava atual (bloqueia se houver lançamentos) |

Vale para **obras e para leads**: as mesmas colunas e funções existem em `leads` (`fn_pausar_lead`, `fn_encerrar_lead`, `fn_reativar_lead`, M07). Encerrada não é etapa: a etapa original continua gravada.

**Views**

```sql
-- Dias por etapa: soma de TODAS as passagens, descontando pausas
create or replace view vw_obra_tempo_etapa as
select h.obra_id, h.etapa_id,
       count(*)                                   as passagens,
       count(*) filter (where h.direcao='retorno') as retornos,
       sum( extract(epoch from (coalesce(h.saiu_em, now()) - h.entrou_em))/86400
            - coalesce((select sum(extract(epoch from (least(coalesce(p.fim,now()),coalesce(h.saiu_em,now()))
                                - greatest(p.inicio,h.entrou_em)))/86400)
                        from obra_pausas p where p.obra_id=h.obra_id
                          and p.inicio < coalesce(h.saiu_em,now()) and coalesce(p.fim,now()) > h.entrou_em),0)
          )::int                                  as dias
from obra_etapa_historico h group by h.obra_id, h.etapa_id;

-- Situação de cada obra
create or replace view vw_obra_status as
select o.id as obra_id, o.etapa_id, e.nome as etapa, o.pausada,
       t.dias as dias_na_etapa, t.retornos as voltou_vezes, e.meta_dias,
       case when o.previsao_termino < current_date and not e.final
            then current_date - o.previsao_termino end as dias_atraso,
       case
         when e.final then 'entregue'
         when o.pausada then 'pausada'
         when o.previsao_termino < current_date then 'atrasada'
         when (e.meta_dias is not null and t.dias > e.meta_dias)
           or (e.nome='Execução' and coalesce(m.dias_sem_medicao, 9999) > cfg('dias_alerta_medicao'))
           or (o.previsao_termino - current_date <= cfg('dias_risco_prazo')
               and coalesce(m.pct_liberado_acum,0) < 90)
           then 'em_risco'
         else 'no_prazo' end as situacao
from obras o
join etapas_obra e on e.id = o.etapa_id
left join vw_obra_tempo_etapa t on t.obra_id=o.id and t.etapa_id=o.etapa_id
left join vw_obra_medicao_resumo m on m.obra_id = o.id;   -- criada na M04

-- Estatística por etapa (tela Obras · visão geral)
create or replace view vw_etapas_stats as
select e.id, e.nome, e.ordem, e.meta_dias,
  (select count(*) from obras o where o.etapa_id=e.id and not o.pausada)          as obras_agora,
  (select round(avg(t.dias)) from vw_obra_tempo_etapa t
     where t.etapa_id=e.id and not exists (select 1 from obra_etapa_historico h
       where h.obra_id=t.obra_id and h.etapa_id=e.id and h.saiu_em is null))       as tempo_medio_dias,
  (select count(distinct obra_id) from obra_etapa_historico h
     where h.etapa_id=e.id and h.direcao='retorno')                                 as voltaram,
  (select count(*) from vw_obra_status s where s.etapa_id=e.id
     and not s.pausada and s.meta_dias is not null and s.dias_na_etapa > s.meta_dias) as acima_meta
from etapas_obra e;

-- Cadastro incompleto: lista do que falta
create or replace view vw_obra_cadastro_incompleto as
select id as obra_id, array_remove(array[
  case when cidade is null then 'cidade' end,
  case when coalesce(valor_venda,0)=0 then 'valor de venda' end,
  case when data_assinatura is null and etapa_id >= 6 then 'data de assinatura' end,
  case when previsao_termino is null and etapa_id >= 6 then 'previsão de término' end,
  case when data_entrega is null and etapa_id = 7 then 'data de entrega' end,
  case when responsavel_id is null then 'responsável' end], null) as faltando
from obras;
```

**Tempo médio:** é a média, entre as obras que **já saíram** da etapa, da soma de dias de todas as passagens de cada obra (sem as pausas). Obras que ainda estão na etapa entram em "obras agora" e "acima da meta", não na média. Assim o número não fica artificialmente baixo.

**Migração de dados**

1. Mapear o texto atual da etapa para `etapa_id`.
2. Obras com etapa "Stand By" (decisão de 23/12/2026; hoje são 4). A migração **só troca o estado**, e **deixa em branco motivo, detalhe e datas** (o usuário preenche no sistema; nada é inventado):
   - **MARIA SIBELLE** → `pausada = true`, etapa `projeto`.
   - **CLEMILTON** → `encerrada = true`, tipo `desistiu`, `etapa_guardada = conformidade`.
   - **ELLEN THAYNA** → `encerrada = true`, tipo `desistiu`, `etapa_guardada = eng_caixa`.
   - **FERNANDA BRUNA** → `encerrada = true`, tipo `desistiu`, `etapa_guardada = conformidade`.
   - Para as 4, a coluna `etapa` volta a ser a etapa guardada; motivo, detalhe, `lembrar_em` e `previsao_retomada` ficam nulos; a lista de pendências mostra "preencher motivo". As pastas do Drive das encerradas serão movidas quando o Drive for ligado.
3. Preencher `obra_etapa_historico` a partir do log atual ("moveu o cliente de X para Y" com data). Obras sem log recebem uma linha `inicio` com `entrou_em = created_at`.
4. Obras "Entregue" com valores zerados aparecem em `vw_obra_cadastro_incompleto`: não inventar valores.

```text
[M02] Crie a migration M02 para obras, seguindo a seção M02 do documento.
1) Compare a tabela de obras/clientes atual com a lista de campos proposta e me mostre o mapeamento (existe / outro nome / falta / significado diferente).
2) Crie: etapa_id (fk etapas_obra), pausada (motivo, detalhe, previsão de retomada), encerrada (tipo desistiu/cancelado, motivo, detalhe, lembrar_em, etapa_guardada), reativada_em/reativado_lead_id, tabela obra_pausas, campos financeiros (valor_venda, valor_financiado, valor_subsidio, valor_fgts, base_medicao), colunas geradas recursos_proprios e composicao_inconsistente, datas (assinatura, previsão, entrega), responsavel_id, area_m2, com_muro, cidade, lead_id.
3) Crie obra_etapa_historico e as funções fn_mudar_etapa_obra (com motivo e aviso de documentos faltando, que só avança com p_forcar=true), fn_pausar_obra, fn_retomar_obra, fn_encerrar_obra e fn_reativar_obra (seção "Pausar, encerrar e reativar", imagem 5.31). Toda mudança de etapa no app deve passar a usar fn_mudar_etapa_obra (procure no frontend onde a etapa é alterada hoje e liste esses pontos).
4) Crie as views vw_obra_tempo_etapa, vw_obra_status, vw_etapas_stats, vw_obra_cadastro_incompleto (vw_obra_status depende de vw_obra_medicao_resumo da M04: crie primeiro uma versão provisória ou ordene a criação).
5) Migração de dados: converter etapa texto→id; as 4 obras em "Stand By" são convertidas como descrito na migração de dados (MARIA SIBELLE pausada em projeto; CLEMILTON, ELLEN THAYNA e FERNANDA BRUNA encerradas como "desistiu", com a etapa guardada informada) deixando motivo, detalhe e datas em branco; popular obra_etapa_historico a partir do log de histórico existente.
6) RLS igual à tabela de obras atual. Rollback comentado. Me mostre o SQL e o relatório de dados afetados antes de aplicar.
```


## M03 · Documentos da obra

**Objetivo.** Cada documento sabe a que grupo pertence, em que etapa passa a ser obrigatório e quanto tempo vale. A ficha mostra "3 de 5" por grupo, documentos vencidos e o que falta para avançar.

**O que procurar na migration antiga:** tabela de documentos/arquivos da obra e como os "slots" (CNH ou RG, Comprovante de residência...) estão definidos: provavelmente fixos no frontend. Eles passam a vir do banco.

```sql
create table if not exists documento_grupos (
  id serial primary key, nome text not null, ordem smallint not null);
-- 1 Docs pessoais, 2 Projetos, 3 Engenharia e conformidade, 4 Contrato, 5 Medições

create table if not exists documento_tipos (
  id                   serial primary key,
  grupo_id             int not null references documento_grupos(id),
  nome                 text not null,
  obrigatorio_etapa_id smallint references etapas_obra(id), -- a partir de qual etapa é exigido
  validade_dias        int,                                  -- null = não vence
  por_dependente       boolean default false,
  ordem                smallint default 0
);

create table if not exists obra_documentos (
  id           bigserial primary key,
  obra_id      uuid not null references obras(id) on delete cascade,
  tipo_id      int not null references documento_tipos(id),
  dependente   text,                         -- quando por_dependente
  arquivo_path text not null,                -- Supabase Storage
  emitido_em   date,                         -- data do documento (para validade)
  enviado_em   timestamptz default now(),
  enviado_por  uuid default auth.uid(),
  substituido  boolean default false         -- versões antigas ficam guardadas
);

create or replace view vw_obra_documentos as
select o.id obra_id, t.id tipo_id, t.grupo_id, t.nome, t.obrigatorio_etapa_id,
       d.arquivo_path, d.emitido_em,
       case when t.validade_dias is not null and d.emitido_em is not null
            then d.emitido_em + t.validade_dias end as valido_ate,
       case
         when d.id is null then 'faltando'
         when t.validade_dias is not null and d.emitido_em + t.validade_dias < current_date then 'vencido'
         else 'enviado' end as situacao,
       (eo.ordem >= ea.ordem) as obrigatorio_agora
from obras o
cross join documento_tipos t
left join lateral (select * from obra_documentos x where x.obra_id=o.id and x.tipo_id=t.id
                   and not x.substituido order by enviado_em desc limit 1) d on true
join etapas_obra eo on eo.id = o.etapa_id
left join etapas_obra ea on ea.id = t.obrigatorio_etapa_id;

create or replace function fn_docs_faltantes(p_obra uuid, p_etapa smallint)
returns table(nome text) language sql stable as $$
  select nome from vw_obra_documentos
   where obra_id = p_obra and obrigatorio_agora and situacao <> 'enviado' $$;
```

**Contador do grupo** ("3 de 5"): `enviado` / total de tipos do grupo. A cor do contador: verde se todos enviados; âmbar se falta algum não obrigatório agora; vermelho se falta algum obrigatório agora ou há vencido.

**Migração de dados:** criar os tipos a partir dos slots atuais do frontend; mover os arquivos já enviados para `obra_documentos` com `tipo_id` correspondente.

```text
[M03] Crie a migration M03 de documentos. Localize no frontend a lista fixa de documentos (CNH ou RG, Comprovante de Residência, Estado Civil, Carteira de Trabalho Digital, Comprovante de Renda, Documentos do Dependente, Projetos, Engenharia e Conformidade, Contrato, Medições) e transforme em dados: documento_grupos e documento_tipos (com obrigatorio_etapa_id e validade_dias; me pergunte as validades e em que etapa cada um é obrigatório, sugerindo: renda e residência validade 90 dias). Crie obra_documentos (com versões: substituido=true na anterior), a view vw_obra_documentos (situação enviado/vencido/faltando e obrigatorio_agora) e a função fn_docs_faltantes usada pela fn_mudar_etapa_obra. Migre os arquivos já enviados para a nova tabela. RLS igual à de obras; Storage com a mesma política do bucket atual.
```


## M04 · Medições: liberação, repasse e receita

**Objetivo.** Separar o dinheiro que a Caixa liberou para o **cliente** do dinheiro que o cliente **repassou para a empresa**. Só o repasse é receita. Criar "A receber dos clientes", repasse parcial e lançamento automático no financeiro.

**O que procurar na migration antiga:** tabela de medições com `descricao` (ex.: "PLS 02"), `% solicitada`, `% liberada`, `status` ('A Solicitar', 'Solicitado', 'Laudo Emitido', 'Paga'), `data de envio`, `valor pago`, `data de pagamento`, e o histórico de status já existente.

**Decisões de 28/12/2026 (Bruno) que valem para a M04:**
- **Repasse = tabela `recebimentos`** (migration 048), reaproveitada em vez de criar `medicao_repasses`. O banco cria o lançamento de entrada ("Medição Caixa" / "Adiantamento cliente"), valida a soma e move a medição entre `liberada` e `repassada`.
- **Base da medição = VALOR DE EXECUÇÃO** (o que vai para a obra), não o valor da Caixa nem o de venda:
  `valor de execução = valor financiado − (pct_terreno × valor do terreno na PCI) + subsídio`, com `pct_terreno` = 80 (Configurações, `pct_terreno_financiado`). Exemplo: 160.000 − 32.000 + 2.000 = 130.000; medição de 30% = 39.000 esperado.
  Obra em **terreno próprio** (modalidade "Terreno próprio") tem terreno 0 de verdade: execução = financiado + subsídio. Em "Aquisição de terreno e Construção" o terreno da PCI (`obras.valor_lote`) é obrigatório. Valor em branco desliga a previsão da obra (a ficha mostra o que falta).
- O valor esperado é só **previsão** (quanto vai cair; fluxo de caixa). Ao liberar, % e valor que realmente caiu são obrigatórios; diferença acima de 2% só avisa.
- "A solicitar" automático só conta obras com a data de início da Execução **confirmada**; entradas do lote importado (antes de 17/07/2026) vão para a lista "confirmar data de início da Execução".
- Na **1ª medição** da obra, ao ficar "solicitada", avisa o que falta de Alvará, CNO e SCPO (só aviso).

**Mudança de significado (importante)**

| Hoje | Passa a ser | Motivo |
|---|---|---|
| status "Paga" | `liberada` | Paga = Caixa depositou ao cliente, ainda não é dinheiro da empresa |
| valor pago | `valor_liberado` | idem |
| data de pagamento | `data_liberacao` | idem |
| (não existe) | `repassada` | o cliente transferiu tudo o que foi liberado |

```sql
alter table medicoes
  add column if not exists numero_pls      text,       -- 'PLS 02' (migrar de descricao)
  add column if not exists numero_laudo    text,
  add column if not exists data_laudo      date,
  add column if not exists anexo_path      text,
  add column if not exists data_liberacao  date,       -- renomear data_pagamento
  add column if not exists valor_liberado  numeric(14,2); -- renomear valor_pago
-- status: check (status in ('a_solicitar','solicitada','laudo_emitido','liberada','repassada'))

create table if not exists medicao_status_historico (
  id bigserial primary key, medicao_id uuid not null references medicoes(id) on delete cascade,
  de text, para text not null, motivo_id int references motivos_retorno(id),
  observacao text, usuario_id uuid default auth.uid(), em timestamptz default now());

create table if not exists medicao_repasses (
  id            bigserial primary key,
  medicao_id    uuid not null references medicoes(id) on delete cascade,
  valor         numeric(14,2) not null check (valor > 0),
  data          date not null,
  conta_id      uuid references contas_bancarias(id),
  lancamento_id uuid,                 -- preenchido pelo trigger
  observacao    text,
  criado_por    uuid default auth.uid(),
  criado_em     timestamptz default now()
);
```

**Regras e validações** (função `fn_mudar_status_medicao(id, novo_status, motivo_id, dados jsonb)`)

- Qualquer status pode voltar. Se o novo status estiver "antes" do atual, `motivo_id` é pedido (a tela mostra a lista; "Outro" exige observação). Gravar sempre em `medicao_status_historico`.
- Para `liberada` são obrigatórios: `percentual_liberado`, `valor_liberado`, `data_liberacao`.
- Para `repassada`: nunca escolhido à mão; é definido pelo trigger dos repasses.
- **Limite de 100% por obra:** `soma(% liberado das medições da obra) ≤ 100`. Ao criar/solicitar: `% solicitado + soma(% liberado das outras) ≤ 100`. Bloqueia com mensagem ("A obra já tem 60% liberado; o máximo para esta medição é 40%").
- **Conferência de valor (só aviso):** `valor_esperado = % liberado × base_medicao / 100`. Se `|valor_liberado − valor_esperado| > 2%` do esperado, mostrar aviso amarelo "Valor diferente do esperado (R$ X)". Não bloqueia.

**Trigger do repasse**

```sql
create or replace function trg_repasse_after() returns trigger language plpgsql as $$
declare v_med medicoes; v_soma numeric; v_lanc uuid; v_cat int;
begin
  select * into v_med from medicoes where id = coalesce(new.medicao_id, old.medicao_id);
  if tg_op = 'INSERT' then
    select coalesce(sum(valor),0) into v_soma from medicao_repasses where medicao_id = v_med.id;
    if v_soma > v_med.valor_liberado + 0.01 then
      raise exception 'Repasse maior que o liberado: faltam apenas R$ %', v_med.valor_liberado - (v_soma - new.valor);
    end if;
    select id into v_cat from categorias where nome = 'Repasse de medição';
    insert into lancamentos (tipo, categoria_id, descricao, valor, data, data_pagamento, status,
                             conta_id, origem, origem_id, rateio_modo)
    values ('entrada', v_cat, 'Repasse ' || coalesce(v_med.numero_pls,'medição'), new.valor,
            new.data, new.data, 'pago', new.conta_id, 'repasse', new.id, 'unico')
    returning id into v_lanc;
    insert into lancamento_obras (lancamento_id, obra_id, percentual, valor)
    values (v_lanc, v_med.obra_id, 100, new.valor);
    update medicao_repasses set lancamento_id = v_lanc where id = new.id;
  elsif tg_op = 'DELETE' then
    delete from lancamentos where id = old.lancamento_id;
  end if;
  select coalesce(sum(valor),0) into v_soma from medicao_repasses where medicao_id = v_med.id;
  update medicoes set status = case when v_soma >= v_med.valor_liberado - 0.01 then 'repassada' else 'liberada' end
   where id = v_med.id and status in ('liberada','repassada');
  return null;
end $$;
create trigger repasse_after after insert or delete on medicao_repasses
for each row execute function trg_repasse_after();
```

**Views**

```sql
create or replace view vw_medicao_saldo as
select m.id medicao_id, m.obra_id, m.numero_pls, m.status, m.valor_liberado, m.data_liberacao,
       coalesce(sum(r.valor),0)                         as repassado,
       coalesce(m.valor_liberado,0) - coalesce(sum(r.valor),0) as a_receber,
       case when m.status='liberada' then current_date - m.data_liberacao end as dias_sem_repasse
from medicoes m left join medicao_repasses r on r.medicao_id = m.id
group by m.id;

create or replace view vw_obra_medicao_resumo as
select o.id obra_id,
  coalesce(sum(m.percentual_liberado) filter (where m.status in ('liberada','repassada')),0) as pct_liberado_acum,
  100 - coalesce(sum(m.percentual_liberado) filter (where m.status in ('liberada','repassada')),0) as saldo_a_medir,
  count(m.id)                                                   as qtd_medicoes,
  max(coalesce(m.data_liberacao, m.data_envio))                 as ultima_medicao_em,
  current_date - max(coalesce(m.data_liberacao, m.data_envio))  as dias_sem_medicao,
  coalesce(sum(s.valor_liberado),0) as valor_liberado_total,
  coalesce(sum(s.repassado),0)      as repassado_total,
  coalesce(sum(s.a_receber),0)      as a_receber_total
from obras o left join medicoes m on m.obra_id = o.id
left join vw_medicao_saldo s on s.medicao_id = m.id
group by o.id;
```

**"A solicitar" calculado:** além das medições gravadas com status `a_solicitar`, entram na lista as obras em Execução, não pausadas, com `dias_sem_medicao > cfg('dias_alerta_medicao')` (ou sem nenhuma medição e há mais de X dias em Execução). View `vw_medicoes_a_solicitar` (obra, motivo: "68 dias em execução, nenhuma medição" / "última medição há 45 dias").

**Contagem por status (pizza):** `vw_medicoes_por_status` = contagem das medições em cada status + as obras da `vw_medicoes_a_solicitar` que ainda não têm registro, somadas em "A solicitar". "Repassada" conta só as do período selecionado (para não crescer sem fim); os demais são "agora".

**Migração de dados**

1. Mapear status: 'A Solicitar'→a_solicitar; 'Solicitado'→solicitada; 'Laudo Emitido'→laudo_emitido; **'Paga'→liberada**.
2. Copiar `valor pago`→`valor_liberado`, `data de pagamento`→`data_liberacao`, `descricao`→`numero_pls` quando começar com "PLS".
3. Copiar o histórico de status atual para `medicao_status_historico`.
4. **Não criar repasses automaticamente.** Gerar o relatório "Medições liberadas: confirmar se o cliente já repassou" para o usuário registrar os repasses reais (os dados de teste do MOISÉS podem ser apagados).

```text
[M04] Crie a migration M04 de medições seguindo a seção M04. Regra de negócio central: "Paga" no sistema atual significa que a Caixa depositou na conta do CLIENTE; passa a se chamar "liberada". A empresa só recebe quando o cliente REPASSA. Novo fluxo: a_solicitar → solicitada → laudo_emitido → liberada → repassada (repassada é automática).
1) Altere a tabela de medições: numero_pls, numero_laudo, data_laudo, anexo_path, data_liberacao (a partir de data de pagamento), valor_liberado (a partir de valor pago), novo check de status. Migre os status antigos (Paga→liberada).
2) Crie medicao_status_historico (com motivo) e a função fn_mudar_status_medicao com as validações: campos obrigatórios para liberada; retorno de status pede motivo; soma de % liberado por obra ≤ 100 (bloqueia); aviso (não bloqueia) quando valor_liberado difere mais de 2% de percentual × base_medicao.
3) Crie medicao_repasses e o trigger que, a cada repasse: valida que a soma não passa do liberado, cria o lançamento de ENTRADA (categoria "Repasse de medição", status pago, rateio 100% na obra) e atualiza o status para repassada quando a soma atingir o valor liberado. Ao excluir um repasse, exclui o lançamento e volta para liberada.
4) Crie as views vw_medicao_saldo, vw_obra_medicao_resumo, vw_medicoes_a_solicitar (usa cfg('dias_alerta_medicao')) e vw_medicoes_por_status.
5) Não crie repasses para medições antigas: gere uma consulta/relatório listando as medições que viraram "liberada" para eu confirmar manualmente.
Depende de M05 (lancamentos, lancamento_obras, categorias): se M05 ainda não existir, crie M05 antes ou ajuste a ordem e me avise.
```


## M05 · Financeiro: categorias, status e rateio

**Objetivo.** (1) Categoria obrigatória ligada a um grupo da DRE. (2) Status pago/pendente com vencimento, para os cards Pagos / A vencer / Vencidos e a pizza de vencimentos. (3) Rateio de um lançamento entre várias obras ou custo geral.

**O que procurar na migration antiga:** tabela de lançamentos (tipo entrada/saída, categoria texto, valor, data, forma de pagamento, status, data de vencimento, obra_id, conta, observações) e a lista de categorias usada no DRE atual.

```sql
create table if not exists categorias (
  id        serial primary key,
  nome      text unique not null,
  tipo      text not null check (tipo in ('entrada','saida')),
  grupo_dre text not null check (grupo_dre in ('receita_obra','custo_obra',
             'despesa_administrativa','despesa_operacional','despesa_comercial',
             'impostos','nao_operacional')),
  cor       text,
  pendente  boolean default false    -- true apenas para 'Sem categoria' (migração)
);
-- Receita obras: Repasse de medição, Adiantamento / recursos próprios do cliente
-- Custo obra: Material de construção, Mão de obra, Projetos e taxas técnicas
-- Administrativo: Salário / Pró-labore, Contador / Contabilidade, Aluguel
-- Operacional: Combustível · Comercial: Comissão corretor · Impostos: DAS / Simples Nacional
-- Decisão de 24/12/2026: grupo_dre ganha também receita_servico, sem_categoria e movimentacao_financeira.
--   movimentacao_financeira (Aporte sócio, Empréstimo, Investidor) entra no FLUXO DE CAIXA e fica FORA da DRE (fn_dre ignora).
--   Tarifas bancárias = despesa_administrativa. INSS vira "INSS de obra" (custo_obra, com obra/rateio) e "INSS folha" (impostos).
--   Novas: Manutenção escritório (despesa_administrativa) e Agência e filmmaker (despesa_comercial, com o marketing).

alter table lancamentos
  add column if not exists categoria_id    int references categorias(id),
  add column if not exists data_competencia date,      -- padrão = data
  add column if not exists data_vencimento  date,
  add column if not exists data_pagamento   date,      -- preenchida quando status = pago
  add column if not exists rateio_modo      text default 'unico'
        check (rateio_modo in ('unico','percentual','valor','iguais')),
  add column if not exists origem           text default 'manual'
        check (origem in ('manual','repasse','comissao')),
  add column if not exists origem_id        bigint;
-- status: check (status in ('pago','pendente'))

create table if not exists lancamento_obras (
  id            bigserial primary key,
  lancamento_id uuid not null references lancamentos(id) on delete cascade,
  obra_id       uuid references obras(id),          -- null = custo geral (escritório)
  percentual    numeric(7,4) not null check (percentual > 0 and percentual <= 100),
  valor         numeric(14,2) not null check (valor > 0)
);
create index on lancamento_obras (obra_id);

-- Soma do rateio = valor do lançamento (verificado no fim da transação)
create or replace function trg_rateio_check() returns trigger language plpgsql as $$
declare v_total numeric; v_soma numeric; v_id uuid := coalesce(new.lancamento_id, old.lancamento_id);
begin
  select valor into v_total from lancamentos where id = v_id;
  select coalesce(sum(valor),0) into v_soma from lancamento_obras where lancamento_id = v_id;
  if v_soma > 0 and abs(v_soma - v_total) > 0.009 then
    raise exception 'Rateio soma R$ % mas o lançamento é R$ %', v_soma, v_total;
  end if;
  return null;
end $$;
create constraint trigger rateio_check after insert or update or delete on lancamento_obras
deferrable initially deferred for each row execute function trg_rateio_check();
```

**Parcelamento (já existe na tela; regra no banco)**

- Campos novos em `lancamentos`: `parcelamento_id uuid` (igual em todas as parcelas da mesma compra), `parcela_num`, `parcela_total`.
- Cada parcela é **um lançamento** com seu `data_vencimento` e valor. Valor padrão = `total / n` arredondado para baixo a 2 casas; a última recebe `total − soma das anteriores`. O usuário pode editar cada valor; a soma das parcelas tem que dar o total.
- Vencimentos sugeridos: mesmo dia do mês a partir da data informada, um mês por parcela; todos editáveis.
- **Parcelas + rateio:** o rateio é aplicado a cada parcela com os mesmos percentuais (`valor_parcela × pct / 100`, último item absorve centavos). Ex.: R$ 3.000 em 3 parcelas e 3 obras (50/30/20) = 3 lançamentos de R$ 1.000, cada um com 500 / 300 / 200.
- Editar uma parcela pergunta: "só esta" ou "esta e as seguintes". Excluir pergunta o mesmo.
- "Visualizar relatório" do lançamento mostra o grupo inteiro (todas as parcelas, status, rateio).

**Cálculo do rateio** (feito na função `fn_salvar_lancamento(payload jsonb)`, que grava lançamento + rateio numa transação):

- **Percentual:** `valor_i = round(total × pct_i / 100, 2)`; a última linha recebe `total − soma das anteriores` (absorve centavos). Exige `soma pct = 100`.
- **Valor:** `pct_i = valor_i / total × 100`. Exige `soma valores = total`.
- **Partes iguais:** `valor_i = round(total / n, 2)`, a última absorve centavos; `pct_i = 100 / n`.
- **Único:** uma linha com 100% (ou nenhuma linha, se "sem obra", que vira pendência).
- **Custo geral:** linha com `obra_id = null`. Entra na DRE como despesa da empresa e **não** entra no custo de nenhuma obra.
- Mudar o valor total depois: no modo percentual, os valores são recalculados; no modo valor, os percentuais são recalculados e a tela exige nova conferência se a soma não bater.

**Views**

```sql
-- Valor de cada lançamento atribuído a cada obra (fonte do "Por obra" e do custo da obra)
create or replace view vw_lancamento_obra as
select l.id lancamento_id, r.obra_id, l.tipo, l.categoria_id, l.status,
       l.data, l.data_pagamento, l.data_competencia,
       r.valor * case when l.tipo='saida' then -1 else 1 end as valor_assinado, r.valor
from lancamentos l join lancamento_obras r on r.lancamento_id = l.id;

-- Situação das contas (cards Pagos / A vencer / Vencidos + pizza)
create or replace view vw_contas_situacao as
select l.*,
  case
    when l.status = 'pago' then 'pago'
    when l.data_vencimento < current_date then 'vencido'
    else 'a_vencer' end as situacao,
  case
    when l.status='pago' or l.data_vencimento < current_date then null
    when l.data_vencimento = current_date then 'hoje'
    when l.data_vencimento <= current_date + 7 then '7_dias'
    when l.data_vencimento <= current_date + 30 then '30_dias'
    else 'apos_30' end as faixa_vencimento
from lancamentos l where l.tipo = 'saida';

-- Pendências de cadastro
create or replace view vw_financeiro_pendencias as
select
 (select count(*) from lancamentos l join categorias c on c.id=l.categoria_id where c.pendente) as sem_categoria_qtd,
 (select coalesce(sum(valor),0) from lancamentos l join categorias c on c.id=l.categoria_id where c.pendente) as sem_categoria_valor,
 (select count(*) from lancamentos l where not exists
    (select 1 from lancamento_obras r where r.lancamento_id=l.id) and l.origem='manual') as sem_obra_qtd,
 (select count(*) from vw_medicao_saldo where status='liberada') as liberadas_sem_repasse;
```

**Migração de dados**

1. Criar `categorias` a partir dos textos usados hoje, com o `grupo_dre` de cada um; textos sem correspondência → categoria "Sem categoria" (`pendente = true`). Isso inclui os R$ 5.830 hoje em "Outros".
2. Para cada lançamento com `obra_id`: inserir `lancamento_obras(lancamento_id, obra_id, 100, valor)`. Lançamentos sem obra **não** recebem linha (aparecem em "sem obra vinculada").
3. `data_pagamento = data` para os pagos; `data_competencia = data`.
4. Manter `lancamentos.obra_id` como obsoleta até as telas novas estarem no ar; depois remover numa migration separada.

```text
[M05] Crie a migration M05 do financeiro seguindo a seção M05.
1) Tabela categorias com grupo_dre (receita_obra, custo_obra, despesa_administrativa, despesa_operacional, despesa_comercial, impostos, nao_operacional) e flag pendente. Popule a partir das categorias em uso; o que não mapear vai para "Sem categoria" (pendente=true). Inclua "Repasse de medição" e "Adiantamento / recursos próprios do cliente" como receita_obra.
2) Altere lancamentos: categoria_id (obrigatória para novos lançamentos), data_competencia, data_vencimento, data_pagamento, rateio_modo, origem/origem_id; status restrito a pago/pendente.
3) Mantenha o parcelamento existente (parcelamento_id, parcela_num, parcela_total; cada parcela é um lançamento; rateio aplicado a cada parcela). Crie lancamento_obras (obra_id nulo = custo geral do escritório) com constraint trigger deferida garantindo soma = valor do lançamento. Crie fn_salvar_lancamento(payload jsonb) que grava lançamento + rateio na mesma transação, com as regras de arredondamento do documento (última linha absorve centavos) e os modos percentual, valor, iguais e único.
4) Migre: cada lançamento com obra_id recebe uma linha de rateio 100%; os sem obra ficam sem linha.
5) Crie as views vw_lancamento_obra, vw_contas_situacao (situacao pago/a_vencer/vencido e faixa hoje/7_dias/30_dias/apos_30) e vw_financeiro_pendencias.
6) Procure todas as queries que hoje leem lancamentos.obra_id e liste-as: elas devem passar a ler vw_lancamento_obra.
```


## M06 · Lucro previsto, composição de custos, cronograma e DRE

**Objetivo.** Usar o que já existe (lucro previsto na aba Editar e a Composição de custos do cronograma), corrigir o cálculo do cronograma mensal e calcular a DRE por mês nos regimes de caixa e de competência.

**O que procurar na migration antiga:** campos de lucro previsto (%) / lucro previsto (R$) / custo máximo permitido da obra; a tabela da Composição de custos (itens com incidência %); a tabela do Cronograma mensal (mês, "% Acum.", entrada/saída previstas); a query do DRE atual. **Reaproveitar tudo**: não criar tabelas paralelas.

**Diagnóstico do erro atual do cronograma**

1. A coluna se chama "% Acum." e o cálculo trata o valor como **acumulado**. O usuário digita 20, 20, 20, 20, 20 querendo "20% por mês"; o sistema lê 20% acumulado em todos os meses, então só o 1º mês tem diferença (R$ 32.400) e os demais dão zero. O total fecha em 20% da obra.
2. A saída prevista fica igual à entrada quando o lucro previsto está vazio: o custo máximo vira igual à venda (R$ 162.000).

**Regras corretas**

| Número | Cálculo |
|---|---|
| Lucro previsto (R$) | `valor_venda × lucro_previsto_pct / 100` (informado na aba Editar; se vazio, a tela avisa e usa 0) |
| Custo máximo permitido | `valor_venda − lucro previsto (R$)` |
| Custo proposto do item | `incidencia_pct × custo máximo / 100` |
| Custo orçado | `soma dos custos propostos`. A soma das incidências **tem que dar 100%** (tolerância 0,01): fora disso, aviso e "Salvar" bloqueado |
| Duração padrão | meses entre `data_assinatura` e `previsao_termino` (editável) |
| % do mês | **informado** (modo Manual) ou gerado: Linear = 100/n; Curva S = pesos `sen(π·(i+0,5)/n)` normalizados. Arredondar a 2 casas; o último mês absorve a diferença. Soma = 100% obrigatória |
| % acumulado | soma dos % do mês até ali (calculado, nunca digitado) |
| Saída prevista do mês | `% do mês × custo orçado / 100` |
| Entrada prevista do mês | `% do mês (m − atraso) × valor_venda / 100`, onde **atraso de recebimento** (0, 1 ou 2 meses; padrão 1) representa a medição da Caixa vindo depois do gasto. O cronograma ganha `atraso` meses no fim só com entradas |
| Saldo do mês | entrada prevista − saída prevista |
| Saldo acumulado | soma dos saldos até o mês |
| Capital de giro necessário | `−min(saldo acumulado)` (0 se nunca negativo) |
| Mês mais apertado | mês do menor saldo acumulado |
| Lucro no fim | saldo acumulado final = venda − custo orçado (bate com o lucro previsto quando as incidências somam 100%) |

**Exemplo (Ana Clara):** venda R$ 162.000; lucro 20% → R$ 32.400; custo máximo R$ 129.600; incidências somam 100,02% → custo orçado R$ 129.626. Linear em 5 meses (20% cada), atraso 1 mês: saída R$ 25.925/mês de jun a out; entrada R$ 32.400/mês de jul a nov. Saldo acumulado: −25.925, −19.450, −12.976, −6.501, −26, +32.374. Capital de giro necessário R$ 25.925 (jun/26). Lucro no fim R$ 32.374 (R$ 26 a menos por causa dos 0,02% excedentes).

```sql
-- Ajustar (não recriar) as tabelas existentes. Nomes ilustrativos:
alter table obras
  add column if not exists lucro_previsto_pct numeric(5,2),        -- já existe na aba Editar: mapear
  add column if not exists cronograma_atraso_meses smallint default 1,
  add column if not exists cronograma_modo text default 'linear' check (cronograma_modo in ('linear','s','manual'));

-- Cronograma mensal: a coluna digitada passa a significar "% do mês"
alter table obra_cronograma rename column pct_acumulado to pct_mes;   -- se o nome atual for esse
-- Migração: converter os valores atuais de acumulado para mensal quando forem crescentes;
-- quando forem todos iguais (ex.: 20,20,20,20,20), tratar como % do mês e avisar o usuário.

create or replace view vw_obra_cronograma_calc as
with base as (
  select o.id obra_id, o.valor_venda,
         o.valor_venda * (1 - coalesce(o.lucro_previsto_pct,0)/100) as custo_max,
         coalesce(o.cronograma_atraso_meses,1) as atraso,
         (select sum(incidencia_pct) from obra_composicao_custos c where c.obra_id=o.id) as soma_incid
  from obras o)
select c.obra_id, c.mes_idx, c.pct_mes,
       sum(c.pct_mes) over w as pct_acumulado,
       c.pct_mes * b.custo_max * b.soma_incid/100 / 100 as saida_prevista,
       coalesce(lag(c.pct_mes, b.atraso) over (partition by c.obra_id order by c.mes_idx),0)
         * b.valor_venda / 100 as entrada_prevista
from obra_cronograma c join base b on b.obra_id = c.obra_id
window w as (partition by c.obra_id order by c.mes_idx);
-- saldo do mês, saldo acumulado, capital de giro e mês mais apertado: calcular sobre esta view
-- (incluindo os meses extras do atraso, gerados com generate_series).
```

**Indicadores da obra** (`vw_obra_financeiro`)

| Indicador | Cálculo |
|---|---|
| Custo orçado | soma da Composição de custos (regra acima) |
| Custo realizado | `−sum(valor_assinado)` das saídas pagas em `vw_lancamento_obra` da obra |
| % custo | `custo realizado / custo orçado × 100` |
| % físico | `pct_liberado_acum` de `vw_obra_medicao_resumo` |
| Divergência | `% custo − % físico`; alerta quando `> cfg('pp_divergencia_custo')` |
| Receita recebida | entradas pagas da obra (repasses + adiantamentos) |
| A receber do cliente | `a_receber_total` de `vw_obra_medicao_resumo` |
| Previsto até hoje | soma de entradas e de saídas previstas do cronograma com mês ≤ mês atual |
| Atraso de cronograma | `% acumulado previsto até hoje − % físico`; alerta quando > 20 p.p. |
| Resultado projetado no fim | `valor_venda − max(custo orçado, custo realizado)` |

**DRE: regime de caixa** (`fn_dre(ini, fim, obra_id default null, regime default 'caixa')`)

- Base: lançamentos **pagos** com `data_pagamento` no período, agrupados por mês, `grupo_dre` e categoria. Filtro por obra usa `vw_lancamento_obra` (valor rateado). Custo geral (obra nula) só aparece sem filtro de obra.
- Linhas: Receita das obras → (−) Custo das obras → **Lucro bruto** → (−) Despesas (administrativo, operacional, comercial) → **Resultado operacional** → (−) Impostos → ± Não operacional → **Resultado líquido**.
- Percentual da receita só quando a receita do período > 0 e o percentual está entre −100% e 100%; senão "—".
- Linha "Sem categoria" sempre visível quando houver valor, com link "classificar".

**DRE: regime de competência (avanço da obra)**

- Receita reconhecida de cada obra no mês = `valor_venda × (% físico acumulado no fim do mês − no início do mês) / 100`, com % físico das medições liberadas (`data_liberacao`). Ex.: obra de R$ 140.000 que passou de 0% para 30% em novembro reconhece R$ 42.000 em novembro.
- Custos por `data_competencia`. Adiantamentos e repasses não são receita na competência (só no caixa).
- O aviso no topo da DRE de caixa mostra `sum(a_receber)` de `vw_medicao_saldo`.

```text
[M06] Crie a migration M06 seguindo a seção M06. NÃO crie tabelas paralelas: localize e reaproveite o lucro previsto da aba Editar, a Composição de custos e o Cronograma mensal que já existem, e me mostre o mapeamento.
1) Corrija o significado do cronograma: a coluna digitada passa a ser "% do mês"; % acumulado é calculado. Migre os dados atuais (valores todos iguais = já eram % do mês; valores crescentes = converter de acumulado para mensal) e me liste as obras convertidas.
2) Acrescente atraso de recebimento (0/1/2, padrão 1) e modo (linear, curva S, manual), e a duração padrão pelas datas de assinatura e previsão.
3) Crie vw_obra_cronograma_calc com % acumulado, saída prevista (% do mês × custo orçado), entrada prevista (% do mês deslocado pelo atraso × venda), saldo do mês, saldo acumulado; e os indicadores capital de giro, mês mais apertado e lucro no fim.
4) Validações: soma das incidências = 100% e soma dos % do mês = 100% para salvar; aviso quando lucro previsto estiver vazio.
5) Crie vw_obra_financeiro com os indicadores da tabela (inclui previsto até hoje, atraso de cronograma e resultado projetado).
6) Crie fn_dre(ini, fim, obra_id, regime) conforme as regras.
Teste com a obra Ana Clara (venda 162.000, lucro 20%, 5 meses linear, atraso 1): capital de giro 25.925 em jun/26 e lucro no fim 32.374 com incidências em 100,02%.
```



## M07 · Comercial: origens, parceiros, histórico e conversão

**Objetivo.** Funil contado pelo histórico (quem **passou** pela etapa), ticket médio correto, origem obrigatória, cadastro único de parceiros com conversão e comissão, e conversão de lead em obra sem redigitar.

**O que procurar na migration antiga:** tabela de leads (nome, telefone, cidade, etapa, origem texto, corretor/indicação texto, renda, valor caixa, valor venda, subsídio, responsável, data de movimentação, created_at), e a lógica atual do "Funil por etapa" e de "Geradores de negócio".

```sql
create table if not exists origens (id serial primary key, nome text unique not null);
-- Tráfego pago, Instagram, Captação ativa, Indicação, Corretor, Não informado

create table if not exists parceiros (
  id             uuid primary key default gen_random_uuid(),
  nome           text not null,
  tipo           text not null check (tipo in ('corretor','indicacao')),
  telefone       text,
  comissao_tipo  text check (comissao_tipo in ('percentual','fixo')),
  comissao_valor numeric(14,2),     -- % sobre a venda ou valor fixo por contrato
  ativo          boolean default true
);

alter table leads
  add column if not exists data_entrada          timestamptz,  -- data REAL de entrada
  add column if not exists origem_id             int references origens(id),
  add column if not exists parceiro_id           uuid references parceiros(id),
  add column if not exists etapa_id              smallint references etapas_comerciais(id),
  add column if not exists ultima_movimentacao_em timestamptz default now(),
  add column if not exists arquivado             boolean default false,
  add column if not exists obra_id               uuid references obras(id);

create table if not exists lead_etapa_historico (
  id bigserial primary key, lead_id uuid not null references leads(id) on delete cascade,
  etapa_id smallint not null references etapas_comerciais(id),
  entrou_em timestamptz default now(), saiu_em timestamptz,
  direcao text default 'avanco', motivo_id int references motivos_retorno(id),
  observacao text, usuario_id uuid default auth.uid());

create table if not exists comissoes (
  id uuid primary key default gen_random_uuid(),
  parceiro_id uuid not null references parceiros(id), lead_id uuid references leads(id),
  obra_id uuid references obras(id), valor numeric(14,2) not null,
  status text default 'devida' check (status in ('devida','paga')),
  lancamento_id uuid references lancamentos(id));
```

**Regras de cálculo** (função `fn_comercial_kpis(ini, fim)` e views)

| Número | Cálculo |
|---|---|
| Oportunidades | leads com `data_entrada` no período (não usar data de importação) |
| Período anterior | mesmo número de dias imediatamente antes |
| Valor potencial | `sum(valor_venda)` dos leads do período com valor > 0 |
| **Ticket médio** | `avg(valor_venda)` **somente** dos leads com valor > 0 (hoje divide por todos os 760, daí R$ 26 mil) |
| Conversão em contrato | leads do período que chegaram a "Contrato assinado" ÷ oportunidades |
| Aprovação | leads do período que chegaram a "Aprovada" ÷ oportunidades |
| Funil "passou por" | para cada etapa de andamento/ganho: leads do período com alguma linha no histórico nessa etapa **ou** em etapa de ordem maior (exceto Reprovada). Reunião (opcional) conta só quem realmente passou por ela |
| Conversão entre etapas | `passou(etapa) ÷ passou(etapa anterior não opcional)` |
| Maior perda | etapa com a menor conversão entre etapas |
| Leads parados | etapa de andamento e `now() − ultima_movimentacao_em > cfg('dias_lead_parado')` |
| Origem: aprovados e conversão | por origem: leads, aprovados, aprovados ÷ leads |
| Parceiro: conversão | contratos ÷ leads do parceiro |
| Comissão devida | por contrato: `percentual × valor_venda / 100` ou valor fixo do parceiro |
| Comissão paga | soma dos lançamentos de origem `comissao` do parceiro (categoria Comissão corretor) |

**`ultima_movimentacao_em`** é atualizado por trigger em qualquer mudança de etapa, edição de valores ou registro de contato.

**Converter em obra** (`fn_converter_lead_em_obra(lead_id)`): cria a obra com nome, telefone, cidade, valor de venda, valor de avaliação, subsídio, responsável e parceiro do lead; etapa Projeto; grava `obras.lead_id` e `leads.obra_id`; se o lead tiver parceiro com regra de comissão, cria `comissoes` com status devida. É idempotente: se `leads.obra_id` já existe, devolve a obra existente. A lista "Aprovadas que ainda não viraram obra" = leads em Aprovada/Contrato assinado com `obra_id` nulo.

**Arquivamento automático** (pg_cron, diário): leads de etapa "andamento" com `ultima_movimentacao_em` mais antiga que `cfg('dias_arquivar_lead')` recebem `arquivado = true`. Saem do kanban, continuam nos relatórios.

**Migração de dados**

1. `data_entrada`: usar a coluna de data original da planilha importada, se existir; senão `created_at`. Avisar se muitos leads têm a mesma data (sinal de importação em massa, como os picos de agosto e setembro).
2. Origem texto → `origem_id`; vazio/"null" → "Não informado".
3. Parceiros: criar a partir dos nomes distintos de corretor/indicação. Gerar `vw_parceiros_possiveis_duplicados` (com `pg_trgm`, similaridade > 0,6, ex.: "Genilza" corretor × "Genilza" indicação, "Gercivania" × "Gercivania SD") para unificação manual numa tela "Gerenciar parceiros".
4. Histórico: popular `lead_etapa_historico` a partir do log atual; leads sem log ganham uma linha na etapa atual com `entrou_em = data_entrada`.
5. Etapas: o card mostra "Contrato assinado" separado de "Aprovada" (hoje: 17 aprovadas × 10 contratos). **Decisão de 23/12/2026:** "contrato assinado" **não** é o campo `enviado_para_obras`; o marco do contrato é a obra passar da etapa Contrato para Execução (a pasta do Drive muda nesse momento). Enquanto isso não estiver definido para o funil, o catálogo `etapas_comerciais` não tem "Contrato assinado".
6. **Pausar, encerrar e reativar no lead** (5.31): `leads` ganha as mesmas colunas de pausa e encerramento da obra (M02) e as funções `fn_pausar_lead`, `fn_encerrar_lead` e `fn_reativar_lead`. Lead encerrado sai do funil, dos KPIs e dos alertas e entra em `vw_encerradas_por_motivo`; reativar abre um lead novo em Simulação para o mesmo cliente. **CPF é obrigatório** para o lead entrar na etapa Simulação (a função de mudar etapa recusa sem CPF válido).

```text
[M07] Crie a migration M07 do comercial seguindo a seção M07.
1) origens, parceiros, comissoes, lead_etapa_historico; em leads: data_entrada (real), origem_id, parceiro_id, etapa_id, ultima_movimentacao_em (trigger), arquivado, obra_id.
2) fn_mudar_etapa_lead (igual à de obra: fecha passagem anterior, registra retorno com motivo, nunca bloqueia).
3) fn_comercial_kpis(ini, fim) e as views vw_funil(ini,fim) [contagem "passou por" pelo histórico], vw_origem_stats, vw_parceiros_stats, vw_leads_parados, vw_aprovadas_sem_obra, com as fórmulas da tabela do documento. Ticket médio só com leads que têm valor_venda > 0.
4) fn_converter_lead_em_obra(lead_id) idempotente, criando comissão devida quando houver parceiro com regra.
5) Job diário (pg_cron) de arquivamento por cfg('dias_arquivar_lead').
6) Migração: data_entrada a partir da data original da importação se existir (me pergunte qual coluna), origens com "Não informado", parceiros a partir dos textos + view de possíveis duplicados com pg_trgm, histórico a partir do log.
```


## M08 · Alertas e insights

**Objetivo.** O sino, a tela Hoje e os "Insights do período" passam a vir de **regras escritas no banco**, com o nome da obra ou do cliente e um link para agir. Hoje os textos são genéricos ("Taxa: 0%", "Invista mais").

**Anotado em 26/12/2026 para entrar nesta etapa (vindo da M02, Pausar/Encerrar/Reativar):**
- Lembrete **"tentar de novo"** quando chegar o `lembrar_em` de uma obra ou lead encerrado (desistiu), no Hoje e no Comercial. **Quem já foi reativado não dispara.** A base já existe: `vw_lembretes_tentar_de_novo` (migration 066).
- Aviso **"retomar ou prorrogar"** quando a pausa de uma obra ou lead chegar na `previsao_retomada` (Retomar / Prorrogar com nova previsão).
- Tela do relatório **"perdidos por motivo"** (`vw_encerradas_por_motivo` das obras e `vw_leads_encerrados_por_motivo` dos leads); reativados continuam contando.

```sql
create or replace view vw_alertas as
-- cada bloco: tipo, gravidade (1 vermelho, 2 âmbar, 3 info), entidade, texto, link, responsavel_id
select 'obra_atrasada' tipo, 1 grav, s.obra_id::text ent, o.nome || ' passou ' || s.dias_atraso || ' dias da previsão' texto,
       '/obras/'||s.obra_id link, o.responsavel_id
  from vw_obra_status s join obras o on o.id=s.obra_id where s.situacao='atrasada'
union all
select 'repasse_pendente', 1, m.medicao_id::text, o.nome || ': R$ ' || m.a_receber || ' liberados há ' || m.dias_sem_repasse || ' dias sem repasse',
       '/medicoes/'||m.medicao_id, o.responsavel_id
  from vw_medicao_saldo m join obras o on o.id=m.obra_id
 where m.status='liberada' and m.dias_sem_repasse > cfg('dias_alerta_repasse')
union all
select 'conta_vencida', 1, id::text, descricao || ' venceu em ' || to_char(data_vencimento,'DD/MM'), '/financeiro/lancamentos/'||id, null
  from vw_contas_situacao where situacao='vencido'
-- ... demais regras do capítulo 6 (medição a solicitar, laudo parado, lead parado,
--     aprovada sem obra, documento vencido, sem categoria, sem obra, cadastro incompleto)
;
create or replace function fn_insights(p_modulo text, p_ini date, p_fim date)
returns table (tipo text, prioridade int, texto text, link text) language plpgsql stable as $$ ... $$;
-- tipo: 'cresceu' | 'preocupa' | 'acao'; devolve a regra de maior prioridade de cada tipo com dados
```

**Contador do sino:** `count(*)` de `vw_alertas` onde `responsavel_id = auth.uid()` ou o usuário é admin. Clicar no sino abre a lista agrupada por gravidade.

```text
[M08] Crie a migration M08 com vw_alertas e fn_insights(modulo, ini, fim) implementando TODAS as regras do capítulo 6 do documento (cada uma é um bloco UNION ALL com tipo, gravidade, entidade, texto já formatado em pt-BR com nomes e valores reais, link e responsável). fn_insights devolve para cada módulo ('comercial','obras','financeiro') as frases de tipo 'cresceu', 'preocupa' e 'acao' de maior prioridade que tenham dados; se nenhuma regra disparar, devolve uma frase neutra ("Sem mudanças relevantes no período"). Substitua os textos fixos atuais de "Análise do Diretor" e "Insights do Período" por esta função. O contador do sino passa a ser count de vw_alertas para o usuário.
```

## M09 · Segurança, índices e tipos

- **RLS** em todas as tabelas novas, com as mesmas políticas de empresa/usuário já usadas (se o projeto tem `empresa_id`/`org_id`, incluir em todas as tabelas novas e nas views com `security_invoker = true`).
- **Índices:** `obra_etapa_historico(obra_id, entrou_em)`, `lead_etapa_historico(lead_id, entrou_em)`, `medicoes(obra_id, status)`, `medicao_repasses(medicao_id)`, `lancamentos(status, data_vencimento)`, `lancamentos(data_pagamento)`, `lancamento_obras(obra_id)`, `leads(etapa_id, ultima_movimentacao_em)`, `leads(data_entrada)`.
- **Funções** que alteram dados (`fn_mudar_*`, `fn_salvar_lancamento`, `fn_converter_*`) com `security definer` e checagem de permissão no início.
- **Tipos:** regenerar os tipos TypeScript do Supabase após cada migration.
- **Tarefas agendadas (pg_cron):** arquivamento de leads (diário); nada mais precisa de job, porque os alertas são views calculadas na hora.

```text
[M09] Revise todas as tabelas, views e funções criadas em M01–M08: habilite RLS com as políticas do projeto (inclua empresa_id/org_id se o projeto usa multi-empresa), views com security_invoker = true, funções de escrita com security definer + checagem de permissão, crie os índices listados na seção M09, regenere os tipos do Supabase e configure o pg_cron do arquivamento de leads. Rode um teste de acesso com um usuário comum e um admin e me mostre o resultado.
```




## M10 · Serviços técnicos (módulo separado)

**Objetivo.** Organizar o módulo de Serviços técnicos sem misturar o financeiro com Obras: cliente único com aviso de duplicidade, proposta com vários serviços, aditivos, tarefas sem repetição, orçamento com margem e financeiro próprio.

**Regra principal: financeiro separado.** Lançamentos de serviços **nunca** entram em telas, views, DRE, relatórios ou insights de Obras, e vice-versa. Duas formas aceitas (o Claude Code escolhe a que já existe no projeto e me mostra):

1. Tabela própria `servico_lancamentos` (se já é assim hoje, manter); ou
2. Mesma tabela `lancamentos` com coluna obrigatória `unidade text not null check (unidade in ('obras','servicos'))`, e **todas** as views de Obras (M05, M06, M08) com `where unidade = 'obras'` e as de serviços com `where unidade = 'servicos'`.

O único ponto compartilhado é o **cadastro de clientes** (e o de parceiros/indicadores e usuários).

**O que procurar na migration antiga:** tabelas de serviços/propostas, itens de serviço, catálogo de serviços (com template de checklist e fases), tarefas, cronograma de tarefas, orçamento/composição de custo do serviço, lançamentos do serviço, indicador e % de comissão, histórico de etapas do serviço.

### Cliente único e aviso de duplicidade

```sql
-- Se cada módulo tem seus próprios dados de cliente, criar/reaproveitar uma tabela única
create table if not exists clientes (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  cpf_cnpj text,               -- guardar só dígitos
  telefone text,               -- guardar só dígitos (com DDD)
  email text,                  -- guardar em minúsculas, sem espaços
  criado_em timestamptz default now()
);
create unique index if not exists clientes_cpf_unico on clientes (cpf_cnpj) where cpf_cnpj is not null;
create extension if not exists pg_trgm;  create extension if not exists unaccent;

-- Pares que o usuário disse "é outra pessoa" (não perguntar de novo)
create table if not exists clientes_nao_duplicados (cliente_a uuid, cliente_b uuid, primary key (cliente_a, cliente_b));

create or replace function fn_buscar_cliente_parecido(p_nome text, p_cpf text, p_tel text, p_email text)
returns table (cliente_id uuid, nome text, motivo text, forca text, vinculos jsonb) language sql stable as $$
  select c.id, c.nome,
    concat_ws(', ',
      case when regexp_replace(coalesce(p_cpf,''),'\D','','g') <> '' and c.cpf_cnpj = regexp_replace(p_cpf,'\D','','g') then 'CPF igual' end,
      case when length(regexp_replace(coalesce(p_tel,''),'\D','','g')) >= 8
            and right(c.telefone,9) = right(regexp_replace(p_tel,'\D','','g'),9) then 'telefone igual' end,
      case when coalesce(p_email,'') <> '' and c.email = lower(trim(p_email)) then 'e-mail igual' end,
      case when similarity(unaccent(lower(c.nome)), unaccent(lower(coalesce(p_nome,'')))) >= 0.8 then 'nome parecido' end),
    case when (c.cpf_cnpj = regexp_replace(coalesce(p_cpf,''),'\D','','g') and c.cpf_cnpj <> '')
           or right(c.telefone,9) = right(regexp_replace(coalesce(p_tel,''),'\D','','g'),9)
           or (c.email = lower(trim(coalesce(p_email,''))) and c.email <> '')
         then 'forte' else 'fraco' end,
    fn_vinculos_cliente(c.id)      -- {servicos:[..], obras:[..], leads:[..]} com etapa
  from clientes c
  where c.cpf_cnpj = regexp_replace(coalesce(p_cpf,''),'\D','','g')
     or right(c.telefone,9) = right(regexp_replace(coalesce(p_tel,''),'\D','','g'),9)
     or c.email = lower(trim(coalesce(p_email,'')))
     or similarity(unaccent(lower(c.nome)), unaccent(lower(coalesce(p_nome,'')))) >= 0.8
  order by 4, 2 limit 5 $$;
```

**Regras do aviso**

| Situação | Comportamento |
|---|---|
| CPF, telefone ou e-mail iguais | Aviso **forte** (amarelo) com o cadastro, o que bate, o que ele tem a mais e onde aparece (serviços, obras, leads) |
| Só nome parecido | Linha **fraca** (cinza), sem bloquear: pode ser homônimo |
| **Usar este cadastro e completar os dados** | Liga a proposta ao `cliente_id` existente; campos vazios do formulário são preenchidos; campos diferentes nos dois lados aparecem lado a lado para escolher qual fica (atualiza o cadastro) |
| **É outra pessoa** | Cria cliente novo e grava o par em `clientes_nao_duplicados`. Se o CPF for igual, exige conferir o número (CPF é único) |
| Quando verifica | Ao sair de cada um dos 5 campos (nome, CPF/CNPJ, telefone, e-mail e **data de nascimento**), com espera de 400 ms |
| Onde vale | Novo serviço, Novo lead (Comercial de obras) e Nova obra |
| Data de nascimento (decisão de 23/12/2026) | `clientes` ganha a coluna `nascimento date` (hoje só leads e obras têm, como texto). Nascimento igual junto com nome parecido conta como aviso **forte**; `fn_buscar_cliente_parecido` recebe `p_nascimento` |
| CPF obrigatório | o lead só entra na etapa **Simulação** com CPF válido. O aviso de duplicidade compara leads, obras e serviços |

**Migração de dados:** unificar clientes existentes por CPF (dígitos). Telefone/e-mail iguais com CPF diferente ou vazio vão para um relatório de "possíveis duplicados" para decisão manual; nada é unido automaticamente sem CPF igual.

### Proposta com vários serviços

```sql
-- O card do funil é a PROPOSTA; cada serviço é um item
create table if not exists servico_propostas (
  id uuid primary key default gen_random_uuid(),
  cliente_id uuid not null references clientes(id),
  etapa_id smallint not null,             -- Novo lead, Contato, Proposta, Negociação, Contrato, Execução, Concluído
  responsavel_id uuid, status_execucao text,
  parceiro_id uuid,  comissao_pct numeric(5,2),
  margem_desejada_pct numeric(5,2),       -- usada no orçamento
  ultima_movimentacao_em timestamptz default now(),
  observacoes text);
create table if not exists servico_itens (
  id uuid primary key default gen_random_uuid(),
  proposta_id uuid not null references servico_propostas(id) on delete cascade,
  catalogo_id uuid not null,              -- tipo de serviço (traz checklist e fases)
  valor numeric(14,2) not null);
-- valor da proposta = soma dos itens; histórico de etapas igual ao das obras (passagens, retornos, motivo)
```

**Migração:** se hoje cada serviço é um registro separado do mesmo cliente criado junto (ex.: Carlos com 3 serviços), agrupar em uma proposta por cliente + data de criação; os serviços viram itens.

### Aditivos

```sql
create table if not exists servico_aditivos (
  id uuid primary key default gen_random_uuid(),
  proposta_id uuid not null references servico_propostas(id) on delete cascade,
  numero smallint not null,                     -- 01, 02… por proposta
  data date not null default current_date,
  tipo text not null check (tipo in ('escopo','valor','supressao','prazo')),
  catalogo_id uuid,                             -- quando é serviço novo
  descricao text not null,
  valor numeric(14,2) not null default 0,       -- negativo na supressão
  prazo_dias int default 0,
  status text not null default 'proposto' check (status in ('proposto','aprovado','recusado')),
  anexo_path text,
  gerar_parcelas boolean default true, n_parcelas int default 1, primeiro_vencimento date,
  aplicar_comissao boolean default true, adicionar_tarefas boolean default true, somar_orcamento boolean default false,
  aprovado_em timestamptz, aprovado_por uuid);
```

| Regra | Cálculo / ação |
|---|---|
| Valor do contrato | `soma dos itens + soma(valor) dos aditivos aprovados` |
| Prazo do contrato | prazo original + soma de `prazo_dias` dos aprovados |
| Aprovar (`fn_aprovar_aditivo`) | grava status e data; se `gerar_parcelas`, cria N lançamentos de entrada (valor/N, última absorve centavos) a partir de `primeiro_vencimento`; se `aplicar_comissao` e há indicador, a comissão passa a incidir sobre o novo valor; se `adicionar_tarefas` e há `catalogo_id`, carrega o checklist do tipo (sem repetir); se `somar_orcamento`, acrescenta ao orçamento; registra no histórico |
| Recusar | só muda o status; fica no histórico; não mexe em nada |
| Supressão | valor negativo; se já houver parcela a receber maior, reduz a última parcela pendente; se não houver, gera aviso |
| Excluir aditivo aprovado | não pode; só "estornar" (cria aditivo inverso) para manter o histórico |

### Tarefas sem repetição

- `servico_tarefas` ganha `template_item_id` (o item do checklist de origem). Índice único `(proposta_id, template_item_id) where template_item_id is not null`.
- `fn_carregar_checklist(proposta_id, catalogo_id)` insere com `on conflict do nothing`; o botão "Carregar checklist padrão" some quando já foi carregado para aquele tipo.
- **Limpeza dos dados atuais:** para cada proposta, tarefas com mesmo nome e mesma fase repetidas: manter a concluída (ou a mais antiga) e apagar as outras. A tela mostra o aviso "N tarefas repetidas · Remover repetidas" até a limpeza ser feita.
- Tarefa atrasada: `prazo < hoje and not concluida`.

### Orçamento do serviço

| Número | Cálculo |
|---|---|
| Margem desejada (R$) | `valor do contrato × margem_desejada_pct / 100` |
| Custo máximo permitido | `valor do contrato − margem desejada` (hoje a base é o valor inteiro, por isso a margem fica zero) |
| Custo previsto do item | `incidência × custo máximo / 100`; soma das incidências = 100% para salvar |
| Gasto até hoje do item | saídas pagas do serviço com a categoria ligada ao item (ou sem item: linha "Não classificado") |
| Cor do item | âmbar quando gasto ≥ 90% do previsto; vermelho acima de 100% |
| Cronograma | `% do mês` digitado, `% acumulado` calculado; saída prevista = % do mês × custo máximo; **entrada prevista = parcelas a receber cadastradas no mês** (contrato + aditivos), e só sem parcelas usa % do mês × valor do contrato |

### Financeiro do serviço e do módulo

| Número | Cálculo |
|---|---|
| Valor do contrato | itens + aditivos aprovados |
| Recebido | entradas pagas do serviço |
| A receber | entradas pendentes (vencidas aparecem em vermelho) |
| **Saídas** (no lugar de "Já lançado") | saídas pagas + a pagar do serviço; subtítulo separa as duas |
| Resultado de caixa | recebido − saídas pagas |
| Margem prevista | valor do contrato − saídas (pagas + a pagar); % sobre o contrato; meta = margem desejada |
| Recebido sobre o contrato | recebido ÷ valor do contrato |
| Saídas sobre o custo máximo | saídas ÷ custo máximo do orçamento |
| Módulo · Contratado | soma do valor do contrato dos serviços em Contrato, Execução, Concluído |
| Módulo · Pago | todas as saídas pagas do módulo (custo, operacional **e** comissões), com a divisão no subtítulo. Hoje o card se chama "comissões de indicação" mas soma todas as saídas: corrigir o rótulo |
| Módulo · Resultado de caixa | recebido − pago (hoje mostra "saldo" usando o valor lançado, não o recebido) |
| Comissão | `comissao_pct × valor recebido de cada parcela`, gerada quando a parcela do cliente é marcada como paga (mantém a regra atual do "Sprint 13.5") |

```text
[M10] Crie a migration M10 de Serviços técnicos seguindo a seção M10. Regra principal: o financeiro de serviços é SEPARADO do de obras. Verifique como é hoje (tabela própria ou campo de unidade) e garanta que nenhuma view, tela, DRE, relatório ou insight de Obras some lançamentos de serviços, e vice-versa; me mostre a lista de queries que precisaram de filtro.
1) Cliente único: tabela clientes (CPF/telefone só dígitos, e-mail minúsculo, CPF único), clientes_nao_duplicados e fn_buscar_cliente_parecido (forte: CPF, telefone pelos últimos 9 dígitos, e-mail; fraco: nome com pg_trgm ≥ 0,8). Migre os clientes de serviços, leads e obras unindo só por CPF igual e gere relatório de possíveis duplicados.
2) Proposta com itens: servico_propostas + servico_itens (valor da proposta = soma dos itens). Agrupe os serviços criados juntos para o mesmo cliente. Histórico de etapas igual ao das obras.
3) Aditivos: servico_aditivos e fn_aprovar_aditivo (parcelas, comissão, tarefas do template sem repetir, orçamento, prazo, histórico); aditivo aprovado não se exclui, só se estorna.
4) Tarefas: template_item_id + índice único, fn_carregar_checklist idempotente e limpeza das tarefas repetidas atuais (mantendo concluídas).
5) Orçamento: margem_desejada_pct, custo máximo = contrato − margem; cronograma com % do mês e entrada prevista pelas parcelas.
6) Views do financeiro do serviço e do módulo com as fórmulas da tabela (inclui "Saídas" no lugar de "Já lançado" e a correção do rótulo e do resultado de caixa).
Mostre o SQL e o relatório de dados afetados antes de aplicar.
```



## M11 · Documentos por município, arquivos e Google Drive

**Objetivo.** Três coisas que andam juntas:

- documentos que são obrigatórios só em alguns municípios;
- um caminho único para todo arquivo (foto, vídeo, PDF): celular → Supabase → Google Drive;
- a pasta do cliente no Drive muda de lugar sozinha quando a etapa muda, e as subpastas ficam na ordem do processo.

**O que procurar na migration antiga:**
- tipos e grupos de documentos (M03);
- como a integração com o Google Drive está feita hoje: conta de serviço ou OAuth de um usuário, onde ficam as credenciais, qual Edge Function ou rota chama a API e quais IDs de pasta estão salvos;
- campo de município/cidade da obra;
- buckets do Storage.

### Documentos por município

```sql
-- Novos tipos no grupo "Engenharia e conformidade" (M03: obrigatorio_etapa_id nulo = opcional)
insert into documento_tipos (grupo_id, nome, obrigatorio_etapa_id)
select g.id, t.nome, null
from documento_grupos g, (values ('Declaração de construção'), ('Inscrição imobiliária')) t(nome)
where g.nome ilike 'engenharia%conformidade'
  and not exists (select 1 from documento_tipos x where x.nome = t.nome);

-- Regra por município: sobrepõe a obrigatoriedade padrão do tipo
create table if not exists documento_regras_municipio (
  id serial primary key,
  documento_tipo_id int not null references documento_tipos(id),
  municipio text not null,            -- sem acento e em minúsculas: unaccent(lower(cidade))
  uf char(2) not null default 'MA',
  obrigatorio boolean not null,
  obrigatorio_etapa_id smallint references etapas_obra(id),  -- a partir de qual etapa (se obrigatório)
  unique (documento_tipo_id, municipio, uf)
);
insert into documento_regras_municipio (documento_tipo_id, municipio, uf, obrigatorio, obrigatorio_etapa_id)
select t.id, m.municipio, 'MA', true, (select id from etapas_obra where nome ilike 'conformidade')
from documento_tipos t
join (values ('Declaração de construção','sao domingos do maranhao'),
             ('Inscrição imobiliária','trizidela do vale')) m(tipo, municipio) on t.nome = m.tipo
on conflict do nothing;

-- Grupo 6 · Entrega (exigido para avançar para "Entregue")
alter table documento_tipos add column if not exists assinavel_pelo_cliente boolean not null default false;
insert into documento_grupos (nome, ordem)
select 'Entrega', 6 where not exists (select 1 from documento_grupos where nome = 'Entrega');
insert into documento_tipos (grupo_id, nome, obrigatorio_etapa_id, assinavel_pelo_cliente)
select g.id, t.nome, (select id from etapas_obra where nome ilike 'entregue'), true
from documento_grupos g, (values ('Termo de recebimento'), ('Termo de vistoria')) t(nome)
where g.nome = 'Entrega' and not exists (select 1 from documento_tipos x where x.nome = t.nome);
```

`fn_docs_faltantes(obra, etapa)` e `vw_obra_documentos` (M03) passam a usar a obrigatoriedade **efetiva**: a regra do município da obra, quando existe; senão, o padrão do tipo.

```sql
-- em vw_obra_documentos (M03), trocar t.obrigatorio_etapa_id pela etapa efetiva:
case when r.id is null then t.obrigatorio_etapa_id
     when r.obrigatorio then coalesce(r.obrigatorio_etapa_id, t.obrigatorio_etapa_id)
     else null end as obrigatorio_etapa_efetiva
-- left join documento_regras_municipio r
--   on r.documento_tipo_id = t.id and r.municipio = unaccent(lower(o.cidade)) and r.uf = coalesce(o.uf,'MA')
```

O chip do grupo mostra dois contadores, "x de y obrigatórios · a de b opcionais". Opcional nunca entra no aviso de documentos faltando nem trava `fn_mudar_etapa_obra`. Na tela aparece só "obrigatório" ou "opcional", sem o nome do município.

### Pastas no Google Drive

As 4 pastas de etapa já existem no Drive da empresa. O sistema só guarda o ID de cada uma (Configurações › Google Drive):

| Grupo | Etapas que caem nele | Pasta (já existe) |
|---|---|---|
| `financiamento` | etapas comerciais a partir de **Documentação**, até a aprovação | Meu Drive / 2.0 - FINANCIAMENTO |
| `aprovado` | lead **Aprovada**, até a obra passar de Contrato para Execução | 2.0 - FINANCIAMENTO / 1. APROVADOS FINANCIAMENTO |
| `obra_andamento` | a partir do momento em que a obra passa de **Contrato** para **Execução** | … / 1. APROVADOS FINANCIAMENTO / 2. OBRA EM ANDAMENTO |
| `entregue` | Entregue | … / 2. OBRA EM ANDAMENTO / 1. CASAS ENTREGUES |
| `desistentes` | processo **encerrado** (desistiu ou cancelou), na obra ou no lead (5.31) | 2.0 - FINANCIAMENTO / DESISTENTES E CANCELADOS |

Subpastas do cliente, numeradas na ordem do processo (nomes e ordem confirmados pelo Bruno; editáveis em Configurações):

| Código | Nome | Criada quando | Grupo de documentos ligado |
|---|---|---|---|
| 01 | DOCS PESSOAIS | pasta do cliente nasce (Documentação) | 1 · Documentos pessoais |
| 02 | PROJETOS | idem | 2 · Projetos |
| 03 | ENGENHARIA E CONFORMIDADE | idem | 3 · Engenharia e conformidade |
| 04 | CONTRATO | idem | 4 · Contrato |
| 05 | MEDIÇÕES | contrato assinado | 5 · Medições |
| 06 | RELATÓRIOS SEMANAIS | contrato assinado | relatórios (M14) |
| 07 | ENTREGA E PÓS-OBRA | obra marcada como Entregue | 6 · Entrega e chamados (M13) |

Dentro de 07: `01 Entrega/` (termos e fotos da vistoria) e `02 Chamados/PO-0011 - 18-12-2026 - assunto/` com `1 Pedido do cliente/`, `2 Execução/`, o termo de conclusão assinado e o relatório do chamado em PDF.

```sql
create table if not exists drive_grupos (
  grupo text primary key check (grupo in ('financiamento','aprovado','obra_andamento','entregue','desistentes')),
  pasta_id text not null              -- ID da pasta no Google Drive
);
create table if not exists drive_subpastas (
  codigo text primary key,            -- '01'..'07'
  nome text not null,
  criar_quando text not null check (criar_quando in ('documentacao','contrato','entregue')),
  documento_grupo_id int references documento_grupos(id)
);
create table if not exists cliente_drive (
  cliente_id uuid primary key references clientes(id),
  pasta_id text not null,             -- pasta do cliente (o ID não muda quando a pasta é movida)
  grupo_atual text references drive_grupos(grupo),
  subpastas jsonb not null default '{}'   -- {"01":"<id>", "02":"<id>", ...}
);

-- Fila de trabalhos com o Drive (nada é chamado direto da tela)
create table if not exists drive_jobs (
  id bigint generated always as identity primary key,
  tipo text not null check (tipo in ('criar_pasta_cliente','criar_subpasta','mover_pasta','renomear','enviar_arquivo','organizar_aplicar')),
  payload jsonb not null,
  status text not null default 'pendente' check (status in ('pendente','feito','erro')),
  tentativas int not null default 0,
  ultimo_erro text,
  criado_em timestamptz default now(), feito_em timestamptz
);
```

**Mover a pasta pela etapa.** Um gatilho na mudança de etapa (lead e obra) calcula o grupo da nova etapa. Se mudou de grupo, enfileira `mover_pasta`. A Edge Function usa `files.update` com `addParents`/`removeParents`: a pasta é movida, não copiada, e o ID e os links continuam os mesmos.

- Voltar de etapa **dentro** do mesmo grupo não move nada.
- Voltar de grupo (ex.: contrato cancelado) move de volta e grava o motivo no histórico.

**Encerrar e reativar.** Encerrar (5.31) move a pasta para o grupo `desistentes`; reativar faz a pasta voltar para `2.0 - FINANCIAMENTO` (grupo `financiamento`). O ID da pasta não muda e nada é apagado.

**Chave "Drive ligado/desligado"** (decisão de 23/12/2026; `configuracoes.drive_ligado`, em Configurações › Google Drive).
- **Desligado (padrão):** todo arquivo é gravado no Supabase com `status='supabase'` (pendente). Os trabalhos de pasta (`criar_pasta_cliente`, `mover_pasta`…) **continuam sendo enfileirados** em `drive_jobs`, mas ficam parados.
- **Ligado:** a fila envia tudo o que está pendente, em ordem, e passa a enviar os novos na hora. Só então os IDs das 4 pastas de etapa (e a de desistentes) são exigidos.
- Isso roda em **rotas de API do Next.js** e reaproveita `entity_storage_folders` e o upload híbrido atual; a árvore antiga `OBRAFLOW/…` do código é descontinuada (nada foi criado com ela). Sem Edge Functions.

**Organizar as pastas atuais.** A função `drive-organizar` tem dois modos.

- **`previa`** monta a lista por cliente:
  - renomear (DOCS PESSOAIS → 01 DOCS PESSOAIS…);
  - criar as que faltam;
  - pastas com nome desconhecido (vão para "revisar");
  - cliente na pasta de etapa errada (ex.: Entregue no sistema e pasta em 2. OBRA EM ANDAMENTO).
- **`aplicar`** executa só a lista aprovada por um administrador.
- Nunca apaga nem move arquivos soltos.

### Arquivos (fotos, vídeos, PDFs)

```sql
create table if not exists arquivos (
  id uuid primary key default gen_random_uuid(),
  origem text not null check (origem in ('obra_documento','relatorio','pos_obra','termo','vistoria')),
  ref_id uuid not null,              -- id do documento, relatório, chamado…
  etapa_relatorio_id uuid,           -- relatório: etapa da foto (M14)
  item_id uuid,                      -- pós-obra: reparo da foto (M13)
  momento text check (momento in ('pedido','antes','depois','execucao','assinatura','termo')),
  cliente_id uuid references clientes(id),
  obra_id uuid references obras(id),
  subpasta text references drive_subpastas(codigo),
  caminho_relativo text not null,    -- ex.: 'Relatório 06 - 15 a 21-12/Cobertura_01.jpg'
  tipo text not null check (tipo in ('foto','video','pdf','outro')),
  mime text, bytes bigint, duracao_s int,
  tirada_em timestamptz,             -- EXIF da foto ou data do vídeo
  legenda text,
  interna boolean not null default false,   -- true = cliente não vê
  storage_path text,                 -- original no Supabase até o Drive confirmar
  thumb_path text,                   -- miniatura (fica sempre no Supabase)
  drive_file_id text,
  status text not null default 'supabase' check (status in ('supabase','drive','erro')),
  tentativas int not null default 0, ultimo_erro text,
  criado_por uuid, criado_em timestamptz default now()
);
create index if not exists arquivos_ref on arquivos (origem, ref_id);
create index if not exists arquivos_pendentes on arquivos (status) where status <> 'drive';
```

**Caminho do arquivo**

1. **No celular (sem internet).** O app instalado como ícone (PWA: manifest + service worker) guarda foto/vídeo e metadados no IndexedDB, numa fila local. A tela mostra "no celular".
2. **No Supabase.** Com internet, envia para o Storage. Vídeos usam upload que retoma de onde parou (TUS). Depois grava a linha em `arquivos` com `status='supabase'`. A partir daqui o arquivo está seguro.
3. **No Drive.** Um webhook do banco (insert em `arquivos`) chama a Edge Function `drive-sync`, que envia para a subpasta certa e grava `drive_file_id` e `status='drive'`.
   - Falhou: `tentativas+1`. Um pg_cron a cada 5 minutos tenta de novo.
   - Passou de `cfg('drive_tentativas')`: `status='erro'` e alerta A20.
4. **Limpeza.** Com `status='drive'`, o original sai do Storage e fica só a miniatura, usada pelas telas e pelo link do cliente.

**Limites e cuidados**

- Vídeo de até `cfg('video_max_segundos')`, gravado em 720p no máximo. A tela avisa o tamanho antes de enviar.
- Confira o limite de tamanho por arquivo do projeto Supabase e ajuste o bucket.
- "Vídeos só no Wi-Fi": usa a informação de conexão do navegador quando ele oferece; onde não oferece (iPhone), o usuário toca em "enviar agora".
- No iPhone o envio acontece com o app aberto. Não há envio em segundo plano.
- Foto escolhida da galeria com `tirada_em` fora do período do relatório pede confirmação.

```text
[M11] Crie a migration M11 seguindo a seção M11. 1) Descubra como a integração com o Google Drive funciona hoje (credenciais, Edge Function/rota, IDs de pasta salvos) e me mostre antes de mudar. 2) Documentos por município: tabela documento_regras_municipio, novos tipos "Declaração de construção" e "Inscrição imobiliária" (opcionais por padrão; obrigatória em São Domingos do Maranhão e em Trizidela do Vale, respectivamente), grupo 6 "Entrega" com Termo de recebimento e Termo de vistoria (exigidos para Entregue, assináveis pelo cliente), e etapa obrigatória efetiva = regra do município senão a do tipo, em fn_docs_faltantes e vw_obra_documentos. 3) Drive: drive_grupos (IDs das 4 pastas que já existem), drive_subpastas (01 DOCS PESSOAIS … 07 ENTREGA E PÓS-OBRA), cliente_drive, drive_jobs, gatilho que enfileira mover_pasta quando a etapa muda de grupo (mover = trocar parents, mesmo ID), e a função drive-organizar com modos previa e aplicar (nunca apagar). 4) Arquivos: tabela arquivos, bucket com miniaturas, Edge Function drive-sync com reenvio por pg_cron e limpeza do original após confirmação. Mostre o SQL e o plano da Edge Function antes de aplicar.
```


## M12 · Links do cliente e assinaturas

**Objetivo.** O cliente não tem login. Ele recebe pelo WhatsApp links próprios para:

- confirmar uma visita de pós-obra ou pedir outro horário;
- assinar o termo de conclusão de um chamado e os termos da entrega;
- acompanhar a obra (relatórios semanais).

```sql
create table if not exists cliente_links (
  id uuid primary key default gen_random_uuid(),
  token text not null unique,          -- aleatório, 32 bytes, base64url (nunca o id)
  acao text not null check (acao in ('acompanhar_obra','confirmar_visita','assinar_conclusao','assinar_termo_entrega')),
  cliente_id uuid not null references clientes(id),
  obra_id uuid references obras(id),
  chamado_id uuid,                     -- M13
  documento_tipo_id int references documento_tipos(id),  -- termo de entrega
  expira_em timestamptz,               -- null no link fixo da obra
  usado_em timestamptz, revogado_em timestamptz,
  criado_por uuid, criado_em timestamptz default now()
);
create table if not exists cliente_link_acessos (
  id bigint generated always as identity primary key,
  link_id uuid references cliente_links(id),
  em timestamptz default now(), ip inet, user_agent text,
  resultado text check (resultado in ('aberto','cpf_ok','cpf_errado','bloqueado','acao'))
);
create table if not exists assinaturas (
  id uuid primary key default gen_random_uuid(),
  link_id uuid references cliente_links(id),
  documento text not null check (documento in ('termo_conclusao','termo_recebimento','termo_vistoria')),
  ref_id uuid not null,                -- chamado ou obra
  nome_assinante text not null, documento_assinante text,
  imagem_path text not null,           -- desenho da assinatura
  avaliacao smallint check (avaliacao between 1 and 5),
  assinado_em timestamptz not null default now(), ip inet, user_agent text,
  pdf_arquivo_id uuid references arquivos(id),
  pdf_sha256 text                      -- impressão digital do PDF gerado
);
```

**Segurança**

- A página pública não lê tabelas. Uma Edge Function pública (`portal-cliente`) chama funções `security definer` que só devolvem o necessário:
  - `fn_link_abrir(token)`: devolve primeiro nome e ação, ou "link inválido/expirado";
  - `fn_link_verificar(token, cpf5)`: confere os **5 primeiros dígitos** do CPF do cliente;
  - `fn_portal_dados(sessao)`, `fn_portal_confirmar_visita`, `fn_portal_pedir_horario(opcao|sugestao)`, `fn_portal_assinar(...)`, `fn_portal_nao_resolvido(texto, fotos)` e `fn_portal_duvida(relatorio_id, texto)`.
- **Tentativas de CPF:** 5 erros em 15 minutos bloqueiam o link por 1 hora e avisam o responsável.
- **Cliente sem CPF (decisão de 23/12/2026):** a maioria dos clientes antigos não tem CPF. Antes de gerar o primeiro link de um cliente sem CPF, o sistema **pede para preencher o CPF**; sem CPF não há link.
- **Sessão:** depois do CPF certo, a sessão vale 30 minutos. No link fixo da obra, o aparelho fica lembrado por 90 dias.
- **Validade:** links de ação expiram em `cfg('po_link_dias_validade')` ou ao serem usados. A equipe pode revogar ou reenviar.
- **O que o cliente nunca vê:** pesos, custos, valores internos, fotos com `interna = true`, nomes de outros clientes.

**Assinatura.** É uma assinatura eletrônica simples: desenho na tela + nome + data, hora, IP e aparelho.

- O sistema gera o PDF do termo com as fotos e a assinatura, grava a impressão digital (SHA-256) e salva no Drive.
- Uma cópia vai para o cliente.
- O termo também pode ser anexado já assinado em papel.
- Se algum termo precisar de validade jurídica mais forte, avaliar com o jurídico um serviço de assinatura certificada.

**Mensagem do WhatsApp.** Não usa API do WhatsApp.

- `fn_mensagem_whatsapp(tipo, ref_id)` devolve telefone e texto prontos, a partir de modelos em Configurações.
- A tela abre `https://wa.me/55<telefone>?text=<texto codificado>` e registra o envio no histórico.

```text
[M12] Crie a migration M12 seguindo a seção M12: cliente_links (token aleatório de 32 bytes, nunca o id), cliente_link_acessos, assinaturas; a Edge Function pública portal-cliente chamando apenas funções security definer (fn_link_abrir, fn_link_verificar com os 5 primeiros dígitos do CPF (cliente sem CPF: pedir o CPF antes do primeiro link) e bloqueio após 5 erros em 15 min, fn_portal_dados, fn_portal_confirmar_visita, fn_portal_pedir_horario, fn_portal_assinar, fn_portal_nao_resolvido, fn_portal_duvida); sessão de 30 min e aparelho lembrado por 90 dias só no link da obra; geração do PDF assinado com SHA-256 salvo via fluxo de arquivos da M11; fn_mensagem_whatsapp com modelos em Configurações e abertura de wa.me. Garanta por teste que nenhuma rota pública devolve pesos, custos, fotos internas ou dados de outro cliente. Mostre o SQL e as regras de RLS antes de aplicar.
```


## M13 · Pós-obra

**Objetivo.** Organizar as manutenções depois da entrega, do pedido do cliente até o termo assinado:

- um chamado pode ter **vários reparos**, cada um com tipo, ambientes, prioridade, garantia e **responsável**;
- os dados da obra vêm do cadastro de Obras;
- os custos vão para o financeiro da obra.

**Papéis**

| Papel | O que faz |
|---|---|
| SDR | abre o chamado a partir do contato do cliente |
| Coordenador | agenda com cliente e equipe |
| Responsáveis | marcam o seu reparo como feito |
| Estagiário | inicia a execução e coleta a assinatura |
| CEO | acompanha pela tela Hoje |

```sql
create table if not exists pos_obra_tipos (          -- Configurações › Pós-obra
  id uuid primary key default gen_random_uuid(),
  nome text not null unique,           -- Hidráulica, Elétrica, Pintura, Revestimento…
  garantia_meses int,                  -- [definir por tipo]; null = "garantia a verificar"
  cargo_sugerido text,                 -- encanador, pintor, pedreiro…
  responsavel_padrao_id uuid           -- pessoa sugerida no reparo
);
create sequence if not exists pos_obra_protocolo_seq;
create table if not exists pos_obra_chamados (
  id uuid primary key default gen_random_uuid(),
  protocolo text not null unique default 'PO-' || lpad(nextval('pos_obra_protocolo_seq')::text, 4, '0'),
  obra_id uuid not null references obras(id),   -- só obras cadastradas
  canal text not null check (canal in ('whatsapp','ligacao','presencial')),
  contato_em timestamptz not null,
  registrado_por uuid not null,                  -- SDR
  coordenador_id uuid,
  status text not null default 'em_aberto'
    check (status in ('em_aberto','agendado','em_execucao','concluido','improcedente','cancelado')),
  prioridade text not null default 'normal' check (prioridade in ('urgente','alta','normal')), -- maior dos reparos (gatilho)
  agendado_inicio timestamptz, agendado_fim timestamptz,
  cliente_confirmou_em timestamptz,
  iniciado_em timestamptz, iniciado_por uuid,
  concluido_em timestamptz,
  motivo_improcedente text,
  drive_pasta_id text,
  criado_em timestamptz default now()
);
create table if not exists pos_obra_itens (              -- reparos do chamado
  id uuid primary key default gen_random_uuid(),
  chamado_id uuid not null references pos_obra_chamados(id) on delete cascade,
  tipo_id uuid not null references pos_obra_tipos(id),
  ambientes text[] not null check (cardinality(ambientes) >= 1),  -- Sala, Quarto, Cozinha…
  prioridade text not null default 'normal' check (prioridade in ('urgente','alta','normal')),
  descricao text not null,             -- como o cliente descreveu
  responsavel_id uuid,
  garantia_ate date,                   -- data de entrega + garantia_meses do tipo
  status text not null default 'pendente' check (status in ('pendente','feito')),
  o_que_foi_feito text, feito_em timestamptz, feito_por uuid,
  materiais text, tempo_min int
);
create table if not exists pos_obra_equipe (              -- quem vai à visita
  chamado_id uuid references pos_obra_chamados(id) on delete cascade,
  usuario_id uuid, primary key (chamado_id, usuario_id)
);
create table if not exists pos_obra_historico (
  id bigint generated always as identity primary key,
  chamado_id uuid references pos_obra_chamados(id),
  de text, para text, motivo text, por uuid, em timestamptz default now()
);
alter table lancamentos add column if not exists pos_obra_chamado_id uuid references pos_obra_chamados(id);
```

**Garantia de cada reparo**

| Situação | Selo |
|---|---|
| tipo sem prazo configurado ou obra sem data de entrega | "Garantia a verificar" |
| `contato_em::date <= data_entrega + garantia_meses` | "Na garantia até dd/mm/aaaa" |
| depois disso | "Fora da garantia" + botão **Converter em serviço técnico** (cria proposta no módulo Serviços, M10) |

**Funções (todas gravam em `pos_obra_historico`)**

| Função | O que faz | Bloqueios |
|---|---|---|
| `fn_po_criar(payload)` | cria chamado + itens + fotos do cliente (`arquivos` com momento 'pedido' e `item_id`); calcula garantia; cria a pasta `07/02 Chamados/PO-… - data - assunto`; notifica coordenador, responsáveis dos itens e CEO (urgente: na hora) | obra precisa existir e estar Entregue (ou exibir aviso para obra em execução) |
| `fn_po_agendar(chamado, inicio, fim, equipe[])` | status → agendado; gera link `confirmar_visita` (M12) | horário no futuro |
| `fn_po_reagendar(chamado, inicio, fim, motivo)` | mantém status, grava motivo | motivo obrigatório |
| `fn_po_iniciar(chamado)` | status → em_execucao, `iniciado_em/por` | precisa estar agendado |
| `fn_po_item_feito(item, o_que_foi_feito, materiais, tempo)` | item → feito | ≥ 1 foto 'depois' do item e descrição |
| `fn_po_pedir_assinatura(chamado)` | gera link `assinar_conclusao` e mensagem do WhatsApp | todos os itens feitos |
| `fn_po_concluir(chamado)` | status → concluido; gera "Relatório PO-….pdf" (pedido, reparos, responsáveis, fotos, custos, assinatura) e salva no Drive | todos os itens feitos **e** assinatura (link, tela ou termo anexado) |
| `fn_po_voltar(chamado, para, motivo)` | volta etapa (ex.: cliente disse "algo não ficou resolvido") | motivo obrigatório |
| `fn_po_improcedente(chamado, motivo)` | status → improcedente | motivo |

A prioridade do chamado é a maior entre os reparos (gatilho em `pos_obra_itens`).

**Views**

| View | Campos |
|---|---|
| `vw_pos_obra_cards` | por status: em_aberto (e quantos sem agendar há mais de `cfg('po_dias_sem_agendar')` dias), agendado (e quantos hoje), em_execucao (e quantos com todos os itens feitos e sem assinatura), concluídos no mês (tempo médio `concluido_em − contato_em` em dias), fora da garantia (abertos com algum item fora) |
| `vw_pos_obra_kanban` | um card por chamado: protocolo, cliente, nº de reparos, tipos/ambientes, chip de prioridade, selo de garantia, nº de fotos, dias em aberto, horário e equipe, situação da assinatura, responsáveis |
| `vw_pos_obra_hoje` | linhas para a tela Hoje (5.1) |
| `vw_pos_obra_custos` | `sum(valor)` de `lancamentos` com `pos_obra_chamado_id`, por chamado e por obra |

**Custos.** Material e serviço de terceiros são lançados no financeiro da obra do cliente, na categoria **"Pós-obra / garantia"**, com `pos_obra_chamado_id`. Aparecem no resultado da obra e nunca no módulo Serviços técnicos.

```text
[M13] Crie a migration M13 de Pós-obra seguindo a seção M13: pos_obra_tipos (garantia e responsável sugerido por tipo, em Configurações), pos_obra_chamados (protocolo PO-0001 por sequência, obra obrigatória do cadastro de Obras), pos_obra_itens (vários reparos por chamado, ambientes como lista, prioridade, responsável, garantia, status), pos_obra_equipe, pos_obra_historico, coluna pos_obra_chamado_id em lancamentos (categoria "Pós-obra / garantia"). Funções fn_po_criar, fn_po_agendar, fn_po_reagendar, fn_po_iniciar, fn_po_item_feito, fn_po_pedir_assinatura, fn_po_concluir, fn_po_voltar, fn_po_improcedente com os bloqueios da tabela; gatilho de prioridade; views vw_pos_obra_cards, vw_pos_obra_kanban, vw_pos_obra_hoje, vw_pos_obra_custos; alertas A13–A16 em vw_alertas. Arquivos e pastas pelo fluxo da M11; links e assinatura pela M12. Mostre o SQL antes de aplicar.
```


## M14 · Relatório semanal de obra

**Objetivo.** Passar o relatório semanal do Word para o sistema. Hoje as fotos vão separadas no grupo; no sistema, tudo fica junto. O cálculo é automático:

- o % anterior vem do último relatório;
- a variação é calculada;
- o % da obra toda considera o peso de cada etapa;
- o realizado é comparado com o previsto no cronograma e com o que a Caixa já mediu.

**As 17 etapas do modelo atual** (catálogo `etapas_relatorio`, editável em Configurações, na ordem):

Infraestrutura · Supraestrutura · Paredes e painéis · Esquadrias · Cobertura · Impermeabilizações · Contrapiso · Reboco interno · Reboco externo · Forro · Piso cerâmico · Revestimento cerâmico · Acabamentos · Instalação elétrica · Instalação hidráulica · Instalação sanitária · Louças e metais.

**Peso de cada etapa** (soma 100 por obra):
- Vem da composição de custos da obra (M06), somando as incidências dos itens ligados a cada etapa por uma tabela de correspondência (`etapas_relatorio_composicao`).
- Obra sem composição usa os pesos padrão de Configurações.

<div class="note"><b>Decisão pendente (Bruno):</b> confirmar se os pesos vêm da composição de custos/planilha da Caixa de cada obra ou de uma tabela padrão única. Os números das imagens são exemplos.</div>

```sql
create table if not exists etapas_relatorio (
  id uuid primary key default gen_random_uuid(),
  nome text not null unique, ordem int not null, peso_padrao numeric(5,2) not null
);
create table if not exists relatorios_semanais (
  id uuid primary key default gen_random_uuid(),
  obra_id uuid not null references obras(id),
  numero int not null,                       -- 1, 2, 3… por obra
  periodo_ini date not null, periodo_fim date not null,
  levantamento_em date not null,
  autor_id uuid not null,                    -- estagiário
  status text not null default 'rascunho'
    check (status in ('rascunho','revisao','aprovado','enviado','visto')),
  revisor_id uuid, aprovado_em timestamptz,
  mensagem_whatsapp text, enviado_em timestamptz, visto_em timestamptz,
  pdf_arquivo_id uuid references arquivos(id), drive_pasta_id text,
  criado_em timestamptz default now(),
  unique (obra_id, numero), unique (obra_id, periodo_ini)
);
create table if not exists relatorio_etapas (
  relatorio_id uuid references relatorios_semanais(id) on delete cascade,
  etapa_id uuid references etapas_relatorio(id),
  peso_pct numeric(5,2) not null,
  pct_anterior numeric(5,2) not null default 0,   -- copiado do último relatório aprovado/enviado
  pct_atual numeric(5,2) not null check (pct_atual between 0 and 100),
  variacao_pp numeric(5,2) generated always as (pct_atual - pct_anterior) stored,
  motivo_reducao text,
  check (pct_atual >= pct_anterior or motivo_reducao is not null),
  primary key (relatorio_id, etapa_id)
);
create table if not exists relatorio_servicos (
  id uuid primary key default gen_random_uuid(),
  relatorio_id uuid references relatorios_semanais(id) on delete cascade,
  tipo text not null check (tipo in ('executado','planejado')),
  etapa_id uuid references etapas_relatorio(id),
  descricao text not null,
  cumprido boolean                          -- planejado: marcado no relatório seguinte
);
create table if not exists relatorio_ocorrencias (
  relatorio_id uuid primary key references relatorios_semanais(id) on delete cascade,
  tipos text[] not null default '{}',       -- chuva, falta_material, visita_caixa, acidente, pedido_cliente, outro
  dias_chuva int, texto text,
  visivel_cliente boolean not null default false
);
```

**Cálculos (view `vw_relatorio_resumo`)**

| Número | Fórmula |
|---|---|
| Obra toda anterior | `Σ(peso_pct × pct_anterior) / 100` |
| Obra toda atual | `Σ(peso_pct × pct_atual) / 100` |
| Avanço da semana | atual − anterior, em pontos percentuais (pp) |
| Quem mais puxou | 3 maiores `variacao_pp × peso_pct / 100` |
| Previsto no cronograma | % acumulado previsto em `obra_cronograma` (M06) na data `periodo_fim` (proporcional aos dias do mês) |
| Diferença | atual − previsto (negativo = atrasado; até `−pp_abaixo_previsto` = "quase no prazo") |
| Evolução semanal | série do % atual de cada relatório da obra (`vw_obra_evolucao_fisica`) |
| Ritmo | média do avanço dos últimos 5 relatórios; semanas para 100% = (100 − atual) ÷ ritmo |
| Medição da Caixa | último % liberado (`vw_obra_medicao_resumo`) × executado; "já dá para pedir a próxima medição" quando executado − medido ≥ `pp_sugerir_medicao` |

Exemplo da imagem (Ana Clara): anterior 46,0% → atual 55,1% = +9,1 pp. O previsto é 56,0%, então a diferença é −0,9 pp. Ainda não há medição, então "já dá para pedir a 1ª".

**Validações de `fn_relatorio_enviar_revisao`**

- toda etapa com `variacao_pp > 0` tem ao menos 1 foto ou vídeo;
- reduções têm motivo;
- avisos que não bloqueiam e vão para o engenheiro:
  - variação acima de `pp_salto_relatorio`;
  - etapa iniciada e não concluída sem avanço há `semanas_sem_avanco` relatórios.

**Funções**

| Função | O que faz |
|---|---|
| `fn_relatorio_criar(obra)` | cria o rascunho da semana (idempotente pela semana). Copia `pct_atual` do último relatório para `pct_anterior` e `pct_atual`, e os pesos |
| `fn_relatorio_enviar_revisao` | valida e muda para revisão |
| `fn_relatorio_aprovar` | aprova (engenheiro); escolhe o que o cliente vê |
| `fn_relatorio_mensagem` | monta o texto: % da obra, avanço, executados resumidos, próxima semana, link fixo da obra |
| `fn_relatorio_marcar_enviado` | marca como enviado. Só libera quando todos os `arquivos` do relatório estão com `status='drive'` |
| marcação "visto" | feita pelo portal (M12) na primeira abertura depois do envio |

**Pasta no Drive:** `06 RELATÓRIOS SEMANAIS/Relatório 06 - 15 a 21-12/` com as fotos e vídeos (`<Etapa>_NN.ext`) e o PDF. A pasta é separada de Medições, porque o relatório nem sempre coincide com uma medição. Na tela de Medições dá para ver e anexar os relatórios do período.

```text
[M14] Crie a migration M14 do relatório semanal seguindo a seção M14: etapas_relatorio (17 etapas do modelo atual, com peso padrão), etapas_relatorio_composicao (de-para com a composição de custos da M06), relatorios_semanais, relatorio_etapas (pct_anterior copiado do último relatório, variacao_pp gerada, redução só com motivo), relatorio_servicos (executado/planejado, com "cumprido" na semana seguinte), relatorio_ocorrencias; views vw_relatorio_resumo, vw_obra_evolucao_fisica e vw_relatorios_hoje; funções fn_relatorio_criar (idempotente), fn_relatorio_enviar_revisao (validações), fn_relatorio_aprovar, fn_relatorio_mensagem, fn_relatorio_marcar_enviado (só com todos os arquivos no Drive). Fotos/vídeos pelo fluxo de arquivos da M11 (subpasta 06), link fixo da obra pela M12. Confira com os números do exemplo: 46,0 → 55,1 (+9,1 pp). Mostre o SQL antes de aplicar.
```



# 5. Telas

Cada tela traz: a imagem de como fica; o que mudou e por quê; uma tabela com **cada elemento** (de onde vem o dado, como é calculado, o que acontece ao clicar e o que aparece quando está vazio); os critérios de aceite; e o prompt para o Claude Code.

## 5.0 Navegação e elementos comuns

**Menu lateral** (ordem da jornada do cliente): Hoje · Comercial · Obras · Financeiro · Serviços técnicos · **Pós-obra** · Configurações. Todos com ícone de traço. O item ativo fica com fundo azul-escuro. "Alertas" sai do menu e vira o **sino** no topo.

| Elemento | Lógica |
|---|---|
| Busca "Buscar cliente… Ctrl K" | Busca global (atalho Ctrl+K) em leads, obras e parceiros por nome, telefone (só dígitos) e cidade. Função `fn_busca_global(texto)` com `ilike` + `unaccent`, limitada a 8 resultados por tipo. Clique abre a ficha. |
| Sino com contador | `count(*)` de `vw_alertas` do usuário (M08). Clique abre painel lateral agrupado por gravidade (vermelho, âmbar, info), cada item com link. Zero: sino sem bolinha. |
| Abas do módulo | Comercial: Visão geral · Pipeline · Propostas · Parceiros. Obras: Visão geral · Obras · Medições. Financeiro: Visão geral · DRE · Lançamentos · Por obra. Mesmo estilo em todos (sem emojis). |
| Botão principal (azul, canto direito) | Ação mais comum do módulo: + Novo lead, + Nova obra, + Lançamento, + Medição. |
| Seletor de período | Mês / Trimestre / Ano / Personalizado + mês. Guardado na URL (`?ini=&fim=`) para manter ao trocar de aba. |
| **Linha de etapas** (modelo atual mantido) | Círculos coloridos por etapa ligados por uma linha (rosa→roxo até a atual, cinza depois). Concluída: ✓ na cor da etapa. Atual: número, maior, com halo e nome na cor da etapa. Futura: número cinza com borda. Abaixo: data e hora de entrada (das obras pode mostrar os dias na etapa). Etapa pulada: "—". Atual com retorno: "voltou Nx". Futura pela qual já passou e voltou: "passou em dd/mm" em cinza. Fonte: histórico de etapas (M02 / M07 / M10). Stand by não aparece (é pausa) |
| Insights do período | Em todas as visões gerais (Comercial, Obras, Financeiro, Serviços técnicos): três blocos "O que cresceu / O que preocupa / Ação recomendada", vindos de `fn_insights(modulo, ini, fim)`. |

```text
[TELA 5.0 · Layout global] Ajuste o layout comum: menu lateral na ordem Hoje, Comercial, Obras, Financeiro, Serviços técnicos, Pós-obra (ícone de escudo com check), Configurações (ícones de traço em todos; remova "Alertas" do menu e crie o sino no topo com contador vindo de vw_alertas e painel lateral agrupado por gravidade). Crie a busca global com atalho Ctrl+K usando uma função fn_busca_global(texto) no Postgres (leads, obras, parceiros; nome, telefone só dígitos, cidade; unaccent). Padronize as abas de cada módulo conforme a tabela 5.0 e o componente de seletor de período (Mês/Trimestre/Ano/Personalizado) que grava ini/fim na URL. Crie um componente reutilizável InsightsDoPeriodo(modulo) que chama fn_insights. Não altere a lógica das telas ainda.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.1 Tela Hoje (início do CEO)

![5.1-hoje](telas/5.1-hoje.png)

**Por quê.** Hoje o dono precisa abrir quatro módulos para saber o que fazer. A tela Hoje junta tudo que pede ação, já com o botão para agir. Passa a ser a tela inicial após o login.

| Elemento | Fonte / cálculo | Clique | Vazio |
|---|---|---|---|
| Saudação + "N itens precisam de você" | "Bom dia/tarde/noite" pelo horário local; N = `count(*)` de `vw_alertas` do usuário | — | "Tudo em dia por aqui." |
| Card **Obras ativas · agora** | `count(*)` de obras com etapa não final e `pausada = false`. Subtítulo: entregues (etapa final) e pausadas | Abre Obras filtrado em ativas | 0 com texto "nenhuma obra ativa" |
| Card **A receber dos clientes** | `sum(a_receber)` de `vw_medicao_saldo` com status liberada. Subtítulo fixo "liberado pela Caixa, sem repasse" | Abre Medições filtrado em "Liberada" | R$ 0 com "nenhum repasse pendente" |
| Card **Previsto da Caixa · 30 dias** | `sum(valor_medicao_prev)` de `obra_cronograma` com competência nos próximos 30 dias, menos o que já foi liberado dessas parcelas, + medições solicitadas/laudo (`% solicitado × base_medicao`) | Abre Medições | "Sem previsão: gere o cronograma das obras" |
| Card **Saldo de caixa · mês** | entradas pagas − saídas pagas do mês atual (`data_pagamento`) | Abre Financeiro | — |
| Painel **Obras atrasadas ou em risco** | `vw_obra_status` com situação atrasada ou em_risco, ordenado por gravidade e dias. Motivo: texto da regra que disparou (previsão vencida há X dias; sem medição há X dias; X dias na etapa · meta Y) | Linha abre a ficha da obra; "Ver todas" abre Obras com filtro | "Nenhuma obra atrasada ou em risco" |
| Painel **Medições da Caixa** | Três tipos de linha: obras em `vw_medicoes_a_solicitar` (botão Solicitar → abre Nova medição já com a obra); laudo emitido há mais de `dias_alerta_laudo` (botão Cobrar → WhatsApp/registro de contato); liberada sem repasse há mais de `dias_alerta_repasse` (botão Cobrar → WhatsApp do cliente com mensagem pronta) | Botões conforme a linha | "Nenhuma medição pedindo ação" |
| Painel **Aprovadas que ainda não viraram obra** | `vw_aprovadas_sem_obra` (lead em Aprovada/Contrato com `obra_id` nulo). Contador no canto | **Converter em obra** → `fn_converter_lead_em_obra` e abre a ficha nova | Painel some quando zero |
| Painel **Leads parados há mais de 7 dias** | `vw_leads_parados` (dias = hoje − `ultima_movimentacao_em`); vermelho acima de 2× o limite | **WhatsApp** abre `https://wa.me/55<telefone>` com mensagem padrão e registra contato (atualiza `ultima_movimentacao_em`) | "Nenhum lead parado" |
| Painel **Pós-obra** (novo, v4) | `vw_pos_obra_hoje`: chamados em aberto sem agendamento (vermelho quando passa de `po_dias_sem_agendar`), agendados para hoje (horário e equipe), feitos sem assinatura do cliente | **Agendar** abre o agendamento do chamado; **Ver** abre o chamado; **Cobrar** reenvia o link de assinatura pelo WhatsApp. "Abrir chamados" abre 5.23 | Painel some quando zero |
| Painel **Relatórios semanais** (novo, v4) | `vw_relatorios_hoje`: obras em execução sem relatório da semana depois de `relatorio_prazo_semana`; relatórios em "revisão"; obras com % geral abaixo do previsto em mais de `pp_abaixo_previsto` | **Cobrar estagiário** (notificação ao autor); **Revisar** abre 5.27 em modo revisão | Painel some quando zero |
| Painel **Entrega** (novo, v4) | `vw_entrega_pendencias`: obras Entregues sem termo de recebimento ou de vistoria; termos enviados para assinatura e ainda não assinados | **Enviar p/ assinar** gera o link (M12) e abre o WhatsApp; **Reenviar link** | Painel some quando zero |
| Faixa **lançamentos sem obra vinculada** | `sem_obra_qtd` de `vw_financeiro_pendencias` no mês | **Vincular** abre Lançamentos filtrado | Faixa some |
| Faixa **contas vencendo em 7 dias** | `count`/`sum` de `vw_contas_situacao` faixa hoje/7_dias | **Ver calendário** abre Financeiro com a pizza no filtro | "Nenhuma conta vencendo nos próximos 7 dias" |

**Critérios de aceite**

- Cada número da tela é igual ao mesmo número no módulo de origem (ex.: "A receber dos clientes" = card de mesmo nome no Financeiro e em Medições).
- Marcar um repasse faz a linha sumir de "Medições da Caixa" e reduzir "A receber dos clientes" sem recarregar a página manualmente (revalidar a query).
- Converter em obra duas vezes não cria duas obras.

```text
[TELA 5.1 · Hoje] Crie a rota /hoje e torne-a a tela inicial após login. Implemente exatamente os elementos da tabela 5.1 do documento, cada um lendo a view indicada (vw_alertas, vw_medicao_saldo, obra_cronograma, vw_obra_status, vw_medicoes_a_solicitar, vw_aprovadas_sem_obra, vw_leads_parados, vw_financeiro_pendencias, vw_contas_situacao). Se fizer sentido, crie uma função fn_hoje() que devolve tudo num único JSON para evitar várias chamadas. Botões: Solicitar (abre Nova medição com a obra preenchida), Cobrar/WhatsApp (abre wa.me com mensagem padrão e registra contato atualizando ultima_movimentacao_em), Converter em obra (fn_converter_lead_em_obra, idempotente). Estados vazios conforme a tabela. Depois de cada ação, revalide as queries afetadas. Inclua também os painéis novos da v4: Pós-obra (vw_pos_obra_hoje), Relatórios semanais (vw_relatorios_hoje) e Entrega (vw_entrega_pendencias), com os botões Agendar/Ver/Cobrar, Cobrar estagiário/Revisar e Enviar p/ assinar/Reenviar link. Rode os critérios de aceite da seção.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.1-hoje.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.2 Comercial: visão geral e parceiros

![5.2-comercial-visao-geral](telas/5.2-comercial-visao-geral.png)

**Por quê.** O painel atual tinha números que não batiam: ticket médio de R$ 26 mil (dividido por leads sem valor), funil mostrando só a etapa atual (Reunião 0), "null" como origem, picos de importação e parceiros duplicados.

| Elemento | Fonte / cálculo | Clique | Vazio |
|---|---|---|---|
| Período (7/30/90/180 dias, 1 ano) | filtra por `leads.data_entrada` (data real). Rótulo deixa isso explícito | Recalcula tudo | — |
| **Oportunidades** | `count(*)` leads com `data_entrada` no período. Subtítulo: total do período anterior (mesmo nº de dias) | Abre lista de leads do período | "Nenhum lead no período" |
| **Valor potencial** | `sum(valor_venda)` dos leads do período com valor > 0; formato R$ 20,1 mi | — | "—" |
| **Ticket médio** | `avg(valor_venda)` só de leads com valor > 0 | — | "—" (sem leads com valor) |
| **Conversão em contrato** | leads do período que passaram por "Contrato assinado" ÷ oportunidades. Subtítulo: aprovados e % de aprovação | — | "0%" com contagens |
| **Funil "passou por"** | `vw_funil(ini,fim)`: para cada etapa, leads do período que passaram pela etapa ou por uma posterior (Reprovada fora; Reunião só quem passou). Barra = % do total; texto = nº · % do anterior. Rodapé: reprovadas e "maior perda" (menor conversão entre etapas) | Clique na barra abre a lista de leads daquela etapa | — |
| **Origem dos leads** | `vw_origem_stats`: leads, aprovados, conversão por origem. "Não informado" em âmbar com link "corrigir" | Clique abre os leads da origem | — |
| **Insights do período** | `fn_insights('comercial', ini, fim)` (regras C1–C6 do capítulo 6) | Link da frase, quando houver | Frase neutra |
| **Parceiros** | `vw_parceiros_stats`: leads, contratos, conversão, comissão devida (regra do parceiro × contratos), comissão paga (lançamentos origem comissão). Selo "2 cadastros · unificar" quando aparece em `vw_parceiros_possiveis_duplicados`. Rodapé com totais | Nome abre os leads do parceiro; "Gerenciar parceiros" abre o cadastro com ação **Unificar** (move leads e comissões para um único parceiro) | "Nenhum lead de parceiro no período" |

**Cálculo do funil, exemplo (180 dias, dados do print):** etapas atuais Lead 632, Simulação 108, Documentação 2, Análise 0, Reprovada 1, Aprovada 17 (das quais 10 com contrato). "Passou por Simulação" = todos que estão em Simulação ou adiante = 108 + 2 + 0 + 17 + 1 (a reprovada passou por análise) = 128. Documentação = 2 + 0 + 17 + 1 = 20. Análise = 17 + 1 = 18. Aprovada = 17. Contrato = 10. O cálculo real usa o histórico; este exemplo só aproxima.

**Critérios de aceite**

- Ticket médio = valor potencial ÷ nº de leads com valor (conferir à mão com 3 leads).
- Um lead que foi Documentação → Reunião → Documentação conta 1 vez em cada etapa.
- Unificar dois parceiros soma seus números e o selo some.

```text
[TELA 5.2 · Comercial visão geral] Refaça a visão geral do Comercial conforme a tabela 5.2, lendo fn_comercial_kpis(ini,fim), vw_funil(ini,fim), vw_origem_stats, vw_parceiros_stats e vw_parceiros_possiveis_duplicados (M07). O filtro de período usa leads.data_entrada. Formato de valores grandes: R$ 20,1 mi / R$ 330 mil. Remova os gráficos "Oportunidades por mês" e "Valor potencial por mês" desta tela OU mantenha-os abaixo, mas usando data_entrada (decida comigo). Adicione a aba "Parceiros" com o cadastro (nome, tipo, telefone, regra de comissão) e a ação Unificar (move leads e comissões e apaga o duplicado, registrando no histórico). Insights pelo componente InsightsDoPeriodo('comercial'). Rode os critérios de aceite.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.2-comercial-visao-geral.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.3 Comercial: propostas em andamento

![5.3-propostas](telas/5.3-propostas.png)

**Por quê.** A tabela atual é boa, mas: o responsável está vazio, alguns clientes têm telefone ou nome de corretor no lugar do nome, não há WhatsApp, a data de movimentação não mostra há quanto tempo o lead está parado, e uma proposta aprovada não tem caminho para virar obra.

| Elemento | Fonte / cálculo | Clique | Vazio |
|---|---|---|---|
| Filtros etapa / responsável / cidade / busca | Parâmetros da query em `leads` (não arquivados, etapa de andamento ou ganho sem obra) | — | — |
| Botão **Parados há +7 dias · N** | N = `count` de `vw_leads_parados` | Aplica o filtro | Botão some quando 0 |
| Coluna **Cliente** + botão **W** | nome; abaixo cidade e, se houver, "Indicação: parceiro". Se o nome for vazio ou só dígitos → "Nome não informado" em âmbar | W abre `wa.me/55<telefone só dígitos>` e registra contato | — |
| **Etapa** | `etapas_comerciais.nome` com cor por tipo (andamento azul, documentação âmbar, ganho verde) | — | — |
| **Renda, Aval. Caixa, Venda, Subsídio** | campos do lead. Subsídio vazio em Simulação → "a simular" (cinza), não "R$ 0" | — | "—" |
| **Responsável** | `responsavel_id`; vazio → botão "Definir" (âmbar) que abre seletor | Definir | — |
| **Parado** | hoje − `ultima_movimentacao_em`: "hoje", "há N dias"; âmbar acima de `dias_lead_parado`, vermelho acima do dobro | — | — |
| **Ação** | Aprovada/Contrato sem obra → **Converter em obra**; já convertida → "✓ Já é obra" (link para a obra); cadastro incompleto → "Completar"; demais → "Abrir" | Conforme o texto | — |
| Linha inteira | abre a ficha do lead | — | — |

**Validações no cadastro do lead (novo e edição):** nome obrigatório e não pode ser só números; telefone obrigatório (formato BR); origem obrigatória; parceiro escolhido da lista (não texto livre); se origem = Corretor/Indicação, parceiro obrigatório.

```text
[TELA 5.3 · Propostas] Ajuste a tabela de Propostas em andamento conforme a tabela 5.3: coluna Cliente com botão de WhatsApp (wa.me, registra contato), "Nome não informado" quando o nome for vazio ou só dígitos, "Indicação: <parceiro>" abaixo do nome, "a simular" para subsídio vazio, Responsável com botão Definir, coluna Parado relativa (âmbar > cfg('dias_lead_parado'), vermelho > 2×), coluna Ação (Converter em obra via fn_converter_lead_em_obra / Já é obra / Completar / Abrir), filtro "Parados há +7 dias". Linha inteira clicável. Adicione as validações do formulário de lead listadas no documento (nome não numérico, telefone BR, origem obrigatória, parceiro da lista).

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.3-propostas.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.4 Obras: visão geral

![5.4-obras-visao-geral](telas/5.4-obras-visao-geral.png)

**Por quê.** Separar o que é "agora" do que é "do período", mostrar o tempo real de cada etapa (somando idas e voltas), tirar Stand by das etapas e deixar as medições clicáveis por status.

| Elemento | Fonte / cálculo | Clique | Vazio |
|---|---|---|---|
| **Obras ativas · agora** | obras não finais e não pausadas | Abre lista | — |
| **Obras novas · mês** | obras com primeira linha de histórico (`inicio`) no período; comparação em valor com o período anterior | Abre lista | "0 · nov: N" |
| **Liberado pela Caixa · mês** | `sum(valor_liberado)` com `data_liberacao` no período; subtítulo: repassado à empresa no período (`sum(medicao_repasses.valor)` por `data`) | Abre Medições | — |
| **Atrasadas · agora** | `count` de `vw_obra_status` situação atrasada; subtítulo: a de maior atraso | Abre Obras filtro Atrasadas | "0" verde |
| Tabela **Etapas** | `vw_etapas_stats`: obras agora; tempo médio (soma de passagens, sem pausas, só obras que já saíram); barra proporcional ao maior tempo médio; barra âmbar quando média > meta; meta (`etapas_obra.meta_dias`); voltaram (obras com retorno para a etapa); acima da meta (obras atualmente na etapa com dias > meta). Linha "Pausadas" separada | Clique na linha abre Obras filtrado na etapa | — |
| **Medições · agora** (pizza) | `vw_medicoes_por_status`. Cores fixas: A solicitar cinza `#94a3b8`, Solicitada azul `#3b82f6`, Laudo roxo `#8b5cf6`, Liberada âmbar `#f59e0b`, Repassada verde `#10b981`. Centro: total. Fatia = quantidade | Clique na fatia ou na legenda mostra ao lado a lista de obras do status, com situação e ação (Solicitar / Abrir / Cobrar) | Anel cinza "sem medições" |
| **Insights do período** | `fn_insights('obras', ini, fim)` (regras O1–O6) | Link | Frase neutra |

**Desenho da pizza** (para o frontend): anel SVG com raio 54 e um `circle` por status; comprimento da fatia = `quantidade / total × 2πr`; deslocamento acumulado; fatia selecionada com traço mais grosso e as outras com opacidade 0,4. A legenda são botões acessíveis que fazem a mesma seleção.

```text
[TELA 5.4 · Obras visão geral] Refaça a visão geral de Obras conforme a tabela 5.4: 4 cards (ativas agora, novas no período com comparação em valor, liberado pela Caixa no período com repassado no subtítulo, atrasadas agora), tabela de etapas lendo vw_etapas_stats (sem Stand by como etapa; pausadas numa linha à parte), pizza clicável de medições por status lendo vw_medicoes_por_status com as cores fixas do documento e lista lateral do status selecionado (dados de vw_medicoes_a_solicitar, vw_medicao_saldo e medicoes), e InsightsDoPeriodo('obras'). Remova o card "Análise do Diretor" atual (substituído pelos insights). Linhas e fatias clicáveis levam à lista filtrada.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.4-obras-visao-geral.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.5 Obras: lista com novos cards

![5.5-obras-lista-cards](telas/5.5-obras-lista-cards.png)

**Por quê.** Os cards atuais mostram campos vazios ("—", "0/0 pagas") e um "progresso" que é só a etapa (Ana Clara com 86% e nenhuma medição). O card novo mostra o que exige ação e separa avanço físico de custo.

| Elemento do card | Fonte / cálculo |
|---|---|
| Nome, cidade · m² · muro | `obras`; nome exibido em formato de título (só na exibição; o banco guarda como digitado) |
| Chip da etapa (cinza) | `etapas_obra.nome`; selo "Pausada" quando `pausada` |
| Chip de situação | `vw_obra_status.situacao`: Atrasada N dias (vermelho) · Em risco + motivo (âmbar) · No prazo (verde) · "término previsto dd/mm" |
| "N dias na etapa" | `vw_obra_tempo_etapa.dias` da etapa atual; "voltou Nx" quando `retornos > 0` |
| Barra **Obra executada (medição)** | `pct_liberado_acum` de `vw_obra_medicao_resumo`; sem medição → "sem medição" em cinza e barra vazia |
| Barra **Custo realizado** | `% custo` de `vw_obra_financeiro` (sobre orçamento, ou sobre a venda com rótulo "da venda"); âmbar se divergência > `pp_divergencia_custo` |
| Caixa **Próxima ação** | primeira regra que dispara, em ordem: (1) cadastro incompleto → "Completar cadastro"; (2) docs obrigatórios faltando → "Enviar documentos"; (3) A solicitar → "Registrar/solicitar medição"; (4) liberada sem repasse → "Cobrar repasse"; (5) laudo parado → "Cobrar laudo"; (6) divergência de custo → "Custo N p.p. à frente da obra. Confira compras"; (7) nada → "Sem pendências". + responsável |
| Rodapé | Venda (ou link "cadastrar" se zero) · Medições "N de M" (M = nº previsto no cronograma; sem cronograma: só N) · "Pré-obra" antes de Execução |
| Card de cadastro incompleto | obras em `vw_obra_cadastro_incompleto` com `faltando` não vazio: lista o que falta + botão "Completar cadastro" |

| Controle da lista | Lógica |
|---|---|
| Filtros por etapa (ordem do processo) com contagem | `count` por `etapa_id`; "Stand by" vira filtro "Pausadas" |
| "Precisa de atenção" | Atrasadas, Em risco (de `vw_obra_status`), Paradas há +15 dias (dias na etapa > 15 sem movimentação), Cadastro incompleto |
| Ordenação padrão "Mais urgentes primeiro" | atrasadas (mais dias primeiro) → em risco → demais por dias na etapa desc |
| Cards / Lista / Kanban | Mesmos dados; Kanban por etapa com arrastar = `fn_mudar_etapa_obra` (pede motivo se for retorno; mostra aviso de documentos) |

```text
[TELA 5.5 · Lista de obras] Substitua o card de obra atual pelo novo card da tabela 5.5, lendo vw_obra_status, vw_obra_tempo_etapa, vw_obra_medicao_resumo, vw_obra_financeiro e vw_obra_cadastro_incompleto (crie uma view vw_obra_card que junte tudo para uma única query). Remova a barra de "progresso" baseada na etapa. Implemente a "Próxima ação" na ordem de regras do documento (pode ser uma coluna calculada na view). Adicione filtros de atenção, ordenação por urgência e as visões Cards / Lista / Kanban; no Kanban, arrastar chama fn_mudar_etapa_obra (pede motivo em retorno; mostra docs faltando e só segue com confirmação). Etapas em chip cinza; vermelho/âmbar só para atraso e risco.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.5-obras-lista-cards.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```



## 5.6 Ficha da obra (etapas e documentos)

![5.6-ficha-da-obra](telas/5.6-ficha-da-obra.png)

**Por quê.** A linha de etapas atual (círculos coloridos) é mantida, mas Stand by deixa de ser a etapa 8 e "Editar" deixa de ser aba. Os documentos ocupam muito espaço vazio e não dizem o que é obrigatório nem o que venceu.

| Elemento | Fonte / cálculo | Clique |
|---|---|---|
| Cabeçalho: nome, chips (etapa, situação, cidade/m²/muro, responsável) | `obras` + `vw_obra_status` | — |
| **Gerar relatório** (botão) | Mantém o relatório da obra que existe hoje (dados, etapas, medições, financeiro) | — |
| **Pausar ou encerrar ▾** (imagem 5.31) | Menu com **Pausar** (`fn_pausar_obra`: motivo, detalhe e previsão de retomar; fica na etapa atual) e **Encerrar** (`fn_encerrar_obra`: Desistiu ou Cancelado, motivo, "lembrar em"). Obra pausada mostra o selo "Pausada · etapa" no cabeçalho e o botão **Retomar** (`fn_retomar_obra`). Obra encerrada mostra o selo "Desistiu" ou "Cancelado" e o botão **Reativar** (`fn_reativar_obra`: abre processo novo em Simulação). **Apagar obra** continua separado, no menu ⋯, só para cadastro errado | — |
| **Editar** (botão) | Abre formulário de cadastro (antes era aba) | — |
| **Avançar etapa** | `fn_mudar_etapa_obra(próxima)`; se voltar `docs_faltando`, abre modal listando e pergunta "Avançar mesmo assim?" (`p_forcar=true`). Para voltar etapa: menu ⋯ "Voltar para…" com motivo | — |
| Linha de etapas | modelo atual do sistema (ver 5.0): círculos coloridos, ✓ nas concluídas, número com destaque na atual. Abaixo: data de entrada e dias na etapa (de `vw_obra_tempo_etapa`), "voltou Nx". Stand by não é etapa | Clique numa etapa mostra as passagens (entrou/saiu/motivo) |
| Abas | Resumo · Medições N/M · Cronograma · **Relatórios semanais N** · **Documentos X/Y** · Financeiro · Histórico (a mesma barra em todas as telas da obra: ficha, cronograma e relatório). Não existe aba Entrega. Contadores: medições liberadas / previstas; documentos enviados válidos / total | — |
| Aviso âmbar | `count(fn_docs_faltantes(obra, etapa atual))` > 0: "N documentos obrigatórios da etapa atual estão faltando" | — |
| Grupos de documentos | `vw_obra_documentos` agrupado por `grupo_id`; chip "X de Y" (verde completo / âmbar falta não obrigatório / vermelho falta obrigatório ou vencido). Grupos completos ficam recolhidos | Abrir/recolher grupo |
| Linha de documento | Documento (+ chip "obrigatório" se `obrigatorio_agora`) · Situação (Enviado / Vencido / Faltando) · Validade ("venceu dd/mm" em vermelho, "90 dias" para os que ainda faltam) · Ação: Ver / Substituir / Enviar | Enviar e Substituir: upload no Storage + insert em `obra_documentos` (a versão anterior fica `substituido=true`) e pedem a data de emissão quando o tipo tem validade |
| Arrastar arquivos | Soltar em um grupo pergunta o tipo | — |
| Grupo **3 · Engenharia e conformidade** (v4) | Além dos documentos padrão, **Declaração de construção** e **Inscrição imobiliária**. A coluna Regra mostra "obrigatório" ou "opcional" conforme `documento_regras_municipio` (M11): declaração obrigatória em São Domingos do Maranhão, inscrição obrigatória em Trizidela do Vale, opcionais nos outros municípios. O chip do grupo separa "x de y obrigatórios · a de b opcionais"; opcional nunca trava o avanço | Enviar / Ver |
| Grupo **6 · Entrega** (v4) | Termo de recebimento e termo de vistoria, exigidos para mudar a etapa para **Entregue**. Podem ser anexados já assinados ou enviados para o cliente assinar pelo link (M12). Arquivos vão para 07 ENTREGA E PÓS-OBRA › 01 Entrega no Drive | Enviar / Enviar p/ assinar |
| Lateral **Resumo da obra** | Valor de venda, financiado, liberado (R$ e % de `vw_obra_medicao_resumo`), a receber do cliente, custo realizado (R$ e %), previsão de término (vermelha se atrasada) | — |
| Lateral **Próxima ação** | mesma regra do card da lista (5.5), com botão da ação | Botão executa |

**Aba Histórico** (já existe e é boa): manter, agrupar por dia, ícone por tipo (etapa, medição, documento, financeiro, comercial) e filtro por tipo.

```text
[TELA 5.6 · Ficha da obra] Reestruture a ficha da obra conforme a tabela 5.6: cabeçalho com chips e botões Pausar/Retomar (fn_pausar_obra/fn_retomar_obra), Editar (botão, não aba) e Avançar etapa (fn_mudar_etapa_obra com modal de documentos faltando e confirmação; "Voltar para…" com motivo no menu). Linha de etapas sem Stand by, cores concluída/atual/futura, dias e "voltou Nx" de vw_obra_tempo_etapa, clique mostra passagens. Abas com contadores. Aba Documentos lendo vw_obra_documentos: grupos com chip X de Y colorido, linhas compactas com situação, validade e ações (upload no Storage com versão anterior marcada como substituída, data de emissão quando houver validade). Lateral com resumo (vw_obra_medicao_resumo, vw_obra_financeiro) e próxima ação. Histórico agrupado por dia com filtro por tipo. Barra de abas igual em todas as telas da obra: Resumo, Medições, Cronograma, Relatórios semanais (nova, abre 5.27), Documentos, Financeiro, Histórico. No grupo Engenharia e conformidade, inclua Declaração de construção e Inscrição imobiliária com obrigatoriedade pelo município da obra (documento_regras_municipio, M11) e contador separado de obrigatórios e opcionais. Crie o grupo 6 · Entrega (termo de recebimento e termo de vistoria, exigidos para avançar para Entregue, com opção de assinatura pelo link da M12). Cada arquivo enviado segue o fluxo de arquivos da M11 (Storage → Drive, subpasta numerada).

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.6-ficha-da-obra.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.7 Medições (liberação e repasse)

![5.7-medicoes](telas/5.7-medicoes.png)

**Por quê.** "Paga" significava apenas que a Caixa pagou o cliente. A empresa precisa ver quanto já está na conta do cliente esperando repasse, registrar repasses (inclusive parciais) e ter a receita lançada sozinha.

**Fluxo de uma medição.** "+ Nova medição" cria **um** registro. Ele anda pelos status. Quando fica "Liberada", aparece **Registrar repasse** dentro dele. O repasse não é uma medição nova.

| Elemento | Fonte / cálculo | Clique | Vazio |
|---|---|---|---|
| Legenda do fluxo | status na ordem, com a frase "qualquer status pode voltar; o motivo fica no histórico" | — | — |
| **A solicitar · calculado** | `count` de `vw_medicoes_a_solicitar` | Filtra a tabela | "0" |
| **Em análise na Caixa** | `count` status solicitada + laudo_emitido | Filtra | "0" |
| **Liberado, aguardando repasse** | `sum(a_receber)` e nº de clientes de `vw_medicao_saldo` status liberada; subtítulo com o mais antigo ("há 6 dias") | Filtra | "Nenhum repasse pendente" |
| **Repassado à empresa · mês** | `sum(medicao_repasses.valor)` com `data` no período | Abre Lançamentos (origem repasse) | "R$ 0" |
| Tabela: Obra, Medição | `numero_pls` | Linha abre edição | — |
| **% liberada** | `percentual_liberado` (só a partir de liberada) | — | "—" |
| **Acumulado da obra** | barra `pct_liberado_acum` + texto "N% de 100%"; "nenhuma liberada" | — | — |
| **Liberado / Repassado** | `valor_liberado` / `repassado` de `vw_medicao_saldo`; repassado âmbar se menor que liberado | — | "—" |
| **Status** | chip com cor do status + tempo no status ("Liberada · há 6 dias") + "voltou Nx" (`count` de retornos no histórico) | — | — |
| **Ação** | por status: A solicitar → Solicitar; Solicitada → Marcar laudo; Laudo → Marcar liberada; Liberada → **Registrar repasse**; Repassada → Abrir | Abre o formulário certo | — |

**+ Nova medição (formulário)**

| Campo / informação | Regra |
|---|---|
| Obra | só obras em Execução (ou Contrato), não pausadas |
| Nº (PLS) | sugerido: próximo número da obra ("PLS 0N") |
| % solicitada | obrigatório; máximo = `saldo_a_medir` da obra; mensagem se passar |
| Data de envio à Caixa | padrão hoje; se status inicial = "A solicitar", fica vazia |
| Status inicial | Solicitada (padrão) ou A solicitar |
| Já liberado / Saldo a medir | `pct_liberado_acum` / `saldo_a_medir` de `vw_obra_medicao_resumo` |
| Valor estimado | `% solicitada × base_medicao / 100` (informativo) |

**Editar medição:** campos por status (laudo: nº e data do laudo + PDF; liberada: % liberada, valor liberado, data de liberação). Mudar para um status anterior abre a escolha do motivo (lista `motivos_retorno` contexto medicao). O **histórico de status** lista cada mudança com data, usuário e motivo.

**Registrar repasse:** mostra liberado ao cliente, já repassado e falta repassar. Campos: valor (padrão = falta repassar; não pode passar), data, conta. Ao salvar: `insert` em `medicao_repasses` → trigger cria a entrada "Receita Obras › Repasse de medição" no financeiro ligada à obra; quando a soma atinge o liberado, o status vira "Repassada". Excluir um repasse remove o lançamento e volta o status para "Liberada".

**Tabela "O que o sistema faz em cada status"** (está na imagem): é a regra que o Claude Code deve seguir; também vale como texto de ajuda na tela.

**Critérios de aceite**

- Liberar 30% numa obra com 80% já liberado é bloqueado com a mensagem do máximo (20%).
- Repasse de R$ 10.000 numa medição liberada de R$ 25.000: status continua Liberada, "a receber" = R$ 15.000, aparece uma entrada de R$ 10.000 no financeiro. Segundo repasse de R$ 15.000: status Repassada, a receber R$ 0.
- Repasse de R$ 26.000 numa medição de R$ 25.000 é recusado.
- Voltar de Laudo emitido para Solicitada exige motivo e aparece no histórico.

```text
[TELA 5.7 · Medições] Refaça a aba Medições conforme a seção 5.7: legenda do fluxo; 4 cards (vw_medicoes_a_solicitar, status solicitada+laudo, vw_medicao_saldo liberada, repasses do período); tabela com acumulado da obra, liberado, repassado, status com tempo e "voltou Nx", e ação por status. Formulário "+ Nova medição" com validação de saldo_a_medir, número PLS sugerido e valor estimado. Edição com campos por status usando fn_mudar_status_medicao (motivo obrigatório ao voltar) e histórico de status. Modal "Registrar repasse" que insere em medicao_repasses (o trigger da M04 cria a receita e atualiza o status). Rode os 4 critérios de aceite da seção e me mostre o resultado.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.7-medicoes.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.8 Financeiro: visão geral

![5.8-financeiro-visao-geral](telas/5.8-financeiro-visao-geral.png)

**Por quê.** Mantém o que funciona bem (cards Pagos / A vencer / Vencidos clicáveis e a pizza de vencimentos), corrige o período sem comparação clara, o gráfico de pizza quebrado ("clique R$1"), o modal vazio sem orientação, e acrescenta o que faltava: **a receber dos clientes**, fluxo previsto e para onde foi o dinheiro.

| Elemento | Fonte / cálculo | Clique | Vazio |
|---|---|---|---|
| Período | Mês / Trimestre / Ano / Personalizado | Recalcula os cards de período | — |
| **Recebido · mês** | `sum(valor)` entradas com status pago e `data_pagamento` no período. Subtítulo: período anterior e diferença em R$ | Abre Lançamentos (entradas pagas do período) | "R$ 0" |
| **Pago · mês** | idem para saídas | idem | — |
| **Resultado do mês** | recebido − pago (vermelho se negativo) | — | — |
| **Pagos (confirmados)** | `sum`/`count` saídas pagas no período (borda verde) | Mostra a lista logo abaixo (últimos lançamentos pagos + "ver todos") | "Nenhum pagamento no período" |
| **A vencer** | `vw_contas_situacao` situação a_vencer (agora, ignora período): `sum`, `count` (borda âmbar) | Lista das contas a vencer, ordenada por vencimento | "Nenhuma conta a vencer" + botão "Lançar conta a pagar" |
| **Vencidos** | situação vencido (borda vermelha) | Lista das vencidas, com botão "Marcar como paga" em cada linha | "Nenhuma conta vencida" |
| **A receber dos clientes** | `sum(a_receber)` de `vw_medicao_saldo` (borda roxa) | Lista das medições liberadas sem repasse, com botão "Registrar repasse" | "Nenhum repasse pendente" |
| Lista abaixo dos cards | conteúdo conforme o card ou a fatia selecionada; título diz o filtro; clicar de novo volta ao padrão (A vencer) | Linha abre o lançamento | Frase do estado vazio |
| **Fluxo de caixa realizado e previsto** | meses passados: entradas e saídas pagas por mês (`data_pagamento`). Meses futuros (tracejado): entradas previstas = parcelas de `obra_cronograma` ainda não liberadas + `a_receber` dos clientes no mês seguinte; saídas previstas = contas pendentes por `data_vencimento`. Rótulo de cada mês = resultado | Clique num mês abre Lançamentos do mês | Sem previsão: barras futuras ocultas com texto "gere os cronogramas" |
| **Vencimentos pendentes** (pizza) | `vw_contas_situacao` faixas: Hoje (vermelho), Em 7 dias (laranja), Em 30 dias (âmbar), Após 30 dias (cinza). Centro: total a pagar | Fatia ou legenda filtra a lista de cima | Anel cinza "nada a pagar" |
| **Para onde foi o dinheiro** (pizza colorida) | saídas pagas por categoria (desde o início ou no período, conforme seletor). Cores fixas por categoria (`categorias.cor`). Legenda: valor e % | Fatia/legenda filtra a lista pela categoria | — |
| **Insights do período** | `fn_insights('financeiro', ini, fim)` (regras F1–F6) | Link | Frase neutra |

**Critérios de aceite**

- Soma das fatias da pizza de vencimentos = valor do card A vencer.
- Marcar uma conta vencida como paga move o valor de Vencidos para Pagos na hora.
- A receber dos clientes = mesmo valor da tela Hoje e de Medições.

```text
[TELA 5.8 · Financeiro visão geral] Refaça a visão geral do Financeiro conforme a tabela 5.8. MANTENHA os cards Pagos (confirmados), A vencer e Vencidos como botões clicáveis e acrescente A receber dos clientes (vw_medicao_saldo). Ao clicar, a lista aparece logo abaixo dos cards (não em modal), com estado vazio explicativo. Pizza de vencimentos (vw_contas_situacao.faixa_vencimento) e pizza "Para onde foi o dinheiro" (saídas pagas por categoria, cores de categorias.cor), ambas clicáveis filtrando a mesma lista; corrija o bug atual da pizza que exibe "clique R$1" quando não há dados. Gráfico de fluxo com meses realizados e previstos (obra_cronograma + contas pendentes). Cards de período com comparação em R$. InsightsDoPeriodo('financeiro'). Botão "Marcar como paga" nas vencidas (atualiza status e data_pagamento). Rode os critérios de aceite.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.8-financeiro-visao-geral.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.9 Financeiro: lançamentos (com rateio)

![5.9-lancamentos](telas/5.9-lancamentos.png)

**Por quê.** A tabela atual tem 9 filtros sempre abertos, Editar/Excluir em cada linha (risco de clique errado) e não mostra rateio nem lançamentos sem obra.

| Elemento | Fonte / cálculo | Clique |
|---|---|---|
| Todos / Entradas / Saídas · Período · Obra · Busca · Mais filtros (N) | Filtros principais visíveis; categoria, forma de pagamento, conta, valor mín/máx e status ficam em "Mais filtros" (N = filtros ativos). Filtro por obra usa `vw_lancamento_obra` (mostra o valor rateado daquela obra) | — |
| Cards do filtro | Entradas, Saídas e Saldo do filtro atual; **Sem obra vinculada** (`sem_obra_qtd`) | Sem obra: aplica o filtro |
| Coluna **Obra** | 1 linha de rateio → nome da obra; várias → chip "Rateado · N obras ▾" que expande sub-linhas (↳ %, obra, valor); obra nula → "Escritório (custo geral)"; nenhuma linha → botão "+ Vincular obra" (âmbar) | Expandir / vincular |
| Coluna **Descrição** | descrição + categoria abaixo; lançamentos automáticos mostram a origem ("criado ao registrar o repasse") | — |
| **Status** | Pago (verde) / Pendente (âmbar) / Vencido (vermelho, de `vw_contas_situacao`) | — |
| **Valor** | saídas em vermelho com "−", entradas em verde com "+" | — |
| Menu **⋯** | Editar · Duplicar · Marcar como paga · Excluir (confirmação). Lançamentos de origem repasse: só "Abrir medição" (excluir pelo repasse) | — |
| **Gerar relatório** | Exporta o filtro atual em PDF/Excel | — |
| **Salvar filtro** | Guarda combinações em `filtros_salvos(usuario_id, nome, json)` | — |

```text
[TELA 5.9 · Lançamentos] Ajuste a tabela de lançamentos conforme a tabela 5.9: filtros principais visíveis e o restante em "Mais filtros (N)"; cards do filtro incluindo "Sem obra vinculada"; coluna Obra com rateio expansível (vw_lancamento_obra), custo geral e botão "+ Vincular obra"; status Pago/Pendente/Vencido; ações num menu ⋯ (Excluir com confirmação; lançamentos de origem repasse não podem ser excluídos aqui, só pela medição). Filtro por obra mostra o valor rateado da obra. Mantenha Gerar relatório e Salvar filtro (tabela filtros_salvos).

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.9-lancamentos.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.10 Novo lançamento com rateio entre obras

![5.10-novo-lancamento](telas/5.10-novo-lancamento.png)

**Por quê.** Hoje um pagamento só pode ir para uma obra. Uma compra de cimento para três obras precisava virar três lançamentos ou ficar errada. O **parcelamento** e o **Visualizar relatório** que já existem continuam e passam a funcionar junto com o rateio.

| Elemento | Regra |
|---|---|
| Entrada / Saída | define `tipo` e filtra as categorias |
| Categoria * | obrigatória, da tabela `categorias` do tipo escolhido |
| Descrição *, Valor total *, Data * | obrigatórios; valor > 0 |
| Status | Pago (preenche `data_pagamento` = data) ou Pendente (exige vencimento) |
| Forma de pagamento, Vencimento, Conta | como hoje; conta com "+" para cadastrar |
| **Dividir entre várias obras** (chave) | desligada: um seletor de obra (ou "Escritório (custo geral)" ou "Sem obra") → rateio único 100% |
| Dividir por **Percentual** | usuário digita %; valor = `round(total × % / 100, 2)` (campo de valor travado); última linha absorve centavos |
| Dividir por **Valor (R$)** | usuário digita valores; % = valor ÷ total × 100 (campo de % travado) |
| Dividir por **Partes iguais** | valor = total ÷ n; % = 100 ÷ n; os dois campos travados; recalcula ao adicionar/remover obra |
| Linha de obra | seletor (obras ativas + "Escritório (custo geral)"), %, valor, remover (×). A mesma obra não pode aparecer duas vezes |
| **+ Adicionar obra** | nova linha com 0 (no modo iguais, redistribui) |
| Barra de conferência | "Distribuído R$ X de R$ Y" + % + barra: verde quando soma = total e todas as linhas têm obra; âmbar "Faltam R$ Z para distribuir" ou "Escolha a obra de cada linha"; vermelho "Passou R$ Z do valor total" |
| Mudar o valor total | modo %: recalcula valores; modo valor: recalcula %; modo iguais: redistribui |
| **Parcelar** (já existe) | chave liga/desliga; nº de parcelas; vencimento de cada parcela (sugerido mês a mês, editável "conforme o boleto"); valor de cada parcela (padrão total ÷ n, última absorve centavos, editável). Caixa verde "Parcelas somam R$ X, igual ao total" ou âmbar "Faltam / Passou R$ Z" |
| Parcelas + rateio | cada parcela é um lançamento com o mesmo rateio em % (ex.: 3 parcelas × 3 obras = 9 linhas de rateio). Resumo ao lado do nº de parcelas: "3x de R$ 1.000,00 · cada parcela rateada entre 3 obras" |
| **Visualizar relatório** (já existe) | abre o relatório do pagamento: dados, parcelas, rateio por obra, status de cada parcela |
| **Criar lançamento (3 parcelas · 3 obras)** | habilitado só com rateio e parcelas fechando o total; chama `fn_salvar_lancamento(payload)`; o banco revalida (constraint trigger) |

**Exemplo de cálculo:** total R$ 1.000,00 em 3 partes iguais → 333,33 + 333,33 + 333,34 (a última absorve R$ 0,01); percentuais 33,3333% cada.

```text
[TELA 5.10 · Novo lançamento] Refaça o modal de Novo lançamento conforme a tabela 5.10, MANTENDO o Parcelar (nº de parcelas, vencimento e valor de cada parcela) e o botão Visualizar relatório que já existem, e incluindo a seção "Dividir entre várias obras" com os modos Percentual, Valor (R$) e Partes iguais, linhas de obra (sem repetir obra; opção Escritório (custo geral)), "+ Adicionar obra", barra de conferência com estados verde/âmbar/vermelho e botão "Criar lançamento (N obras)" habilitado só quando a soma fechar. Toda a gravação via fn_salvar_lancamento(payload) da M05 (lançamento + lancamento_obras na mesma transação). A edição de um lançamento existente abre o mesmo modal com o rateio carregado. Teste: R$ 1.000 em 3 partes iguais grava 333,33/333,33/333,34; R$ 3.000 em 3 parcelas e 3 obras (50/30/20) grava 3 lançamentos de R$ 1.000 com rateio 500/300/200 cada.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.10-novo-lancamento.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.11 DRE (caixa e competência)

![5.11-dre](telas/5.11-dre.png)

**Por quê.** A DRE atual não tem período ("Todos os lançamentos"), mostra percentuais sem sentido (683%, −867%), não recebe as medições e tem R$ 5.830 em "Outros".

| Elemento | Fonte / cálculo | Clique |
|---|---|---|
| Período e Obra | `fn_dre(ini, fim, obra_id, regime)`; colunas = meses do período + total | — |
| Regime de caixa / Competência | alterna o parâmetro `regime` (regras na M06) | — |
| Aviso de receita baixa | aparece quando `sum(a_receber)` de `vw_medicao_saldo` > 0: "R$ X liberados pela Caixa ainda não foram repassados" | "Ver medições" |
| Linhas de receita | Repasse de medições; Adiantamento / recursos próprios | Clique na linha abre os lançamentos que a compõem |
| (−) Custo das obras | Material, Mão de obra, Projetos e taxas | idem |
| **Lucro bruto** | receita − custo das obras | — |
| (−) Despesas da empresa | Administrativo, Operacional, Comercial (comissões) | idem |
| (−) Impostos | DAS / Simples | idem |
| **Sem categoria** | categorias `pendente = true`, em âmbar com "classificar" | Abre Lançamentos filtrado |
| **Resultado líquido** | lucro bruto − despesas − impostos ± não operacional | — |
| Margem sobre a receita | resultado ÷ receita × 100, exibida só se receita > 0 e −100% ≤ margem ≤ 100% | — |
| Exportar PDF | gera o relatório do período | — |

**Fórmulas (caixa, período = 4º tri 2026, números do print)**

- Receita das obras = 22.080
- Custo das obras = 150.989 + 38.911 + 5.889 = 195.789 → Lucro bruto = 22.080 − 195.789 = −173.709
- Despesas = 1.825 + 394 + 4.200 = 6.419 → Resultado operacional = −180.128
- Impostos = 5.685; Sem categoria = 5.830 → Resultado líquido = −180.128 − 5.685 − 5.830 = **−191.643**
- Margem: não exibida (−868% está fora da faixa).

```text
[TELA 5.11 · DRE] Refaça a DRE conforme a seção 5.11 usando fn_dre(ini, fim, obra_id, regime) da M06: colunas por mês + total, alternância Caixa/Competência, aviso de repasses pendentes, linhas clicáveis que abrem os lançamentos, linha "Sem categoria" com link para classificar, subtotais (lucro bruto, resultado operacional, resultado líquido), percentual/margem só quando receita > 0 e dentro de ±100%. Confira com os dados atuais: o resultado líquido do 4º trimestre deve dar −R$ 191.643 no regime de caixa.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.11-dre.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```



## 5.12 Cronograma físico-financeiro

![5.12-cronograma](telas/5.12-cronograma.png)

**Por quê.** O cronograma atual só calcula o 1º mês: a coluna "% Acum." é lida como acumulado, e quem digita 20 em todos os meses quer dizer 20% por mês. Além disso, sem lucro previsto, a saída prevista fica igual à entrada. O lucro previsto já existe na aba Editar; ele passa a aparecer aqui também.

| Elemento | Fonte / cálculo | Ação |
|---|---|---|
| **1 · Parâmetros**: valor de venda | `obras.valor_venda` (aba Editar) | — |
| Lucro previsto (%) | `obras.lucro_previsto_pct` (o mesmo campo da aba Editar; mudar aqui atualiza lá) | Recalcula tudo |
| Lucro previsto (R$) / Custo máximo permitido | `venda × lucro%` / `venda − lucro` | — |
| Aviso "Lucro previsto não informado" | lucro vazio ou 0 | — |
| Duração (meses) | padrão = meses entre assinatura e previsão de término; editável | Regera os meses |
| Recebimento atrasa | 0, 1 ou 2 meses (padrão 1): a entrada de um mês vem da medição do mês anterior | Recalcula entradas |
| **2 · Composição de custos** (já existe) | itens com incidência %; custo proposto = incidência × custo máximo. Chip com a soma: verde em 100%, âmbar fora ("soma 100,02% · ajuste 0,02%") | Edição das incidências como hoje |
| Custo orçado (rodapé) | soma dos custos propostos | — |
| **3 · Cronograma mensal**: Linear / Curva S / Manual | Linear = 100/n por mês; Curva S = mais no meio da obra; Manual = digita o % de cada mês | Troca o modo |
| Mês | mês/ano a partir do mês seguinte à assinatura; meses extras "só recebe" quando há atraso | — |
| **% do mês** | digitado (Manual) ou gerado | — |
| % acumulado | calculado | — |
| Entrada prevista | % do mês (deslocado pelo atraso) × venda | — |
| Saída prevista | % do mês × custo orçado | — |
| Saldo do mês / Saldo acumulado | entrada − saída / soma até o mês (vermelho quando negativo) | — |
| Total | soma de % (vermelho se ≠ 100%), entradas, saídas, saldo | — |
| Aviso de soma | "A soma dos meses está em X%. Ela precisa dar 100% para salvar." | — |
| **Capital de giro necessário** | `−min(saldo acumulado)` | — |
| **Mês mais apertado** | mês do menor saldo acumulado | — |
| **Lucro no fim da obra** | saldo acumulado final; tem que bater com o lucro previsto | — |
| **Gerar relatório** / **Salvar cronograma** | relatório do cronograma; salvar fica desabilitado se as somas não fecharem | — |
| Nota (já existe) | "O comparativo com o realizado fica no Financeiro da obra, aba Orçado × Realizado" | — |

**Critérios de aceite**

- 5 meses com 20% cada geram saída em todos os 5 meses (não só no 1º).
- Com lucro 20%, a saída total = 80% da venda (ajustada pela soma das incidências).
- Mudar o lucro na aba Editar muda o cronograma, e vice-versa.
- Ana Clara (venda 162.000, lucro 20%, linear, atraso 1): capital de giro R$ 25.925 em jun/26; lucro no fim R$ 32.374.

```text
[TELA 5.12 · Cronograma físico-financeiro] Corrija a aba Cronograma Físico-Financeiro da ficha da obra conforme a seção 5.12 e a M06. PRESERVE a Composição de custos, o campo de duração, o botão Salvar cronograma e a nota sobre Orçado × Realizado. Mudanças: (1) bloco de parâmetros no topo com valor de venda, lucro previsto (%) ligado ao mesmo campo da aba Editar, lucro (R$), custo máximo, duração (padrão pelas datas) e atraso de recebimento (0/1/2, padrão 1); (2) a coluna digitada passa a ser "% do mês" e o "% acumulado" vira coluna calculada; (3) modos Linear, Curva S e Manual; (4) saída prevista = % do mês × custo orçado; entrada prevista = % do mês deslocado pelo atraso × venda; saldo do mês e acumulado; (5) cards de capital de giro, mês mais apertado e lucro no fim; (6) validações: soma das incidências e soma dos meses = 100% para salvar; aviso quando lucro vazio; (7) botão Gerar relatório. Use vw_obra_cronograma_calc. Rode os critérios de aceite.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.12-cronograma.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.13 Financeiro da obra: fluxo de caixa

![5.13-financeiro-da-obra-fluxo](telas/5.13-financeiro-da-obra-fluxo.png)

**Por quê.** Hoje a aba mostra só os últimos 30 dias por semana, numa escala de R$ 100, e com os previstos zerados quando falta cronograma. Isso não responde à pergunta da obra: "estou dentro do planejado?".

| Elemento | Fonte / cálculo | Clique |
|---|---|---|
| Cabeçalho | nome, cidade, etapa, nº de lançamentos, venda, lucro previsto | — |
| **+ Lançamento nesta obra** | abre Novo lançamento com a obra já no rateio | — |
| **Gerar relatório** (já existe) | relatório financeiro da obra | — |
| Abas (já existem) | Visão geral · **Fluxo de caixa** · Orçado × Realizado · Lançamentos · Recebimentos | — |
| Período | **Obra inteira** (novo padrão, da assinatura ao fim do cronograma + atraso) · Próximos 30 dias · Últimos 30 dias · Personalizado. Os períodos Hoje/7/30 de hoje continuam disponíveis | — |
| Alerta de atraso | quando `% acumulado previsto até hoje − % físico > 20 p.p.`: texto com o previsto e o realizado até hoje | **Replanejar a partir de hoje**: regera o cronograma a partir do mês atual com o % que falta executar, mantendo duração restante = meses até a previsão de término (pede nova data se já passou) |
| Sem cronograma | aviso "Esta obra não tem cronograma" | **Gerar cronograma** (abre 5.12) |
| **Entradas até hoje** | recebido (entradas pagas da obra); abaixo, entrada prevista até o mês atual | — |
| **Saídas até hoje** | pago (saídas pagas rateadas para a obra); abaixo, saída prevista até o mês atual | — |
| **Saldo realizado** | recebido − pago desde o início | — |
| **Resultado projetado no fim** | `venda − max(custo orçado, custo realizado)` | — |
| Gráfico previsto × realizado | por mês: entrada prevista (contorno verde), recebido (verde cheio), saída prevista (contorno vermelho), pago (vermelho cheio). Escala automática pelo maior valor | Clique no mês filtra a aba Lançamentos |
| Tabela mês a mês | entrada prevista, recebido, saída prevista, pago, saldo do mês (realizado), saldo acumulado (realizado). Linha do mês atual destacada; meses futuros só com previsto | Clique no mês |
| Próximos 30 dias | a pagar (contas pendentes da obra), a receber do cliente (repasse pendente), medição prevista | — |

```text
[TELA 5.13 · Financeiro da obra · Fluxo de caixa] Refaça a aba Fluxo de caixa do financeiro da obra (aberta por Por obra → Ver detalhes) conforme a seção 5.13. PRESERVE as abas Visão geral, Orçado × Realizado, Lançamentos, Recebimentos, o botão Gerar relatório e os períodos Hoje/7 dias/30 dias/Personalizado. Acrescente o período "Obra inteira" como padrão (mês a mês), os 4 cards (entradas e saídas até hoje com previsto ao lado, saldo realizado, resultado projetado), o gráfico previsto × realizado por mês, a tabela mês a mês com saldo acumulado, o alerta de atraso com "Replanejar a partir de hoje" e o aviso "Gerar cronograma" quando não houver. Fontes: vw_obra_cronograma_calc (previsto) e vw_lancamento_obra (realizado). Acrescente o botão "+ Lançamento nesta obra".

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.13-financeiro-da-obra-fluxo.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.14 Financeiro por obra (4 por linha)

![5.14-financeiro-por-obra](telas/5.14-financeiro-por-obra.png)

**Por quê.** Hoje cabem 3 cards grandes por linha, a maioria com tudo zerado ("Valor de venda não definido", "0 lançamentos"), e o saldo vermelho assusta sem dizer se a obra está bem ou mal.

| Elemento | Fonte / cálculo | Clique |
|---|---|---|
| Busca, etapa, ordenação | ordenação padrão "Pior resultado primeiro"; também maior gasto, maior a receber, nome | — |
| **Com movimento · N** / **Sem lançamentos · N** | com movimento = obras com pelo menos 1 linha em `vw_lancamento_obra`; as demais ficam escondidas por padrão | Alterna o filtro |
| **Gerar relatório** | relatório de todas as obras do filtro (mantém a função de relatório existente) | — |
| Totais do topo | recebido, pago, resultado, a receber dos clientes (todas as obras do filtro) | — |
| Card: chip de resultado | recebido − pago (verde positivo, vermelho negativo) | — |
| Recebido / Pago | entradas / saídas pagas rateadas para a obra | — |
| A receber | `a_receber_total` (repasses pendentes) | — |
| A pagar | contas pendentes rateadas para a obra (âmbar se > 0) | — |
| Custo × orçado | `% custo` de `vw_obra_financeiro`; "sem venda" quando a obra não tem valor de venda | — |
| Obra executada | `% físico`; "sem medição" ou "pré-obra" antes da Execução | — |
| Rodapé | nº de lançamentos; **Abrir financeiro →** (abre 5.13); se faltar venda: **Cadastrar venda →** | Abre a ficha |
| Card "N obras sem lançamentos" | contagem das escondidas | **Mostrar** |

**Layout:** grade de 4 colunas em telas ≥ 1280 px, 3 em ≥ 1024, 2 em tablet e 1 no celular.

```text
[TELA 5.14 · Financeiro por obra] Refaça a aba Por obra conforme a seção 5.14: grade de 4 colunas (responsiva), cards compactos (resultado, recebido, pago, a receber, a pagar, custo × orçado, obra executada, nº de lançamentos, Abrir financeiro / Cadastrar venda), totais no topo, busca, filtro de etapa, ordenação (pior resultado primeiro como padrão), filtro "Com movimento / Sem lançamentos" (obras sem lançamento escondidas num card "Mostrar") e botão Gerar relatório. PRESERVE a busca de cliente e o "Ver detalhes" que abre o financeiro da obra com suas abas. Fontes: vw_lancamento_obra, vw_obra_financeiro, vw_obra_medicao_resumo, vw_contas_situacao.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.14-financeiro-por-obra.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```



# Serviços técnicos (módulo separado)

As telas 5.15 a 5.22 são do módulo Serviços técnicos. O financeiro delas é **separado** do de Obras (M10). Todas usam a mesma linha de etapas do sistema (5.0).


## 5.15 Serviços · Funil (1 card por proposta)

![5.15-servicos-funil](telas/5.15-servicos-funil.png)

**Por quê.** Hoje há 7 colunas largas e a última fica escondida; o "+ Novo serviço" fica dentro da coluna Novo lead; e o mesmo cliente com 3 serviços aparece como 1 card aqui e 3 linhas na Equipe.

| Elemento | Fonte / cálculo | Clique |
|---|---|---|
| Busca | nome, CPF ou telefone (só dígitos) do cliente | — |
| Filtros | responsável, tipo de serviço (catálogo) | — |
| **Ocultar etapas vazias** (padrão ligado) | etapas sem card viram uma faixa estreita com nome e "0" | Mostra/oculta |
| Em proposta e negociação | soma do valor das propostas nessas etapas; nº de propostas e de serviços | Filtra |
| Em execução | soma do valor do contrato (com aditivos) | Filtra |
| Parados há +7 dias | propostas com `ultima_movimentacao_em` mais antiga que `cfg('dias_lead_parado')` | Filtra |
| Tarefas atrasadas | tarefas com prazo vencido e não concluídas | Filtra |
| Card | cliente; chip "N serviços" quando > 1; nomes dos serviços; valor (proposta ou contrato com aditivos); responsável; chips: indicação, "voltou Nx", "parado N dias" (âmbar), "N tarefas atrasadas" (vermelho), "aditivo +R$" e "parcela vence hoje" | Abre a ficha |
| Card em Execução | barra "Recebido" (recebido ÷ contrato) | — |
| Arrastar card | muda etapa pelo histórico (motivo ao voltar) | — |
| **+ Novo serviço** | no topo da tela | Abre 5.16 |

```text
[TELA 5.15 · Serviços · Funil] Ajuste o kanban do Comercial de Serviços técnicos conforme a seção 5.15: um card por PROPOSTA (servico_propostas com itens), "+ Novo serviço" no topo, etapas vazias recolhidas por padrão, 4 resumos no topo, chips do card (N serviços, indicação, voltou Nx, parado N dias, tarefas atrasadas, aditivo, parcela vence hoje), barra de recebido nos cards em Execução, arrastar = mudança de etapa com histórico. PRESERVE as colunas/etapas atuais, a abertura da ficha e o Novo serviço.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.15-servicos-funil.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.16 Serviços · Novo serviço com aviso de cliente já cadastrado

![5.16-servicos-novo-servico](telas/5.16-servicos-novo-servico.png)

**Por quê.** Hoje só o CPF é verificado. As quatro informações principais (nome, CPF/CNPJ, telefone e e-mail) passam a ser verificadas, e o usuário escolhe usar o cadastro existente e completar os dados.

| Elemento | Regra |
|---|---|
| Nome, CPF/CNPJ, telefone, e-mail | ao sair de cada campo chama `fn_buscar_cliente_parecido`. Campo que bateu ganha o selo "já cadastrado" e borda âmbar |
| Aviso forte (amarelo) | aparece quando CPF, telefone ou e-mail batem. Mostra: nome, CPF mascarado (123.***.***-09), telefone, e-mail, o que bate ("igual"), o que falta neste formulário e onde o cliente já aparece (serviços, obras, leads com etapa) |
| **Usar este cadastro e completar os dados** | liga ao `cliente_id`; preenche os vazios (selo verde "preenchido do cadastro"); conflitos aparecem lado a lado para escolher; mostra "Desfazer" |
| **É outra pessoa** | cliente novo; grava o par em `clientes_nao_duplicados`; com CPF igual exige conferir o número |
| **Ver cadastro** | abre o cadastro existente em outra aba |
| Aviso fraco (cinza) | só nome parecido; não bloqueia |
| Serviços desta proposta | itens do catálogo com valor, "+ Adicionar serviço", remover; total da proposta = soma |
| Responsável, status de execução | como hoje |
| Indicador | lista do cadastro de parceiros (com "+" para cadastrar); % de comissão |
| Comissão estimada | `% × total`; texto: paga proporcionalmente a cada parcela recebida; aditivos aprovados entram no cálculo |
| Criar serviço | cria proposta + itens; carrega o checklist de cada tipo uma única vez |

```text
[TELA 5.16 · Novo serviço] Ajuste o modal Novo serviço conforme a seção 5.16: verificação de duplicidade nos 4 campos (nome, CPF/CNPJ, telefone, e-mail) usando fn_buscar_cliente_parecido ao sair de cada campo (espera de 400 ms), aviso forte com o cadastro encontrado e os vínculos, botões "Usar este cadastro e completar os dados" (com escolha nos conflitos e Desfazer), "É outra pessoa" e "Ver cadastro", aviso fraco para nome parecido, total da proposta, comissão estimada. Use o mesmo componente de aviso também em Novo lead e Nova obra. PRESERVE todos os campos atuais (cliente, serviços do catálogo com valor, + Adicionar serviço, responsável, status de execução, indicador com "+", % de comissão, observações, a nota do parcelamento da comissão).

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.16-servicos-novo-servico.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.17 Serviços · Ficha e aditivos

![5.17-servicos-ficha-aditivos](telas/5.17-servicos-ficha-aditivos.png)

**Por quê.** Depois de criado o serviço, não há como incluir um aditivo (escopo ou valor a mais). Também falta um resumo do contrato na aba Geral.

| Elemento | Fonte / cálculo | Clique |
|---|---|---|
| Cabeçalho | cliente, etapa, serviços, responsável | — |
| **Gerar relatório**, **Editar** (botão), avançar etapa | relatório existente; formulário de edição atual; `fn_mudar_etapa` | — |
| Linha de etapas | modelo do sistema (5.0) | — |
| Abas | Geral · **Aditivos N** · Orçamento · Tarefas X/Y · Cronograma · Financeiro · Arquivos · Histórico | — |
| Valor original | soma dos itens da proposta | — |
| Aditivos aprovados | soma dos aprovados; subtítulo: aprovados e aguardando | Abre aba Aditivos |
| Valor do contrato hoje | original + aprovados | — |
| Recebido / a receber | entradas pagas / pendentes; % a receber sobre o contrato | Abre Financeiro |
| Tabela de aditivos | nº, data, tipo, descrição, valor (azul se aprovado, cinza se aguardando), prazo, situação; aguardando mostra **Aprovar** / **Recusar** | Linha abre o aditivo |
| **+ Aditivo** (formulário) | tipo (escopo, valor, supressão, só prazo), serviço do catálogo (opcional), descrição, valor, impacto no prazo, data, situação; opções: gerar parcelas (nº e 1º vencimento), aplicar comissão, adicionar tarefas do template, somar ao orçamento; anexar PDF; quadro azul resumindo o efeito ("Contrato passa de R$ X para R$ Y…") | Salvar → `fn_aprovar_aditivo` se aprovado |
| Resumo financeiro | despesas pagas, comissão, margem prevista, resultado de caixa | Abre Financeiro |

```text
[TELA 5.17 · Serviços · Ficha e aditivos] Na ficha do serviço, crie a aba "Aditivos N" e o botão "+ Aditivo" conforme a seção 5.17 e a M10 (servico_aditivos, fn_aprovar_aditivo). Na aba Geral, mostre os cards valor original, aditivos aprovados, valor do contrato hoje e recebido/a receber, a tabela de aditivos com Aprovar/Recusar e o resumo financeiro. Valor do contrato = itens + aditivos aprovados em TODAS as telas do módulo (funil, financeiro, equipe, orçamento). PRESERVE as abas Geral, Orçamento, Tarefas, Cronograma, Financeiro, Arquivos, Histórico, o Editar, o Gerar relatório, os cards Valor da proposta e Comissão e o botão de avançar etapa.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.17-servicos-ficha-aditivos.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.18 Serviços · Orçamento

![5.18-servicos-orcamento](telas/5.18-servicos-orcamento.png)

**Por quê.** Hoje a base do orçamento é o valor inteiro da proposta, então o custo ocupa 100% e a margem fica zero; o cronograma tem o mesmo problema do "% acumulado" das obras.

| Elemento | Fonte / cálculo |
|---|---|
| Valor do contrato | itens + aditivos aprovados |
| Margem desejada (%) / (R$) | `margem_desejada_pct` (editável) / contrato × % |
| Custo máximo permitido | contrato − margem |
| Composição de custo | itens com incidência (soma = 100% para salvar; chip verde/âmbar), custo previsto = incidência × custo máximo, **gasto até hoje** por item (âmbar ≥ 90%, vermelho > 100%), "+ Item de custo" |
| Cronograma | duração; **% do mês** digitado; % acumulado calculado; entrada prevista pelas parcelas cadastradas; saída prevista = % do mês × custo máximo; saldo acumulado; total = 100% para salvar |
| Botões | **Gerar relatório**, **Salvar orçamento** |

```text
[TELA 5.18 · Serviços · Orçamento] Corrija a aba Orçamento do serviço conforme a seção 5.18 e a M10: margem desejada (%) e custo máximo = contrato − margem como base da composição; coluna "gasto até hoje" por item com cores; cronograma com "% do mês" digitado, "% acumulado" calculado, entrada prevista pelas parcelas a receber e saída prevista pelo custo máximo. PRESERVE a Composição de custo (itens, %, valor, remover, + Item de custo), a duração em meses, Salvar orçamento e Gerar relatório.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.18-servicos-orcamento.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.19 Serviços · Tarefas

![5.19-servicos-tarefas](telas/5.19-servicos-tarefas.png)

**Por quê.** O checklist padrão foi carregado duas vezes e as tarefas aparecem repetidas (4 de 32 em vez de 4 de 16).

| Elemento | Regra |
|---|---|
| Aviso "N tarefas repetidas" + **Remover repetidas** | aparece enquanto houver repetidas; remove mantendo a concluída (ou a mais antiga) de cada par |
| Lista / Kanban (já existem) | mantidos |
| Contador | concluídas / total e nº de atrasadas (mesmo número da aba) |
| "Checklist padrão já carregado" | substitui o botão "Carregar checklist padrão" depois do primeiro uso; se a proposta tiver outro tipo de serviço ainda não carregado, o botão aparece para esse tipo |
| **+ Tarefa** | tarefa avulsa (sem `template_item_id`) |
| Fases | agrupadas com chip "X de Y" (verde completo, âmbar em andamento, cinza não iniciada); fases completas podem ficar recolhidas |
| Linha da tarefa | concluir (risca), responsável ("Definir" se vazio), prazo, situação (Feita, A fazer, Atrasada em vermelho) |

```text
[TELA 5.19 · Serviços · Tarefas] Ajuste a aba Tarefas conforme a seção 5.19 e a M10: carregamento do checklist idempotente (template_item_id + on conflict do nothing), botão substituído por "Checklist padrão já carregado", aviso "N tarefas repetidas" com "Remover repetidas" (mantém concluídas), responsável e prazo por tarefa, situação Atrasada, contador com atrasadas. PRESERVE as visões Lista e Kanban, as fases, os checkboxes, a aba Cronograma (gantt com datas de início e fim por tarefa) e o Gerar relatório.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.19-servicos-tarefas.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.20 Serviços · Aba Financeiro do serviço

![5.20-servicos-aba-financeiro](telas/5.20-servicos-aba-financeiro.png)

**Por quê.** "Já lançado" repete o valor da proposta e não ajuda; o que o usuário precisa ver é quanto já saiu. A pessoa já tem o relatório geral do serviço; esta aba mostra a situação financeira dele.

| Elemento | Fonte / cálculo | Clique |
|---|---|---|
| Valor do contrato | itens + aditivos aprovados (subtítulo com o aditivo) | — |
| Recebido | entradas pagas; "N de M parcelas" | — |
| A receber | entradas pendentes; próximas datas | — |
| **Saídas** (no lugar de "Já lançado") | saídas pagas + a pagar; subtítulo separa | — |
| Resultado de caixa | recebido − saídas pagas | — |
| Margem prevista | contrato − saídas; % e meta (margem desejada do orçamento) | — |
| Barra recebido sobre o contrato | recebido ÷ contrato | — |
| Barra saídas sobre o custo máximo | saídas ÷ custo máximo (âmbar ≥ 90%, vermelho > 100%); "restam R$ X" | Abre Orçamento |
| Entradas (pagamentos do cliente) | parcelas do contrato e dos aditivos, vencimento ("hoje" em âmbar), status; **Marcar pago** nas pendentes | — |
| Saídas (despesas e comissões) | descrição, data, valor, categoria, status | — |
| **+ Novo lançamento** (já existe) | modal atual: Pagamento do cliente (valor total, data da 1ª parcela, nº de parcelas, forma) e Outra despesa (categoria, descrição, valor, data, forma, status) | — |
| **Gerar relatório** | relatório financeiro do serviço | — |
| Nota | "Estes lançamentos pertencem só ao financeiro de Serviços técnicos" | — |

```text
[TELA 5.20 · Serviços · Aba Financeiro] Ajuste a aba Financeiro do serviço conforme a seção 5.20: troque "Já lançado" por "Saídas" (pagas + a pagar), acrescente Resultado de caixa e Margem prevista, as barras "recebido sobre o contrato" e "saídas sobre o custo máximo", listas de entradas e saídas com "Marcar pago". Valor do contrato inclui aditivos aprovados. PRESERVE o "+ Novo lançamento" com as opções Pagamento do cliente (com parcelas) e Outra despesa, o excluir (×) e o marcar pago atuais, e acrescente Gerar relatório. Nada daqui entra no financeiro de Obras.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.20-servicos-aba-financeiro.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.21 Serviços · Financeiro do módulo

![5.21-servicos-financeiro-modulo](telas/5.21-servicos-financeiro-modulo.png)

**Por quê.** "Saldo do período R$ 2.436" usa o valor lançado (R$ 10.500) em vez do recebido (R$ 5.250); o caixa real é −R$ 2.814. O card "Contas a pagar · comissões de indicação" soma todas as saídas (custo R$ 7.964 + operacional R$ 100), não só comissões.

| Elemento | Fonte / cálculo | Clique |
|---|---|---|
| Dashboard · Lançamentos · **DRE de serviços** | DRE própria do módulo (mesma estrutura da 5.11, só com lançamentos de serviços) | — |
| Selo "Separado do financeiro de Obras" | fixo | — |
| Contratado | soma dos contratos (com aditivos) em Contrato, Execução, Concluído | — |
| Recebido · mês / Pago · mês | entradas / saídas pagas no período | Lista |
| Resultado de caixa · mês | recebido − pago | — |
| Contas a receber · clientes | Recebido, A vencer, Vencido (clicáveis, como hoje) | Lista |
| Contas a pagar · **despesas e comissões** | Pago (subtítulo: custo, operacional, comissões), A vencer, Vencido | Lista |
| Por serviço | contrato, recebido, a receber, despesas, margem prevista, resultado de caixa; propostas sem contrato listadas abaixo | Abre o serviço |
| Insights do período | `fn_insights('servicos', ini, fim)` | Link |
| Mantidos | Fluxo mensal, Parcelas de clientes vencendo (pizza clicável), Distribuição de saídas por grupo, + Novo lançamento, Gerar relatório | — |

```text
[TELA 5.21 · Serviços · Financeiro] Ajuste o financeiro do módulo de Serviços técnicos conforme a seção 5.21: cards Contratado, Recebido, Pago e Resultado de caixa (corrigindo o "saldo" que hoje usa o valor lançado), renomeie "Contas a pagar · comissões de indicação" para "despesas e comissões" com a divisão no subtítulo, tabela por serviço, Insights do período e aba "DRE de serviços". Garanta que tudo leia só lançamentos de serviços. PRESERVE os cards clicáveis de contas a receber/pagar, o fluxo mensal, a pizza de parcelas vencendo, a distribuição de saídas por grupo, a aba Lançamentos e o + Novo lançamento.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.21-servicos-financeiro-modulo.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.22 Serviços · Equipe

![5.22-servicos-equipe](telas/5.22-servicos-equipe.png)

**Por quê.** Hoje o Carlos aparece 3 vezes (um por serviço) e o total "em propostas ativas" mistura contrato e proposta.

| Elemento | Fonte / cálculo |
|---|---|
| Card do responsável | nome, cargo, nº de propostas ativas |
| Em contrato / Em proposta | soma do valor do contrato (com aditivos) / soma das propostas sem contrato |
| Tarefas | nº de atrasadas do responsável (vermelho se > 0) |
| Lista | uma linha por **proposta**: cliente, serviços, valor, tarefas feitas/total, chip da etapa |

```text
[TELA 5.22 · Serviços · Equipe] Ajuste a aba Equipe conforme a seção 5.22: uma linha por proposta (não por item), valores separados em contrato e em proposta, contador de tarefas atrasadas por responsável. PRESERVE os cards por responsável e o acesso à ficha do serviço.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.22-servicos-equipe.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```



# Pós-obra, relatório semanal e Google Drive (v4)

As telas 5.23 a 5.30 são novas na versão 4. Elas usam as migrations M11 (arquivos e Drive), M12 (links do cliente e assinaturas), M13 (pós-obra) e M14 (relatório semanal).

Regras que valem para todas:

- o cliente **não** tem login; ele usa links (M12);
- todo arquivo segue o caminho celular → Supabase → Drive (M11);
- a linha de etapas segue o modelo do sistema (5.0);
- **Pós-obra** é uma página do menu, entre Serviços técnicos e Configurações.


## 5.23 Pós-obra · Chamados (kanban)

![5.23-pos-obra-chamados](telas/5.23-pos-obra-chamados.png)

**Por quê.** Hoje as manutenções chegam pelo WhatsApp e ficam soltas: ninguém sabe o que está aberto, quem vai e o que falta para fechar. O kanban mostra cada chamado na sua etapa e o próximo passo em cada cartão.

| Elemento | Fonte / cálculo | Clique |
|---|---|---|
| Abas | Painel · **Chamados** · Agenda (calendário das visitas por dia e equipe) | — |
| **+ Novo chamado** | — | Abre 5.24 |
| Card **Em aberto** | `vw_pos_obra_cards.em_aberto`; subtítulo: quantos sem agendar há mais de `po_dias_sem_agendar` (vermelho) | Filtra |
| Card **Agendados** | agendados; subtítulo: quantos hoje e horário do primeiro | Filtra |
| Card **Em execução** | em execução; subtítulo: quantos com todos os reparos feitos e sem assinatura | Filtra |
| Card **Concluídos · mês** | concluídos no mês; subtítulo: tempo médio (contato → conclusão, em dias) | Filtra |
| Card **Fora da garantia** | abertos com algum reparo fora da garantia; subtítulo "pode virar serviço cobrado" | Filtra |
| Busca e filtros | protocolo, cliente ou telefone (só dígitos); tipo de manutenção; responsável; garantia | — |
| Kanban / Lista | mesma fonte (`vw_pos_obra_kanban`) em dois formatos | — |
| Colunas | Em aberto (SDR registrou) · Agendado (responsável combinou) · Em execução (estagiário iniciou) · Concluído (assinado + fotos). Improcedente/cancelado ficam num filtro à parte | — |
| Cartão | protocolo, cliente, nº de reparos e tipos/ambientes, chip de prioridade, selo de garantia, nº de fotos, dias em aberto ou horário e equipe, situação da assinatura, responsáveis | Abre 5.25 |
| Botão do cartão | conforme a etapa: **Agendar** · **Iniciar execução** · **Confirmar pelo WhatsApp** (cliente não confirmou) · **Coletar assinatura** · **Abrir** | Chama a função da M13 |
| Arrastar cartão | muda de etapa pela mesma função; voltar pede motivo | — |

**Critérios de aceite**

- Os números dos 5 cards são iguais à contagem das colunas e ao painel Pós-obra da tela Hoje.
- Um chamado só aparece em Concluído depois de `fn_po_concluir`, que exige todos os reparos feitos e a assinatura.

```text
[TELA 5.23 · Pós-obra · Chamados] Crie a página Pós-obra no menu (entre Serviços técnicos e Configurações, ícone de escudo com check) com as abas Painel, Chamados e Agenda, conforme a seção 5.23. Aba Chamados: 5 cards de vw_pos_obra_cards, busca e filtros, alternância Kanban/Lista, 4 colunas (Em aberto, Agendado, Em execução, Concluído; improcedente/cancelado em filtro), cartões de vw_pos_obra_kanban com o botão do próximo passo (Agendar, Iniciar execução, Confirmar pelo WhatsApp, Coletar assinatura, Abrir) chamando as funções da M13, e arrastar com motivo ao voltar. Agenda: visitas por dia e equipe.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.23-pos-obra-chamados.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.24 Pós-obra · Novo chamado (SDR)

![5.24-pos-obra-novo-chamado-1](telas/5.24-pos-obra-novo-chamado-1.png)

![5.24-pos-obra-novo-chamado-2](telas/5.24-pos-obra-novo-chamado-2.png)

**Por quê.** O cliente manda mensagem pelo WhatsApp, e o SDR é quem registra e avisa a equipe. O chamado nasce ligado à obra cadastrada, com um ou vários reparos, e cada reparo já com o seu responsável.

| Elemento | Regra |
|---|---|
| Como o cliente entrou em contato | WhatsApp / Ligação / Presencial |
| Data e hora do contato | padrão agora; editável |
| Registrado por | usuário logado (SDR), só leitura |
| **1 · Cliente e obra** | busca só em clientes com obra cadastrada (nome, CPF ou telefone). O cartão verde mostra os dados que vêm de Obras (entrega, cidade, endereço, telefone mascarado, engenheiro) e os chamados anteriores. Nada é digitado de novo |
| **2 · Reparos** (um por tipo) | cada reparo tem: tipo (catálogo `pos_obra_tipos`), prioridade (Urgente/Alta/Normal), **ambientes com várias opções** (Sala, Quarto, Cozinha, Banheiro, Área de serviço, Área externa/muro, Fachada, Cobertura, Outro), "o que está acontecendo" (como o cliente descreveu), responsável e garantia. **Remover** e **+ Adicionar outro reparo** |
| Responsável sugerido | `pos_obra_tipos.responsavel_padrao_id` (ex.: Hidráulica → encanador; Pintura → pintor; Revestimento → pedreiro). Pode trocar |
| Garantia do reparo | calculada (M13): "Na garantia até [data]", "Garantia a verificar" (âmbar) ou "Fora da garantia" |
| Prioridade do chamado | a maior entre os reparos |
| **3 · Fotos enviadas pelo cliente** | arrastar, escolher ou colar (Ctrl+V) do WhatsApp; cada foto fica ligada a um reparo (`arquivos.item_id`) |
| **4 · Quem coordena e agenda** | coordenador do pós-obra; avisar também (padrão: CEO na tela Hoje + responsáveis dos reparos) |
| **Criar chamado e avisar a equipe** | `fn_po_criar`: protocolo PO-NNNN, pasta no Drive, notificações (urgente avisa na hora) |

```text
[TELA 5.24 · Pós-obra · Novo chamado] Crie o modal Novo chamado conforme a seção 5.24: canal, data/hora, registrado por (logado); busca só em clientes com obra cadastrada mostrando os dados de Obras sem redigitar e os chamados anteriores; lista de reparos com tipo, prioridade, ambientes múltiplos, descrição, responsável sugerido pelo tipo (pode trocar), garantia calculada, Remover e + Adicionar outro reparo; fotos do cliente com colar Ctrl+V e ligação a um reparo (fluxo de arquivos da M11); coordenador e quem avisar; botão Criar chamado e avisar a equipe chamando fn_po_criar. Use o mesmo componente de busca de cliente que já existe (aviso de duplicidade não se aplica aqui: o cliente já existe).

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.24-pos-obra-novo-chamado-1.png e docs/redesign/telas/5.24-pos-obra-novo-chamado-2.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.25 Pós-obra · Chamado e conclusão

![5.25-pos-obra-chamado-conclusao](telas/5.25-pos-obra-chamado-conclusao.png)

**Por quê.** O chamado precisa mostrar em um lugar só o pedido, a agenda, cada reparo com seu responsável e o que falta para concluir. O chamado só fecha com prova: fotos do serviço feito e documento assinado pelo cliente.

| Elemento | Fonte / cálculo | Clique |
|---|---|---|
| Cabeçalho | protocolo e cliente; chips: etapa, nº de reparos e tipos/ambientes, garantia, prioridade, obra (entregue) | — |
| **WhatsApp do cliente** · **Abrir pasta no Drive** · **Gerar relatório** · **Editar** | wa.me; `drive_pasta_id`; relatório PDF do chamado; formulário | — |
| Linha de etapas | modelo do sistema (5.0) com Em aberto, Agendado, Em execução, Concluído: data, hora e quem | Mostra o histórico |
| Abas | Geral · Agendamento · Fotos e arquivos N · Custos · Assinatura · Histórico | — |
| **Reparos deste chamado** | `pos_obra_itens`: reparo, ambientes, responsável, situação ("✓ feito dd/mm hh:mm"); **+ Adicionar reparo** | Linha abre o reparo (o que foi feito, materiais, tempo, fotos antes/depois) |
| Pedido do cliente | descrição original + fotos do cliente; canal, data e SDR | — |
| Agendamento | data e horário, equipe (`pos_obra_equipe`), confirmação do cliente (pelo link da M12); **Reagendar** pede motivo | — |
| Execução | o que foi feito (obrigatório), materiais, tempo no local, resolveu? | — |
| **Concluir chamado** (lateral) | lista do que falta: fotos do serviço feito (≥ 1 por reparo), todos os reparos feitos com descrição, documento assinado pelo cliente. O selo mostra "falta N item(ns)" | — |
| Assinatura | três formas: **na tela** (assinar com o dedo + nome + documento opcional + avaliação), **Enviar link de assinatura pelo WhatsApp** (`fn_po_pedir_assinatura`), **Anexar termo assinado (foto/PDF)** | — |
| Botão **Concluir chamado** | desabilitado até tudo estar ok; chama `fn_po_concluir` (gera o PDF com tudo e envia ao cliente) | — |
| Custos do chamado | `vw_pos_obra_custos`: material, mão de obra; texto "lançado no financeiro da obra da cliente, categoria Pós-obra / garantia" | Abre o lançamento |

```text
[TELA 5.25 · Pós-obra · Chamado] Crie a tela do chamado conforme a seção 5.25: cabeçalho com chips e botões (WhatsApp do cliente, Abrir pasta no Drive, Gerar relatório, Editar), linha de etapas no modelo do sistema, abas (Geral, Agendamento, Fotos e arquivos, Custos, Assinatura, Histórico), quadro Reparos deste chamado com responsável e situação por reparo (fn_po_item_feito exige foto 'depois' e descrição), pedido do cliente, agendamento com Reagendar e motivo, execução, painel Concluir chamado com a lista do que falta e as três formas de assinatura (tela, link pelo WhatsApp via fn_po_pedir_assinatura, termo anexado), botão Concluir habilitado só quando fn_po_concluir permitir, e custos de vw_pos_obra_custos lançados na obra (categoria Pós-obra / garantia).

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.25-pos-obra-chamado-conclusao.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.26 Link da cliente: confirmar visita e assinar o termo

![5.26-link-cliente-pos-obra](telas/5.26-link-cliente-pos-obra.png)

**Por quê.** O cliente não tem acesso ao ObraFlow. Ele recebe um link pelo WhatsApp, abre no celular e confirma a visita ou assina o termo, sem login e sem senha.

| Passo | O que acontece | Função (M12/M13) |
|---|---|---|
| 1 · Mensagem | gerada por modelo: saudação, protocolo, data e horário, link curto | `fn_mensagem_whatsapp('confirmar_visita')` + wa.me |
| Abrir o link | mostra empresa, primeiro nome e protocolo; pede os **5 primeiros dígitos do CPF** | `fn_link_abrir`, `fn_link_verificar` |
| 2 · Confirmar o agendamento | data e horário, equipe, lista do que será feito; **Confirmar visita** ou **Preciso de outro horário** (escolhe entre opções livres do coordenador ou escreve sugestão) | `fn_portal_confirmar_visita` / `fn_portal_pedir_horario` |
| 3 · Assinar o termo | cada reparo com descrição e fotos antes/depois; texto do termo; assinar com o dedo; avaliação opcional; **Assinar e concluir** ou **Algo não ficou resolvido** (texto + foto) | `fn_portal_assinar` / `fn_portal_nao_resolvido` |
| 4 · No ObraFlow | confirmou: cartão ganha "✓ cliente confirmou" e a equipe é avisada; outro horário: volta ao coordenador e aparece no Hoje; assinou: PDF com assinatura, data, hora, IP e aparelho, cópia ao cliente, chamado concluído; não resolvido: volta para Em execução com o motivo | — |
| Segurança | link aleatório de um só chamado, 5 primeiros dígitos do CPF, validade `po_link_dias_validade`, bloqueio após 5 erros, revogar e reenviar | — |

O mesmo link de assinatura serve para os **termos de entrega** (recebimento e vistoria) do grupo 6 · Entrega.

```text
[TELA 5.26 · Link da cliente] Crie a página pública do cliente (sem login, rota fora da área autenticada, layout para celular) conforme a seção 5.26 e a M12: abertura por token, confirmação pelos 5 primeiros dígitos do CPF, telas Confirmar agendamento (Confirmar visita / Preciso de outro horário) e Assinar o termo (reparos com fotos antes/depois, texto do termo, assinatura com o dedo, avaliação, Assinar e concluir / Algo não ficou resolvido). Use a mesma página para os termos de entrega. Toda leitura e escrita passa pela Edge Function portal-cliente e funções security definer; nada de consulta direta às tabelas. Logo e nome da empresa vêm de Configurações.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.26-link-cliente-pos-obra.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.27 Relatório semanal de obra (preenchimento e revisão)

![5.27-relatorio-semanal-1](telas/5.27-relatorio-semanal-1.png)

![5.27-relatorio-semanal-2](telas/5.27-relatorio-semanal-2.png)

**Por quê.** Hoje o relatório é um Word preenchido à mão. Os % anteriores são copiados de outro arquivo e as fotos vão soltas no grupo do WhatsApp. No sistema:

- o % anterior vem sozinho;
- a variação e o % da obra toda são calculados;
- cada foto fica ligada a uma etapa;
- o engenheiro revisa antes de o cliente ver.

| Elemento | Fonte / cálculo | Clique |
|---|---|---|
| Cabeçalho | "Relatório semanal nº N · período"; endereço, data do levantamento, autor; status (Rascunho → revisão do engenheiro → enviado ao cliente → visto) | — |
| Abas da obra | Resumo · Medições · Cronograma · **Relatórios semanais N** · Documentos · Financeiro · Histórico | — |
| **1 · Andamento físico** | 17 etapas: peso, anterior (`pct_anterior`, só leitura), **atual** (digitado), variação (`variacao_pp`, verde quando > 0), fotos da etapa ("N fotos", "falta foto" em vermelho se avançou sem foto) | — |
| Linha "concluída" | anterior e atual = 100: campo bloqueado com chip verde | — |
| Aviso na etapa | "sem avanço há N semanas · motivo?" (âmbar) quando bate `semanas_sem_avanco`; redução pede motivo | — |
| Obra toda (ponderado) | `Σ peso × %` / 100 para anterior e atual; variação em pp | — |
| **2 · Serviços executados** | lista com etapa e texto; + Adicionar | — |
| **3 · Planejado para a próxima semana** | lista com etapa; na semana seguinte aparece ao lado dos executados para marcar "cumprido" | — |
| **4 · Ocorrências** | chips (Chuva · N dias, Falta de material, Visita da Caixa, Acidente, Pedido do cliente, Outro), texto, **Mostrar esta observação ao cliente** | — |
| **5 · Fotos da semana · N** | miniaturas com a etapa; "ver todas"; área para arrastar/escolher/tirar; foto marcada como interna não vai para o cliente | — |
| Rodapé | "Salvo automaticamente às hh:mm · pode continuar no celular"; **Salvar rascunho**; **Enviar para revisão do engenheiro** (`fn_relatorio_enviar_revisao`) | — |
| Lateral **Resumo da semana** | obra toda; semana passada; avanço; previsto no cronograma; diferença (âmbar "quase no prazo" até `pp_abaixo_previsto`, vermelho abaixo); "quem mais puxou a semana" | — |
| Lateral **Evolução semanal** | barras do % da obra toda por relatório; ritmo médio e previsão de semanas até 100% | — |
| Lateral **Medição da Caixa** | medições feitas (ex.: 0 de 5) e último % liberado × executado; "Já dá para pedir a Nª medição"; **Abrir Medições** | — |
| Modo revisão (engenheiro) | mesmos campos editáveis + avisos de salto (`pp_salto_relatorio`); escolhe fotos/observações visíveis; **Aprovar** → mensagem pronta (5.29) | — |

**Exemplo conferido (Ana Clara):**
- obra toda de 46,0% para 55,1%, +9,1 pp;
- previsto 56,0%, diferença −0,9 pp;
- 18 fotos: Cobertura +25 (2,2 pp), Paredes +10 (1,4 pp), Esquadrias +20 (1,4 pp);
- nenhuma medição ainda, já dá para pedir a 1ª.

```text
[TELA 5.27 · Relatório semanal] Crie a aba Relatórios semanais na ficha da obra (lista dos relatórios com nº, período, % da obra, variação, status, visto) e a tela do relatório conforme a seção 5.27 e a M14: tabela das 17 etapas com peso, anterior automático, atual digitado, variação e fotos por etapa; obra toda ponderada; serviços executados e planejados (com "cumprido" na semana seguinte); ocorrências com "mostrar ao cliente"; fotos da semana por etapa com marcação interna; salvamento automático; Enviar para revisão; lateral com resumo (previsto do cronograma), evolução semanal e medição da Caixa; modo revisão do engenheiro com Aprovar. Todos os números de vw_relatorio_resumo e vw_obra_evolucao_fisica. Confira o exemplo 46,0 → 55,1 (+9,1 pp).

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.27-relatorio-semanal-1.png e docs/redesign/telas/5.27-relatorio-semanal-2.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.28 Relatório semanal no celular do estagiário

![5.28-relatorio-celular](telas/5.28-relatorio-celular.png)

**Por quê.** As fotos e vídeos são tirados na obra, muitas vezes sem internet. O estagiário usa o ObraFlow instalado como ícone no celular (PWA). Não depende do WhatsApp para mandar fotos.

| Tela | Regra |
|---|---|
| 1 · Etapas da semana | faixa "Sem internet · N arquivos guardados no celular"; obra toda com avanço; etapas em andamento com antes, nº de fotos/vídeos ("falta foto" em vermelho), campo % atual, variação e botão de câmera; "Ver todas as 17 etapas"; **Serviços, ocorrências e envio** |
| 2 · Câmera da etapa | **Tirar foto**, **Gravar vídeo** (até `video_max_segundos`, comprimido no aparelho), **Escolher da galeria** (data de outra semana pede confirmação); miniaturas com o estado do arquivo: no celular / enviando / no Drive; legenda; **Só para a equipe** |
| 3 · Fila de envio | quantos no Drive (com a pasta), enviando (barra), esperando internet (fotos, vídeos, MB), erros (3 tentativas e depois aviso); **Vídeos só pelo Wi-Fi** |
| 4 · Caminho do arquivo | celular (IndexedDB) → Supabase Storage (seguro) → Google Drive (Edge Function) → o Supabase fica só com a miniatura |
| Pasta | `… / 2. OBRA EM ANDAMENTO / ANA CLARA / 06 RELATÓRIOS SEMANAIS / Relatório 06 - 15 a 21-12/` (separada de 05 MEDIÇÕES) |
| Envio para revisão com arquivos na fila | permitido; o engenheiro vê "N arquivos ainda chegando" e só pode enviar ao cliente quando todos estiverem no Drive |

```text
[TELA 5.28 · Relatório no celular] Transforme o ObraFlow em PWA (manifest, ícone, service worker) e crie a versão para celular do relatório semanal conforme a seção 5.28: lista de etapas com % e botão de câmera por etapa; câmera com foto, vídeo (limite video_max_segundos, compressão no aparelho, no máximo 720p) e galeria (checagem de data); legenda e "só para a equipe"; fila local em IndexedDB que funciona sem internet e envia ao Supabase quando voltar (upload retomável para vídeo); tela da fila com estados no celular/enviando/no Drive/erro e "vídeos só pelo Wi-Fi" (onde o navegador não informa a conexão, botão "enviar agora"). Depois do Storage, o arquivo segue o fluxo da M11 até o Drive. Teste no Android e no iPhone; no iPhone o envio acontece com o app aberto.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.28-relatorio-celular.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.29 Relatório semanal: o que o cliente recebe

![5.29-relatorio-cliente](telas/5.29-relatorio-cliente.png)

**Por quê.** O cliente quer saber como está a obra sem precisar perguntar. Toda semana recebe uma mensagem curta com um link que mostra números e fotos juntos.

| Elemento | Regra |
|---|---|
| 1 · Mensagem gerada | `fn_relatorio_mensagem`: relatório nº e período, % da obra toda e avanço em pontos, o que foi feito, próxima semana, link fixo da obra. O engenheiro pode editar; **Enviar pelo WhatsApp** abre wa.me com o número do cliente |
| Link fixo "Acompanhe sua obra" | um por obra (`acao='acompanhar_obra'`, sem validade); 5 primeiros dígitos do CPF uma vez por aparelho; abas Esta semana · Fotos · Anteriores |
| 2 · Esta semana | obra toda com barra e avanço ("era 46,0%"); andamento por etapa com %, avanço da semana e barra (verde quando 100%); etapas não iniciadas ficam escondidas |
| 3 · Fotos e próximos passos | fotos por etapa com o avanço e o texto do serviço; próxima semana; **Aviso da obra** só quando a ocorrência está marcada para o cliente; **Tenho uma dúvida sobre este relatório** |
| 4 · No ObraFlow | estagiário preenche → engenheiro revisa e aprova → envio → "visto em dd/mm hh:mm" na primeira abertura; dúvida vai para o engenheiro e aparece no Hoje |
| Hoje dos CEOs | obras sem relatório da semana (`relatorio_prazo_semana`), relatórios esperando revisão, obras abaixo do previsto |
| O cliente nunca vê | pesos, custos, fotos internas, ocorrências não marcadas |

```text
[TELA 5.29 · Relatório para o cliente] Crie a área "Acompanhe sua obra" na mesma página pública da 5.26 (link fixo por obra, M12), conforme a seção 5.29: abas Esta semana (obra toda, avanço e barras por etapa iniciada), Fotos (por etapa com texto, próximos passos, aviso só se visível ao cliente, botão Tenho uma dúvida → fn_portal_duvida) e Anteriores (relatórios enviados). Marque "visto" na primeira abertura após o envio. No sistema, crie o botão Enviar pelo WhatsApp com a mensagem de fn_relatorio_mensagem (editável) e só habilitado quando todos os arquivos estiverem no Drive. Nunca exponha pesos, custos ou fotos internas.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.29-relatorio-cliente.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```


## 5.30 Google Drive: a pasta do cliente acompanha a etapa

![5.30-drive-pastas](telas/5.30-drive-pastas.png)

**Por quê.** O Drive de vocês já é organizado por etapa, mas as pastas são movidas à mão, e as subpastas do cliente aparecem em ordem alfabética. O sistema passa a:

- mover a pasta sozinho quando a etapa muda;
- numerar as subpastas na ordem do processo.

Nada é copiado nem apagado.

| Parte | Regra |
|---|---|
| 1 · Onde a pasta fica | Documentação: `2.0 - FINANCIAMENTO / CLIENTE` (cria a pasta) → aprovado: `… / 1. APROVADOS FINANCIAMENTO / CLIENTE` → obra passa de Contrato para Execução: `… / 2. OBRA EM ANDAMENTO / CLIENTE` → entregue: `… / 1. CASAS ENTREGUES / CLIENTE`. **Encerrado** (desistiu ou cancelou): `2.0 - FINANCIAMENTO / DESISTENTES E CANCELADOS / CLIENTE`; **reativado**: volta para `2.0 - FINANCIAMENTO`. Mover mantém o ID e os links. Chave **Drive ligado/desligado** em Configurações (M11) |
| Voltar de etapa | dentro do mesmo grupo não move; voltando de grupo, a pasta volta junto e o motivo fica no histórico |
| 2 · Subpastas | 01 DOCS PESSOAIS · 02 PROJETOS · 03 ENGENHARIA E CONFORMIDADE · 04 CONTRATO (criadas com a pasta) · 05 MEDIÇÕES · 06 RELATÓRIOS SEMANAIS (contrato assinado) · 07 ENTREGA E PÓS-OBRA (entregue: `01 Entrega/` e `02 Chamados/PO-… /`) |
| Ligação com os documentos | cada grupo de documentos (5.6) envia para a sua subpasta; relatórios para 06; termos e chamados para 07 |
| 3 · Arrumar o que já existe | Configurações › Google Drive › **Organizar pastas dos clientes**: prévia por cliente (renomear, criar, revisar nomes desconhecidos, cliente na pasta de etapa errada) e aplicar só após confirmação; nada é apagado e arquivos soltos ficam onde estão |
| Configuração | IDs das 4 pastas de etapa e nomes/ordem das subpastas editáveis |

```text
[TELA 5.30 · Google Drive] Em Configurações › Google Drive, crie a tela conforme a seção 5.30 e a M11: seleção das 4 pastas de etapa que já existem (2.0 - FINANCIAMENTO, 1. APROVADOS FINANCIAMENTO, 2. OBRA EM ANDAMENTO, 1. CASAS ENTREGUES), lista editável das subpastas numeradas (01 a 07, com quando são criadas e o grupo de documentos ligado), e o botão Organizar pastas dos clientes com prévia (renomear, criar, revisar, mover para a pasta da etapa certa) e Aplicar só depois de confirmar. Mostre também a fila do Drive (drive_jobs e arquivos com erro) com Tentar de novo. Use a integração com o Drive que já existe no projeto.

REFERÊNCIA VISUAL: abra e analise a imagem docs/redesign/telas/5.30-drive-pastas.png antes de começar. Siga o layout, a hierarquia, as cores semânticas e os textos dela, adaptando aos componentes e ao estilo que o projeto já usa. Os números da imagem são exemplos; os dados reais vêm das views indicadas.

PRESERVAR: antes de alterar, gere o inventário de todos os botões, campos, abas, filtros, ações e relatórios desta tela; nenhum item pode ser removido, mesmo que não apareça na imagem. Ao terminar, mostre o inventário antes × depois.
```



## 5.31 Pausar, encerrar e reativar (substitui o Stand By)

![5.31-pausar-encerrar](telas/5.31-pausar-encerrar.png)

**Por quê.** "Stand by" misturava quem vai continuar e quem desistiu. O botão da obra (e o do lead) pergunta o que aconteceu: **Pausar** (continua depois, na mesma etapa) ou **Encerrar** (desistiu ou cancelou; sai dos números e do funil, mas pode ser reativado como processo novo, sem recadastrar o cliente). Vale para obras e para leads. Nomes e datas da imagem são exemplos.

| Elemento | Fonte / cálculo | Clique |
|---|---|---|
| Botão **Pausar ou encerrar ▾** na ficha | substitui o "Stand By" da ficha da obra e do lead; fica ao lado de "Próxima etapa" | abre o menu |
| Cartão da obra pausada | selo âmbar "Pausada · etapa"; motivo; "retomar em dd/mm · há N dias" (`pausada_desde`, `previsao_retomada`) | **Retomar** |
| Cartão da obra encerrada | selo cinza "Desistiu" ou "Cancelado"; motivo; "parou em {etapa_guardada}"; "lembrar em 6 meses" | **Reativar** |
| Modal **Pausar** | Motivo (lista em Configurações), detalhe ("o que falta para continuar") e previsão para retomar. Aviso: "A obra fica na etapa atual. O tempo pausado não conta como atraso da etapa. Na data prevista aparece no Hoje: retomar ou prorrogar." | **Pausar** (laranja) / Cancelar |
| Modal **Encerrar** | "O que aconteceu": **Desistiu** (pode voltar um dia; escolhe quando lembrar: 3 meses, 6 meses, 1 ano ou não lembrar) ou **Cancelado** (definitivo; sem lembrete). Motivo (lista em Configurações). Aviso: "Encerrado sai das contagens, do funil e dos alertas. Fica no relatório 'perdidos por motivo'. A pasta do Drive vai para 2.0 - FINANCIAMENTO / DESISTENTES E CANCELADOS." | **Encerrar** (vermelho) / Cancelar |
| **Reativar** | abre um **processo novo**: lead na etapa **Simulação** para o mesmo cliente, com o cadastro já preenchido. O processo antigo fica guardado no histórico, com o motivo. A pasta do Drive volta para 2.0 - FINANCIAMENTO. | confirma e abre o lead novo |
| **Lembrete** | na data de `lembrar_em`, o encerrado aparece no Hoje e no Comercial como "tentar de novo" | abre o cadastro |
| Pausada na data prevista | aparece no Hoje: "retomar ou prorrogar" | Retomar / Prorrogar (nova previsão) |
| Relatório **perdidos por motivo** | `vw_encerradas_por_motivo`: contagem de encerrados por tipo (desistiu/cancelado) e motivo, no período | abre a lista |
| **Apagar obra** | continua separado, no menu ⋯, só para cadastro errado, com a trava atual | — |

**Regras.**
- Pausar nunca muda a etapa. Encerrar guarda a etapa em `etapa_guardada`.
- Pausada não conta como atrasada nem entra em "acima da meta"; encerrada não entra em nenhuma contagem (obras ativas, funil, KPIs, alertas).
- Toda ação grava no histórico (quem, quando, motivo).
- **Datas são informadas pelo usuário, nunca inventadas** (decisão de 23/12/2026, migration 064):
  - **Mudar para Entregue**: a tela pede **"Data da entrega"** (vem com hoje, pode escolher outro dia; não aceita data futura nem anterior à `data_inicio`). `fn_mudar_etapa_obra` recebe essa data (`p_data_entrega`); sem data, não muda para Entregue. A garantia do pós-obra conta a partir dela.
  - **Pausar** e **Encerrar**: campo **"Desde quando"** (padrão hoje, editável, sem data futura) → `p_desde` / `p_em`.
  - **Mudar de etapa**: campo opcional **"Aconteceu em outro dia?"** (sem data futura nem anterior à entrada na etapa atual); a data vira o `entrou_em` do histórico.
  - Se alguma tela antiga gravar a etapa direto, `data_entrega` fica **em branco** e a obra entra na lista de pendências de cadastro; o gatilho não preenche nada sozinho.
  - As 10 datas de entrega que a 063 tinha derivado do log foram **zeradas** para o usuário preencher as reais.
- **Lead** (migration 065, decisão de 24/12/2026): mesmas colunas e mesmo menu "Pausar ou encerrar ▾" na ficha do lead; funções `fn_pausar_lead`, `fn_retomar_lead`, `fn_prorrogar_pausa_lead`, `fn_encerrar_lead`, `fn_reativar_lead` com as mesmas datas informadas ("desde quando", "quando aconteceu"). Lead **já enviado para Obras** não pausa nem encerra (o processo é da obra); lead **encerrado** não muda de etapa (o banco recusa). Encerrado sai do funil, das propostas, do dashboard e dos alertas do Comercial e vai para a aba **Encerrados** (motivo, etapa em que parou, data, "lembrar em"); pausado continua no funil, com selo "Pausado", e não gera alerta. Reativar abre lead novo em Simulação (CPF obrigatório). Fica para a M07: histórico de etapas e tabela de pausas do lead.
- **Lead reativado mostra o passado** (migration 066): `leads.lead_anterior_id` / `obra_anterior_id` guardam de onde veio. Na linha do tempo, o "Lead" mostra a data em que o cliente entrou da primeira vez (sobe a cadeia de reativações); na aba Histórico há o bloco **"Processo anterior"** com o histórico completo do processo antigo e o link para abri-lo. Todo lead criado grava "criou o Lead." no histórico por gatilho do banco. Reativados saem da lista padrão de Encerrados (filtro "Mostrar reativados"), continuam contando em "perdidos por motivo" e não geram lembrete.
- **Etapa inicial da obra** (migration 065): obra nova nasce em **Projeto** (também o padrão do banco). O cadastro tem o campo "Etapa inicial" (sem Entregue) e o opcional "Aconteceu em outro dia?", que grava a data real de entrada na etapa (`fn_definir_inicio_obra`, só logo na criação).
- As 4 obras que hoje estão em "Stand By" são convertidas na M02 (MARIA SIBELLE pausada em projeto; CLEMILTON, ELLEN THAYNA e FERNANDA BRUNA como "desistiu", com a etapa guardada conformidade, eng_caixa e conformidade). **Motivo, detalhe e datas ficam em branco** para o usuário preencher no sistema.

```text
[TELA 5.31 · Pausar, encerrar e reativar] Substitua o botão Stand By da ficha da obra e do lead pelo menu "Pausar ou encerrar ▾" conforme a seção 5.31 e a M02: modais Pausar (motivo, detalhe, previsão) e Encerrar (Desistiu ou Cancelado, motivo, lembrar em), botões Retomar e Reativar, selos nos cartões, painéis no Hoje (retomar ou prorrogar; lembretes de desistentes) e o relatório "perdidos por motivo". Todas as ações chamam fn_pausar_*, fn_retomar_*, fn_encerrar_* e fn_reativar_*. Primeiro gere o inventário do que existe hoje na ficha (inclusive o Stand By/Retomar e o Apagar obra atuais) e mostre antes × depois; "Apagar obra" não pode sumir. Não preencha motivo, detalhe nem datas em nenhum registro existente.
```


# 6. Catálogo de insights e alertas

Cada regra tem: código, módulo, tipo (cresceu / preocupa / ação), condição, texto gerado e prioridade (1 = mais importante). `fn_insights` escolhe, para cada tipo, a regra de maior prioridade cuja condição for verdadeira. Os valores entre chaves são preenchidos com dados reais.

## 6.1 Comercial

| Código | Tipo | Condição | Texto | Prior. |
|---|---|---|---|---|
| C1 | cresceu | oportunidades > período anterior × 1,1 | "{n} leads no período, {x} vezes o anterior. {origem_top} trouxe {pct}% deles." | 1 |
| C2 | cresceu | contratos > período anterior | "{n} contratos assinados, {d} a mais que no período anterior." | 2 |
| C3 | preocupa | conversão Lead→Simulação < 30% | "{pct}% dos leads param antes da Simulação." | 1 |
| C4 | preocupa | leads parados > 0 | "{n} leads estão parados há mais de {dias} dias." | 2 |
| C5 | ação | parceiro com conversão ≥ 50% e ≥ 3 leads | "{parceiro} converteu {c} de {l} indicações: vale priorizar essa parceria." | 1 |
| C6 | ação | leads em Lead sem simulação > 0 | "Simular os {n} leads em aberto, começando pelos mais recentes." | 2 |

## 6.2 Obras

| Código | Tipo | Condição | Texto | Prior. |
|---|---|---|---|---|
| O1 | cresceu | obras novas no período > anterior | "{n} obras novas em {mês}, {d} a mais que em {mês_ant}." | 1 |
| O2 | cresceu | entregas no período > 0 | "{n} obras entregues no período." | 2 |
| O3 | preocupa | obras atrasadas > 0 | "{obra} passou {d} dias da previsão." (com "e mais N" se houver mais) | 1 |
| O4 | preocupa | etapa com média > meta (fora Execução) | "{etapa} leva {d} dias em média, acima da meta de {m}." | 2 |
| O5 | ação | obras A solicitar > 0 | "Solicitar medição de {obra} ({d} dias sem medição)." | 1 |
| O7 | preocupa | obra com atraso de cronograma > 20 p.p. | "{obra} está {d} p.p. atrás do cronograma." | 2 |
| O6 | ação | liberadas sem repasse > `dias_alerta_repasse` | "Cobrar o repasse de {obra} (R$ {v})." | 2 |

## 6.3 Financeiro

| Código | Tipo | Condição | Texto | Prior. |
|---|---|---|---|---|
| F1 | cresceu | recebido > período anterior | "Recebido R$ {v}, R$ {d} a mais que em {mês_ant}." | 1 |
| F2 | cresceu | sempre (descritivo) | "{categoria_top} é {pct}% de tudo que saiu; maior gasto: {descr} (R$ {v}, {obra})." | 3 |
| F3 | preocupa | a receber dos clientes > 0 com dias > limite | "R$ {v} liberados pela Caixa há {d} dias sem repasse." | 1 |
| F4 | preocupa | vencidos > 0 | "{n} contas vencidas somando R$ {v}." | 1 |
| F5 | preocupa | sem categoria > 0 | "{n} lançamentos sem categoria (R$ {v})." | 3 |
| F6 | ação | combinação de F3/F4/F5 | "Cobrar o repasse de {obra}, pagar {conta} e classificar os lançamentos pendentes." | 1 |

## 6.3b Serviços técnicos

| Código | Tipo | Condição | Texto | Prior. |
|---|---|---|---|---|
| S1 | cresceu | aditivos aprovados no período > 0 | "{n} aditivo(s) aprovado(s) (+R$ {v} em {cliente})." | 1 |
| S2 | preocupa | serviço com saídas > recebido | "{cliente}: R$ {pago} pagos e R$ {recebido} recebidos." | 1 |
| S3 | preocupa | saídas ≥ 90% do custo máximo | "{cliente} já usou {pct}% do orçamento." | 2 |
| S4 | ação | parcela vencendo hoje ou vencida | "Cobrar a parcela de R$ {v} de {cliente} ({data})." | 1 |
| S5 | ação | propostas paradas > limite | "{n} propostas (R$ {v}) paradas em {etapa}." | 2 |

## 6.3c Pós-obra e relatório semanal (v4)

| Código | Tipo | Condição | Texto | Prior. |
|---|---|---|---|---|
| P1 | preocupa | chamados abertos no período ≥ 2× a média dos 3 períodos anteriores | "{n} chamados de pós-obra no período (média {m})." | 1 |
| P2 | preocupa | tipo de reparo que mais se repete no período | "{tipo} foi o reparo mais pedido ({n})." | 2 |
| P3 | cresceu | tempo médio de conclusão menor que o do período anterior | "Chamados concluídos em {d} dias em média ({dif} a menos)." | 3 |
| P4 | preocupa | custo de pós-obra no período (categoria Pós-obra / garantia) | "R$ {v} gastos em garantia ({obras})." | 2 |
| R1 | ação | obra com executado − medido ≥ `pp_sugerir_medicao` | "{obra} já pode pedir a {n}ª medição." | 1 |
| R2 | preocupa | obras abaixo do previsto no período | "{n} obras abaixo do cronograma." | 1 |

## 6.4 Alertas (sino e tela Hoje)

| Código | Gravidade | Condição | Texto |
|---|---|---|---|
| A1 | vermelho | obra com `previsao_termino` < hoje e não entregue | "{obra} passou {d} dias da previsão" |
| A2 | vermelho | medição liberada sem repasse há > `dias_alerta_repasse` | "{obra}: R$ {v} liberados há {d} dias sem repasse" |
| A3 | vermelho | conta vencida | "{descrição} venceu em {data}" |
| A4 | vermelho | documento obrigatório vencido | "{obra}: {documento} venceu em {data}" |
| A5 | âmbar | obra A solicitar | "{obra}: {motivo}" |
| A6 | âmbar | laudo emitido há > `dias_alerta_laudo` | "{obra}: laudo há {d} dias sem liberação" |
| A7 | âmbar | obra em risco | "{obra}: {motivo do risco}" |
| A8 | âmbar | lead parado | "{lead} parado em {etapa} há {d} dias" |
| A9 | âmbar | conta vencendo hoje | "{descrição} vence hoje (R$ {v})" |
| A10 | info | aprovada sem obra | "{lead} aprovado: converter em obra" |
| A11 | info | lançamentos sem categoria ou sem obra | "{n} lançamentos para classificar" |
| A12 | info | cadastro de obra incompleto | "{obra}: faltam {campos}" |
| A13 | vermelho | chamado de pós-obra em aberto sem agendamento há > `po_dias_sem_agendar` (urgente: > `po_horas_urgente` horas) | "{protocolo} {cliente}: em aberto há {d} dias, sem agendar" |
| A14 | âmbar | visita agendada sem confirmação do cliente até a véspera | "{protocolo}: cliente não confirmou a visita de {data}" |
| A15 | âmbar | chamado com todos os reparos feitos e sem assinatura há > 1 dia | "{protocolo}: feito, falta assinatura" |
| A16 | âmbar | cliente pediu outro horário ou disse "algo não ficou resolvido" | "{protocolo}: {cliente} pediu {o quê}" |
| A17 | âmbar | obra em execução sem relatório da semana depois de `relatorio_prazo_semana` | "{obra}: sem relatório desta semana" |
| A18 | info | relatório em revisão há > 1 dia útil | "{obra}: relatório nº {n} aguardando revisão" |
| A19 | âmbar | % geral abaixo do previsto em mais de `pp_abaixo_previsto` | "{obra}: avançou {x} pp, previsto {y} pp" |
| A20 | vermelho | arquivo com erro de envio ao Drive depois de `drive_tentativas` | "{n} arquivos não chegaram ao Drive" |
| A21 | âmbar | obra Entregue sem termo de recebimento ou de vistoria; termo enviado e não assinado há > 2 dias | "{obra}: falta {termo}" |
| A22 | info | cliente fez pergunta pelo relatório semanal | "{cliente} tem uma dúvida no relatório nº {n}" |


# 7. Ordem de implementação e checklist de testes

## 7.1 Ordem

| Fase | O que | Depende de |
|---|---|---|
| 1 | Prompt geral → relatório de diferenças | — |
| 2 | M01 configurações e catálogos | 1 |
| 3 | M05 financeiro (categorias, rateio) | M01 |
| 4 | M02 obras e histórico · M03 documentos | M01 |
| 5 | M04 medições e repasse | M02, M05 |
| 6 | M06 orçamento, cronograma, DRE | M04, M05 |
| 7 | M07 comercial | M01, M02 |
| 8 | M08 alertas e insights · M09 segurança | todas |
| 9 | M10 serviços técnicos | M01, M02, M07 |
| 10 | Telas 5.0 → 5.22 (sugestão: 5.10, 5.9, 5.7, 5.12, 5.13, 5.14, 5.8, 5.11, 5.6, 5.5, 5.4, 5.3, 5.2, 5.1) | banco pronto |
| 11 | M11 documentos por município, arquivos e Drive · M12 links e assinaturas | M03, M09 |
| 12 | M13 pós-obra · M14 relatório semanal | M11, M12, M06 |
| 13 | Telas v4: 5.30 (Drive), 5.28 (celular), 5.27, 5.29, 5.24, 5.23, 5.25, 5.26; depois revisar 5.1 (painéis novos) e 5.6 (abas e documentos) | fase 12 |

Começar pelas telas de entrada de dados (novo lançamento, medições) garante que os painéis já nasçam com dados corretos.

**Decisão de 27/12/2026 — Google Drive só no final.** A configuração do Google (conta de serviço, só leitura primeiro) **não acontece agora**. Fica para depois de TODAS as outras migrations e telas, e então é feita de uma vez: (1) configuração no Google, (2) **M03b — importar documentos por link** (a pasta do cliente é lida, o sistema sugere o tipo de cada arquivo e o usuário confirma; sem copiar arquivo), (3) **M11 — pastas por etapa**. Até lá, o botão **"Já tenho (está no Drive)"** da M03 resolve: conta como enviado, registra quem marcou e quando, e permite anexar ou vincular o link depois. As colunas `documentos.origem`, `marcado_por`, `marcado_em` e `link_externo` (migration 067) já deixam o caminho pronto.

## 7.2 Checklist de testes (rodar ao final)

**Pós-obra, relatório semanal e Drive (v4)**

- [ ] Chamado com 3 reparos: prioridade do chamado = maior prioridade; cada responsável recebe aviso só do seu reparo.
- [ ] Concluir chamado sem assinatura ou com reparo pendente é recusado por `fn_po_concluir` (não só pelo botão).
- [ ] Link do cliente com CPF errado 5 vezes bloqueia; link expirado mostra "link expirado"; nenhuma resposta pública traz custos, pesos ou fotos internas.
- [ ] Relatório nº 2 já nasce com o "anterior" igual ao "atual" do nº 1; obra toda do exemplo = 55,1% (46,0 + 9,1).
- [ ] Etapa que avançou sem foto impede "Enviar para revisão"; reduzir % sem motivo é recusado pelo banco.
- [ ] Foto tirada sem internet aparece "no celular", vai para "no Drive" ao reconectar e fica em `06 RELATÓRIOS SEMANAIS/Relatório NN…/`.
- [ ] Mudar a obra para Entregue move a pasta para `1. CASAS ENTREGUES` com o mesmo ID e cria `07 ENTREGA E PÓS-OBRA`; voltar Eng. Caixa → Projeto não move nada.
- [ ] "Organizar pastas" em modo prévia não altera nada no Drive.
- [ ] Obra em São Domingos do Maranhão exige Declaração de construção; em Trizidela do Vale exige Inscrição imobiliária; em Pedreiras as duas aparecem como "opcional" e não travam.
- [ ] Avançar para Entregue sem termo de recebimento e de vistoria mostra o aviso de documentos faltando.

**Dados e consistência**

- [ ] "A receber dos clientes" é igual na tela Hoje, no Financeiro e em Medições.
- [ ] "Liberado pela Caixa" no mês é igual em Obras · visão geral e em Medições.
- [ ] Soma dos valores de `vw_lancamento_obra` por obra = custo realizado da ficha da obra.
- [ ] Nenhum card mostra variação percentual com base zero ou de sinal trocado.
- [ ] Nenhum gráfico quebra com zero dados (testar com uma empresa vazia).

**Medições**

- [ ] Bloqueio de mais de 100% liberado por obra.
- [ ] Repasse parcial + repasse final → status Repassada, duas entradas no financeiro.
- [ ] Excluir repasse → entrada removida, status volta para Liberada.
- [ ] Voltar status exige motivo e aparece no histórico.

**Rateio**

- [ ] R$ 1.000 em 3 partes iguais = 333,33 / 333,33 / 333,34.
- [ ] Soma diferente do total é recusada pelo banco mesmo se o frontend falhar.
- [ ] Custo geral (escritório) entra na DRE e não entra em nenhuma obra.

**Etapas**

- [ ] Obra que foi Eng. Caixa → Projeto → Eng. Caixa mostra "voltou 1x" e soma os dias das duas passagens.
- [ ] Dias pausados não contam no tempo da etapa.
- [ ] Avançar com documento obrigatório faltando pede confirmação.

**Comercial**

- [ ] Ticket médio só com leads que têm valor.
- [ ] Funil conta "passou por" pelo histórico.
- [ ] Converter em obra duas vezes devolve a mesma obra.
- [ ] Parceiros duplicados aparecem marcados e podem ser unificados.

**Parcelas e preservação**

- [ ] R$ 3.000 em 3 parcelas e 3 obras (50/30/20) cria 3 lançamentos de R$ 1.000 com rateio 500/300/200 cada.
- [ ] Editar "esta e as seguintes" altera só as parcelas a partir da escolhida.
- [ ] Inventário antes × depois de cada tela sem nenhum item removido (Gerar relatório, Salvar filtro, Visualizar relatório, abas do financeiro da obra, Histórico etc.).

**Cronograma**

- [ ] 5 meses × 20% geram saída em todos os meses.
- [ ] Soma dos meses ≠ 100% ou incidências ≠ 100% bloqueia o salvar.
- [ ] Ana Clara: capital de giro R$ 25.925 (jun/26) e lucro no fim R$ 32.374.

**Serviços técnicos**

- [ ] Digitar um CPF, telefone ou e-mail já cadastrado mostra o aviso forte; "Usar este cadastro" preenche os vazios.
- [ ] "É outra pessoa" não pergunta de novo para o mesmo par.
- [ ] Aditivo aprovado de R$ 2.000 muda o contrato de R$ 10.500 para R$ 12.500 no funil, na ficha, no financeiro e na equipe, e cria a parcela.
- [ ] Carregar o checklist duas vezes não duplica tarefas.
- [ ] Nenhum lançamento de serviço aparece em telas, DRE ou relatórios de Obras (e vice-versa).
- [ ] Financeiro do módulo: resultado de caixa = recebido − pago (−R$ 2.814 com os dados atuais da Besser).

**DRE**

- [ ] 4º tri 2026 em caixa = −R$ 191.643 (dados atuais).
- [ ] Competência: obra de R$ 140.000 com 30% liberado em novembro reconhece R$ 42.000 em novembro.


# 8. Glossário

| Termo | Significado no ObraFlow |
|---|---|
| Liberada | A Caixa depositou o valor da medição na conta do **cliente** |
| Repasse | Transferência do cliente para a **empresa** do valor liberado; é receita |
| A receber dos clientes | Liberado − repassado, somado em todas as medições |
| Base da medição | Valor do contrato com a Caixa sobre o qual o % do PLS é aplicado (padrão: financiado + subsídio) |
| % físico | Percentual acumulado liberado nas medições da obra |
| Rateio | Divisão de um lançamento entre obras (ou custo geral) |
| Custo geral | Despesa do escritório, sem obra; entra na DRE, não no custo de obra |
| Pausada | Parte do antigo "Stand by": a obra fica parada na etapa em que estava, com motivo e previsão de retomar; os dias não contam |
| Encerrada | Outra parte do antigo "Stand by": o cliente desistiu (pode voltar, com lembrete) ou cancelou (definitivo). Sai de contagens, funil e alertas |
| Reativar | Abre um processo novo (lead em Simulação) para o mesmo cliente; o antigo fica no histórico |
| Passou por (funil) | O lead esteve na etapa em algum momento ou chegou a uma etapa posterior |
| Agora × no período | "Agora" é a situação atual; "no período" é filtrado pelo seletor de datas |
| Regime de caixa | Receita e despesa quando o dinheiro entra ou sai |
| Aditivo | Alteração do contrato de um serviço (escopo, valor, supressão ou prazo); só o aprovado muda o valor |
| Proposta (serviços) | O card do funil: um cliente com um ou vários serviços (itens) |
| Regime de competência | Receita conforme o avanço físico da obra; despesa pela data de competência |
| Chamado (pós-obra) | Pedido de manutenção de um cliente com obra entregue, com protocolo PO-NNNN; pode ter vários reparos |
| Reparo | Item do chamado: tipo, ambientes, prioridade, garantia e responsável próprios |
| Garantia a verificar | Tipo sem prazo configurado ou obra sem data de entrega |
| Link do cliente | Endereço único enviado pelo WhatsApp; o cliente abre sem login e confirma com os 5 primeiros dígitos do CPF |
| Relatório semanal | Registro semanal do % de cada uma das 17 etapas, com fotos e vídeos, revisado pelo engenheiro e enviado ao cliente |
| pp (pontos percentuais) | Diferença entre dois percentuais (55,1% − 46,0% = 9,1 pp) |
| Peso da etapa | Participação da etapa no custo da obra; soma 100 |
| Obra toda (ponderado) | Σ (peso × % da etapa) ÷ 100 |
| PWA | O ObraFlow instalado como ícone no celular, que funciona sem internet e envia depois |
| Pasta do cliente | Pasta do cliente no Google Drive; muda de lugar com a etapa e tem subpastas numeradas 01 a 07 |

<div class="end">Fim do documento. Dúvidas de regra de negócio devem ser decididas pelo responsável antes de virar código.</div>
