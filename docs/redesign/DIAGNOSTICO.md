# Diagnóstico do redesign (fase 1 da especificação)

Data: 23/12/2026. Base: `docs/redesign/ESPECIFICACAO.md` (capítulos 2, 3, 4 e 7).
Nada foi alterado: nenhuma migration criada, nenhum código mudado. Este arquivo é a única coisa nova.

> **Atualizado em 23/12/2026** com as respostas às decisões da seção 6 e a ordem da seção 5 aprovada. Veja a **seção 7** (decisões e o que mudou no plano). Onde o texto das seções 0 a 6 divergir da seção 7, vale a seção 7.

---

## 0. Resumo

**O que já está perto da especificação**
- Multitenancy por `workspace_id` + RLS com `get_my_workspace_id()` e `has_permission()` em todas as tabelas.
- Tabelas que antecipam partes das migrations: `recebimentos` (≈ repasses da M04), `clientes` (M10), `servicos` com `proposta_id`, `categorias_servico`/`templates_servico`/`catalogo_servicos` (M10), `entity_storage_folders` e `document_storage_sync` (M11), `config` (M01), `obra_log`/`lead_log`/`servico_log` (M02/M07), `lancamentos.parcela_num/total`.
- `medicoes` já separa "% solicitado / % liberado / valor liberado / data de liberação".

**O que a especificação assume e o projeto não tem**
- **Nenhuma view e nenhuma função de negócio no banco.** O banco real tem 0 views e só 10 funções (todas de auth/permissão). Todo número da tela é calculado no navegador (centenas de `reduce`/`filter` em 5 arquivos, seção 2.3). Isso é a maior distância entre o sistema e o princípio 3.1.
- Catálogos (`etapas_obra`, `etapas_comerciais`, `categorias`, `documento_tipos`): hoje são texto + listas fixas no código.
- Rateio entre obras, categorias do DRE, regras de município, Pós-obra, relatório semanal, links do cliente, tela Hoje, Edge Functions, PWA/fila offline.

**Cinco conflitos que precisam de decisão sua antes da M01** (detalhe na seção 6)
1. **Stand By:** a especificação diz que Stand By **não é etapa**, e sim pausa. Implementamos como etapa em 30/10 e **4 obras já estão em `stand_by`**. Precisa ser desfeito (M02).
2. **Modelo de etapas:** a spec usa `etapa_id` numérico; o `CLAUDE.md` manda manter etapas como texto. Proposta: catálogos com chave textual (seção 3, M01).
3. **Google Drive:** a spec assume 4 pastas já existentes e Edge Functions. O projeto tem OAuth por rota Next.js, uma árvore de pastas **diferente** (`OBRAFLOW/2.0_OBRAS/...`) e **não está ativo** em produção (`storage_provider = 'supabase'`, 0 pastas, 0 arquivos sincronizados).
4. **Financeiro de Serviços:** hoje divide a mesma tabela `lancamentos` (coluna `servico_id`). Funciona, mas toda view de Obras precisa de `servico_id is null`.
5. **Lançamentos sem obra:** a M05 trata "sem obra" como pendência. Na Concretize, 63 de 295 lançamentos não têm obra nem serviço e a maioria é custo geral legítimo (Administrativo, Impostos, Marketing). Precisam virar "custo geral", não pendência.

---

## 1. Como foi feito e o que não deu para verificar

**Banco real (projeto Supabase de produção).** Consultei pela API REST com a service_role: esquema OpenAPI (tabelas, colunas, funções RPC), contagem de linhas de cada tabela, distribuição dos dados, e teste de acesso com a chave anônima em cada tabela.

**Não consegui verificar no banco real** (a API REST não expõe):
- texto das políticas de RLS (`pg_policies`), corpo das funções, gatilhos e índices. Para esses itens usei os arquivos de `supabase/migrations/` (001–060) como fonte;
- extensões `pg_trgm`, `unaccent` e `pg_cron`. **Nenhuma migration as cria.** A spec usa as três (M07, M10, M11). Precisa conferir em Database → Extensions;
- a função `rls_auto_enable()` aparece no banco e **não está em nenhuma migration**. Foi criada à mão. Vale saber o que ela faz.

Teste de RLS: com a chave anônima, **todas as 36 tabelas** devolvem vazio ou bloqueio (nenhuma vaza). `workspace_integracoes` responde 401 (privilégio de coluna, migration 044), o que é intencional.

---

## 2. Inventário do que existe

### 2.1 Banco real

36 tabelas, **0 views**, 10 funções públicas. Workspace único em produção: CONCRETIZE ENGENHARIA.

| Tabela | Linhas | Observação |
|---|---:|---|
| leads | 1.234 | 41 colunas; etapa em texto; `data_contato` é texto `AAAA-MM-DD` |
| lead_log | 1.638 | histórico de etapa do lead (fonte para `lead_etapa_historico`) |
| historico | 1.620 | auditoria geral (lead, comercial, obras, serviço, medição, documento) |
| clientes | 250 | só 24 com CPF; 184 com telefone |
| lancamentos | 295 | refeitos à mão depois da limpeza de outubro; 273 saídas, 22 entradas |
| obras | 67 | 56 colunas; etapa em texto |
| obra_log | 151 | só 51 das 67 obras têm log |
| permissoes_cargo | 60 | 6 cargos × 10 setores |
| catalogo_servicos | 47 | com `tarefas_padrao` e `fases_execucao` em jsonb |
| servico_log / servicos | 28 / 5 | 4 em Proposta, 1 em Execução |
| medicoes | 15 | 12 `paga`, 2 `solicitada`, 1 `laudo_emitido` |
| documentos | 4 | só 4 arquivos enviados no sistema inteiro |
| recebimentos | 0 | tabela já pronta (048), sem uso |
| entity_storage_folders / document_storage_sync | 0 / 0 | Drive nunca usado |
| config | 2 | prazos por workspace (30 colunas) |
| demais (cargos, cidades, contas_bancarias, correspondentes, corretores, indicadores, metas_dashboard, categorias_servico, templates_servico, integracoes, planos, profiles, workspaces, workspace_invites, subscriptions, saas_admins…) | 0 a 17 | cadastros e SaaS |

**Funções públicas existentes:** `get_my_workspace_id`, `get_workspace_access_status`, `has_feature`, `has_permission`, `is_saas_admin`, `is_workspace_owner`, `pode_documento`, `pode_documento_storage`, `seed_cargos_padrao`, `rls_auto_enable`. Gatilhos nas migrations: `log_lead_etapa`, `log_obra_etapa`, `auto_set_workspace_id`, `set_updated_at`, `handle_new_user` e guardas de cargo/perfil/documento.

**RLS (migrations):** todas as tabelas criadas têm `enable row level security`. Padrão: `workspace_id = get_my_workspace_id()` + `has_permission(setor, acao)`. Setores hoje: `comercial, obras, financeiro, notificacoes, configuracoes, metas, membros, integracoes, documentos, servicos-tecnicos`. **Faltam** setores para Pós-obra, Hoje e Relatórios (as 6 cargos precisarão de linhas novas em `permissoes_cargo`).

**Índices:** 28 nas migrations. Nenhum dos nove índices pedidos na M09 existe.

### 2.2 Telas, rotas e ações

**Menu hoje (6 itens):** Comercial, Obras, Financeiro, Serviços técnicos, Notificações, Configurações. **Não existem:** tela Hoje, Pós-obra, Relatórios semanais, portal do cliente.

**Rotas de página:** `/comercial`, `/obras`, `/financeiro`, `/servicos-tecnicos`, `/notificacoes`, `/configuracoes`, `/admin`, `/login`, `/cadastro`, `/onboarding`, `/aceitar-convite`, `/assinatura-pendente`, `/reset-password`.

**Rotas de API:** `/api/admin/clientes`, `/api/integrations/[slug]/{connect,callback,disconnect,status,test}`, `/api/storage/{documentos, documentos/[id], leads/[id]/folder-event, obras/[id]/folder-event, provider, usage}`, `/api/webhooks/payment`. Não há Edge Functions (`supabase/functions` não existe).

**Inventário de ações por tela** (extraído do código por varredura de `<Button>`, `title=` e `pode()`; **é um ponto de partida**, o inventário completo de cada tela será refeito antes de mexer nela, regra 9):

