"use client";
import { createClient } from "@/lib/supabase/client";
import type {
  Medicao, StatusMedicao, ValorExecucao, AvisosMedicao, MedicaoASolicitar, ExecucaoAConfirmar,
  MedicaoHistoricoLinha, ResumoMedicaoObra,
} from "@/types/app.types";

const supabase = createClient();

// Toda a regra (permissão, campos obrigatórios, 100% por obra, motivo ao voltar, avisos) está nas funções
// do banco (migrations 069 a 071). Aqui só chamamos; as mensagens de erro do banco já vêm em português.
async function chamar<T>(fn: string, args: Record<string, unknown>): Promise<T> {
  const { data, error } = await supabase.rpc(fn as never, args as never);
  if (error) throw new Error(error.message);
  return data as T;
}

// Cálculo do valor de execução da obra, aberto passo a passo (vw_obra_valor_execucao)
export async function getValorExecucao(obraId: string): Promise<ValorExecucao | null> {
  const { data, error } = await supabase
    .from("vw_obra_valor_execucao" as never)
    .select("*")
    .eq("obra_id", obraId)
    .maybeSingle();
  if (error) throw error;
  return (data as unknown as ValorExecucao) ?? null;
}

// % liberado acumulado e saldo a medir da obra (vw_obra_medicao_resumo)
export async function getResumoMedicaoObra(obraId: string): Promise<ResumoMedicaoObra | null> {
  const { data, error } = await supabase
    .from("vw_obra_medicao_resumo" as never)
    .select("*")
    .eq("obra_id", obraId)
    .maybeSingle();
  if (error) throw error;
  return (data as unknown as ResumoMedicaoObra) ?? null;
}

// Previsão da medição (% × valor de execução). Devolve null se a previsão estiver desligada para a obra.
export async function getValorEsperado(obraId: string, pct: number): Promise<number | null> {
  const v = await chamar<number | null>("fn_valor_esperado", { p_obra: obraId, p_pct: pct });
  return v == null ? null : Number(v);
}

export interface DadosMudancaStatus {
  pct_solicitada?: number | null;
  data_envio_caixa?: string | null;
  data_laudo?: string | null;
  numero_laudo?: string | null;
  pct_liberada?: number | null;
  valor_liberado?: number | null;
  data_liberacao?: string | null;
}

// Muda o status da medição (a única via para liberada/voltar). Devolve os AVISOS (valor diferente do
// esperado; documentos que faltam na 1ª medição). Aviso nunca trava.
export async function mudarStatusMedicao(
  medicaoId: string,
  status: StatusMedicao,
  op: { motivoId?: number | null; obs?: string | null; dados?: DadosMudancaStatus } = {},
): Promise<AvisosMedicao> {
  const r = await chamar<{ avisos?: AvisosMedicao }>("fn_mudar_status_medicao", {
    p_medicao: medicaoId,
    p_status: status,
    p_motivo: op.motivoId ?? null,
    p_obs: op.obs ?? null,
    p_dados: op.dados ?? {},
  });
  return r?.avisos ?? {};
}

export async function getMedicao(id: string): Promise<Medicao | null> {
  const { data, error } = await supabase.from("medicoes").select("*").eq("id", id).maybeSingle();
  if (error) throw error;
  return (data as unknown as Medicao) ?? null;
}

export async function getHistoricoMedicao(medicaoId: string): Promise<MedicaoHistoricoLinha[]> {
  const { data, error } = await supabase
    .from("medicao_status_historico" as never)
    .select("id, de, para, observacao, em, motivo:motivos_retorno(nome)")
    .eq("medicao_id", medicaoId)
    .order("em", { ascending: false });
  if (error) throw error;
  return (data ?? []) as unknown as MedicaoHistoricoLinha[];
}

// "A solicitar": medições gravadas nesse status + obras em Execução há tempo sem medir
export async function getMedicoesASolicitar(): Promise<MedicaoASolicitar[]> {
  const { data, error } = await supabase
    .from("vw_medicoes_a_solicitar" as never)
    .select("*")
    .order("cliente");
  if (error) throw error;
  return (data ?? []) as unknown as MedicaoASolicitar[];
}

// Obras em Execução cuja data de início veio do lote importado e precisa ser confirmada
export async function getExecucaoAConfirmar(): Promise<ExecucaoAConfirmar[]> {
  const { data, error } = await supabase
    .from("vw_execucao_data_a_confirmar" as never)
    .select("*")
    .order("cliente");
  if (error) throw error;
  return (data ?? []) as unknown as ExecucaoAConfirmar[];
}

export async function confirmarInicioExecucao(obraId: string, data: string): Promise<void> {
  await chamar("fn_confirmar_inicio_execucao", { p_obra: obraId, p_data: data });
}

// ── Configuração numérica simples (tabela configuracoes) ──────────────────────
export const CHAVE_PCT_TERRENO = "pct_terreno_financiado";

export async function getConfigNumero(chave: string): Promise<number | null> {
  const { data, error } = await supabase.from("configuracoes").select("valor").eq("chave", chave).maybeSingle();
  if (error) throw error;
  const v = (data as unknown as { valor: number | null } | null)?.valor;
  return v == null ? null : Number(v);
}

export async function salvarConfigNumero(workspaceId: string, chave: string, valor: number | null, descricao: string): Promise<void> {
  const { error } = await supabase
    .from("configuracoes")
    .upsert({ workspace_id: workspaceId, chave, valor, descricao } as never, { onConflict: "workspace_id,chave" });
  if (error) throw error;
}
