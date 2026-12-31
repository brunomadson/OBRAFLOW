export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[];

// GERADO por gen-types.mjs a partir do esquema real do Supabase. Não editar à mão.
// Restrições CHECK (ex.: status) aparecem como string; as uniões estreitas ficam em app.types.ts.

export type Database = {
  public: {
    Tables: {
      cargos: {
        Row: {
          id: string;
          workspace_id: string;
          nome: string;
          sistema: boolean;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          workspace_id: string;
          nome: string;
          sistema?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          workspace_id?: string;
          nome?: string;
          sistema?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "cargos_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      catalogo_servicos: {
        Row: {
          id: string;
          workspace_id: string | null;
          nome: string;
          categoria: string | null;
          descricao: string | null;
          ativo: boolean;
          created_at: string;
          updated_at: string;
          tarefas_padrao: Json;
          fases_execucao: Json;
          categoria_id: string | null;
          template_padrao_id: string | null;
        };
        Insert: {
          id?: string;
          workspace_id?: string | null;
          nome: string;
          categoria?: string | null;
          descricao?: string | null;
          ativo?: boolean;
          created_at?: string;
          updated_at?: string;
          tarefas_padrao: Json;
          fases_execucao: Json;
          categoria_id?: string | null;
          template_padrao_id?: string | null;
        };
        Update: {
          id?: string;
          workspace_id?: string | null;
          nome?: string;
          categoria?: string | null;
          descricao?: string | null;
          ativo?: boolean;
          created_at?: string;
          updated_at?: string;
          tarefas_padrao?: Json;
          fases_execucao?: Json;
          categoria_id?: string | null;
          template_padrao_id?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "catalogo_servicos_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "catalogo_servicos_categoria_id_fkey";
            columns: ["categoria_id"];
            isOneToOne: false;
            referencedRelation: "categorias_servico";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "catalogo_servicos_template_padrao_id_fkey";
            columns: ["template_padrao_id"];
            isOneToOne: false;
            referencedRelation: "templates_servico";
            referencedColumns: ["id"];
          },
        ];
      };
      categorias: {
        Row: {
          id: number;
          workspace_id: string;
          nome: string;
          tipo: string;
          grupo_dre: string;
          grupo_legado: string | null;
          cor: string | null;
          pendente: boolean;
          ativo: boolean;
          ordem: number;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id: number;
          workspace_id: string;
          nome: string;
          tipo: string;
          grupo_dre: string;
          grupo_legado?: string | null;
          cor?: string | null;
          pendente?: boolean;
          ativo?: boolean;
          ordem?: number;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: number;
          workspace_id?: string;
          nome?: string;
          tipo?: string;
          grupo_dre?: string;
          grupo_legado?: string | null;
          cor?: string | null;
          pendente?: boolean;
          ativo?: boolean;
          ordem?: number;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "categorias_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      categorias_servico: {
        Row: {
          id: string;
          workspace_id: string | null;
          nome: string;
          ordem: number;
          ativo: boolean;
          created_at: string;
        };
        Insert: {
          id?: string;
          workspace_id?: string | null;
          nome: string;
          ordem?: number;
          ativo?: boolean;
          created_at?: string;
        };
        Update: {
          id?: string;
          workspace_id?: string | null;
          nome?: string;
          ordem?: number;
          ativo?: boolean;
          created_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "categorias_servico_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      cidades: {
        Row: {
          id: string;
          nome: string;
          ativo: boolean | null;
          created_at: string | null;
          workspace_id: string | null;
        };
        Insert: {
          id?: string;
          nome: string;
          ativo?: boolean | null;
          created_at?: string | null;
          workspace_id?: string | null;
        };
        Update: {
          id?: string;
          nome?: string;
          ativo?: boolean | null;
          created_at?: string | null;
          workspace_id?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "cidades_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      clientes: {
        Row: {
          id: string;
          workspace_id: string | null;
          nome: string;
          cpf_cnpj: string | null;
          telefone: string | null;
          email: string | null;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          workspace_id?: string | null;
          nome: string;
          cpf_cnpj?: string | null;
          telefone?: string | null;
          email?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          workspace_id?: string | null;
          nome?: string;
          cpf_cnpj?: string | null;
          telefone?: string | null;
          email?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "clientes_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      config: {
        Row: {
          id: string;
          created_at: string;
          updated_at: string;
          workspace_id: string | null;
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
          servico_sem_movimentacao_dias: number;
          recebimento_pendente_alerta_dias: number;
          recebimento_pendente_critico_dias: number;
          obra_sem_movimentacao_dias: number;
          caixa_minimo: number | null;
        };
        Insert: {
          id?: string;
          created_at?: string;
          updated_at?: string;
          workspace_id?: string | null;
          analise_credito_horas?: number;
          analise_credito_alerta_horas?: number;
          documentacao_alerta_dias?: number;
          documentacao_critico_dias?: number;
          projeto_arquitetonico_dias?: number;
          projeto_arquitetonico_alerta?: number;
          projeto_complementar_dias?: number;
          projeto_complementar_alerta?: number;
          solicitacao_eng_alerta_dias?: number;
          vistoria_eng_caixa_dias?: number;
          laudo_eng_caixa_dias?: number;
          laudo_apos_solicitada_dias?: number;
          conformidade_dias?: number;
          conformidade_alerta_dias?: number;
          contrato_apos_conforme_dias?: number;
          pls_intervalo_dias?: number;
          pls_alerta_dias?: number;
          pagamento_apos_laudo_dias?: number;
          pagamento_apos_laudo_alerta?: number;
          pagamento_dias_uteis?: number;
          pagamento_alerta_dias_uteis?: number;
          servico_sem_movimentacao_dias?: number;
          recebimento_pendente_alerta_dias?: number;
          recebimento_pendente_critico_dias?: number;
          obra_sem_movimentacao_dias?: number;
          caixa_minimo?: number | null;
        };
        Update: {
          id?: string;
          created_at?: string;
          updated_at?: string;
          workspace_id?: string | null;
          analise_credito_horas?: number;
          analise_credito_alerta_horas?: number;
          documentacao_alerta_dias?: number;
          documentacao_critico_dias?: number;
          projeto_arquitetonico_dias?: number;
          projeto_arquitetonico_alerta?: number;
          projeto_complementar_dias?: number;
          projeto_complementar_alerta?: number;
          solicitacao_eng_alerta_dias?: number;
          vistoria_eng_caixa_dias?: number;
          laudo_eng_caixa_dias?: number;
          laudo_apos_solicitada_dias?: number;
          conformidade_dias?: number;
          conformidade_alerta_dias?: number;
          contrato_apos_conforme_dias?: number;
          pls_intervalo_dias?: number;
          pls_alerta_dias?: number;
          pagamento_apos_laudo_dias?: number;
          pagamento_apos_laudo_alerta?: number;
          pagamento_dias_uteis?: number;
          pagamento_alerta_dias_uteis?: number;
          servico_sem_movimentacao_dias?: number;
          recebimento_pendente_alerta_dias?: number;
          recebimento_pendente_critico_dias?: number;
          obra_sem_movimentacao_dias?: number;
          caixa_minimo?: number | null;
        };
        Relationships: [
          {
            foreignKeyName: "config_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      configuracoes: {
        Row: {
          workspace_id: string;
          chave: string;
          valor: number | null;
          descricao: string | null;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          workspace_id: string;
          chave: string;
          valor?: number | null;
          descricao?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          workspace_id?: string;
          chave?: string;
          valor?: number | null;
          descricao?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "configuracoes_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      contas_bancarias: {
        Row: {
          id: string;
          workspace_id: string | null;
          nome: string;
          ativo: boolean;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          workspace_id?: string | null;
          nome: string;
          ativo?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          workspace_id?: string | null;
          nome?: string;
          ativo?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "contas_bancarias_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      correspondentes: {
        Row: {
          id: string;
          nome: string;
          contato: string | null;
          banco: string | null;
          ativo: boolean;
          obs: string | null;
          created_at: string;
          agencia: string | null;
          email: string | null;
          cidade: string | null;
          workspace_id: string | null;
        };
        Insert: {
          id?: string;
          nome: string;
          contato?: string | null;
          banco?: string | null;
          ativo?: boolean;
          obs?: string | null;
          created_at?: string;
          agencia?: string | null;
          email?: string | null;
          cidade?: string | null;
          workspace_id?: string | null;
        };
        Update: {
          id?: string;
          nome?: string;
          contato?: string | null;
          banco?: string | null;
          ativo?: boolean;
          obs?: string | null;
          created_at?: string;
          agencia?: string | null;
          email?: string | null;
          cidade?: string | null;
          workspace_id?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "correspondentes_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      corretores: {
        Row: {
          id: string;
          nome: string;
          telefone: string | null;
          email: string | null;
          ativo: boolean | null;
          created_at: string | null;
          workspace_id: string | null;
        };
        Insert: {
          id?: string;
          nome: string;
          telefone?: string | null;
          email?: string | null;
          ativo?: boolean | null;
          created_at?: string | null;
          workspace_id?: string | null;
        };
        Update: {
          id?: string;
          nome?: string;
          telefone?: string | null;
          email?: string | null;
          ativo?: boolean | null;
          created_at?: string | null;
          workspace_id?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "corretores_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      document_storage_sync: {
        Row: {
          id: string;
          workspace_id: string;
          documento_id: string;
          provider: string;
          external_file_id: string | null;
          external_folder_id: string | null;
          external_url: string | null;
          nome_original: string | null;
          nome_padronizado: string | null;
          sync_status: string;
          ultima_sincronizacao: string | null;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          workspace_id: string;
          documento_id: string;
          provider: string;
          external_file_id?: string | null;
          external_folder_id?: string | null;
          external_url?: string | null;
          nome_original?: string | null;
          nome_padronizado?: string | null;
          sync_status?: string;
          ultima_sincronizacao?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          workspace_id?: string;
          documento_id?: string;
          provider?: string;
          external_file_id?: string | null;
          external_folder_id?: string | null;
          external_url?: string | null;
          nome_original?: string | null;
          nome_padronizado?: string | null;
          sync_status?: string;
          ultima_sincronizacao?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "document_storage_sync_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "document_storage_sync_documento_id_fkey";
            columns: ["documento_id"];
            isOneToOne: false;
            referencedRelation: "documentos";
            referencedColumns: ["id"];
          },
        ];
      };
      documento_grupos: {
        Row: {
          workspace_id: string;
          slug: string;
          nome: string;
          ordem: number;
          aparece_na_etapa_obra: string | null;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          workspace_id: string;
          slug: string;
          nome: string;
          ordem: number;
          aparece_na_etapa_obra?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          workspace_id?: string;
          slug?: string;
          nome?: string;
          ordem?: number;
          aparece_na_etapa_obra?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "documento_grupos_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      documento_tipos: {
        Row: {
          id: number;
          workspace_id: string;
          grupo_slug: string;
          secao: string;
          slug: string;
          nome: string;
          ordem: number;
          multiplo: boolean;
          condicao: string | null;
          somente_municipios: (string)[] | null;
          obrigatorio: boolean;
          validade_dias: number | null;
          aviso_etapa_lead: string | null;
          aviso_etapa_obra: string | null;
          aviso_prazo_dias: number | null;
          exigido_primeira_medicao: boolean;
          ativo: boolean;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id: number;
          workspace_id: string;
          grupo_slug: string;
          secao: string;
          slug: string;
          nome: string;
          ordem?: number;
          multiplo?: boolean;
          condicao?: string | null;
          somente_municipios?: (string)[] | null;
          obrigatorio?: boolean;
          validade_dias?: number | null;
          aviso_etapa_lead?: string | null;
          aviso_etapa_obra?: string | null;
          aviso_prazo_dias?: number | null;
          exigido_primeira_medicao?: boolean;
          ativo?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: number;
          workspace_id?: string;
          grupo_slug?: string;
          secao?: string;
          slug?: string;
          nome?: string;
          ordem?: number;
          multiplo?: boolean;
          condicao?: string | null;
          somente_municipios?: (string)[] | null;
          obrigatorio?: boolean;
          validade_dias?: number | null;
          aviso_etapa_lead?: string | null;
          aviso_etapa_obra?: string | null;
          aviso_prazo_dias?: number | null;
          exigido_primeira_medicao?: boolean;
          ativo?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "documento_tipos_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      documentos: {
        Row: {
          id: string;
          lead_id: string | null;
          obra_id: string | null;
          secao: string;
          tipo_doc: string;
          nome_arquivo: string;
          tamanho_bytes: number | null;
          mime_type: string | null;
          storage_path: string;
          created_at: string;
          usuario_id: string | null;
          ativo: boolean | null;
          workspace_id: string | null;
          servico_id: string | null;
          tipo_id: number | null;
          emitido_em: string | null;
          vence_em: string | null;
          origem: string;
          marcado_por: string | null;
          marcado_em: string | null;
          link_externo: string | null;
        };
        Insert: {
          id?: string;
          lead_id?: string | null;
          obra_id?: string | null;
          secao: string;
          tipo_doc: string;
          nome_arquivo: string;
          tamanho_bytes?: number | null;
          mime_type?: string | null;
          storage_path: string;
          created_at?: string;
          usuario_id?: string | null;
          ativo?: boolean | null;
          workspace_id?: string | null;
          servico_id?: string | null;
          tipo_id?: number | null;
          emitido_em?: string | null;
          vence_em?: string | null;
          origem?: string;
          marcado_por?: string | null;
          marcado_em?: string | null;
          link_externo?: string | null;
        };
        Update: {
          id?: string;
          lead_id?: string | null;
          obra_id?: string | null;
          secao?: string;
          tipo_doc?: string;
          nome_arquivo?: string;
          tamanho_bytes?: number | null;
          mime_type?: string | null;
          storage_path?: string;
          created_at?: string;
          usuario_id?: string | null;
          ativo?: boolean | null;
          workspace_id?: string | null;
          servico_id?: string | null;
          tipo_id?: number | null;
          emitido_em?: string | null;
          vence_em?: string | null;
          origem?: string;
          marcado_por?: string | null;
          marcado_em?: string | null;
          link_externo?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "documentos_lead_id_fkey";
            columns: ["lead_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "documentos_obra_id_fkey";
            columns: ["obra_id"];
            isOneToOne: false;
            referencedRelation: "obras";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "documentos_usuario_id_fkey";
            columns: ["usuario_id"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "documentos_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "documentos_servico_id_fkey";
            columns: ["servico_id"];
            isOneToOne: false;
            referencedRelation: "servicos";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "documentos_tipo_id_fkey";
            columns: ["tipo_id"];
            isOneToOne: false;
            referencedRelation: "documento_tipos";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "documentos_marcado_por_fkey";
            columns: ["marcado_por"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
        ];
      };
      entity_storage_folders: {
        Row: {
          id: string;
          workspace_id: string;
          provider: string;
          chave: string;
          external_folder_id: string;
          nome_pasta: string;
          entidade_tipo: string | null;
          entidade_id: string | null;
          created_at: string;
        };
        Insert: {
          id?: string;
          workspace_id: string;
          provider: string;
          chave: string;
          external_folder_id: string;
          nome_pasta: string;
          entidade_tipo?: string | null;
          entidade_id?: string | null;
          created_at?: string;
        };
        Update: {
          id?: string;
          workspace_id?: string;
          provider?: string;
          chave?: string;
          external_folder_id?: string;
          nome_pasta?: string;
          entidade_tipo?: string | null;
          entidade_id?: string | null;
          created_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "entity_storage_folders_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      etapas_comerciais: {
        Row: {
          workspace_id: string;
          slug: string;
          nome: string;
          ordem: number;
          opcional: boolean;
          tipo: string;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          workspace_id: string;
          slug: string;
          nome: string;
          ordem: number;
          opcional?: boolean;
          tipo: string;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          workspace_id?: string;
          slug?: string;
          nome?: string;
          ordem?: number;
          opcional?: boolean;
          tipo?: string;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "etapas_comerciais_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      etapas_obra: {
        Row: {
          workspace_id: string;
          slug: string;
          nome: string;
          ordem: number;
          meta_dias: number | null;
          etapa_final: boolean;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          workspace_id: string;
          slug: string;
          nome: string;
          ordem: number;
          meta_dias?: number | null;
          etapa_final?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          workspace_id?: string;
          slug?: string;
          nome?: string;
          ordem?: number;
          meta_dias?: number | null;
          etapa_final?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "etapas_obra_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      historico: {
        Row: {
          id: string;
          lead_id: string | null;
          obra_id: string | null;
          tipo: string;
          acao: string;
          usuario_id: string | null;
          usuario_nome: string;
          setor: string | null;
          etapa: string | null;
          created_at: string;
          workspace_id: string | null;
          servico_id: string | null;
        };
        Insert: {
          id?: string;
          lead_id?: string | null;
          obra_id?: string | null;
          tipo: string;
          acao: string;
          usuario_id?: string | null;
          usuario_nome?: string;
          setor?: string | null;
          etapa?: string | null;
          created_at?: string;
          workspace_id?: string | null;
          servico_id?: string | null;
        };
        Update: {
          id?: string;
          lead_id?: string | null;
          obra_id?: string | null;
          tipo?: string;
          acao?: string;
          usuario_id?: string | null;
          usuario_nome?: string;
          setor?: string | null;
          etapa?: string | null;
          created_at?: string;
          workspace_id?: string | null;
          servico_id?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "historico_lead_id_fkey";
            columns: ["lead_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "historico_obra_id_fkey";
            columns: ["obra_id"];
            isOneToOne: false;
            referencedRelation: "obras";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "historico_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "historico_servico_id_fkey";
            columns: ["servico_id"];
            isOneToOne: false;
            referencedRelation: "servicos";
            referencedColumns: ["id"];
          },
        ];
      };
      indicadores: {
        Row: {
          id: string;
          workspace_id: string | null;
          nome: string;
          telefone: string | null;
          email: string | null;
          tipo: string | null;
          ativo: boolean;
          created_at: string;
        };
        Insert: {
          id?: string;
          workspace_id?: string | null;
          nome: string;
          telefone?: string | null;
          email?: string | null;
          tipo?: string | null;
          ativo?: boolean;
          created_at?: string;
        };
        Update: {
          id?: string;
          workspace_id?: string | null;
          nome?: string;
          telefone?: string | null;
          email?: string | null;
          tipo?: string | null;
          ativo?: boolean;
          created_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "indicadores_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      integracoes: {
        Row: {
          id: string;
          codigo: string;
          nome: string;
          descricao: string | null;
          ativo: boolean;
          created_at: string;
          provider: string | null;
          categoria: string | null;
          tipo_acesso: string;
        };
        Insert: {
          id?: string;
          codigo: string;
          nome: string;
          descricao?: string | null;
          ativo?: boolean;
          created_at?: string;
          provider?: string | null;
          categoria?: string | null;
          tipo_acesso?: string;
        };
        Update: {
          id?: string;
          codigo?: string;
          nome?: string;
          descricao?: string | null;
          ativo?: boolean;
          created_at?: string;
          provider?: string | null;
          categoria?: string | null;
          tipo_acesso?: string;
        };
        Relationships: [
        ];
      };
      lancamento_obras: {
        Row: {
          id: number;
          workspace_id: string;
          lancamento_id: string;
          obra_id: string | null;
          percentual: number;
          valor: number;
          created_at: string;
        };
        Insert: {
          id: number;
          workspace_id: string;
          lancamento_id: string;
          obra_id?: string | null;
          percentual: number;
          valor: number;
          created_at?: string;
        };
        Update: {
          id?: number;
          workspace_id?: string;
          lancamento_id?: string;
          obra_id?: string | null;
          percentual?: number;
          valor?: number;
          created_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "lancamento_obras_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "lancamento_obras_lancamento_id_fkey";
            columns: ["lancamento_id"];
            isOneToOne: false;
            referencedRelation: "lancamentos";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "lancamento_obras_obra_id_fkey";
            columns: ["obra_id"];
            isOneToOne: false;
            referencedRelation: "obras";
            referencedColumns: ["id"];
          },
        ];
      };
      lancamentos: {
        Row: {
          id: string;
          descricao: string;
          valor: number;
          tipo: string;
          data: string;
          obs: string | null;
          obra_id: string | null;
          user_id: string | null;
          created_at: string;
          grupo: string | null;
          data_vencimento: string | null;
          data_confirmacao: string | null;
          forma_pagamento: string | null;
          status_pagamento: string | null;
          parcela_num: number | null;
          parcela_total: number | null;
          categoria: string | null;
          workspace_id: string | null;
          conta_bancaria_id: string | null;
          servico_id: string | null;
          categoria_id: number | null;
          data_competencia: string | null;
          data_pagamento: string | null;
          rateio_modo: string;
          origem: string;
          origem_id: string | null;
          parcelamento_id: string | null;
        };
        Insert: {
          id?: string;
          descricao: string;
          valor: number;
          tipo: string;
          data: string;
          obs?: string | null;
          obra_id?: string | null;
          user_id?: string | null;
          created_at?: string;
          grupo?: string | null;
          data_vencimento?: string | null;
          data_confirmacao?: string | null;
          forma_pagamento?: string | null;
          status_pagamento?: string | null;
          parcela_num?: number | null;
          parcela_total?: number | null;
          categoria?: string | null;
          workspace_id?: string | null;
          conta_bancaria_id?: string | null;
          servico_id?: string | null;
          categoria_id?: number | null;
          data_competencia?: string | null;
          data_pagamento?: string | null;
          rateio_modo?: string;
          origem?: string;
          origem_id?: string | null;
          parcelamento_id?: string | null;
        };
        Update: {
          id?: string;
          descricao?: string;
          valor?: number;
          tipo?: string;
          data?: string;
          obs?: string | null;
          obra_id?: string | null;
          user_id?: string | null;
          created_at?: string;
          grupo?: string | null;
          data_vencimento?: string | null;
          data_confirmacao?: string | null;
          forma_pagamento?: string | null;
          status_pagamento?: string | null;
          parcela_num?: number | null;
          parcela_total?: number | null;
          categoria?: string | null;
          workspace_id?: string | null;
          conta_bancaria_id?: string | null;
          servico_id?: string | null;
          categoria_id?: number | null;
          data_competencia?: string | null;
          data_pagamento?: string | null;
          rateio_modo?: string;
          origem?: string;
          origem_id?: string | null;
          parcelamento_id?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "lancamentos_obra_id_fkey";
            columns: ["obra_id"];
            isOneToOne: false;
            referencedRelation: "obras";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "lancamentos_user_id_fkey";
            columns: ["user_id"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "lancamentos_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "lancamentos_conta_bancaria_id_fkey";
            columns: ["conta_bancaria_id"];
            isOneToOne: false;
            referencedRelation: "contas_bancarias";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "lancamentos_servico_id_fkey";
            columns: ["servico_id"];
            isOneToOne: false;
            referencedRelation: "servicos";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "lancamentos_categoria_id_fkey";
            columns: ["categoria_id"];
            isOneToOne: false;
            referencedRelation: "categorias";
            referencedColumns: ["id"];
          },
        ];
      };
      lead_log: {
        Row: {
          id: string;
          lead_id: string;
          etapa: string;
          obs: string | null;
          user_id: string | null;
          created_at: string;
          dados_extras: Json | null;
        };
        Insert: {
          id?: string;
          lead_id: string;
          etapa: string;
          obs?: string | null;
          user_id?: string | null;
          created_at?: string;
          dados_extras?: Json | null;
        };
        Update: {
          id?: string;
          lead_id?: string;
          etapa?: string;
          obs?: string | null;
          user_id?: string | null;
          created_at?: string;
          dados_extras?: Json | null;
        };
        Relationships: [
          {
            foreignKeyName: "lead_log_lead_id_fkey";
            columns: ["lead_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "lead_log_user_id_fkey";
            columns: ["user_id"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
        ];
      };
      leads: {
        Row: {
          id: string;
          nome: string;
          cpf: string | null;
          telefone: string | null;
          cidade: string | null;
          origem: string | null;
          tipo_renda: string | null;
          modalidade: string | null;
          renda_bruta: number | null;
          valor_caixa: number | null;
          valor_venda: number | null;
          valor_subsidio: number | null;
          com_conjuge: boolean | null;
          dependente: boolean | null;
          fgts_3anos: boolean | null;
          etapa: string;
          obs: string | null;
          pls: string | null;
          data_contato: string | null;
          data_reuniao: string | null;
          local_reuniao: string | null;
          data_analise: string | null;
          correspondente_id: string | null;
          responsavel_id: string | null;
          created_at: string;
          updated_at: string;
          email: string | null;
          nascimento: string | null;
          indicado_por: string | null;
          corretor: string | null;
          tamanho_imovel: string | null;
          com_muro: string | null;
          valor_lote: number | null;
          valor_financiamento: number | null;
          origem_recurso: string | null;
          enviado_para_obras: boolean | null;
          data_envio_obras: string | null;
          corretor_id: string | null;
          workspace_id: string | null;
          recursos_proprios: number | null;
          cliente_id: string | null;
          pausada: boolean;
          pausada_desde: string | null;
          motivo_pausa_id: number | null;
          detalhe_pausa: string | null;
          previsao_retomada: string | null;
          encerrada: boolean;
          encerrada_em: string | null;
          encerramento_tipo: string | null;
          motivo_encerramento_id: number | null;
          detalhe_encerramento: string | null;
          lembrar_em: string | null;
          etapa_guardada: string | null;
          reativada_em: string | null;
          reativado_lead_id: string | null;
          lead_anterior_id: string | null;
          obra_anterior_id: string | null;
        };
        Insert: {
          id?: string;
          nome: string;
          cpf?: string | null;
          telefone?: string | null;
          cidade?: string | null;
          origem?: string | null;
          tipo_renda?: string | null;
          modalidade?: string | null;
          renda_bruta?: number | null;
          valor_caixa?: number | null;
          valor_venda?: number | null;
          valor_subsidio?: number | null;
          com_conjuge?: boolean | null;
          dependente?: boolean | null;
          fgts_3anos?: boolean | null;
          etapa?: string;
          obs?: string | null;
          pls?: string | null;
          data_contato?: string | null;
          data_reuniao?: string | null;
          local_reuniao?: string | null;
          data_analise?: string | null;
          correspondente_id?: string | null;
          responsavel_id?: string | null;
          created_at?: string;
          updated_at?: string;
          email?: string | null;
          nascimento?: string | null;
          indicado_por?: string | null;
          corretor?: string | null;
          tamanho_imovel?: string | null;
          com_muro?: string | null;
          valor_lote?: number | null;
          valor_financiamento?: number | null;
          origem_recurso?: string | null;
          enviado_para_obras?: boolean | null;
          data_envio_obras?: string | null;
          corretor_id?: string | null;
          workspace_id?: string | null;
          recursos_proprios?: number | null;
          cliente_id?: string | null;
          pausada?: boolean;
          pausada_desde?: string | null;
          motivo_pausa_id?: number | null;
          detalhe_pausa?: string | null;
          previsao_retomada?: string | null;
          encerrada?: boolean;
          encerrada_em?: string | null;
          encerramento_tipo?: string | null;
          motivo_encerramento_id?: number | null;
          detalhe_encerramento?: string | null;
          lembrar_em?: string | null;
          etapa_guardada?: string | null;
          reativada_em?: string | null;
          reativado_lead_id?: string | null;
          lead_anterior_id?: string | null;
          obra_anterior_id?: string | null;
        };
        Update: {
          id?: string;
          nome?: string;
          cpf?: string | null;
          telefone?: string | null;
          cidade?: string | null;
          origem?: string | null;
          tipo_renda?: string | null;
          modalidade?: string | null;
          renda_bruta?: number | null;
          valor_caixa?: number | null;
          valor_venda?: number | null;
          valor_subsidio?: number | null;
          com_conjuge?: boolean | null;
          dependente?: boolean | null;
          fgts_3anos?: boolean | null;
          etapa?: string;
          obs?: string | null;
          pls?: string | null;
          data_contato?: string | null;
          data_reuniao?: string | null;
          local_reuniao?: string | null;
          data_analise?: string | null;
          correspondente_id?: string | null;
          responsavel_id?: string | null;
          created_at?: string;
          updated_at?: string;
          email?: string | null;
          nascimento?: string | null;
          indicado_por?: string | null;
          corretor?: string | null;
          tamanho_imovel?: string | null;
          com_muro?: string | null;
          valor_lote?: number | null;
          valor_financiamento?: number | null;
          origem_recurso?: string | null;
          enviado_para_obras?: boolean | null;
          data_envio_obras?: string | null;
          corretor_id?: string | null;
          workspace_id?: string | null;
          recursos_proprios?: number | null;
          cliente_id?: string | null;
          pausada?: boolean;
          pausada_desde?: string | null;
          motivo_pausa_id?: number | null;
          detalhe_pausa?: string | null;
          previsao_retomada?: string | null;
          encerrada?: boolean;
          encerrada_em?: string | null;
          encerramento_tipo?: string | null;
          motivo_encerramento_id?: number | null;
          detalhe_encerramento?: string | null;
          lembrar_em?: string | null;
          etapa_guardada?: string | null;
          reativada_em?: string | null;
          reativado_lead_id?: string | null;
          lead_anterior_id?: string | null;
          obra_anterior_id?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "leads_correspondente_id_fkey";
            columns: ["correspondente_id"];
            isOneToOne: false;
            referencedRelation: "correspondentes";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "leads_responsavel_id_fkey";
            columns: ["responsavel_id"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "leads_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "leads_cliente_id_fkey";
            columns: ["cliente_id"];
            isOneToOne: false;
            referencedRelation: "clientes";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "leads_motivo_pausa_id_fkey";
            columns: ["motivo_pausa_id"];
            isOneToOne: false;
            referencedRelation: "motivos_retorno";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "leads_motivo_encerramento_id_fkey";
            columns: ["motivo_encerramento_id"];
            isOneToOne: false;
            referencedRelation: "motivos_retorno";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "leads_reativado_lead_id_fkey";
            columns: ["reativado_lead_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "leads_lead_anterior_id_fkey";
            columns: ["lead_anterior_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "leads_obra_anterior_id_fkey";
            columns: ["obra_anterior_id"];
            isOneToOne: false;
            referencedRelation: "obras";
            referencedColumns: ["id"];
          },
        ];
      };
      medicao_status_historico: {
        Row: {
          id: number;
          workspace_id: string;
          medicao_id: string;
          de: string | null;
          para: string;
          motivo_id: number | null;
          observacao: string | null;
          usuario_id: string | null;
          em: string;
        };
        Insert: {
          id: number;
          workspace_id: string;
          medicao_id: string;
          de?: string | null;
          para: string;
          motivo_id?: number | null;
          observacao?: string | null;
          usuario_id?: string | null;
          em?: string;
        };
        Update: {
          id?: number;
          workspace_id?: string;
          medicao_id?: string;
          de?: string | null;
          para?: string;
          motivo_id?: number | null;
          observacao?: string | null;
          usuario_id?: string | null;
          em?: string;
        };
        Relationships: [
          {
            foreignKeyName: "medicao_status_historico_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "medicao_status_historico_medicao_id_fkey";
            columns: ["medicao_id"];
            isOneToOne: false;
            referencedRelation: "medicoes";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "medicao_status_historico_motivo_id_fkey";
            columns: ["motivo_id"];
            isOneToOne: false;
            referencedRelation: "motivos_retorno";
            referencedColumns: ["id"];
          },
        ];
      };
      medicoes: {
        Row: {
          id: string;
          obra_id: string;
          numero_medicao: number | null;
          valor: number;
          status: string;
          data_envio: string | null;
          data_vencimento: string | null;
          obs: string | null;
          created_at: string;
          updated_at: string;
          nome: string | null;
          pct_solicitada: number | null;
          pct_liberada: number | null;
          valor_liberado: number | null;
          data_envio_caixa: string | null;
          data_laudo: string | null;
          data_liberacao: string | null;
          historico: Json | null;
          numero_pls: string | null;
          numero_laudo: string | null;
        };
        Insert: {
          id?: string;
          obra_id: string;
          numero_medicao?: number | null;
          valor?: number;
          status?: string;
          data_envio?: string | null;
          data_vencimento?: string | null;
          obs?: string | null;
          created_at?: string;
          updated_at?: string;
          nome?: string | null;
          pct_solicitada?: number | null;
          pct_liberada?: number | null;
          valor_liberado?: number | null;
          data_envio_caixa?: string | null;
          data_laudo?: string | null;
          data_liberacao?: string | null;
          historico?: Json | null;
          numero_pls?: string | null;
          numero_laudo?: string | null;
        };
        Update: {
          id?: string;
          obra_id?: string;
          numero_medicao?: number | null;
          valor?: number;
          status?: string;
          data_envio?: string | null;
          data_vencimento?: string | null;
          obs?: string | null;
          created_at?: string;
          updated_at?: string;
          nome?: string | null;
          pct_solicitada?: number | null;
          pct_liberada?: number | null;
          valor_liberado?: number | null;
          data_envio_caixa?: string | null;
          data_laudo?: string | null;
          data_liberacao?: string | null;
          historico?: Json | null;
          numero_pls?: string | null;
          numero_laudo?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "medicoes_obra_id_fkey";
            columns: ["obra_id"];
            isOneToOne: false;
            referencedRelation: "obras";
            referencedColumns: ["id"];
          },
        ];
      };
      metas_dashboard: {
        Row: {
          id: string;
          workspace_id: string | null;
          indicador: string;
          periodo: string;
          valor_meta: number;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          workspace_id?: string | null;
          indicador: string;
          periodo: string;
          valor_meta?: number;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          workspace_id?: string | null;
          indicador?: string;
          periodo?: string;
          valor_meta?: number;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "metas_dashboard_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      motivos_retorno: {
        Row: {
          id: number;
          workspace_id: string;
          contexto: string;
          nome: string;
          ordem: number;
          ativo: boolean;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id: number;
          workspace_id: string;
          contexto: string;
          nome: string;
          ordem?: number;
          ativo?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: number;
          workspace_id?: string;
          contexto?: string;
          nome?: string;
          ordem?: number;
          ativo?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "motivos_retorno_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      obra_etapa_historico: {
        Row: {
          id: number;
          workspace_id: string;
          obra_id: string;
          etapa: string;
          entrou_em: string;
          saiu_em: string | null;
          direcao: string;
          motivo_id: number | null;
          observacao: string | null;
          usuario_id: string | null;
          created_at: string;
          data_confirmada: boolean;
        };
        Insert: {
          id: number;
          workspace_id: string;
          obra_id: string;
          etapa: string;
          entrou_em?: string;
          saiu_em?: string | null;
          direcao?: string;
          motivo_id?: number | null;
          observacao?: string | null;
          usuario_id?: string | null;
          created_at?: string;
          data_confirmada?: boolean;
        };
        Update: {
          id?: number;
          workspace_id?: string;
          obra_id?: string;
          etapa?: string;
          entrou_em?: string;
          saiu_em?: string | null;
          direcao?: string;
          motivo_id?: number | null;
          observacao?: string | null;
          usuario_id?: string | null;
          created_at?: string;
          data_confirmada?: boolean;
        };
        Relationships: [
          {
            foreignKeyName: "obra_etapa_historico_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "obra_etapa_historico_obra_id_fkey";
            columns: ["obra_id"];
            isOneToOne: false;
            referencedRelation: "obras";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "obra_etapa_historico_motivo_id_fkey";
            columns: ["motivo_id"];
            isOneToOne: false;
            referencedRelation: "motivos_retorno";
            referencedColumns: ["id"];
          },
        ];
      };
      obra_log: {
        Row: {
          id: string;
          obra_id: string;
          etapa: string;
          obs: string | null;
          user_id: string | null;
          created_at: string;
        };
        Insert: {
          id?: string;
          obra_id: string;
          etapa: string;
          obs?: string | null;
          user_id?: string | null;
          created_at?: string;
        };
        Update: {
          id?: string;
          obra_id?: string;
          etapa?: string;
          obs?: string | null;
          user_id?: string | null;
          created_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "obra_log_obra_id_fkey";
            columns: ["obra_id"];
            isOneToOne: false;
            referencedRelation: "obras";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "obra_log_user_id_fkey";
            columns: ["user_id"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
        ];
      };
      obra_pausas: {
        Row: {
          id: number;
          workspace_id: string;
          obra_id: string;
          inicio: string;
          fim: string | null;
          motivo_id: number | null;
          detalhe: string | null;
          previsao_retomada: string | null;
          criado_por: string | null;
          created_at: string;
        };
        Insert: {
          id: number;
          workspace_id: string;
          obra_id: string;
          inicio: string;
          fim?: string | null;
          motivo_id?: number | null;
          detalhe?: string | null;
          previsao_retomada?: string | null;
          criado_por?: string | null;
          created_at?: string;
        };
        Update: {
          id?: number;
          workspace_id?: string;
          obra_id?: string;
          inicio?: string;
          fim?: string | null;
          motivo_id?: number | null;
          detalhe?: string | null;
          previsao_retomada?: string | null;
          criado_por?: string | null;
          created_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "obra_pausas_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "obra_pausas_obra_id_fkey";
            columns: ["obra_id"];
            isOneToOne: false;
            referencedRelation: "obras";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "obra_pausas_motivo_id_fkey";
            columns: ["motivo_id"];
            isOneToOne: false;
            referencedRelation: "motivos_retorno";
            referencedColumns: ["id"];
          },
        ];
      };
      obra_recebimento_parcelas: {
        Row: {
          id: number;
          workspace_id: string;
          obra_id: string;
          tipo: string;
          vencimento: string;
          valor: number;
          created_at: string;
        };
        Insert: {
          id: number;
          workspace_id: string;
          obra_id: string;
          tipo?: string;
          vencimento: string;
          valor: number;
          created_at?: string;
        };
        Update: {
          id?: number;
          workspace_id?: string;
          obra_id?: string;
          tipo?: string;
          vencimento?: string;
          valor?: number;
          created_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "obra_recebimento_parcelas_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "obra_recebimento_parcelas_obra_id_fkey";
            columns: ["obra_id"];
            isOneToOne: false;
            referencedRelation: "obras";
            referencedColumns: ["id"];
          },
        ];
      };
      obras: {
        Row: {
          id: string;
          cliente: string;
          cpf: string | null;
          telefone: string | null;
          cidade: string | null;
          modalidade: string | null;
          engenheiro: string | null;
          pls: string | null;
          renda_bruta: number | null;
          valor_caixa: number | null;
          valor_venda: number | null;
          valor_subsidio: number | null;
          etapa: string;
          obs: string | null;
          data_inicio: string | null;
          prazo_conclusao: string | null;
          correspondente_id: string | null;
          lead_id: string | null;
          responsavel_id: string | null;
          created_at: string;
          updated_at: string;
          projeto: Json | null;
          licencas: Json | null;
          eng_caixa: Json | null;
          conformidade: Json | null;
          nome: string | null;
          email: string | null;
          nascimento: string | null;
          tipo_renda: string | null;
          dependente: boolean | null;
          fgts_3anos: boolean | null;
          com_muro: string | null;
          tamanho_imovel: string | null;
          valor_lote: number | null;
          valor_financiamento: number | null;
          com_conjuge: boolean | null;
          origem: string | null;
          corretor: string | null;
          corretor_id: string | null;
          indicado_por: string | null;
          origem_recurso: string | null;
          data_contato: string | null;
          data_reuniao: string | null;
          endereco: string | null;
          valor_obra: number | null;
          responsavel_comercial_id: string | null;
          anotacoes_comercial: string | null;
          data_assinatura: string | null;
          previsao_termino: string | null;
          progresso: number | null;
          workspace_id: string | null;
          recursos_proprios: number | null;
          lucro_previsto_pct: number | null;
          composicao_custos: Json | null;
          cronograma_financeiro: Json | null;
          cliente_id: string | null;
          pausada: boolean;
          pausada_desde: string | null;
          motivo_pausa_id: number | null;
          detalhe_pausa: string | null;
          previsao_retomada: string | null;
          encerrada: boolean;
          encerrada_em: string | null;
          encerramento_tipo: string | null;
          motivo_encerramento_id: number | null;
          detalhe_encerramento: string | null;
          lembrar_em: string | null;
          etapa_guardada: string | null;
          reativada_em: string | null;
          reativado_lead_id: string | null;
          valor_fgts: number;
          data_entrega: string | null;
          composicao_inconsistente: boolean | null;
          valor_construcao_pci: number | null;
          cronograma_atraso_meses: number;
          cronograma_modo: string;
          lote_da_concretize: boolean;
          valor_pago_dono_lote: number | null;
          data_repasse_dono_lote: string | null;
        };
        Insert: {
          id?: string;
          cliente: string;
          cpf?: string | null;
          telefone?: string | null;
          cidade?: string | null;
          modalidade?: string | null;
          engenheiro?: string | null;
          pls?: string | null;
          renda_bruta?: number | null;
          valor_caixa?: number | null;
          valor_venda?: number | null;
          valor_subsidio?: number | null;
          etapa?: string;
          obs?: string | null;
          data_inicio?: string | null;
          prazo_conclusao?: string | null;
          correspondente_id?: string | null;
          lead_id?: string | null;
          responsavel_id?: string | null;
          created_at?: string;
          updated_at?: string;
          projeto?: Json | null;
          licencas?: Json | null;
          eng_caixa?: Json | null;
          conformidade?: Json | null;
          nome?: string | null;
          email?: string | null;
          nascimento?: string | null;
          tipo_renda?: string | null;
          dependente?: boolean | null;
          fgts_3anos?: boolean | null;
          com_muro?: string | null;
          tamanho_imovel?: string | null;
          valor_lote?: number | null;
          valor_financiamento?: number | null;
          com_conjuge?: boolean | null;
          origem?: string | null;
          corretor?: string | null;
          corretor_id?: string | null;
          indicado_por?: string | null;
          origem_recurso?: string | null;
          data_contato?: string | null;
          data_reuniao?: string | null;
          endereco?: string | null;
          valor_obra?: number | null;
          responsavel_comercial_id?: string | null;
          anotacoes_comercial?: string | null;
          data_assinatura?: string | null;
          previsao_termino?: string | null;
          progresso?: number | null;
          workspace_id?: string | null;
          recursos_proprios?: number | null;
          lucro_previsto_pct?: number | null;
          composicao_custos?: Json | null;
          cronograma_financeiro?: Json | null;
          cliente_id?: string | null;
          pausada?: boolean;
          pausada_desde?: string | null;
          motivo_pausa_id?: number | null;
          detalhe_pausa?: string | null;
          previsao_retomada?: string | null;
          encerrada?: boolean;
          encerrada_em?: string | null;
          encerramento_tipo?: string | null;
          motivo_encerramento_id?: number | null;
          detalhe_encerramento?: string | null;
          lembrar_em?: string | null;
          etapa_guardada?: string | null;
          reativada_em?: string | null;
          reativado_lead_id?: string | null;
          valor_fgts?: number;
          data_entrega?: string | null;
          composicao_inconsistente?: boolean | null;
          valor_construcao_pci?: number | null;
          cronograma_atraso_meses?: number;
          cronograma_modo?: string;
          lote_da_concretize?: boolean;
          valor_pago_dono_lote?: number | null;
          data_repasse_dono_lote?: string | null;
        };
        Update: {
          id?: string;
          cliente?: string;
          cpf?: string | null;
          telefone?: string | null;
          cidade?: string | null;
          modalidade?: string | null;
          engenheiro?: string | null;
          pls?: string | null;
          renda_bruta?: number | null;
          valor_caixa?: number | null;
          valor_venda?: number | null;
          valor_subsidio?: number | null;
          etapa?: string;
          obs?: string | null;
          data_inicio?: string | null;
          prazo_conclusao?: string | null;
          correspondente_id?: string | null;
          lead_id?: string | null;
          responsavel_id?: string | null;
          created_at?: string;
          updated_at?: string;
          projeto?: Json | null;
          licencas?: Json | null;
          eng_caixa?: Json | null;
          conformidade?: Json | null;
          nome?: string | null;
          email?: string | null;
          nascimento?: string | null;
          tipo_renda?: string | null;
          dependente?: boolean | null;
          fgts_3anos?: boolean | null;
          com_muro?: string | null;
          tamanho_imovel?: string | null;
          valor_lote?: number | null;
          valor_financiamento?: number | null;
          com_conjuge?: boolean | null;
          origem?: string | null;
          corretor?: string | null;
          corretor_id?: string | null;
          indicado_por?: string | null;
          origem_recurso?: string | null;
          data_contato?: string | null;
          data_reuniao?: string | null;
          endereco?: string | null;
          valor_obra?: number | null;
          responsavel_comercial_id?: string | null;
          anotacoes_comercial?: string | null;
          data_assinatura?: string | null;
          previsao_termino?: string | null;
          progresso?: number | null;
          workspace_id?: string | null;
          recursos_proprios?: number | null;
          lucro_previsto_pct?: number | null;
          composicao_custos?: Json | null;
          cronograma_financeiro?: Json | null;
          cliente_id?: string | null;
          pausada?: boolean;
          pausada_desde?: string | null;
          motivo_pausa_id?: number | null;
          detalhe_pausa?: string | null;
          previsao_retomada?: string | null;
          encerrada?: boolean;
          encerrada_em?: string | null;
          encerramento_tipo?: string | null;
          motivo_encerramento_id?: number | null;
          detalhe_encerramento?: string | null;
          lembrar_em?: string | null;
          etapa_guardada?: string | null;
          reativada_em?: string | null;
          reativado_lead_id?: string | null;
          valor_fgts?: number;
          data_entrega?: string | null;
          composicao_inconsistente?: boolean | null;
          valor_construcao_pci?: number | null;
          cronograma_atraso_meses?: number;
          cronograma_modo?: string;
          lote_da_concretize?: boolean;
          valor_pago_dono_lote?: number | null;
          data_repasse_dono_lote?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "obras_correspondente_id_fkey";
            columns: ["correspondente_id"];
            isOneToOne: false;
            referencedRelation: "correspondentes";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "obras_lead_id_fkey";
            columns: ["lead_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "obras_responsavel_id_fkey";
            columns: ["responsavel_id"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "obras_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "obras_cliente_id_fkey";
            columns: ["cliente_id"];
            isOneToOne: false;
            referencedRelation: "clientes";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "obras_motivo_pausa_id_fkey";
            columns: ["motivo_pausa_id"];
            isOneToOne: false;
            referencedRelation: "motivos_retorno";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "obras_motivo_encerramento_id_fkey";
            columns: ["motivo_encerramento_id"];
            isOneToOne: false;
            referencedRelation: "motivos_retorno";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "obras_reativado_lead_id_fkey";
            columns: ["reativado_lead_id"];
            isOneToOne: false;
            referencedRelation: "leads";
            referencedColumns: ["id"];
          },
        ];
      };
      permissoes_cargo: {
        Row: {
          id: string;
          cargo_id: string;
          setor: string;
          pode_visualizar: boolean;
          pode_criar: boolean;
          pode_editar: boolean;
          pode_excluir: boolean;
        };
        Insert: {
          id?: string;
          cargo_id: string;
          setor: string;
          pode_visualizar?: boolean;
          pode_criar?: boolean;
          pode_editar?: boolean;
          pode_excluir?: boolean;
        };
        Update: {
          id?: string;
          cargo_id?: string;
          setor?: string;
          pode_visualizar?: boolean;
          pode_criar?: boolean;
          pode_editar?: boolean;
          pode_excluir?: boolean;
        };
        Relationships: [
          {
            foreignKeyName: "permissoes_cargo_cargo_id_fkey";
            columns: ["cargo_id"];
            isOneToOne: false;
            referencedRelation: "cargos";
            referencedColumns: ["id"];
          },
        ];
      };
      plano_integracoes: {
        Row: {
          plano_id: string;
          integracao_id: string;
          disponivel: boolean;
        };
        Insert: {
          plano_id: string;
          integracao_id: string;
          disponivel?: boolean;
        };
        Update: {
          plano_id?: string;
          integracao_id?: string;
          disponivel?: boolean;
        };
        Relationships: [
          {
            foreignKeyName: "plano_integracoes_plano_id_fkey";
            columns: ["plano_id"];
            isOneToOne: false;
            referencedRelation: "planos";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "plano_integracoes_integracao_id_fkey";
            columns: ["integracao_id"];
            isOneToOne: false;
            referencedRelation: "integracoes";
            referencedColumns: ["id"];
          },
        ];
      };
      planos: {
        Row: {
          id: string;
          codigo: string;
          nome: string;
          created_at: string;
          storage_limit_mb: number | null;
        };
        Insert: {
          id?: string;
          codigo: string;
          nome: string;
          created_at?: string;
          storage_limit_mb?: number | null;
        };
        Update: {
          id?: string;
          codigo?: string;
          nome?: string;
          created_at?: string;
          storage_limit_mb?: number | null;
        };
        Relationships: [
        ];
      };
      profiles: {
        Row: {
          id: string;
          nome: string | null;
          cargo: string | null;
          setor: string | null;
          ativo: boolean;
          avatar_url: string | null;
          created_at: string;
          updated_at: string;
          workspace_id: string | null;
          setores: (string)[] | null;
          cargo_id: string | null;
        };
        Insert: {
          id: string;
          nome?: string | null;
          cargo?: string | null;
          setor?: string | null;
          ativo?: boolean;
          avatar_url?: string | null;
          created_at?: string;
          updated_at?: string;
          workspace_id?: string | null;
          setores?: (string)[] | null;
          cargo_id?: string | null;
        };
        Update: {
          id?: string;
          nome?: string | null;
          cargo?: string | null;
          setor?: string | null;
          ativo?: boolean;
          avatar_url?: string | null;
          created_at?: string;
          updated_at?: string;
          workspace_id?: string | null;
          setores?: (string)[] | null;
          cargo_id?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "profiles_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "profiles_cargo_id_fkey";
            columns: ["cargo_id"];
            isOneToOne: false;
            referencedRelation: "cargos";
            referencedColumns: ["id"];
          },
        ];
      };
      recebimento_parcela_alocacoes: {
        Row: {
          id: number;
          workspace_id: string;
          recebimento_id: string;
          parcela_id: number;
          valor: number;
          created_at: string;
        };
        Insert: {
          id: number;
          workspace_id: string;
          recebimento_id: string;
          parcela_id: number;
          valor: number;
          created_at?: string;
        };
        Update: {
          id?: number;
          workspace_id?: string;
          recebimento_id?: string;
          parcela_id?: number;
          valor?: number;
          created_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "recebimento_parcela_alocacoes_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "recebimento_parcela_alocacoes_recebimento_id_fkey";
            columns: ["recebimento_id"];
            isOneToOne: false;
            referencedRelation: "recebimentos";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "recebimento_parcela_alocacoes_parcela_id_fkey";
            columns: ["parcela_id"];
            isOneToOne: false;
            referencedRelation: "obra_recebimento_parcelas";
            referencedColumns: ["id"];
          },
        ];
      };
      recebimentos: {
        Row: {
          id: string;
          workspace_id: string | null;
          obra_id: string;
          origem_tipo: string;
          medicao_id: string | null;
          lancamento_id: string | null;
          valor: number;
          data: string;
          forma_pagamento: string | null;
          obs: string | null;
          created_at: string;
          created_by: string | null;
          conta_bancaria_id: string | null;
          parcela_id: number | null;
        };
        Insert: {
          id?: string;
          workspace_id?: string | null;
          obra_id: string;
          origem_tipo: string;
          medicao_id?: string | null;
          lancamento_id?: string | null;
          valor: number;
          data: string;
          forma_pagamento?: string | null;
          obs?: string | null;
          created_at?: string;
          created_by?: string | null;
          conta_bancaria_id?: string | null;
          parcela_id?: number | null;
        };
        Update: {
          id?: string;
          workspace_id?: string | null;
          obra_id?: string;
          origem_tipo?: string;
          medicao_id?: string | null;
          lancamento_id?: string | null;
          valor?: number;
          data?: string;
          forma_pagamento?: string | null;
          obs?: string | null;
          created_at?: string;
          created_by?: string | null;
          conta_bancaria_id?: string | null;
          parcela_id?: number | null;
        };
        Relationships: [
          {
            foreignKeyName: "recebimentos_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "recebimentos_obra_id_fkey";
            columns: ["obra_id"];
            isOneToOne: false;
            referencedRelation: "obras";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "recebimentos_medicao_id_fkey";
            columns: ["medicao_id"];
            isOneToOne: false;
            referencedRelation: "medicoes";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "recebimentos_lancamento_id_fkey";
            columns: ["lancamento_id"];
            isOneToOne: false;
            referencedRelation: "lancamentos";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "recebimentos_created_by_fkey";
            columns: ["created_by"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "recebimentos_conta_bancaria_id_fkey";
            columns: ["conta_bancaria_id"];
            isOneToOne: false;
            referencedRelation: "contas_bancarias";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "recebimentos_parcela_id_fkey";
            columns: ["parcela_id"];
            isOneToOne: false;
            referencedRelation: "obra_recebimento_parcelas";
            referencedColumns: ["id"];
          },
        ];
      };
      saas_admins: {
        Row: {
          id: string;
          user_id: string;
          nome: string | null;
          created_at: string;
        };
        Insert: {
          id?: string;
          user_id: string;
          nome?: string | null;
          created_at?: string;
        };
        Update: {
          id?: string;
          user_id?: string;
          nome?: string | null;
          created_at?: string;
        };
        Relationships: [
        ];
      };
      servico_log: {
        Row: {
          id: string;
          servico_id: string;
          etapa: string;
          dados_extras: Json | null;
          criado_em: string;
          criado_por: string | null;
        };
        Insert: {
          id?: string;
          servico_id: string;
          etapa: string;
          dados_extras?: Json | null;
          criado_em?: string;
          criado_por?: string | null;
        };
        Update: {
          id?: string;
          servico_id?: string;
          etapa?: string;
          dados_extras?: Json | null;
          criado_em?: string;
          criado_por?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "servico_log_servico_id_fkey";
            columns: ["servico_id"];
            isOneToOne: false;
            referencedRelation: "servicos";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "servico_log_criado_por_fkey";
            columns: ["criado_por"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
        ];
      };
      servicos: {
        Row: {
          id: string;
          workspace_id: string | null;
          cliente_id: string;
          catalogo_servico_id: string | null;
          etapa: string;
          valor_proposta: number | null;
          indicador_id: string | null;
          indicador_pct: number | null;
          responsavel_id: string | null;
          anotacoes: string | null;
          tarefas: Json;
          created_at: string;
          updated_at: string;
          fase_execucao_id: string | null;
          template_id: string | null;
          proposta_id: string | null;
          status_execucao: string;
          composicao_custos: Json;
          cronograma_financeiro: Json;
        };
        Insert: {
          id?: string;
          workspace_id?: string | null;
          cliente_id: string;
          catalogo_servico_id?: string | null;
          etapa?: string;
          valor_proposta?: number | null;
          indicador_id?: string | null;
          indicador_pct?: number | null;
          responsavel_id?: string | null;
          anotacoes?: string | null;
          tarefas: Json;
          created_at?: string;
          updated_at?: string;
          fase_execucao_id?: string | null;
          template_id?: string | null;
          proposta_id?: string | null;
          status_execucao?: string;
          composicao_custos: Json;
          cronograma_financeiro: Json;
        };
        Update: {
          id?: string;
          workspace_id?: string | null;
          cliente_id?: string;
          catalogo_servico_id?: string | null;
          etapa?: string;
          valor_proposta?: number | null;
          indicador_id?: string | null;
          indicador_pct?: number | null;
          responsavel_id?: string | null;
          anotacoes?: string | null;
          tarefas?: Json;
          created_at?: string;
          updated_at?: string;
          fase_execucao_id?: string | null;
          template_id?: string | null;
          proposta_id?: string | null;
          status_execucao?: string;
          composicao_custos?: Json;
          cronograma_financeiro?: Json;
        };
        Relationships: [
          {
            foreignKeyName: "servicos_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "servicos_cliente_id_fkey";
            columns: ["cliente_id"];
            isOneToOne: false;
            referencedRelation: "clientes";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "servicos_catalogo_servico_id_fkey";
            columns: ["catalogo_servico_id"];
            isOneToOne: false;
            referencedRelation: "catalogo_servicos";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "servicos_indicador_id_fkey";
            columns: ["indicador_id"];
            isOneToOne: false;
            referencedRelation: "indicadores";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "servicos_responsavel_id_fkey";
            columns: ["responsavel_id"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "servicos_template_id_fkey";
            columns: ["template_id"];
            isOneToOne: false;
            referencedRelation: "templates_servico";
            referencedColumns: ["id"];
          },
        ];
      };
      subscriptions: {
        Row: {
          id: string;
          workspace_id: string;
          plan_id: string;
          gateway_provider: string;
          gateway_customer_id: string | null;
          gateway_subscription_id: string | null;
          status: string;
          trial_start: string | null;
          subscription_start: string | null;
          next_billing_date: string | null;
          canceled_at: string | null;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          workspace_id: string;
          plan_id: string;
          gateway_provider: string;
          gateway_customer_id?: string | null;
          gateway_subscription_id?: string | null;
          status?: string;
          trial_start?: string | null;
          subscription_start?: string | null;
          next_billing_date?: string | null;
          canceled_at?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          workspace_id?: string;
          plan_id?: string;
          gateway_provider?: string;
          gateway_customer_id?: string | null;
          gateway_subscription_id?: string | null;
          status?: string;
          trial_start?: string | null;
          subscription_start?: string | null;
          next_billing_date?: string | null;
          canceled_at?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "subscriptions_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "subscriptions_plan_id_fkey";
            columns: ["plan_id"];
            isOneToOne: false;
            referencedRelation: "planos";
            referencedColumns: ["id"];
          },
        ];
      };
      templates_servico: {
        Row: {
          id: string;
          workspace_id: string | null;
          nome: string;
          descricao: string | null;
          fases_execucao: Json;
          tarefas_padrao: Json;
          ativo: boolean;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          workspace_id?: string | null;
          nome: string;
          descricao?: string | null;
          fases_execucao: Json;
          tarefas_padrao: Json;
          ativo?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          workspace_id?: string | null;
          nome?: string;
          descricao?: string | null;
          fases_execucao?: Json;
          tarefas_padrao?: Json;
          ativo?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "templates_servico_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
        ];
      };
      workspace_integracoes: {
        Row: {
          id: string;
          workspace_id: string | null;
          integracao_id: string;
          status: string;
          conectado_em: string | null;
          created_at: string;
          updated_at: string;
          connected_by: string | null;
          credentials_encrypted: string | null;
          settings: Json;
          last_sync: string | null;
        };
        Insert: {
          id?: string;
          workspace_id?: string | null;
          integracao_id: string;
          status?: string;
          conectado_em?: string | null;
          created_at?: string;
          updated_at?: string;
          connected_by?: string | null;
          credentials_encrypted?: string | null;
          settings: Json;
          last_sync?: string | null;
        };
        Update: {
          id?: string;
          workspace_id?: string | null;
          integracao_id?: string;
          status?: string;
          conectado_em?: string | null;
          created_at?: string;
          updated_at?: string;
          connected_by?: string | null;
          credentials_encrypted?: string | null;
          settings?: Json;
          last_sync?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "workspace_integracoes_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "workspace_integracoes_integracao_id_fkey";
            columns: ["integracao_id"];
            isOneToOne: false;
            referencedRelation: "integracoes";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "workspace_integracoes_connected_by_fkey";
            columns: ["connected_by"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
        ];
      };
      workspace_integration_logs: {
        Row: {
          id: string;
          workspace_id: string;
          workspace_integracao_id: string;
          evento: string;
          detalhe: string | null;
          created_at: string;
        };
        Insert: {
          id?: string;
          workspace_id: string;
          workspace_integracao_id: string;
          evento: string;
          detalhe?: string | null;
          created_at?: string;
        };
        Update: {
          id?: string;
          workspace_id?: string;
          workspace_integracao_id?: string;
          evento?: string;
          detalhe?: string | null;
          created_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "workspace_integration_logs_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "workspace_integration_logs_workspace_integracao_id_fkey";
            columns: ["workspace_integracao_id"];
            isOneToOne: false;
            referencedRelation: "workspace_integracoes";
            referencedColumns: ["id"];
          },
        ];
      };
      workspace_invites: {
        Row: {
          id: string;
          email: string;
          workspace_id: string;
          cargo: string;
          setores: (string)[];
          nome: string | null;
          created_by: string | null;
          created_at: string;
          used_at: string | null;
          cargo_id: string | null;
        };
        Insert: {
          id?: string;
          email: string;
          workspace_id: string;
          cargo?: string;
          setores: (string)[];
          nome?: string | null;
          created_by?: string | null;
          created_at?: string;
          used_at?: string | null;
          cargo_id?: string | null;
        };
        Update: {
          id?: string;
          email?: string;
          workspace_id?: string;
          cargo?: string;
          setores?: (string)[];
          nome?: string | null;
          created_by?: string | null;
          created_at?: string;
          used_at?: string | null;
          cargo_id?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "workspace_invites_workspace_id_fkey";
            columns: ["workspace_id"];
            isOneToOne: false;
            referencedRelation: "workspaces";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "workspace_invites_created_by_fkey";
            columns: ["created_by"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "workspace_invites_cargo_id_fkey";
            columns: ["cargo_id"];
            isOneToOne: false;
            referencedRelation: "cargos";
            referencedColumns: ["id"];
          },
        ];
      };
      workspaces: {
        Row: {
          id: string;
          nome: string;
          tipo_conta: string;
          documento: string | null;
          slug: string | null;
          owner_id: string | null;
          ativo: boolean;
          created_at: string;
          updated_at: string;
          plano_id: string | null;
          storage_provider: string;
        };
        Insert: {
          id?: string;
          nome: string;
          tipo_conta?: string;
          documento?: string | null;
          slug?: string | null;
          owner_id?: string | null;
          ativo?: boolean;
          created_at?: string;
          updated_at?: string;
          plano_id?: string | null;
          storage_provider?: string;
        };
        Update: {
          id?: string;
          nome?: string;
          tipo_conta?: string;
          documento?: string | null;
          slug?: string | null;
          owner_id?: string | null;
          ativo?: boolean;
          created_at?: string;
          updated_at?: string;
          plano_id?: string | null;
          storage_provider?: string;
        };
        Relationships: [
          {
            foreignKeyName: "workspaces_owner_id_fkey";
            columns: ["owner_id"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "workspaces_plano_id_fkey";
            columns: ["plano_id"];
            isOneToOne: false;
            referencedRelation: "planos";
            referencedColumns: ["id"];
          },
        ];
      };
    };
    Views: {
      vw_contas_situacao: {
        Row: {
          lancamento_id: string | null;
          workspace_id: string | null;
          descricao: string | null;
          valor: number | null;
          data: string | null;
          data_vencimento: string | null;
          data_pagamento: string | null;
          status: string | null;
          categoria_id: number | null;
          obra_id: string | null;
          conta_bancaria_id: string | null;
          forma_pagamento: string | null;
          parcelamento_id: string | null;
          parcela_num: number | null;
          parcela_total: number | null;
          situacao: string | null;
          faixa_vencimento: string | null;
        };
        Relationships: [];
      };
      vw_docs_pendencias_leads: {
        Row: {
          workspace_id: string | null;
          lead_id: string | null;
          cliente: string | null;
          etapa: string | null;
          tipo_id: number | null;
          secao: string | null;
          nome: string | null;
          situacao: string | null;
          vence_em: string | null;
          aviso_etapa: string | null;
          alerta_ativo: boolean | null;
        };
        Relationships: [];
      };
      vw_docs_pendencias_obras: {
        Row: {
          workspace_id: string | null;
          obra_id: string | null;
          cliente: string | null;
          etapa: string | null;
          tipo_id: number | null;
          secao: string | null;
          nome: string | null;
          situacao: string | null;
          vence_em: string | null;
          aviso_etapa: string | null;
          alerta_ativo: boolean | null;
          lembrete_semanal: boolean | null;
          proximo_lembrete: string | null;
        };
        Relationships: [];
      };
      vw_encerradas_por_motivo: {
        Row: {
          workspace_id: string | null;
          tipo: string | null;
          motivo: string | null;
          obras: number | null;
          valor_venda: number | null;
        };
        Relationships: [];
      };
      vw_etapas_stats: {
        Row: {
          workspace_id: string | null;
          etapa: string | null;
          nome: string | null;
          ordem: number | null;
          meta_dias: number | null;
          obras_agora: number | null;
          tempo_medio_dias: number | null;
          voltaram: number | null;
          acima_meta: number | null;
        };
        Relationships: [];
      };
      vw_execucao_data_a_confirmar: {
        Row: {
          workspace_id: string | null;
          obra_id: string | null;
          cliente: string | null;
          entrou_em: string | null;
        };
        Relationships: [];
      };
      vw_financeiro_pendencias: {
        Row: {
          workspace_id: string | null;
          sem_categoria_qtd: number | null;
          sem_categoria_valor: number | null;
          sem_obra_qtd: number | null;
          sem_obra_valor: number | null;
          liberadas_sem_repasse_qtd: number | null;
          liberadas_sem_repasse_valor: number | null;
          parcelas_atrasadas_qtd: number | null;
          parcelas_atrasadas_valor: number | null;
        };
        Relationships: [];
      };
      vw_lancamento_obra: {
        Row: {
          workspace_id: string | null;
          lancamento_id: string | null;
          rateio_id: number | null;
          obra_id: string | null;
          tipo: string | null;
          categoria_id: number | null;
          status: string | null;
          data: string | null;
          data_pagamento: string | null;
          data_competencia: string | null;
          data_vencimento: string | null;
          percentual: number | null;
          valor: number | null;
          valor_assinado: number | null;
        };
        Relationships: [];
      };
      vw_lancamentos_pendentes: {
        Row: {
          workspace_id: string | null;
          lancamento_id: string | null;
          tipo: string | null;
          descricao: string | null;
          valor: number | null;
          data: string | null;
          categoria_texto: string | null;
          sem_categoria: boolean | null;
          sem_obra: boolean | null;
        };
        Relationships: [];
      };
      vw_lead_cadastro_incompleto: {
        Row: {
          workspace_id: string | null;
          lead_id: string | null;
          nome: string | null;
          etapa: string | null;
          faltando: (string)[] | null;
        };
        Relationships: [];
      };
      vw_leads_encerrados_por_motivo: {
        Row: {
          workspace_id: string | null;
          tipo: string | null;
          motivo: string | null;
          leads: number | null;
        };
        Relationships: [];
      };
      vw_lembretes_tentar_de_novo: {
        Row: {
          workspace_id: string | null;
          origem: string | null;
          registro_id: string | null;
          cliente: string | null;
          tipo: string | null;
          lembrar_em: string | null;
          etapa_guardada: string | null;
        };
        Relationships: [];
      };
      vw_medicao_saldo: {
        Row: {
          workspace_id: string | null;
          medicao_id: string | null;
          obra_id: string | null;
          numero: string | null;
          status: string | null;
          pct_solicitada: number | null;
          pct_liberada: number | null;
          valor_execucao: number | null;
          valor_esperado: number | null;
          valor_liberado: number | null;
          data_liberacao: string | null;
          repassado: number | null;
          a_receber: number | null;
          dias_sem_repasse: number | null;
        };
        Relationships: [];
      };
      vw_medicoes_a_solicitar: {
        Row: {
          workspace_id: string | null;
          obra_id: string | null;
          cliente: string | null;
          medicao_id: string | null;
          tipo: string | null;
          dias: number | null;
          motivo: string | null;
        };
        Relationships: [];
      };
      vw_medicoes_liberadas_sem_repasse: {
        Row: {
          workspace_id: string | null;
          medicao_id: string | null;
          obra_id: string | null;
          cliente: string | null;
          numero: string | null;
          valor_liberado: number | null;
          repassado: number | null;
          a_receber: number | null;
          data_liberacao: string | null;
          dias_sem_repasse: number | null;
        };
        Relationships: [];
      };
      vw_obra_cadastro_incompleto: {
        Row: {
          workspace_id: string | null;
          obra_id: string | null;
          cliente: string | null;
          etapa: string | null;
          faltando: (string)[] | null;
        };
        Relationships: [];
      };
      vw_obra_cronograma_base: {
        Row: {
          workspace_id: string | null;
          obra_id: string | null;
          cliente: string | null;
          valor_venda: number | null;
          soma_fontes: number | null;
          diferenca_venda: number | null;
          lote_da_concretize: boolean | null;
          valor_lote: number | null;
          valor_pago_dono_lote: number | null;
          lote_efetivo: number | null;
          lote_pago_nao_informado: boolean | null;
          base_lucro: number | null;
          lucro_vazio: boolean | null;
          lucro_previsto: number | null;
          custo_maximo: number | null;
          soma_incidencias: number | null;
          composicao_vazia: boolean | null;
          custo_orcado: number | null;
          atraso: number | null;
          modo: string | null;
          qtd_meses: number | null;
          ref_inicio: string | null;
          origem: string | null;
          valor_execucao: number | null;
          execucao_faltando: (string)[] | null;
          entrada_terreno: number | null;
          repasse_dono_lote: number | null;
          data_repasse_dono_lote: string | null;
          repasse_dono_lote_pago: number | null;
          a_pagar_dono_lote: number | null;
          repasse_sem_mes: boolean | null;
          repasse_sem_calendario: boolean | null;
          qtd_parcelas: number | null;
          soma_parcelas: number | null;
          recursos_proprios: number | null;
          parcelas_sem_calendario: boolean | null;
          terreno_sem_calendario: boolean | null;
          venda_falta_preencher: (string)[] | null;
          data_assinatura_invalida: boolean | null;
        };
        Relationships: [];
      };
      vw_obra_cronograma_calc: {
        Row: {
          workspace_id: string | null;
          obra_id: string | null;
          mes_idx: number | null;
          mes_ref: string | null;
          so_recebe: boolean | null;
          pct_mes: number | null;
          pct_acumulado: number | null;
          entrada_caixa_prevista: number | null;
          entrada_terreno_prevista: number | null;
          entrada_cliente_prevista: number | null;
          entrada_prevista: number | null;
          saida_obra_prevista: number | null;
          saida_repasse_lote_prevista: number | null;
          saida_prevista: number | null;
          saldo_mes: number | null;
          saldo_acumulado: number | null;
        };
        Relationships: [];
      };
      vw_obra_cronograma_resumo: {
        Row: {
          workspace_id: string | null;
          obra_id: string | null;
          cliente: string | null;
          valor_venda: number | null;
          soma_fontes: number | null;
          diferenca_venda: number | null;
          lote_da_concretize: boolean | null;
          valor_lote: number | null;
          valor_pago_dono_lote: number | null;
          lote_efetivo: number | null;
          lote_pago_nao_informado: boolean | null;
          base_lucro: number | null;
          lucro_vazio: boolean | null;
          lucro_previsto: number | null;
          custo_maximo: number | null;
          soma_incidencias: number | null;
          composicao_vazia: boolean | null;
          custo_orcado: number | null;
          atraso: number | null;
          modo: string | null;
          qtd_meses: number | null;
          ref_inicio: string | null;
          origem: string | null;
          valor_execucao: number | null;
          execucao_faltando: (string)[] | null;
          entrada_terreno: number | null;
          repasse_dono_lote: number | null;
          data_repasse_dono_lote: string | null;
          repasse_dono_lote_pago: number | null;
          a_pagar_dono_lote: number | null;
          repasse_sem_mes: boolean | null;
          repasse_sem_calendario: boolean | null;
          recursos_proprios: number | null;
          qtd_parcelas: number | null;
          soma_parcelas: number | null;
          parcelas_sem_calendario: boolean | null;
          terreno_sem_calendario: boolean | null;
          soma_pct_meses: number | null;
          capital_giro: number | null;
          mes_apertado_idx: number | null;
          mes_apertado_ref: string | null;
          lucro_fim: number | null;
          venda_falta_preencher: (string)[] | null;
          data_assinatura_invalida: boolean | null;
          saldo_final_caixa: number | null;
          lote_recuperado_na_grade: number | null;
        };
        Relationships: [];
      };
      vw_obra_financeiro: {
        Row: {
          workspace_id: string | null;
          obra_id: string | null;
          cliente: string | null;
          etapa: string | null;
          valor_venda: number | null;
          base_lucro: number | null;
          custo_orcado: number | null;
          custo_realizado: number | null;
          pct_custo: number | null;
          pct_fisico: number | null;
          divergencia: number | null;
          limite_divergencia: number | null;
          alerta_divergencia: boolean | null;
          receita_recebida: number | null;
          a_receber_caixa: number | null;
          a_receber_cliente: number | null;
          entrada_prevista_ate_hoje: number | null;
          saida_prevista_ate_hoje: number | null;
          pct_previsto_ate_hoje: number | null;
          atraso_cronograma: number | null;
          limite_atraso: number | null;
          alerta_atraso: boolean | null;
          resultado_projetado: number | null;
        };
        Relationships: [];
      };
      vw_obra_medicao_resumo: {
        Row: {
          workspace_id: string | null;
          obra_id: string | null;
          pct_liberado_acum: number | null;
          saldo_a_medir: number | null;
          qtd_medicoes: number | null;
          ultima_medicao_em: string | null;
          dias_sem_medicao: number | null;
          valor_liberado_total: number | null;
          repassado_total: number | null;
          a_receber_total: number | null;
        };
        Relationships: [];
      };
      vw_obra_parcelas: {
        Row: {
          workspace_id: string | null;
          obra_id: string | null;
          parcela_id: number | null;
          numero: number | null;
          tipo: string | null;
          vencimento: string | null;
          valor: number | null;
          pago: number | null;
          saldo: number | null;
          status: string | null;
          dias_atraso: number | null;
          com_pagamento_parcial: boolean | null;
        };
        Relationships: [];
      };
      vw_obra_parcelas_resumo: {
        Row: {
          workspace_id: string | null;
          obra_id: string | null;
          recursos_proprios: number | null;
          qtd_parcelas: number | null;
          soma_parcelas: number | null;
          diferenca_plano: number | null;
          recebido_cliente: number | null;
          a_receber_cliente: number | null;
          qtd_atrasadas: number | null;
          valor_atrasado: number | null;
          proximo_vencimento: string | null;
        };
        Relationships: [];
      };
      vw_obra_pendencias_cadastro: {
        Row: {
          workspace_id: string | null;
          obra_id: string | null;
          cliente: string | null;
          etapa: string | null;
          pausada: boolean | null;
          faltando: (string)[] | null;
          qtd_pendencias: number | null;
        };
        Relationships: [];
      };
      vw_obra_status: {
        Row: {
          workspace_id: string | null;
          obra_id: string | null;
          etapa: string | null;
          etapa_nome: string | null;
          etapa_ordem: number | null;
          pausada: boolean | null;
          encerrada: boolean | null;
          dias_na_etapa: number | null;
          voltou_vezes: number | null;
          meta_dias: number | null;
          dias_atraso: number | null;
          situacao: string | null;
        };
        Relationships: [];
      };
      vw_obra_tempo_etapa: {
        Row: {
          workspace_id: string | null;
          obra_id: string | null;
          etapa: string | null;
          passagens: number | null;
          retornos: number | null;
          dias: number | null;
        };
        Relationships: [];
      };
      vw_obra_valor_execucao: {
        Row: {
          workspace_id: string | null;
          obra_id: string | null;
          financiado: number | null;
          terreno_pci: number | null;
          pct_terreno: number | null;
          subsidio: number | null;
          valor_construcao_pci: number | null;
          calculo_completo: boolean | null;
          abatimento_terreno: number | null;
          valor_execucao: number | null;
          faltando: (string)[] | null;
          terreno_proprio: boolean | null;
          modalidade: string | null;
        };
        Relationships: [];
      };
    };
    Functions: {
      cfg: { Args: { p_chave: string; p_workspace_id?: string }; Returns: number | null };
      fn_alocar_recebimento: { Args: { p_rec: string; p_validar: boolean }; Returns: Json };
      fn_calcular_rateio: { Args: { p_itens: Json; p_modo: string; p_total: number }; Returns: Json };
      fn_confirmar_inicio_execucao: { Args: { p_data: string; p_obra: string }; Returns: Json };
      fn_cronograma_gerar: { Args: { p_modo?: string; p_n: number }; Returns: Json };
      fn_cronograma_normalizar: { Args: { p_json: Json }; Returns: Json };
      fn_cronograma_regra: { Args: { p_json: Json }; Returns: Json };
      fn_data_para_instante: { Args: { p_data: string }; Returns: Json };
      fn_data_texto: { Args: { p: string }; Returns: Json };
      fn_definir_inicio_obra: { Args: { p_data: string; p_obra: string }; Returns: Json };
      fn_docs_faltantes: { Args: { p_etapa_alvo?: string; p_lead?: string; p_obra?: string }; Returns: Json };
      fn_docs_situacao: { Args: { p_etapa_alvo?: string; p_lead?: string; p_obra?: string }; Returns: Json };
      fn_dre: { Args: { p_fim: string; p_ini: string; p_obra?: string; p_regime?: string }; Returns: Json };
      fn_dre_avisos: { Args: { p_fim: string; p_ini: string; p_obra?: string; p_regime?: string }; Returns: Json };
      fn_encerrar_lead: { Args: { p_detalhe?: string; p_em?: string; p_lead: string; p_lembrar_meses?: number; p_motivo: number; p_tipo: string }; Returns: Json };
      fn_encerrar_obra: { Args: { p_detalhe?: string; p_em?: string; p_lembrar_meses?: number; p_motivo: number; p_obra: string; p_tipo: string }; Returns: Json };
      fn_excluir_lancamento: { Args: { p_escopo?: string; p_id: string }; Returns: Json };
      fn_fmt_brl: { Args: { p_valor: number }; Returns: Json };
      fn_fmt_pct: { Args: { p_valor: number }; Returns: Json };
      fn_gerar_parcelas_recursos_proprios: { Args: { p_entrada_data?: string; p_entrada_pct?: number; p_entrada_valor?: number; p_n_parcelas?: number; p_obra: string; p_primeira_data?: string }; Returns: Json };
      fn_medicoes_por_status: { Args: { p_fim: string; p_ini: string }; Returns: Json };
      fn_mudar_etapa_obra: { Args: { p_aconteceu_em?: string; p_data_entrega?: string; p_etapa: string; p_forcar?: boolean; p_motivo?: number; p_obra: string; p_obs?: string }; Returns: Json };
      fn_mudar_status_medicao: { Args: { p_dados?: Json; p_medicao: string; p_motivo?: number; p_obs?: string; p_status: string }; Returns: Json };
      fn_norm_texto: { Args: { p_texto: string }; Returns: Json };
      fn_parcela_aberta_mais_antiga: { Args: { p_obra: string }; Returns: Json };
      fn_pausar_lead: { Args: { p_desde?: string; p_detalhe?: string; p_lead: string; p_motivo: number; p_previsao?: string }; Returns: Json };
      fn_pausar_obra: { Args: { p_desde?: string; p_detalhe?: string; p_motivo: number; p_obra: string; p_previsao?: string }; Returns: Json };
      fn_prorrogar_pausa: { Args: { p_nova_previsao: string; p_obra: string }; Returns: Json };
      fn_prorrogar_pausa_lead: { Args: { p_lead: string; p_nova_previsao: string }; Returns: Json };
      fn_realocar_recebimentos_obra: { Args: { p_obra: string }; Returns: Json };
      fn_reativar_lead: { Args: { p_lead: string }; Returns: Json };
      fn_reativar_obra: { Args: { p_obra: string }; Returns: Json };
      fn_registrar_historico_lead: { Args: { p_acao: string; p_etapa: string; p_lead: string }; Returns: Json };
      fn_registrar_historico_obra: { Args: { p_acao: string; p_etapa: string; p_obra: string }; Returns: Json };
      fn_resumo_exclusao_obra: { Args: { p_obra: string }; Returns: Json };
      fn_retomar_lead: { Args: { p_lead: string }; Returns: Json };
      fn_retomar_obra: { Args: { p_obra: string }; Returns: Json };
      fn_salvar_lancamento: { Args: { p_payload: Json }; Returns: Json };
      fn_sem_obra_e_custo_geral: { Args: { p_grupo: string }; Returns: Json };
      fn_status_medicao_pelos_repasses: { Args: { p_medicao: string }; Returns: Json };
      fn_tipo_documento_em_uso: { Args: { p_tipo_id: number }; Returns: Json };
      fn_valor_esperado: { Args: { p_obra: string; p_pct: number }; Returns: Json };
      get_my_workspace_id: { Args: Record<PropertyKey, never>; Returns: string };
      get_workspace_access_status: { Args: Record<PropertyKey, never>; Returns: string };
      has_feature: { Args: { p_feature_codigo: string; p_workspace_id: string }; Returns: boolean };
      has_permission: { Args: { p_acao: string; p_setor: string }; Returns: boolean };
      hoje_br: { Args: Record<PropertyKey, never>; Returns: string };
      is_saas_admin: { Args: Record<PropertyKey, never>; Returns: boolean };
      is_workspace_owner: { Args: { p_workspace_id: string }; Returns: boolean };
      pode_documento: { Args: { p_acao: string; p_lead_id: string; p_obra_id: string }; Returns: boolean };
      pode_documento_storage: { Args: { p_acao: string; p_id: string }; Returns: boolean };
      rls_auto_enable: { Args: Record<PropertyKey, never>; Returns: undefined };
      seed_cargos_padrao: { Args: { p_workspace_id: string }; Returns: undefined };
      seed_categorias_lote: { Args: { p_workspace_id: string }; Returns: Json };
      seed_categorias_padrao: { Args: { p_workspace_id: string }; Returns: Json };
      seed_configuracoes_padrao: { Args: { p_workspace_id: string }; Returns: Json };
      seed_cronograma_padrao: { Args: { p_workspace_id: string }; Returns: Json };
      seed_documentos_padrao: { Args: { p_workspace_id: string }; Returns: Json };
      seed_medicoes_padrao: { Args: { p_workspace_id: string }; Returns: Json };
    };
    Enums: { [_ in never]: never };
    CompositeTypes: { [_ in never]: never };
  };
};