| Tela / componente | Abas e ações encontradas |
|---|---|
| Comercial (`SetorComercial`, `DashboardComercial`, `Pipeline`, `TabelaPropostas`) | Abas Dashboard, Pipeline de Vendas, Propostas em Andamento; períodos 7D/30D/90D/180D/360D; **+ Novo Lead**; ordenação das colunas; permissão `comercial.criar` |
| Lead (`ModalLead`, 1.241 linhas) | Abas Dados do Lead, Perfil, Documentos, Histórico, Editar; agendar reunião + Google Agenda; Enviar para Análise; Aprovada/Reprovada; **Enviar para Obras**; gerenciar correspondentes, corretores e cidades (adicionar/remover) |
| Obras (`SetorObras`, `AbaObras`, `CardObra`, `DashboardObras`) | Abas Dashboard, Obras, Medições; busca; filtros por etapa com contagem; **+ Nova Obra** |
| Ficha da obra (`ModalObra`, 1.435 linhas) | Abas Dados, Perfil, Medições, Cronograma Físico-Financeiro, Documentos, Histórico, Editar; acompanhamento Eng. Caixa e Conformidade; **→ próxima etapa**; **⏸ Stand By / ▶ Retomar**; **Apagar obra**; + Medição; ver histórico de cliente; Salvar Cronograma; gerenciar correspondentes/corretores |
| Medições (`AbaMedicoes`, `ModalMedicao`) | lista por obra; editar; **Excluir** (`obras.excluir`); Salvar |
| Documentos (`AbaDocumentos`, `ChecklistDocumentosObra`) | upload por documento, baixar, remover; documentos do dependente; PLS 01–05; Salvar Checklist |
| Histórico (`AbaHistorico`) | filtros Comercial, Obras, Serviços técnicos, Documentos, Medições, Sistema |
| Financeiro (`SetorFinanceiro`, 2.272 linhas) | Dashboard, DRE, Lançamentos, Por Obra; por obra: Visão Geral, Fluxo de Caixa (Hoje/7/30/Personalizado), Orçado × Realizado, Lançamentos, Recebimentos; **Salvar filtro**/filtros favoritos; **Registrar Recebimento**; gerenciar contas/bancos; novo lançamento com **parcelas**; editar/excluir |
| Serviços (`SetorServicosTecnicos`, `ModalServico`, abas) | Abas Comercial, Gestão de Projetos, Equipe, Financeiro; **+ Novo Serviço**; Catálogo e Templates; fases/etapas; na ficha: Geral, Orçamento, Tarefas (Lista/Kanban), Cronograma, Financeiro, Arquivos, Histórico, Editar; **📄 Gerar Relatório**; gerenciar indicadores |
| Configurações | Prazos, Metas, Membros (convidar), Cargos (matriz de permissões), Integrações (conectar, testar, desconectar) |
| Notificações / Sidebar / ModalCliente | filtros por setor e tipo; contador de alertas; Sair; histórico do cliente |

**Gap importante em relação à seção 3.8:** o inventário automático **não captou** botões que são criados fora de `<Button>`/`<button>` (ex.: "Gerar relatório" do Financeiro, "Visualizar relatório" do lançamento, "Parcelar", "Ver detalhes"). Eles existem no código (há `src/lib/pdf/` com relatórios de fluxo de caixa, lançamentos, orçado × realizado, serviço e visão geral). Serão inventariados um a um antes de tocar cada tela.

### 2.3 Cálculo no navegador (viola o princípio 3.1)

Ocorrências de `reduce(`/`.filter(` por arquivo: `SetorFinanceiro` 64, `useNotificacoes` 26, `DashboardObras` 19, `PainelFinanceiroServicos` 18, `DashboardComercial` 15. Mais `lib/cronogramaFinanceiro.ts`, `lib/visaoGeralObra.ts`, `lib/orcamentoServico.ts` e `lib/propostas.ts`. Os alertas (`useNotificacoes`) e os dashboards inteiros precisam migrar para views/funções.

### 2.4 Google Drive hoje

- Integração por OAuth (`/api/integrations/google-drive/*`), credenciais cifradas (`INTEGRATIONS_ENCRYPTION_KEY`). `GOOGLE_CLIENT_ID/SECRET` **não estão configurados** no ambiente local e `workspaces.storage_provider = 'supabase'` em produção. O Drive não está em uso.
- Árvore criada pelo código: `OBRAFLOW/1.0_COMERCIAL (1.1_LEADS_ATIVOS, 1.2_LEADS_APROVADOS, 1.3_LEADS_REPROVADOS)`, `2.0_OBRAS (2.1_PROCESSOS, 2.2_OBRAS_EM_ANDAMENTO, 2.3_CASAS_ENTREGUES)`, `3.0_FINANCEIRO`, `4.0_SERVICOS_TECNICOS`. Subpastas do cliente `01_DOCS_PESSOAIS`… `05_MEDIÇÕES` (com underscore).
- A especificação descreve **outra** estrutura (`2.0 - FINANCIAMENTO › 1. APROVADOS FINANCIAMENTO › 2. OBRA EM ANDAMENTO › 1. CASAS ENTREGUES`, nomes com espaço, `01`–`07`) e diz que as 4 pastas **já existem** no Drive da empresa. Elas não estão registradas em nenhuma tabela.
- Já existe mover pasta por etapa (`moverObraEtapa`, `folder-event`), mas só entre as 3 categorias de `2.0_OBRAS`.
- Upload híbrido já existe (`documentoHibrido.service.ts`): tenta o Drive e cai no Supabase com `pendente_migracao`. É um embrião do fluxo "Supabase → Drive" da M11, só que sem tabela `arquivos`, fila nem miniaturas.

---

## 3. M01 a M14: existe, falta, conflita, adaptação

Legenda: ✅ já existe · 🔁 existe com outro nome · ➕ falta · ⚠️ conflita.
Regra comum a todas: toda tabela nova com `workspace_id` + RLS `get_my_workspace_id()`/`has_permission()` (a spec não tem `workspace_id`); views com `security_invoker = true`; migrations idempotentes e numeradas a partir da **061**; rollback comentado.

### M01 · Configurações e catálogos
| Item da spec | Situação | Adaptação |
|---|---|---|
| `configuracoes` (chave/valor) + `cfg()` | 🔁 `config`: **1 linha por workspace com 30 colunas** de prazos (`analise_credito_horas`, `conformidade_dias`, `pls_intervalo_dias`…), mais 4 colunas do alerta financeiro | Manter `config`. Criar `configuracoes(workspace_id, chave, valor, descricao)` para as chaves novas e `cfg(chave)` que lê do workspace do usuário. Mapear os equivalentes (`pls_intervalo_dias` ≈ `dias_alerta_medicao`; `pagamento_apos_laudo_dias` ≈ `dias_alerta_laudo`) em vez de duplicar |
| `etapas_obra` com `id smallint` | ⚠️ etapa é texto livre (`projeto`, `licencas`, `eng_caixa`, `conformidade`, `contrato`, `execucao`, `entregue`, hoje também `stand_by`) | Catálogo com **chave textual**: `etapas_obra(workspace_id, slug pk, nome, ordem, meta_dias, final)`. Views fazem `join etapas_obra e on e.slug = o.etapa`. `obras.etapa` continua texto, sem mudar o modelo |
| `etapas_comerciais` | ⚠️ leads usam `leads, simulacao, reuniao, documentacao, analise, aprovada, reprovada`. **Não existe "Contrato assinado"** | Catálogo por slug igual ao de obras. "Contrato assinado" só passa a existir se você quiser (ver risco R7) |
| `motivos_retorno` | ➕ | Criar como está, com `workspace_id` |
| Metas por etapa (`meta_dias`) | ✅ parcial: `config` tem prazos por etapa em dias | Semear `meta_dias` a partir de `config` em vez dos números sugeridos |

