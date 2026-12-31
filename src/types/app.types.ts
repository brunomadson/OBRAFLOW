// ─── Domínio: Usuário / Perfil ────────────────────────────────────────────────
export interface Profile {
  id: string;
  nome: string;
  cargo: string;
  cargo_id: string | null;
  ativo: boolean;
  avatar_url: string | null;
  setores: string[];
  workspace_id?: string | null;
}

// ─── Domínio: RBAC (cargos e matriz de permissão) ─────────────────────────────
export type SetorPermissao =
  | "comercial" | "obras" | "financeiro" | "notificacoes" | "configuracoes"
  | "metas" | "membros" | "integracoes" | "documentos" | "servicos-tecnicos";
export type AcaoPermissao = "visualizar" | "criar" | "editar" | "excluir";

export interface Cargo {
  id: string;
  workspace_id?: string | null;
  nome: string;
  sistema: boolean;
  created_at: string;
  updated_at: string;
}

export interface PermissaoCargo {
  id: string;
  cargo_id: string;
  setor: SetorPermissao;
  pode_visualizar: boolean;
  pode_criar: boolean;
  pode_editar: boolean;
  pode_excluir: boolean;
}

export interface CargoComPermissoes extends Cargo {
  permissoes: PermissaoCargo[];
}

// ─── Domínio: Etapas ──────────────────────────────────────────────────────────
export interface Etapa {
  id: string;
  label: string;
  cor: string;
}

// ─── Domínio: Cidade ──────────────────────────────────────────────────────────
export interface Cidade {
  id: string;
  nome: string;
  ativo: boolean;
  workspace_id?: string | null;
}

// ─── Domínio: Serviços Técnicos ───────────────────────────────────────────────
// "Catálogo, não código" (Sprint 13.2) — um serviço novo que a empresa passa
// a vender (ex: "Energia Solar") é uma linha aqui, nunca uma tabela/tela nova.
// Checklist-modelo agrupado por etapa — um serviço de "Reforma" tem um fluxo
// (ex: Levantamento, Execução, Entrega) bem diferente de um "Projeto
// Arquitetônico" (Estudo Preliminar, Detalhamento, Compatibilização) ou de
// um "INSS de Obra". Cada grupo vira uma seção na aba Tarefas quando
// carregado (Sprint 13.7).
export interface GrupoTarefasPadrao {
  grupo: string;
  tarefas: string[];
}

// Colunas do quadro Kanban da aba "Gestão de Projetos" — configuráveis por
// tipo de serviço (Sprint 13.7), já que o fluxo de execução de uma Reforma
// não tem nada a ver com o de um Projeto Arquitetônico ou de um INSS de
// Obra. `id` é estável (não muda ao reordenar/renomear) — é o que
// servico.fase_execucao_id referencia.
export interface FaseExecucao {
  id: string;
  nome: string;
  cor: string;
}

// Categoria do catálogo (Sprint 13.8) — substitui o texto livre que
// catalogo_servicos.categoria era antes; navegação vira Categoria → Serviço.
export interface CategoriaServico {
  id: string;
  nome: string;
  ordem: number;
  ativo: boolean;
  workspace_id?: string | null;
}

// Template (Sprint 13.8) — separa "o que se vende" (CatalogoServico) de
// "como se executa" (fases/tarefas). Reutilizável: dois serviços do
// catálogo podem apontar pro mesmo template, ou cada um pro seu.
export interface TemplateServico {
  id: string;
  nome: string;
  descricao: string | null;
  fases_execucao: FaseExecucao[];
  tarefas_padrao: GrupoTarefasPadrao[];
  ativo: boolean;
  workspace_id?: string | null;
  created_at: string;
}

export interface CatalogoServico {
  id: string;
  nome: string;
  // Legado (pré-13.8) — não é mais escrito pela UI, só existe pra não
  // perder o dado das linhas antigas. Categoria de verdade é categoria_id.
  categoria: string | null;
  categoria_id: string | null;
  template_padrao_id: string | null;
  descricao: string | null;
  // Resolvidos a partir do template ligado (template_padrao_id) na leitura
  // — ver catalogoServicos.service.ts. Nunca escritos diretamente mais:
  // quem edita fases/tarefas é o template, não o item do catálogo.
  tarefas_padrao: GrupoTarefasPadrao[];
  fases_execucao: FaseExecucao[];
  ativo: boolean;
  workspace_id?: string | null;
  created_at: string;
  // joins
  categoriaServico?: CategoriaServico | null;
}

// Cadastro próprio — não é só corretor, ver decisão confirmada no
// due-diligence (parceiro, cliente indicando cliente, engenheiro, arquiteto,
// construtora, contador também indicam).
export interface Indicador {
  id: string;
  nome: string;
  telefone: string | null;
  email: string | null;
  tipo: string | null;
  ativo: boolean;
  workspace_id?: string | null;
}

export type EtapaServico =
  | "novo_lead" | "contato" | "proposta" | "negociacao" | "contrato" | "execucao" | "concluido";

// Sobreposto à etapa, não um passo a mais nela — um serviço em
// etapa="execucao" pode estar parado (paralisado) ou ter sido desistido
// (cancelado) sem sair do funil. Ver Servico.status_execucao.
export type StatusExecucaoServico = "ativo" | "paralisado" | "cancelado";

// Kanban de status da tarefa (Sprint 13.10) — eixo diferente da "Fase de
// Execução" do serviço (FaseExecucao/servico.fase_execucao_id): aquela é 1
// card = 1 serviço inteiro, entre serviços do mesmo tipo; esta é 1 card = 1
// tarefa, dentro de um único serviço.
export type StatusTarefa = "a_fazer" | "em_andamento" | "em_revisao" | "aprovado" | "concluido";
export type PrioridadeTarefa = "baixa" | "media" | "alta";

// Tarefas, Cronograma e o Kanban de status (aba do ModalServico) leem a
// MESMA lista — três renderizações (checklist vs. timeline vs. quadro) do
// mesmo dado, nunca tabelas divergentes.
export interface TarefaServico {
  id: string;
  texto: string;
  // Fonte da verdade pro "concluída" em todo lugar que já lia isso antes do
  // Kanban existir (contadores de progresso, PDF, cards) — sempre mantido
  // em sincronia com status==="concluido" nas mutações (ver
  // AbaTarefasServico). Tarefas antigas sem `status` continuam funcionando
  // pela leitura derivada (ver statusDeTarefa).
  feito: boolean;
  status?: StatusTarefa;
  prioridade?: PrioridadeTarefa;
  responsavel_id?: string | null;
  descricao?: string;
  // Etapa/categoria da tarefa (ex: "Arquitetônico", "Levantamento") — igual
  // ao grupo do template de origem. Ausente = tarefas antigas/avulsas,
  // tratadas como grupo "Geral" na renderização.
  grupo?: string;
  // Início/Fim planejados — usados pro Gantt do Cronograma (duração = a
  // diferença entre os dois). data_prevista continua sendo "a data que
  // importa" pra Tarefas/alertas quando só uma das duas está preenchida.
  data_inicio?: string | null;
  data_prevista?: string | null;
  data_conclusao?: string | null;
}

export interface ServicoLog {
  id: string;
  servico_id: string;
  etapa: string;
  dados_extras: Record<string, unknown> | null;
  criado_em: string;
}

export interface Servico {
  id: string;
  cliente_id: string;
  catalogo_servico_id: string | null;
  etapa: EtapaServico;
  status_execucao: StatusExecucaoServico;
  valor_proposta: number | null;
  indicador_id: string | null;
  indicador_pct: number | null;
  responsavel_id: string | null;
  anotacoes: string | null;
  tarefas: TarefaServico[];
  // Coluna atual no quadro Kanban de execução (ver CatalogoServico.fases_execucao
  // do catalogo_servico deste serviço) — null = tipo sem fases configuradas,
  // ou serviço ainda não chegou em Execução.
  fase_execucao_id: string | null;
  // Preparatórios pra Sprint 13.9 (aplicar template na criação; agrupar
  // vários serviços do mesmo cliente numa única proposta) — sem uso na UI
  // ainda.
  template_id: string | null;
  proposta_id: string | null;
  // Orçamento analítico (Sprint 13.11) — mesmo formato do que Obras usa
  // (ItemComposicaoCusto/EtapaCronogramaMensal, ver aquele domínio), mas é
  // uma feature própria daqui: por serviço (não por proposta, cada
  // disciplina tem seu próprio custo), sem "custo máximo" vindo de
  // valor_venda/lucro% (usa valor_proposta direto), e sem comparação com o
  // realizado (isso é papel do Financeiro, que é unificado por proposta).
  composicao_custos: ItemComposicaoCusto[];
  cronograma_financeiro: EtapaCronogramaMensal[];
  workspace_id?: string | null;
  created_at: string;
  updated_at: string;
  // joins
  log?: ServicoLog[];
  cliente?: Cliente | null;
  catalogoServico?: CatalogoServico | null;
  indicador?: Indicador | null;
  responsavel?: Profile | null;
}