### M02 · Obras: cadastro, pausa e histórico
| Item | Situação | Adaptação |
|---|---|---|
| `etapa_id` | ⚠️ ver M01 | manter `etapa` texto |
| `pausada`, `pausada_desde`, `motivo_pausa`, `obra_pausas` | ➕ e ⚠️ **hoje Stand By é etapa** | Criar pausa; migrar as 4 obras; **remover** `stand_by` de `ETAPAS_OBRA`, e trocar os botões Stand By/Retomar por `fn_pausar_obra`/`fn_retomar_obra`. Todo código que testa `etapa === "stand_by"` muda (CardObra, ModalObra, DashboardObras, notificações, useObras, AbaDocumentos) |
| `valor_venda`, `valor_subsidio` | ✅ | — |
| `valor_financiado` | 🔁 `valor_financiamento` | usar o existente |
| `valor_fgts` | ➕ | criar (default 0) |
| `recursos_proprios` **gerado** | ⚠️ hoje é coluna **informada** (migration 047) e o aviso `AvisoComposicaoVenda` compara os três valores | Decidir: tornar gerada (perde o valor digitado) ou manter informada e usar `composicao_inconsistente`. Recomendo manter informada nesta fase |
| `base_medicao` | 🔁 `valor_caixa` | confirmar se `valor_caixa` já é o contrato com a Caixa; se sim, só renomear na view |
| `data_assinatura`, `previsao_termino` | ⚠️ existem **dois pares**: `data_inicio`/`prazo_conclusao` (tipo `date`, usados pela tela) e `data_assinatura`/`previsao_termino` (tipo `text`, **0 linhas preenchidas**) | Usar `data_inicio` e `prazo_conclusao` como as oficiais; as colunas texto ficam obsoletas |
| `data_entrega` | ➕ | criar; preencher com a data em que a obra entrou em `entregue` no `obra_log` |
| `responsavel_id`, `lead_id`, `cidade` | ✅ | — |
| `area_m2`, `com_muro` boolean | ⚠️ `tamanho_imovel` e `com_muro` são **texto** (`sem_muro`/`com_muro`/`muro_parcial`) | manter; `area_m2` só se precisarem de número |
| `obra_etapa_historico` | 🔁 `obra_log` (etapa, `created_at`; **sem** `saiu_em`, direção nem motivo) | Criar `obra_etapa_historico` e popular a partir de `obra_log` + `historico` |
| `fn_mudar_etapa_obra` | ➕ hoje a etapa muda por `UPDATE` direto (`updateObra`) em `avancarEtapa`, `EngCaixaSection` e na importação | Listar e trocar os pontos de escrita |
| Views `vw_obra_tempo_etapa`, `vw_obra_status`, `vw_etapas_stats`, `vw_obra_cadastro_incompleto` | ➕ | Criar; `vw_obra_status` depende da M04 (versão provisória) |

### M03 · Documentos da obra
| Item | Situação | Adaptação |
|---|---|---|
| `documento_grupos`, `documento_tipos` | ➕ lista fixa em `AbaDocumentos.tsx` (`pessoal`, `projetos`, `engenharia`, `contrato`, PLS 01–05) | Semear a partir do código; validade e etapa obrigatória: **perguntar a você** (a spec manda perguntar) |
| `obra_documentos` | 🔁 `documentos` (4 linhas: `lead_id`/`obra_id`/`servico_id`, `secao`, `tipo_doc`, `storage_path`, `ativo`) | Não criar tabela paralela: acrescentar `tipo_id`, `emitido_em`, `dependente`, `substituido` em `documentos`. Só 4 arquivos para migrar |
| `fn_docs_faltantes` | ➕ e hoje o "aviso ao avançar" não existe | Criar |
| Permissão de documentos | ✅ `pode_documento()` e RLS própria (migrations 036/037) | Preservar |

### M04 · Medições
| Item | Situação | Adaptação |
|---|---|---|
| Status `paga` → `liberada` | 🔁 **o código já trata `paga` como "Caixa liberou"** (migration 048: "Caixa liberou pro cliente" × "construtora recebeu de fato") | Renomear status; 12 medições |
| `valor_liberado`, `data_liberacao`, `data_laudo`, `pct_solicitada/liberada` | ✅ já existem | `numero_pls`: hoje `nome`; `numero_laudo`, `anexo_path` faltam |
| `medicao_repasses` | 🔁 `recebimentos` (`origem_tipo` = `medicao` ou `recursos_proprios`, `lancamento_id`, 0 linhas) | **Reaproveitar `recebimentos`** como repasse (já gera lançamento de entrada). Não criar `medicao_repasses` |
| `medicao_status_historico` | 🔁 `medicoes.historico` jsonb (8 de 15 preenchidos) + `historico` geral | Criar tabela e migrar o jsonb |
| Limite de 100%, conferência de valor, `fn_mudar_status_medicao` | ➕ | Criar |
| Trigger do repasse (usa `categorias`, `lancamento_obras`, colunas `origem`) | ⚠️ depende da M05 | Adaptar ao modelo atual de `recebimentos` |
| Views `vw_medicao_saldo`, `vw_obra_medicao_resumo`, `vw_medicoes_a_solicitar`, `vw_medicoes_por_status` | ➕ | Criar |

### M05 · Financeiro
| Item | Situação | Adaptação |
|---|---|---|
| `categorias` com `grupo_dre` | 🔁 `lancamentos.categoria` (texto, ~24 valores) e `lancamentos.grupo` (texto: Custo Obra, Administrativo, Operacional, Impostos, Marketing, Comercial, Receita Obras…) | Criar `categorias` semeada dos valores distintos usando o `grupo` existente para decidir o `grupo_dre`. 11 lançamentos sem categoria/grupo → "Sem categoria" |
| `status` pago/pendente | ✅ `status_pagamento` (286 pago, 9 pendente) | manter nome |
| `data_vencimento` | ✅ | — |
| `data_pagamento` | 🔁 `data_confirmacao` (timestamp) + `data` | decidir qual é a data de caixa. Recomendo `data_pagamento date` nova, preenchida com `data` |
| `data_competencia` | ➕ | criar (= `data`) |
| `lancamento_obras` (rateio) e `obra_id` único | ➕ (`lancamentos.obra_id`, 1 por lançamento) | Criar e migrar. `obra_id` continua até as telas novas |
| `parcelamento_id` | ➕ (existe `parcela_num/total`; **só 1 compra parcelada**, 4 parcelas) | Criar e preencher para essa compra |
| Separação Obras × Serviços | ⚠️ ver M10 | views com `servico_id is null` |
| Contas bancárias | ✅ `conta_bancaria_id` (123 de 295 sem conta) | — |
| Views e `fn_salvar_lancamento` | ➕ | Criar |

### M06 · Lucro, composição, cronograma e DRE
| Item | Situação | Adaptação |
|---|---|---|
| `lucro_previsto_pct`, composição, cronograma | ✅ colunas em `obras`: `lucro_previsto_pct`, `composicao_custos` (jsonb), `cronograma_financeiro` (jsonb). **Só 1 obra de 67** tem isso preenchido | A spec fala de tabelas `obra_composicao_custos`/`obra_cronograma`. Aqui são **jsonb dentro de `obras`**. Decidir: normalizar em tabelas (melhor para views) ou ler o jsonb. Recomendo normalizar |
| `% Acum.` → `% do mês` | ⚠️ confirmado: `calcularCronogramaMensal` em `lib/cronogramaFinanceiro.ts` trata como acumulado | Conversão de dados só afeta 1 obra |
| Atraso de recebimento, modo | ➕ | criar. Confirmado no código: `lib/cronogramaFinanceiro.ts` lê `pctAcumulado` e calcula o incremento do mês por diferença, que é o erro descrito na spec |
| `vw_obra_cronograma_calc`, `vw_obra_financeiro`, `fn_dre` | ➕ (hoje tudo em TypeScript e em `SetorFinanceiro`) | Criar. Teste obrigatório: Ana Clara |

### M07 · Comercial
| Item | Situação | Adaptação |
|---|---|---|
| `origens` | 🔁 `leads.origem` texto: Tráfego pago 806, Instagram 338, Indicação 34, Captação ativa 33 (+1 "Captacao ativa" sem acento), Corretor 14, vazio 8 | catálogo + normalizar |
| `parceiros` | 🔁 três cadastros: `corretores` (8), `indicadores` (1) e textos `leads.corretor` (16) / `indicado_por` (23) | unificar numa tabela com `tipo` |
| `data_entrada` | ✅ `leads.data_contato` (texto `AAAA-MM-DD`, 1.231 de 1.234) é a data real. `created_at` tem picos de importação (165 em 16/07, 113 em 18/09) | usar `data_contato` |
| `lead_etapa_historico` | 🔁 `lead_log` (1.638, **sem** `saiu_em`) | popular a partir dele |
| `ultima_movimentacao_em`, `arquivado`, `obra_id` em leads | ➕ (`enviado_para_obras` boolean e `data_envio_obras` existem; `obras.lead_id` já liga no sentido inverso) | criar `leads.obra_id` e preencher por `obras.lead_id` |
| `fn_converter_lead_em_obra` | 🔁 o botão **"Enviar para Obras"** hoje copia os dados no cliente (`ModalLead`) | virar função idempotente; **preservar o botão** |
| `comissoes` | ➕ (3 lançamentos de comissão/bônus à mão) | criar |
| `fn_comercial_kpis`, views | ➕ (cálculo em `DashboardComercial`) | criar |
| pg_cron para arquivamento | ➕ extensão não confirmada | conferir |

### M08 · Alertas e insights
Hoje `useNotificacoes.ts` (410 linhas, 26 filtros) calcula tudo no navegador, com os `config.*` de prazo. Spec: `vw_alertas` + `fn_insights`. **Falta** tudo no banco. Os limites existentes em `config` devem alimentar as regras para não perder os alertas atuais (prazo de análise de crédito, documentação, laudo, conformidade, PLS, pagamento, recebimento pendente, obra sem movimentação, caixa mínimo, serviço sem movimentação).