// ─── Domínio: Cliente ───────────────────────────────────────────────────────
// Entidade compartilhada entre Obras e (futuro) Serviços Técnicos — a base
// pra histórico cruzado e LTV. Ver Sprint 13.1.
export interface Cliente {
  id: string;
  nome: string;
  cpf_cnpj: string | null;
  telefone: string | null;
  email: string | null;
  workspace_id?: string | null;
  created_at: string;
}

// ─── Domínio: Correspondente ──────────────────────────────────────────────────
export interface Correspondente {
  id: string;
  nome: string;
  agencia: string | null;
  contato: string | null;
  email: string | null;
  cidade: string | null;
  banco: string | null;
  ativo: boolean;
  obs: string | null;
  workspace_id?: string | null;
}

// ─── Domínio: Corretor ────────────────────────────────────────────────────────
export interface Corretor {
  id: string;
  nome: string;
  telefone: string | null;
  email: string | null;
  ativo: boolean;
  workspace_id?: string | null;
}

// ─── Domínio: Conta Bancária ────────────────────────────────────────────────
export interface ContaBancaria {
  id: string;
  nome: string;
  ativo: boolean;
  workspace_id?: string | null;
}

// ─── Domínio: Lead ────────────────────────────────────────────────────────────
export type ComMuro = "sem_muro" | "com_muro" | "muro_parcial";
export type EtapaLead =
  | "leads"
  | "simulacao"
  | "reuniao"
  | "documentacao"
  | "analise"
  | "reprovada"
  | "aprovada";


export interface LeadLog {
  id: string;
  lead_id: string;
  etapa: string;
  dados_extras: Record<string, unknown> | null;
  created_at: string;
}

export interface Lead {
  id: string;
  nome: string;
  cpf: string | null;
  telefone: string | null;
  email: string | null;
  nascimento: string | null;
  origem: string;
  indicado_por: string | null;
  corretor: string | null;
  corretor_id: string | null;
  origem_recurso: string | null;
  renda_bruta: number | null;
  tipo_renda: string | null;
  modalidade: string | null;
  dependente: boolean;
  fgts_3anos: boolean;
  com_conjuge: boolean;
  cidade: string | null;
  tamanho_imovel: string | null;
  com_muro: ComMuro | null;
  data_contato: string | null;
  data_reuniao: string | null;
  local_reuniao: string | null;
  responsavel_id: string | null;
  valor_caixa: number | null;
  valor_venda: number | null;
  valor_lote: number | null;
  valor_subsidio: number | null;
  valor_financiamento: number | null;
  recursos_proprios: number | null;
  obs: string | null;
  etapa: EtapaLead;
  enviado_para_obras: boolean;
  data_envio_obras: string | null;
  correspondente_id: string | null;
  cliente_id: string | null;
  workspace_id?: string | null;
  // Pausar / Encerrar / Reativar (M02c, migration 065)
  pausada: boolean;
  pausada_desde: string | null;
  motivo_pausa_id: number | null;
  detalhe_pausa: string | null;
  previsao_retomada: string | null;
  encerrada: boolean;
  encerrada_em: string | null;
  encerramento_tipo: "desistiu" | "cancelado" | null;
  motivo_encerramento_id: number | null;
  detalhe_encerramento: string | null;
  lembrar_em: string | null;
  etapa_guardada: string | null;
  reativada_em: string | null;
  reativado_lead_id: string | null;
  // De onde veio um lead reativado (migration 066)
  lead_anterior_id?: string | null;
  obra_anterior_id?: string | null;
  created_at: string;
  updated_at: string;
  // joins
  log?: LeadLog[];
  responsavel?: Profile | null;
  correspondente?: Correspondente | null;
  cliente?: Cliente | null;
}