### M09 · Segurança, índices e tipos
RLS já cobre 100% das tabelas. Faltam os 9 índices, `security_invoker` (não há views ainda), `security definer` com checagem nas funções novas, regeneração de `database.types.ts` após cada migration e `pg_cron`. Dos 9 índices pedidos, **não encontrei nenhum** nas migrations (os existentes são de `workspace_id` e de `historico`). Também faltam testes de RLS para as tabelas novas (já existem `rbac-test.mjs` e `security-test.mjs` como base).

### M10 · Serviços técnicos
| Item | Situação | Adaptação |
|---|---|---|
| Financeiro separado | ⚠️ opção 2 da spec, mas com `servico_id` em vez de `unidade` (8 lançamentos com `servico_id`) | Manter `servico_id`; **toda** view/tela de Obras filtra `servico_id is null` e vice-versa. Listar as queries de `SetorFinanceiro` que ainda não filtram |
| `clientes` única | ✅ já existe (migration 051): `nome`, `cpf_cnpj`, `telefone`, `email`; ligada a `leads`, `obras`, `servicos` por `cliente_id` | Faltam: CPF só dígitos e único, `clientes_nao_duplicados`, `fn_buscar_cliente_parecido`. **Só 24 de 250 clientes têm CPF**, então "unir por CPF" quase não une nada. 1.025 leads e 17 obras sem `cliente_id` |
| `servico_propostas` + `servico_itens` | 🔁 `servicos` é 1 linha por serviço, com `proposta_id` já criado (3 de 5 preenchidos) | Criar `servico_propostas`/`servico_itens` e migrar |
| `servico_aditivos`, `fn_aprovar_aditivo` | ➕ | criar |
| `servico_tarefas` com `template_item_id` | ⚠️ tarefas são **jsonb dentro de `servicos`** (16 a 32 por serviço). Índice único não é possível em jsonb | Normalizar em tabela; deduplicar na migração |
| Orçamento e financeiro do serviço | ✅ parcial: `composicao_custos`/`cronograma_financeiro` jsonb em `servicos` (migration 060), `lancamentosServico.service`, `orcamentoServico.ts` | mover cálculo para views |
| Dados | 5 serviços só | risco baixo |

### M11 · Documentos por município, arquivos e Drive
| Item | Situação | Adaptação |
|---|---|---|
| Regras por município | ➕ `obras.cidade` texto existe (**27 de 67 sem cidade**). Cidades: São Domingos do Maranhão 13, Pedreiras 11, Trizidela do Vale 11 | Obras sem cidade não recebem a regra: tratar como cadastro incompleto |
| Grupo 6 Entrega | ➕ | criar com M03 |
| `drive_grupos`, `drive_subpastas`, `cliente_drive`, `drive_jobs` | 🔁 `entity_storage_folders` (chave, `external_folder_id`, entidade) cobre parte | Decidir: reaproveitar `entity_storage_folders` como `cliente_drive`, ou criar as novas. Ver conflito Drive (0) |
| Edge Function `drive-sync`/`drive-organizar` | ⚠️ não há Edge Functions; o Drive roda em rota Next.js com OAuth | seguir a regra do `CLAUDE.md`: **usar a rota de API do Next.js** (ou Edge Function só se for necessário para webhook do banco/pg_cron) |
| Tabela `arquivos`, miniaturas, PWA offline, TUS | ➕ tudo novo; hoje o upload é direto ao Storage | é o maior item de infraestrutura nova |
| Pastas do Drive | ⚠️ estrutura divergente (seção 2.4) | **Perguntar:** os IDs das 4 pastas existentes no Drive da Concretize e se o Drive deve ser ligado em produção agora |

### M12 · Links do cliente
Tudo novo (`cliente_links`, `cliente_link_acessos`, `assinaturas`, rota pública `portal-cliente`, funções `security definer`, bloqueio por CPF, PDF com SHA-256). Pontos do projeto: não existe nenhuma rota pública além de login/cadastro; o `src/middleware.ts` e o `AppShell` precisam liberar `/portal/*` sem sessão; `clientes.cpf_cnpj` está vazio em 226 de 250 clientes, então **o link por "4 últimos dígitos do CPF" não funciona para a maioria dos clientes** hoje (R5).

### M13 · Pós-obra
Tudo novo (6 tabelas, 9 funções, 4 views, setor de permissão novo, categoria "Pós-obra / garantia", `lancamentos.pos_obra_chamado_id`). Depende de: obra com `data_entrega` (M02), arquivos (M11), links (M12), garantia por tipo (**definir valores com você**). 18 obras já estão `entregue`, mas **sem `data_entrega`** gravada (R6).

### M14 · Relatório semanal
Tudo novo. Pesos: a spec deixa pendente se vêm da composição de custos (só 1 obra tem composição) ou de tabela padrão; hoje a única fonte real é o padrão PCI no `ModalObra` (`ITENS_COMPOSICAO_PADRAO`, 20 itens, **não 17**). O de-para 20 itens ↔ 17 etapas do relatório precisa ser definido. Nenhuma obra tem `progresso` preenchido (todas 0).

---

## 4. Riscos

### 4.1 Dados que precisam de migração ou correção

| # | Risco | Números reais | Tratamento sugerido |
|---|---|---|---|
| R1 | **4 obras em `stand_by`** viram pausa | ELLEN THAYNA (última etapa real `eng_caixa`), Maria Sibelle (`projeto`), FERNANDA BRUNA (`conformidade`), **CLEMILTON sem nenhum log anterior** (e a captura de tela que você enviou do setor Obras o mostrava em Conformidade) | Migrar as 3 pelo log; CLEMILTON entra no relatório de revisão manual |
| R2 | Histórico de etapas incompleto | 16 de 67 obras sem `obra_log` (11 em execução); `obra_log` tem linhas duplicadas no mesmo instante (ex.: duas `eng_caixa` em 16/07, efeito da importação); só `created_at` (sem `saiu_em`) | Gerar `obra_etapa_historico` deduplicando; as 16 recebem só a linha `inicio`. **Tempos por etapa dessas obras serão aproximados** |
| R3 | Medições `paga` → `liberada` | 12 medições; 0 repasses registrados (`recebimentos` vazia). "A receber dos clientes" vai nascer **alto** | Relatório "confirmar se o cliente já repassou" (a spec já pede). Há 6 entradas "Medição Caixa" em `lancamentos` que podem ser esses repasses, a confirmar |
| R4 | Lançamentos sem categoria/grupo | 11 de 295; 13 lançamentos "Custo Obra" sem obra; 63 sem obra e sem serviço no total (maioria Administrativo/Impostos/Marketing = custo geral) | "Sem categoria" pendente para os 11 e para os 13; os demais viram custo geral (obra nula no rateio) |
| R5 | CPF ausente nos clientes | 226 de 250 clientes sem CPF; 159 de 1.234 leads com CPF | Link do cliente (M12) e unificação por CPF (M10) não servem a esses clientes. Alternativa: pedir CPF antes de gerar o primeiro link, ou outra verificação |
| R6 | Obras entregues sem `data_entrega` | 18 | preencher a partir do `obra_log` (momento em que entrou em `entregue`); sem log → relatório |
| R7 | "Contrato assinado" não existe nos leads | 33 aprovadas; 27 enviadas para obras; 25 obras com `lead_id` | Definir: `enviado_para_obras = true` conta como Contrato assinado? As 27×25 divergem em 2 |
| R8 | `data_entrada` do lead | 1.231/1.234 têm `data_contato` | usar essa coluna (confirmado); as 3 restantes usam `created_at` |
| R9 | Obras sem dados de cadastro | 27 sem cidade; 17 sem `cliente_id`; 42 sem `lead_id`; só 1 com lucro previsto/composição/cronograma | entram em `vw_obra_cadastro_incompleto`. Não inventar valores |
| R10 | Cronograma financeiro | 1 obra com dados | conversão trivial |
| R11 | Duplicidade de grafia nas origens | "Captacao ativa" × "Captação ativa" | normalizar na M07 |
| R12 | Tarefas de serviço duplicadas | 5 serviços com 16 a 32 tarefas em jsonb (suspeita de repetição) | deduplicar ao normalizar |
| R13 | `recursos_proprios` informado × gerado | coluna existente é editável | decisão (M02) |
| R14 | Datas em texto | `obras.data_contato`, `data_reuniao`, `nascimento`, `leads.data_*` são texto; `data_assinatura`/`previsao_termino` (texto) vazias | converter só o necessário; manter as de uso corrente |

### 4.2 Funções atuais que poderiam sumir (seção 3.8 e outras)

Itens da 3.8 que dependem de código a ser reescrito, e o que protegê-los exige:

| Função existente | Risco | Proteção |
|---|---|---|
| **Stand By / Retomar** e "Apagar obra" (feitos em 30/10) | O Stand By muda de modelo; Apagar obra deve ficar | manter os botões, trocar a implementação por pausa. **Apagar obra** continua com a trava de lançamentos (e a M05 muda onde isso é checado: `lancamento_obras`) |
| Parcelar + rateio | hoje parcela sem rateio; ao introduzir o rateio, o "Parcelar" pode quebrar | testes do capítulo 7.2 |
| Gerar relatório / Visualizar relatório / Salvar filtro / Filtros favoritos / Ver detalhes | botões fora de `<Button>`; saem fácil se a tela for reescrita | inventário manual antes de cada tela |
| Edição de composição/cronograma na ficha | muda de jsonb para tabelas | migrar e testar com a obra que tem dados |
| "Enviar para Obras" no lead | vira `fn_converter_lead_em_obra` | manter o botão |
| Gerenciar correspondentes/corretores/cidades/indicadores (modais com adicionar/remover) | `corretores`+`indicadores` viram `parceiros` | manter os modais apontando para a nova tabela |
| Notificações por setor/tipo e contador no menu | trocadas por `vw_alertas` | conferir que cada alerta atual tem equivalente (lista na 2.3) |
| Documentos por obra/lead/serviço, PLS 01–05, documento do dependente | modelo de tipos novo | preservar `documentos` e a RLS própria (036/037) |
| Alertas financeiros novos (migração 050) | já em produção | virarem regras da `vw_alertas` |
| Google Agenda no agendamento da reunião do lead | fora da spec | preservar |
| Painel admin SaaS (`/admin`), convites, cargos, assinatura | fora da spec | não tocar |

**Dado perdido no passado (contexto):** em 29/10 apagamos os 566 lançamentos do Notion a seu pedido (backup em arquivo temporário). Os 295 de hoje foram digitados à mão depois; o redesign não deve reimportar nada do Notion.

---

## 5. Ordem de execução proposta

Segue o capítulo 7, com ajustes pelo que encontrei. Cada passo: eu mostro o SQL, você cola no SQL Editor e eu confiro no banco (nada de migration aplicada sem conferência).

| Fase | O quê | Por que nesta posição |
|---|---|---|
| 0 | **Decisões da seção 6** (Stand By, etapas por slug, Drive, "sem obra", CPF) + conferir extensões `pg_trgm`, `unaccent`, `pg_cron` | bloqueiam M01/M02 |
| 1 | **Base limpa**: dar push dos 2 commits locais pendentes (`CLAUDE.md`/docs e script legado) e regenerar `database.types.ts` | partir de base consistente |
| 2 | **M01** configurações e catálogos (slug) | base das demais |
| 3 | **M05** financeiro (categorias, `lancamento_obras`, `parcelamento_id`, views, `fn_salvar_lancamento`) | é o que você usa todo dia e já tem 295 lançamentos reais; precisa estar certo antes de medições |
| 4 | **M02** obras (pausa no lugar de etapa, histórico, `fn_mudar_etapa_obra`, views) + **M03** documentos | exige migrar as 4 obras e trocar os pontos de escrita de etapa |
| 5 | **M04** medições (reaproveitando `recebimentos`) | depende de M02 e M05 |
| 6 | **M06** cronograma/DRE | depende de M04/M05; normalizar jsonb |
| 7 | **M07** comercial | depende de M01 e M02 |
| 8 | **M08** alertas + **M09** segurança/índices/tipos | só fazem sentido depois das views |
| 9 | **M10** serviços técnicos | depende de M01/M02/M07; **adiantar a parte de separação do financeiro** (filtro `servico_id is null`) já na M05 |
| 10 | Telas 5.10 → 5.14 → 5.8 → 5.11 → 5.7 → 5.12/5.13 → 5.6 → 5.5 → 5.4 → 5.3 → 5.2 → 5.1 | só depois do banco; cada tela com inventário antes × depois |
| 11 | **M11** documentos por município + Drive/arquivos + **M12** links e assinaturas | depende de decisão do Drive e de CPF |
| 12 | **M13** Pós-obra + **M14** relatório semanal | dependem de M11/M12/M06 |
| 13 | Telas v4 (5.30, 5.28, 5.27, 5.29, 5.24, 5.23, 5.25, 5.26), depois 5.1 e 5.6 | fim |

**Ajustes em relação ao capítulo 7**
- Antes de qualquer tela nova, fazer o inventário completo (regra 9) começando pela de lançamentos, porque os botões "Gerar relatório" etc. não foram captados automaticamente.
- A separação Obras × Serviços entra já na M05 (não só na M10), porque as views novas de Obras nascem erradas se não filtrarem.
- Mudar o Stand By é a primeira alteração de código real, e precisa sair junto da M02.
- O Drive (M11) fica depois, e depende da sua decisão sobre ligar o Drive em produção.

---

## 6. Decisões que eu precisava de você (respondidas em 23/12/2026; ver seção 7)

1. **Stand By:** confirmar que passa a ser **pausa** (como na spec) e que as 4 obras vão para o relatório de revisão. E o que fazer com o CLEMILTON (sem histórico).
2. **Etapas:** aceitar catálogo por **slug textual** (sem `etapa_id` numérico), mantendo o modelo atual.
3. **Lançamentos sem obra:** confirmar que Administrativo/Impostos/Marketing/Operacional sem obra são **custo geral** e que "Custo Obra" sem obra (13) e sem categoria (11) vão para pendências.
4. **Drive:** (a) ligar o Google Drive em produção agora ou só no fim? (b) os IDs das 4 pastas existentes; (c) manter a árvore `OBRAFLOW/...` já codificada ou migrar para a da spec?
5. **Clientes sem CPF (226 de 250):** como verificar o cliente no link (M12)? Opções: exigir CPF no cadastro antes do primeiro link, ou aceitar os 4 últimos dígitos do telefone.
6. **Contrato assinado:** hoje não existe. `enviado_para_obras = true` conta como contrato assinado?
7. **`recursos_proprios`:** manter como campo informado (recomendado) ou gerar.
8. **Composição de custos e cronograma:** normalizar os jsonb em tabelas (recomendado) ou manter jsonb.
9. **M03:** validade e etapa de exigência de cada documento (a spec manda perguntar; sugestão dela: renda e residência com validade de 90 dias).
10. **M13/M14:** garantia por tipo de reparo (meses) e pesos das 17 etapas do relatório (composição de custos × tabela padrão).
11. **Extensões:** conferir `pg_trgm`, `unaccent` e `pg_cron` no painel do Supabase (nenhuma migration as cria).


---

## 7. Decisões de 23/12/2026 e o que mudou no plano

A ordem de execução da seção 5 foi **aprovada**. As definições abaixo já estão escritas na `ESPECIFICACAO.md` (nota de decisões antes do capítulo 2, M02, M07, M10, M11, M12, seção 5.6, nova seção 5.31, glossário).

### 7.1 Decisões