// ─── Domínio: Obra ────────────────────────────────────────────────────────────
export type EtapaObra =
  | "projeto"
  | "licencas"
  | "eng_caixa"
  | "conformidade"
  | "contrato"
  | "execucao"
  | "entregue";

export type StatusItem = "pendente" | "concluido" | "nao_necessario";
// "Paga" do sistema antigo virou "liberada" (a Caixa depositou ao CLIENTE). "repassada" nasce dos repasses (M04).
export type StatusMedicao = "a_solicitar" | "solicitada" | "laudo_emitido" | "liberada" | "repassada";

export interface ProjetoObra {
  arquitetonico: StatusItem;
  dtArquitetonico: string;
  complementares: StatusItem;
  dtComplementares: string;
}

export interface LicencasObra {
  art: StatusItem;
  dtArt: string;
  pci: StatusItem;
  dtPci: string;
  projetoLegal: StatusItem;
  dtProjetoLegalSolicitado: string;
  dtProjetoLegalAprovado: string;
  usoOcupacao: StatusItem;
  dtUsoOcupacaoSolicitado: string;
  dtUsoOcupacaoAprovado: string;
}

export interface EngCaixaObra {
  enviado: StatusItem;
  dtEnviado: string;
  solicitado: StatusItem;
  dtSolicitado: string;
  boletoPago: StatusItem;
  dtBoletoPago: string;
  vistoriaRealizada: StatusItem;
  dtVistoria: string;
  laudoEmitido: StatusItem;
  dtLaudo: string;
}

// Composição do custo da obra por item de serviço (Barracão, Infraestrutura,
// Supraestrutura...) — o que o usuário chama de "PCI" na conversa, mas o
// campo/coluna não pode se chamar "pci": esse nome já é usado em
// LicencasObra.pci (Projeto de Combate a Incêndio, outro assunto).
export interface ItemComposicaoCusto {
  item: string;
  incidenciaPct: number;
}

// Planejamento mês a mês da obra (% de conclusão acumulada por mês) — vira
// a base do Orçado x Realizado no Financeiro por Obra.
export interface EtapaCronogramaMensal {
  mes: number;
  pctAcumulado: number;
  pctMes?: number; // M06: o que o usuário digita; pctAcumulado passa a ser calculado pelo banco
}

export interface ConformidadeObra {
  docsGerados: StatusItem;
  dtDocsGerados: string;
  docsAssinados: StatusItem;
  dtDocsAssinados: string;
  docsEnviados: StatusItem;
  dtDocsEnviados: string;
  conforme: StatusItem;
  dtConforme: string;
  inconforme: StatusItem;
  dtInconforme: string;
}

export interface ObraLog {
  id: string;
  obra_id: string;
  etapa: string;
  created_at: string;
}

export interface MedicaoHistoricoEntry {
  status: StatusMedicao;
  data: string;
}

export interface Medicao {
  id: string;
  obra_id: string;
  nome: string;
  pct_solicitada: number | null;
  pct_liberada: number | null;
  valor_liberado: number | null;
  status: StatusMedicao;
  data_envio_caixa: string | null;
  data_laudo: string | null;
  data_liberacao: string | null;
  historico: MedicaoHistoricoEntry[] | null;
  numero_pls?: string | null;
  numero_laudo?: string | null;
  created_at: string;
  updated_at: string;
}

// Cálculo do valor de execução da obra (vw_obra_valor_execucao): base do % de cada medição
export interface ValorExecucao {
  obra_id: string;
  financiado: number | null;
  terreno_pci: number | null;
  pct_terreno: number | null;
  subsidio: number | null;
  valor_construcao_pci: number | null;
  calculo_completo: boolean;
  abatimento_terreno: number | null;
  valor_execucao: number | null;
  faltando: string[];
  terreno_proprio?: boolean;
  modalidade?: string | null;
}

// Avisos devolvidos ao mudar o status de uma medição (nunca travam)
export interface AvisosMedicao {
  valor?: { esperado: number; informado: number; diferenca_pct: number };
  documentos?: { nome: string; situacao: string }[];
}

export interface MedicaoASolicitar {
  workspace_id: string;
  obra_id: string;
  cliente: string;
  medicao_id: string | null;
  tipo: "automatica" | "gravada";
  dias: number | null;
  motivo: string;
}

export interface ExecucaoAConfirmar {
  workspace_id: string;
  obra_id: string;
  cliente: string;
  entrou_em: string;
}

export interface MedicaoHistoricoLinha {
  id: number;
  de: string | null;
  para: string;
  observacao: string | null;
  em: string;
  motivo: { nome: string } | null;
}

// Motivos configuráveis (pausa, encerramento, retorno de etapa...) — tabela motivos_retorno (M01)
export interface MotivoRetorno {
  id: number;
  contexto: "obra" | "lead" | "medicao" | "pausa" | "encerramento";
  nome: string;
  ordem: number;
  ativo: boolean;
}

export interface Obra {
  id: string;
  lead_id: string | null;
  // DB usa "cliente" como nome principal da obra
  cliente: string | null;
  nome: string | null;        // alias / legado
  cpf: string | null;
  telefone: string | null;
  email: string | null;
  nascimento: string | null;
  cidade: string | null;
  modalidade: string | null;
  endereco: string | null;
  engenheiro: string | null;
  correspondente_id: string | null;
  cliente_id: string | null;
  responsavel_id: string | null;
  tamanho_imovel: string | null;
  com_muro: ComMuro | null;
  valor_obra: number | null;
  valor_caixa: number | null;
  valor_venda: number | null;
  valor_lote: number | null;
  valor_construcao_pci?: number | null;
  // Lote (M06b): padrão é de terceiro; o valor pago ao dono pode ser diferente do terreno da PCI
  cronograma_atraso_meses?: number;
  cronograma_modo?: "linear" | "s" | "manual";
  lote_da_concretize?: boolean;
  valor_pago_dono_lote?: number | null;
  data_repasse_dono_lote?: string | null;
  valor_subsidio: number | null;
  valor_financiamento: number | null;
  recursos_proprios: number | null;
  lucro_previsto_pct: number | null;
  renda_bruta: number | null;
  tipo_renda: string | null;
  dependente: boolean;
  fgts_3anos: boolean;
  com_conjuge: boolean;
  origem: string | null;
  corretor: string | null;
  corretor_id: string | null;
  indicado_por: string | null;
  origem_recurso: string | null;
  responsavel_comercial_id: string | null;
  data_contato: string | null;
  data_reuniao: string | null;
  data_inicio: string | null;
  prazo_conclusao: string | null;
  anotacoes_comercial: string | null;
  data_assinatura: string | null;
  previsao_termino: string | null;
  etapa: EtapaObra;
  progresso: number;
  pls: string | null;
  obs: string | null;
  workspace_id?: string | null;
  // Pausar / Encerrar / Reativar (M02, migration 063)
  pausada: boolean;
  pausada_desde: string | null;
  motivo_pausa_id: number | null;
  detalhe_pausa: string | null;
  previsao_retomada: string | null;
  encerrada: boolean;
  encerrada_em: string | null;
  encerramento_tipo: "desistiu" | "cancelado" | null;
  motivo_encerramento_id: number | null;
  detalhe_encerramento: string | null;
  lembrar_em: string | null;
  etapa_guardada: EtapaObra | null;
  reativada_em: string | null;
  reativado_lead_id: string | null;
  valor_fgts: number;
  data_entrega: string | null;
  composicao_inconsistente?: boolean | null;
  projeto: ProjetoObra;
  licencas: LicencasObra;
  eng_caixa: EngCaixaObra;
  conformidade: ConformidadeObra;
  composicao_custos: ItemComposicaoCusto[] | null;
  cronograma_financeiro: EtapaCronogramaMensal[] | null;
  created_at: string;
  updated_at: string;
  // joins
  log?: ObraLog[];
  // Passagens por etapa (obra_etapa_historico): usadas na linha do tempo, com as datas informadas
  historico_etapas?: { etapa: string; entrou_em: string; saiu_em: string | null; direcao: string }[];
  medicoes?: Medicao[];
  correspondente?: Correspondente | null;
  // "cliente" (string) já é o nome de exibição da obra — o registro
  // vinculado na tabela clientes usa um nome de campo diferente pra não
  // colidir.
  clienteRef?: Cliente | null;
}