| # | Tema | Decisão | Efeito no plano |
|---|---|---|---|
| 1 | Stand By | Deixa de ser etapa. Vira **Pausar** (fica na etapa, motivo, detalhe, previsão de retomar, não conta como atraso, aparece no Hoje na data), **Encerrar** (Desistiu com "lembrar em" 3 meses / 6 meses / 1 ano / não lembrar, ou Cancelado; com motivo; sai de contagens, funil e alertas; entra em "perdidos por motivo"; pasta vai para DESISTENTES E CANCELADOS) e **Reativar** (processo novo em Simulação para o mesmo cliente; antigo fica no histórico). Vale para obra **e lead**. "Apagar obra" continua separado, com a trava | M02 (obras) e M07 (leads) ganham colunas e `fn_pausar_*`, `fn_retomar_*`, `fn_encerrar_*`, `fn_reativar_*`. M01 já cria as listas de motivos (`pausa` e `encerramento`). A etapa `stand_by` sai de `ETAPAS_OBRA` na M02 |
| 1b | As 4 obras de hoje | MARIA SIBELLE → pausada (projeto). CLEMILTON, ELLEN THAYNA, FERNANDA BRUNA → desistiu (etapas guardadas conformidade, eng_caixa, conformidade). **Motivo, detalhe e datas em branco** | Migração da M02 só troca o estado; lista de pendência "preencher motivo". Resolve o R1 (CLEMILTON agora tem a etapa guardada informada por você, não pelo log) |
| 2 | Etapas | Catálogo por **slug** textual, mantendo o modelo atual | M01 já nasce assim (`etapas_obra`, `etapas_comerciais`) |
| 3 | Lançamentos sem obra | Administrativo, Impostos, Marketing, Operacional sem obra = **custo geral**. Os 13 "Custo Obra" sem obra e os 11 sem categoria = **pendências** que você organiza | M05: sem linha de rateio com obra nula para os custos gerais; pendência só para os 24 |
| 4 | Drive | (a) ligar **só no fim**, tudo preparado, com chave **Drive ligado/desligado** em Configurações (desligado: arquivos pendentes no Supabase; ao ligar a fila envia tudo). (b) IDs das pastas serão passados na hora de ligar. (c) Migrar para a árvore da especificação, com **DESISTENTES E CANCELADOS** e subpastas `01 DOCS PESSOAIS` a `07 ENTREGA E PÓS-OBRA` (com espaço). A árvore `OBRAFLOW/…` do código sai (nada foi criado com ela). Reaproveitar `entity_storage_folders` e o upload híbrido. Rotas do Next.js | M01 cria a chave `drive_ligado` (padrão 0). M11 troca `folderStructure.ts`, mantém a fila parada enquanto desligado |
| 5 | CPF | **Obrigatório quando o lead chega em Simulação.** Checagem de duplicidade por telefone, nome, CPF, e-mail e **data de nascimento** (leads, obras, serviços). Link do cliente: **5 primeiros dígitos** do CPF; cliente antigo sem CPF: pede o CPF antes do primeiro link | M07 (trava em `fn_mudar_etapa_lead`), M10 (`clientes.nascimento`, `fn_buscar_cliente_parecido` com nascimento), M12 (`cpf5`). Os 226 clientes sem CPF viram lista de pendência |
| 6 | Contrato assinado | **Não** é `enviado_para_obras`. A pasta vai para "2. OBRA EM ANDAMENTO" quando a obra passa de **Contrato** para **Execução**; lead aprovado → "1. APROVADOS FINANCIAMENTO"; obra entregue → "1. CASAS ENTREGUES" | M01 **não** inclui "Contrato assinado" em `etapas_comerciais`. Ponto em aberto para a M07: como o funil conta "contrato" (ver 7.3) |
| 7 | `recursos_proprios` | Continua informado, com `composicao_inconsistente` | M02 sem coluna gerada |
| 8 | Composição e cronograma | Normalizar os jsonb em tabelas | M06 |
| 9 | Documentos (M03) | Eu monto a tabela de validade e etapa de exigência e **mostro antes da M03** | Entrega própria antes da M03 |
| 10 | Garantia e pesos | Decididos antes da M13/M14. Pesos: composição de custos da obra, senão o padrão PCI (`ITENS_COMPOSICAO_PADRAO`, 20 itens) com de-para para as 17 etapas, que eu proponho | M13/M14 |
| 11 | Extensões | Você ativou `pg_trgm`, `unaccent`, `pg_cron` | **Não consegui confirmar pela API** (ver 7.2). A M01 abre com uma consulta de verificação para você rodar |

### 7.2 Verificação das extensões

A API REST do Supabase só enxerga o schema `public`; `pg_extension` não aparece. Tentei confirmar e **não é possível por aqui**. A migration 061 (M01) começa com um bloco que **só lê** `pg_extension` e devolve as três linhas esperadas. Se alguma faltar, o resultado mostra antes de qualquer outra coisa. Nada nas migrations criadas até hoje usa essas extensões, então a M01 por si só não depende delas.

### 7.3 Regras de dados aprovadas para os riscos

| Risco | Regra aprovada |
|---|---|
| R3 medições `paga` sem repasse | **Só renomear o status** para `liberada` (M04). Nenhum repasse é criado. Você registra os repasses no sistema. As 6 entradas "Medição Caixa" de `lancamentos` **não** são ligadas a nada automaticamente |
| R6 obras entregues sem `data_entrega` | Preencher pelo `obra_log` quando houver; as sem log ficam **em branco** numa lista de pendências (M02) |
| R9 obras sem cidade (27) | Não preencher. Entrego a lista para você preencher |
| R2 obras sem histórico (16) | Aceito: o histórico dessas começa agora, só com a linha `inicio` |
| Regra geral | Nunca inventar nem preencher dados pessoais, motivos, datas ou valores. Criar campos, telas e listas de pendência |

### 7.4 Pontos que ainda ficam em aberto (não bloqueiam a M01)

1. **Funil e "contrato"** (M07): como contar "Contrato assinado" no funil comercial, já que não é `enviado_para_obras`. Opção natural: a obra ter passado da etapa Contrato (existe `obra_log`). Decidir antes da M07.
2. **`meta_dias` por etapa**: a M01 usa os números sugeridos pela especificação (15, 10, 20, 30, 20, 120 dias; Entregue sem meta). São editáveis em Configurações. Se você preferir outros valores, é só dizer antes de aplicar a M01.
3. **`configuracoes` × `config`**: as duas passam a coexistir (a `config` antiga, de prazos por workspace, continua alimentando os alertas atuais). Unificar fica para a M08.
4. **Chave `relatorio_prazo_semana`** ("sexta 18:00") não é numérica: fica fora da M01 e entra na M14 com tipo próprio. `pp_sugerir_medicao` está "[definir]" na especificação e também fica fora.

### 7.5 Decisões de 24/12/2026 sobre prazos (revisão da 061)

1. **As 3 equivalências estão confirmadas:** `dias_alerta_medicao` = `config.pls_intervalo_dias`; `dias_alerta_laudo` = `config.pagamento_apos_laudo_dias`; `dias_alerta_repasse` = `config.recebimento_pendente_alerta_dias`. `cfg()` lê a coluna existente; a 061 não cria chave nova para elas.
2. **Os 26 prazos de `config` ficam como estão** (valor atual da Concretize), e o Bruno os revisa na mesma tela. A linha de `config` sem workspace não é tocada.
3. **Quem preenche é o Bruno** (as regras mudam com a Caixa):
   - `etapas_obra.meta_dias`: **todas em branco**.
   - As 10 chaves de regra de negócio nascem **em branco**: `dias_lead_parado`, `dias_arquivar_lead`, `dias_risco_prazo`, `pp_divergencia_custo`, `po_dias_sem_agendar`, `po_horas_urgente`, `po_link_dias_validade`, `pp_salto_relatorio`, `semanas_sem_avanco`, `pp_abaixo_previsto`. Por isso `configuracoes.valor` aceita `null`.
   - As 4 técnicas mantêm o valor sugerido: `limite_cards_kanban` 20, `video_max_segundos` 120, `drive_tentativas` 3, `drive_ligado` 0.
4. **Regra: prazo em branco = alerta/regra desligado.** `cfg()` devolve `null` e a view ignora a regra. Nunca se usa um número padrão escondido no código ou no banco no lugar do branco.
5. **Tela Configurações › Prazos (depois da 061):** um só lugar com os 26 prazos atuais, as chaves novas e o prazo de cada etapa da obra, todos editáveis, cada um com uma frase do que controla e o aviso "em branco: alerta desligado". Nenhum prazo em dois lugares (as 3 chaves equivalentes só aparecem como as colunas existentes).
6. **`relatorio_prazo_semana`** (sexta 18:00) entra na **M14**.
7. **Os 5 prazos sem alerta** (`projeto_complementar_dias/alerta`, `conformidade_dias/alerta_dias`, `contrato_apos_conforme_dias`) ficam na tela e **ganham os alertas na M08**.
8. **`cfg()` como `security definer`**, limitada ao workspace do usuário: aprovado.

**Pontos que decorrem disso e ficam registrados para as próximas etapas**
- **`po_link_dias_validade` em branco:** "desligar a regra" significaria link que **nunca expira**. Proposta para a M12: com a validade em branco, o sistema **não gera** link de ação, em vez de gerar sem prazo.
- **Padrão escondido que já existe:** o código usa `CONFIG_PADRAO` quando a `config` não pode ser lida (usuário sem a permissão "Configurações › visualizar") ou não existe. Isso contraria a regra 4 para os 26 prazos atuais; corrigir na tarefa da tela Prazos (ler os prazos por função, como a `cfg()`).
- **Seed da 061 e `auto_set_workspace_id`:** conferido na migration 013. A função só preenche `workspace_id` quando ele vem nulo; a semente passa o `workspace_id` explícito, então roda no SQL Editor sem usuário logado.

### 7.6 Migration 061 aplicada (24/12/2026) e decisões que fecharam os dois pontos

**Aplicada e conferida no banco real.** Resultado do Editor: `CONCRETIZE ENGENHARIA | 14 | 4 | 7 | 0 | 7 | 23`. Conferido por consulta direta: 14 chaves (10 em branco, 4 com valor: `limite_cards_kanban` 20, `video_max_segundos` 120, `drive_tentativas` 3, `drive_ligado` 0); 7 etapas de obra, todas com `meta_dias` em branco; 7 etapas comerciais (sem "Contrato assinado"); 23 motivos (obra 4, lead 4, medição 4, pausa 5, encerramento 6). `cfg()` devolve 30, 5 e 3 para as três chaves equivalentes (lendo `config`) e `null` para chave em branco ou inexistente. Chave anônima não lê as 4 tabelas nem executa a `cfg()`. A `config` (26 prazos e a linha sem workspace) não foi alterada. Obras fora do catálogo: só as 4 em `stand_by` (esperado até a M02); leads: nenhum.