// ─── Domínio: Financeiro ──────────────────────────────────────────────────────
export type TipoLancamento  = "entrada" | "saida";
export type StatusPagamento = "pendente" | "pago" | "vencido";

export interface Lancamento {
  id: string;
  obra_id: string | null;
  servico_id: string | null;
  tipo: TipoLancamento;
  categoria: string;
  grupo: string | null;
  descricao: string;
  valor: number;
  data: string;
  data_vencimento: string | null;
  data_confirmacao: string | null;
  forma_pagamento: string | null;
  status_pagamento: StatusPagamento;
  parcela_num: number | null;
  parcela_total: number | null;
  conta_bancaria_id: string | null;
  obs: string | null;
  workspace_id?: string | null;
  created_at: string;
}

// ─── Domínio: Recebimento ───────────────────────────────────────────────────
// Repasse real de um valor liberado (medição da Caixa) ou de recursos
// próprios — cada um gera automaticamente 1 lançamento (pago) no Financeiro.
export type OrigemRecebimento = "medicao" | "recursos_proprios";

export interface Recebimento {
  id: string;
  obra_id: string;
  origem_tipo: OrigemRecebimento;
  medicao_id: string | null;
  lancamento_id: string | null;
  valor: number;
  data: string;
  forma_pagamento: string | null;
  obs: string | null;
  workspace_id?: string | null;
  created_at: string;
}

// ─── Domínio: Documento (upload de arquivos) ──────────────────────────────────
export interface Documento {
  id: string;
  lead_id: string | null;
  obra_id: string | null;
  servico_id: string | null;
  secao: string;
  tipo_doc: string;
  nome_arquivo: string;
  tamanho_bytes: number | null;
  mime_type: string | null;
  storage_path: string;
  usuario_id: string | null;
  ativo: boolean;
  workspace_id?: string | null;
  // M03 (migration 067)
  tipo_id?: number | null;
  emitido_em?: string | null;
  vence_em?: string | null;
  origem?: "upload" | "marcado" | "link_drive";
  marcado_por?: string | null;
  marcado_em?: string | null;
  link_externo?: string | null;
  created_at: string;
}

// ─── Domínio: Catálogo de documentos (M03, migration 067) ─────────────────────
export interface DocumentoGrupo {
  slug: string;
  nome: string;
  ordem: number;
  aparece_na_etapa_obra: string | null;
}

export interface DocumentoTipo {
  id: number;
  grupo_slug: string;
  secao: string;
  slug: string;
  nome: string;
  ordem: number;
  multiplo: boolean;
  condicao: "com_conjuge" | "dependente" | "fgts_ou_clt" | null;
  somente_municipios: string[] | null;
  obrigatorio: boolean;
  validade_dias: number | null;
  aviso_etapa_lead: string | null;
  aviso_etapa_obra: string | null;
  aviso_prazo_dias: number | null;
  exigido_primeira_medicao: boolean;
  ativo: boolean;
}

// Situação de um documento para um lead ou uma obra (fn_docs_situacao): só status, nunca o arquivo.
export interface DocSituacao {
  tipo_id: number;
  grupo_slug: string;
  secao: string;
  slug: string;
  nome: string;
  ordem: number;
  multiplo: boolean;
  obrigatorio: boolean;
  validade_dias: number | null;
  aviso_etapa: string | null;
  aviso_agora: boolean;
  alerta_ativo: boolean;
  situacao: "faltando" | "enviado" | "vencido";
  vence_em: string | null;
  tem_arquivo: boolean;
  origem: "upload" | "marcado" | "link_drive" | null;
  marcado_por_nome: string | null;
  marcado_em: string | null;
  sem_data: boolean;
  exigido_primeira_medicao: boolean;
  lembrete_semanal: boolean;
  ultimo_lembrete: string | null;
  proximo_lembrete: string | null;
}