**Decisões fechadas**
1. **`po_link_dias_validade` em branco → o sistema não gera o link.** Vale para todo link de ação da M12 (confirmar visita, assinar conclusão, assinar termo de entrega). A tela avisa "defina a validade dos links em Configurações › Prazos". Não existe link sem prazo.
2. **`CONFIG_PADRAO`:** na tarefa da tela Prazos, os 26 prazos atuais passam a ser lidos por função (como a `cfg()`), e o padrão escondido do código sai. Prazo em branco = alerta desligado, também para os 26.

**Já anotado:** `relatorio_prazo_semana` → M14; os 5 prazos sem alerta ganham o alerta na M08.

### 7.7 CORREÇÃO dos números do diagnóstico: registros órfãos (24/12/2026)

Ao preparar a M05 descobri que **várias tabelas têm registros sem `workspace_id`** (restos de dados de demonstração de junho/2026, de antes do multi-workspace). Nenhum usuário os enxerga (a RLS exige `workspace_id = get_my_workspace_id()`), mas eles entraram nas minhas contagens da seção 2 e 4, que usaram a tabela inteira:

| Tabela | Total na tabela (usado antes) | **Só da Concretize** | Órfãos (sem workspace) |
|---|---:|---:|---:|
| lancamentos | 295 | **234** | 61 (R$ 322.405,00; criados 27 e 28/06) |
| obras | 67 | **58** | 9 |
| leads | 1.234 | **1.224** | 10 |
| clientes | 250 | **234** | 16 |
| historico | 1.620 | **1.611** | 9 |
| documentos | 4 | **0** | 4 |
| correspondentes / corretores / cidades | — | — | 5 / 4 / 8 |
| config | 2 | 1 | 1 (a "linha sem workspace") |

**Efeitos nos riscos da seção 4.1 (R4):**
- **"11 lançamentos sem categoria": na Concretize são 0.** Os 11 eram órfãos. Os que de fato precisam de classificação são os **7 lançamentos da categoria "Outros"** (R$ 6.106,73), tratados como "Sem categoria" na M05, como pede a especificação.
- **Sem obra e sem serviço: 30** (não 63): 13 viram custo geral (Administrativo 7, Operacional 4, Impostos 1, Marketing 1) e **17 ficam como pendência** (Material de construção 10, Outros 4, Projetos e taxas técnicas 2, Mão de obra 1). Os "13 Custo Obra sem obra" que você citou estão certos (10 + 2 + 1).
- **Só 1 lançamento está pendente de pagamento**; 233 estão pagos. Nenhum é parcelado na Concretize (as 4 parcelas "Andaimes" eram órfãs). Nenhum lançamento de "Medição Caixa" existe na Concretize.
- Os 4 obras órfãs ligadas aos lançamentos órfãos são de demonstração (Paulo Henrique Marques, Luciana Barbosa Campos, Marco Antônio Pereira, Sandra Regina Nunes).

**Risco para o "Apagar obra":** `deleteObra` conta os lançamentos da obra pela API, que respeita a RLS e **não enxerga os órfãos**. Uma obra ligada a lançamento órfão passaria na trava e falharia no banco (chave estrangeira). Só afeta as 4 obras órfãs de demonstração; vira um não-problema se os órfãos forem limpos.

**Proposta (precisa do seu OK, não faço sozinho):** apagar os órfãos de demonstração, com backup em arquivo antes. A M05 e as próximas migrations **ignoram** registros sem workspace, então não dependem dessa limpeza.

**Regra de `data_pagamento` adotada na M05** (para lançamentos já pagos): se o lançamento tem `data_confirmacao` (foi marcado como pago pelo botão "Pagar"), vale o **dia da confirmação no horário de Brasília**; senão vale `data` (o que o usuário digitou). São 20 lançamentos da Concretize com confirmação, todos com dia diferente de `data`; a M05 deixa uma consulta de revisão desses 20.

### 7.8 Decisões de 24/12/2026 antes de aplicar a 062

- **`data_pagamento` dos já pagos = data digitada** (confirmado no app).
- **Categorias (31 por workspace):** Tarifas bancárias passa para `despesa_administrativa`; Empréstimo, Aporte sócio e Investidor vão para o novo grupo `movimentacao_financeira` (no fluxo de caixa, fora da DRE); `INSS` vira "INSS de obra" (`custo_obra`) e "INSS folha" (`impostos`); novas "Manutenção escritório" (`despesa_administrativa`) e "Agência e filmmaker" (`despesa_comercial`). A M06 (`fn_dre`) precisa ignorar `movimentacao_financeira` e o fluxo de caixa precisa incluí-lo.
- **As telas atuais** ainda oferecem a lista antiga de categorias (`constants/financeiro.ts`, com "INSS" e "Tarifas bancárias" em Impostos). Um lançamento novo gravado por elas com "INSS" cai em "Sem categoria" (pendência visível) até a tela de lançamentos ser refeita.
- **Pendência de tela (Besser Engenharia):** as 2 parcelas do serviço aparecem como "(1/1)" por terem sido lançadas separadas. Não alterar agora. Quando a tela de lançamentos/financeiro do serviço for refeita, mostrar como ligar as duas no mesmo parcelamento (1/2 e 2/2).
- **Capital na regra de custo geral (24/12/2026):** aporte, empréstimo e investidor nunca têm obra; lançamento sem obra do grupo antigo "Capital" vira custo geral (linha de rateio com obra nula), igual a Administrativo, Impostos, Marketing e Operacional. Efeito nos dados atuais: nenhum (0 lançamentos de Capital na Concretize).

### 7.9 Migration 062 (M05) aplicada e conferida (24/12/2026)

**Aplicada pelo Bruno após backup.** Na primeira tentativa a migration falhou ao confirmar a transação (erro de tipo no gatilho `trg_rateio_check`: o `CASE` misturava o `id` numérico de `lancamento_obras` com o `lancamento_id` uuid) e foi desfeita por inteiro; nada ficou aplicado pela metade. Corrigido e testado antes de rodar de novo num Postgres local (PGlite) carregado com os dados reais: migration duas vezes sem erro, conferência igual ao calculado à parte e 12 de 12 testes. Corrigido também um vazamento do aviso `obraflow.rateio_manual` dentro da mesma transação.

**Resultado no Editor:** `CONCRETIZE ENGENHARIA | 31 | 240 | 0 | 7 | 215 | 13 | 17 | 239 | 0 | 61`.

**Conferido por fora, no banco real:** 31 categorias com os grupos DRE decididos (inclui `movimentacao_financeira` para Aporte/Empréstimo/Investidor, "INSS" antiga removida); lançamentos por grupo DRE: custo_obra 209, despesa_operacional 8, despesa_administrativa 7, sem_categoria 7, receita_obra 3, impostos 2, despesa_comercial 2, receita_servico 2. Invariantes: 0 rateios com soma diferente do valor; 0 lançamentos de serviço com rateio; 0 pagos com `data_pagamento` diferente da data digitada; 0 pendentes com data de pagamento; 0 com competência diferente da data; coluna de texto `categoria` intacta (7 "Outros"). Views respondem (`vw_financeiro_pendencias`: 7 sem categoria R$ 6.106,73; 17 sem obra R$ 22.984,63). Chave anônima não lê nenhuma tabela/view nova nem executa as funções de gravação. Órfãos: 61 intactos, nenhum com rateio.

**Observação:** consultas com a chave de serviço (scripts) ignoram a RLS e por isso as views incluem os 61 órfãos (ex.: `vw_contas_situacao` mostra 8 vencidos que são órfãos). Para usuários do app a RLS filtra e eles não aparecem.

**Pendências que seguem em aberto:** rodar `supabase/tests/M05_testes.sql` no Supabase (cobre RLS e permissões, que o teste local não cobre); telas passarem a usar `fn_salvar_lancamento`/`fn_excluir_lancamento`; "Apagar obra" checar também `lancamento_obras`; CHECK de `status_pagamento`; `vw_financeiro_pendencias` ganhar "liberadas sem repasse" na M04; limpeza dos órfãos (com backup).


### 7.10 Migration 063 (M02) aplicada e decisões sobre datas (23/12/2026)

**063 aplicada e conferida:** `58 | 58 | 123 | 1 | 3 | 0 | 17 | 10 | 7 | 0 | 9` (bateu com o esperado). No banco real: histórico com 123 linhas em 58 obras, nenhuma linha aberta com anomalia, 4 obras Stand By convertidas (MARIA SIBELLE pausada em projeto; CLEMILTON e FERNANDA BRUNA desistiram, etapa guardada conformidade; ELLEN THAYNA desistiu, eng_caixa), motivo/detalhe/datas em branco. MARIA SIBELLE não tem linha em `obra_pausas` (foi convertida antes do gatilho existir): retomar funciona assim mesmo (teste T13).

**Decisão sobre `data_entrega`:** o usuário preenche as datas reais, porque a garantia do pós-obra conta a partir delas. A 063 tinha derivado 10 datas do log; a 064 as zera (SQL à parte), e o gatilho **não grava mais a data do dia**. A tela pede a data ao entregar (padrão hoje, sem futuro, não antes da `data_inicio`); pausar/encerrar pedem "desde quando"; mudar de etapa tem o campo opcional "aconteceu em outro dia?". Detalhes na seção 5.31 da especificação.

**Interface (seção 5.31):** o botão "Stand By" saiu; a ficha da obra tem "Pausar ou encerrar ▾", Retomar/Prorrogar e Reativar. Cartões ganharam selos Pausada / Desistiu / Cancelado; a lista de obras ganhou os filtros "Pausadas" e "Encerradas"; encerradas ficam fora das contagens, do dashboard, das medições e dos alertas; pausadas não geram alerta de prazo nem contam como atrasadas.

**Fora desta entrega:** seletores de obra no Financeiro ainda listam encerradas; botão "Voltar para…" (retorno com motivo) não implementado; mover pasta no Drive (Drive desligado até o fim); pausar/encerrar/reativar **lead** (parte da M02 para leads).

**Enquanto a interface nova não for publicada:** o site no ar mostra as 3 obras desistentes como ativas nas etapas em que pararam, e o botão antigo "Stand By" cria uma pausa sem motivo (sem como retomar naquela tela). A equipe foi avisada para não usá-lo.


### 7.11 Migration 064 e 065 aplicadas; telas dos leads (24/12/2026)

**064 aplicada e testada no Supabase:** as 4 funções com assinatura nova, sem assinatura antiga; `M02_testes` T0–T15 ok; `M05_testes` ok. As 10 datas de entrega derivadas pela 063 foram zeradas (`entregues_com_data_entrega = 0`) para o usuário preencher as reais.

**065 aplicada e testada:** `etapa_padrao_obra = projeto | 0 | 0 | true | 6` (+10 leads órfãos ignorados); `M02c_testes` T1–T9 ok. Nenhum lead existente foi alterado.

**Telas:** Pausar/Encerrar/Reativar no lead (menu na ficha, selo "Pausado" no funil, aba "Encerrados", encerrados fora de funil/KPIs/alertas); "Etapa inicial" e "aconteceu em" no cadastro de obra; encerradas fora dos seletores do Financeiro (lançamentos antigos continuam visíveis).

**Infraestrutura:** o husky **nunca esteve ativo** até 24/12/2026 (não havia `.husky`); agora o pré-commit roda só o eslint (o prettier não roda, 141 arquivos fora do padrão; formatação fica para um commit à parte). `npm run lint` = `eslint src`, 0 erros; as regras novas do React Compiler ficaram como aviso.

**Ainda de fora:** lembretes de "tentar de novo" (`lembrar_em`) no Hoje/Comercial; pausa vencida ("retomar ou prorrogar") nos alertas; relatório "perdidos por motivo" na tela; botão "Voltar para…" com motivo; mover pasta no Drive (Drive desligado).


### 7.12 Ajustes após o teste das telas dos leads (26/12/2026)

**Migration 066** (processo anterior do lead reativado, registro de criação do lead e lembretes). O "criou o Lead." só era gravado quando o lead nascia pela tela; o lead reativado, criado pelo banco, ficava sem. Agora um gatilho grava para todo lead novo, e a tela deixou de gravar (senão duplicaria). Os leads que ainda não tinham o registro recebem um, com a data de `leads.created_at` (para os importados, é a data da importação). O lembrete "tentar de novo" ganhou a view `vw_lembretes_tentar_de_novo`, que não inclui quem já foi reativado.

**Anotado para a M08:** lembrete "tentar de novo" (obra e lead) no Hoje e no Comercial; aviso "retomar ou prorrogar" na data prevista da pausa (obra e lead); tela do relatório "perdidos por motivo".


### 7.13 M03 (documentos) aplicada; Drive só no final (27/12/2026)

**067 aplicada e testada no Supabase:** conferência `5 | 32 | 2 | 4 | 2 | 3 | 7 | 3 | true | true`; `M03_testes` T1–T18 ok.

**Regras que valem:** documento NUNCA trava (faltando ou vencido é só aviso: ao avançar de etapa, na lista de pendências e nos alertas); validade conta da emissão (ou do vencimento informado) e só Inteiro teor e Certidão de ônus vencem (30 dias); "Já tenho (está no Drive)" conta como enviado sem arquivo; obra Entregue não gera pendência nem alerta; CNO, SCPO e Alvará têm lembrete semanal em Execução até a 1ª medição; quem pode ver a obra ou o lead vê a situação dos documentos mesmo sem permissão de documentos (a função é security definer e nunca devolve caminho nem link do arquivo).

**Telas:** Configurações › Documentos (validade, obrigatório/opcional, etapa de aviso, grupos, lembrete semanal e espaço usado), ficha de lead e de obra lendo o catálogo, "Já tenho", data de emissão ao anexar, aviso ao avançar de etapa (obra e lead) e abas "Pendências de documentos" em Obras e Comercial.

**Espaço:** o plano Free do Supabase tem 1 GB de arquivos e 50 MB por arquivo; em 27/12/2026 o ObraFlow usa 0,72 MB (5 arquivos). A tela de Configurações mostra o que o ObraFlow anexou contra o limite de `armazenamento_limite_mb` (padrão 1024). O consumo total do projeto está no painel do Supabase.

**Google Drive fica para o final** (decisão do Bruno): configuração no Google (conta de serviço, só leitura), M03b (importar por link, com tela de conferência e data de emissão só sugerida) e M11 (pastas por etapa), tudo de uma vez, depois das outras migrations e telas. Até lá vale o "Já tenho".

**Criar tipo de documento (28/12/2026):** Configurações › Documentos ganhou "+ Novo documento" por grupo (nome, grupo, obrigatório/opcional, aceita vários arquivos, validade, etapa de aviso, lembrete, 1ª medição e municípios) e a edição dos municípios. Tipo que já tem documento (arquivo, "já tenho", link, ativo ou removido) **não é apagado, só desativado**; o banco garante isso (migration 068, gatilho em documento_tipos).

**Ainda de fora:** alertas no sino e no Hoje (M08); Alvará, CNO e SCPO cobrados de novo ao pedir a 1ª medição (M04, decisão de 28/12/2026).


### 7.14 M04 (medições) — migrations 069, 070 e 071 e telas (28/12/2026)

**Aplicadas e testadas no Supabase:** 069 (`80 | 0 | 0 | true | 2 | 2 | 20 | 20 | 13`; M04a T1–T9), 070 (`4 | 10 | 20 | 5 | 3 | true | true`; M04b T1–T10). A 071 (terreno próprio) está escrita e testada localmente (M04c T1–T5), aguardando aplicação.

**Dados:** as 2 medições de teste do MOISÉS foram apagadas; as 10 "paga" órfãs viraram "liberada". Das 20 obras em Execução, nenhuma tem o Valor Financiado preenchido (a previsão fica desligada até preencher); 10 têm a data de início da Execução vinda do lote importado e esperam confirmação.

**Telas:** ficha da obra com o valor de execução aberto e o campo "Valor da Construção (PCI)"; modal de medição com o fluxo novo (a solicitar → solicitada → laudo emitido → liberada → repassada), previsão e valor esperado como sugestão editável, motivo ao voltar, histórico de status e "Registrar repasse"; aba Medições com "a solicitar agora"; aba "Confirmar Execução"; % do terreno em Configurações › Prazos.

**Ainda de fora:** painel "A receber dos clientes" e a pizza do período (fase de telas); alertas do sino e do Hoje para "a solicitar", "liberada sem repasse" e lembrete de CNO/SCPO/Alvará (M08).

**Ajustes após o teste local (29/12/2026), migration 072:** medição só é criada com a obra em Execução (o banco recusa; as que já existem ficam), mensagem do limite de 100% sem o "60.%" (fn_fmt_pct), terreno próprio reconhecido por "contém terreno próprio". Na tela: campo de valor em branco grava null (em branco ≠ 0) na ficha da obra e no lead, medição liberada mostra "Solicitado X% · Liberado Y%", a aba Medições da obra mostra % liberado acumulado e saldo a medir, e os botões de voltar somem enquanto houver repasses.