// O que falta ao entrar numa etapa (fn_docs_faltantes)
export interface DocFaltante {
  tipo_id: number;
  nome: string;
  secao: string;
  situacao: "faltando" | "vencido";
  vence_em: string | null;
  aviso_etapa: string | null;
}

// Linha da lista de pendências (vw_docs_pendencias_obras / vw_docs_pendencias_leads)
export interface PendenciaDoc {
  workspace_id: string;
  obra_id?: string;
  lead_id?: string;
  cliente: string;
  etapa: string;
  tipo_id: number;
  secao: string;
  nome: string;
  situacao: "faltando" | "vencido";
  vence_em: string | null;
  aviso_etapa: string | null;
  alerta_ativo: boolean;
  lembrete_semanal?: boolean;
  proximo_lembrete?: string | null;
}

// ─── Domínio: Histórico ───────────────────────────────────────────────────────
export type TipoHistorico = "lead" | "comercial" | "obras" | "documento" | "medicao" | "sistema" | "servico_tecnico";

export interface Historico {
  id: string;
  lead_id: string | null;
  obra_id: string | null;
  servico_id: string | null;
  tipo: TipoHistorico;
  acao: string;
  usuario_id: string | null;
  usuario_nome: string;
  setor: string | null;
  etapa: string | null;
  workspace_id?: string | null;
  created_at: string;
}

// ─── Domínio: Notificações ────────────────────────────────────────────────────
export type TipoNotificacao = "critico" | "alerta" | "info";
export type SetorNotificacao = "comercial" | "obras" | "financeiro" | "servicos-tecnicos";

export interface Notificacao {
  id: number;
  tipo: TipoNotificacao;
  setor: SetorNotificacao;
  titulo: string;
  mensagem: string;
  acao?: string;
  // Link de ação (ex: abrir a obra na aba certa do Financeiro/Obras).
  href?: string;
  dias?: number;
  horas?: number;
  prazo?: number;
  unidade?: "h" | "du" | "d";
}

// ─── Domínio: Configuração ────────────────────────────────────────────────────
export interface ConfigPrazos {
  analise_credito_horas: number;
  analise_credito_alerta_horas: number;
  documentacao_alerta_dias: number;
  documentacao_critico_dias: number;
  projeto_arquitetonico_dias: number;
  projeto_arquitetonico_alerta: number;
  projeto_complementar_dias: number;
  projeto_complementar_alerta: number;
  solicitacao_eng_alerta_dias: number;
  vistoria_eng_caixa_dias: number;
  laudo_eng_caixa_dias: number;
  laudo_apos_solicitada_dias: number;
  conformidade_dias: number;
  conformidade_alerta_dias: number;
  contrato_apos_conforme_dias: number;
  pls_intervalo_dias: number;
  pls_alerta_dias: number;
  pagamento_apos_laudo_dias: number;
  pagamento_apos_laudo_alerta: number;
  pagamento_dias_uteis: number;
  pagamento_alerta_dias_uteis: number;
  recebimento_pendente_alerta_dias: number;
  recebimento_pendente_critico_dias: number;
  obra_sem_movimentacao_dias: number;
  caixa_minimo: number | null;
  servico_sem_movimentacao_dias: number;
}

// ─── Domínio: Metas de Dashboard ──────────────────────────────────────────────
export type IndicadorMeta =
  | "comercial_oportunidades"
  | "comercial_valor_potencial"
  | "comercial_taxa_conversao"
  | "obras_ativas"
  | "obras_valor_liberado_caixa"
  | "financeiro_receita_total";

export interface MetaDashboard {
  id: string;
  workspace_id?: string | null;
  indicador: IndicadorMeta;
  periodo: string; // "YYYY-MM"
  valor_meta: number;
  created_at: string;
  updated_at: string;
}

// ─── Domínio: Integrações ─────────────────────────────────────────────────────
export type CodigoIntegracao =
  | "whatsapp"
  | "google_drive"
  | "google_agenda"
  | "ia"
  | "open_finance"
  | "importacao_externa";

export type StatusIntegracao = "nao_conectado" | "conectado" | "erro";
export type TipoAcessoIntegracao = "essential" | "premium";

export interface Plano {
  id: string;
  codigo: string;
  nome: string;
}

export interface Integracao {
  id: string;
  codigo: CodigoIntegracao;
  nome: string;
  descricao: string | null;
  ativo: boolean;
  provider: string | null;
  categoria: string | null;
  tipo_acesso: TipoAcessoIntegracao;
}

// Visão já resolvida: integração + se o plano do workspace libera + estado de conexão.
export interface IntegracaoComStatus extends Integracao {
  disponivelNoPlano: boolean;
  status: StatusIntegracao;
  temProvider: boolean; // tem implementação real registrada (Sprint 11.1)? se não, botão "Conectar" fica desabilitado.
  lastSync: string | null;
}

// Resumo das medições da obra (vw_obra_medicao_resumo)
export interface ResumoMedicaoObra {
  obra_id: string;
  pct_liberado_acum: number;
  saldo_a_medir: number;
  qtd_medicoes: number;
  valor_liberado_total: number;
  repassado_total: number;
  a_receber_total: number;
}

// ─── M06: plano de recebimento dos recursos próprios e cronograma calculado no banco ─────────────
export type StatusParcela = "paga" | "parcial" | "atrasada" | "a_vencer";

export interface ParcelaPlano {
  parcela_id: number;
  obra_id: string;
  numero: number;
  tipo: "entrada" | "parcela";
  vencimento: string;
  valor: number;
  pago: number;
  saldo: number;
  status: StatusParcela;
  dias_atraso: number;
  com_pagamento_parcial: boolean;
}

export interface ResumoParcelas {
  obra_id: string;
  recursos_proprios: number | null;
  qtd_parcelas: number;
  soma_parcelas: number;
  diferenca_plano: number | null;
  recebido_cliente: number;
  a_receber_cliente: number | null;
  qtd_atrasadas: number;
  valor_atrasado: number;
  proximo_vencimento: string | null;
}

export interface CronogramaLinha {
  obra_id: string;
  mes_idx: number;
  mes_ref: string | null;
  so_recebe: boolean;
  pct_mes: number;
  pct_acumulado: number;
  entrada_caixa_prevista: number | null;
  entrada_terreno_prevista: number;
  entrada_cliente_prevista: number;
  entrada_prevista: number | null;
  saida_obra_prevista: number | null;
  saida_repasse_lote_prevista: number;
  saida_prevista: number | null;
  saldo_mes: number | null;
  saldo_acumulado: number | null;
}

export interface CronogramaResumo {
  obra_id: string;
  valor_venda: number | null;
  soma_fontes: number | null;
  diferenca_venda: number | null;
  venda_falta_preencher: string[];
  lote_da_concretize: boolean;
  valor_lote: number | null;
  valor_pago_dono_lote: number | null;
  lote_efetivo: number;
  lote_pago_nao_informado: boolean;
  base_lucro: number;
  lucro_vazio: boolean;
  lucro_previsto: number;
  custo_maximo: number;
  soma_incidencias: number;
  composicao_vazia: boolean;
  custo_orcado: number | null;
  atraso: number;
  modo: "linear" | "s" | "manual";
  qtd_meses: number;
  ref_inicio: string | null;
  origem: "assinatura" | "execucao" | null;
  valor_execucao: number | null;
  execucao_faltando: string[];
  entrada_terreno: number | null;
  repasse_dono_lote: number | null;
  data_repasse_dono_lote: string | null;
  repasse_dono_lote_pago: number;
  a_pagar_dono_lote: number | null;
  repasse_sem_mes: boolean;
  repasse_sem_calendario: boolean;
  recursos_proprios: number | null;
  qtd_parcelas: number;
  soma_parcelas: number;
  parcelas_sem_calendario: boolean;
  terreno_sem_calendario: boolean;
  soma_pct_meses: number | null;
  capital_giro: number | null;
  mes_apertado_idx: number | null;
  mes_apertado_ref: string | null;
  // Lucro da obra: saldo final de caixa sem o que a grade recebeu pelo lote (migration 076)
  lucro_fim: number | null;
  data_assinatura_invalida: boolean;
  saldo_final_caixa?: number | null;
  lote_recuperado_na_grade?: number;
}
