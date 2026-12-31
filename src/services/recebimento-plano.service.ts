"use client";
import { createClient } from "@/lib/supabase/client";
import type { ParcelaPlano, ResumoParcelas, CronogramaLinha, CronogramaResumo } from "@/types/app.types";

const supabase = createClient();

function falha(error: { message: string } | null): void {
  if (error) throw new Error(error.message);
}

// ── Plano de recebimento dos recursos próprios (M06b) ─────────────────────────

export async function getParcelas(obraId: string): Promise<ParcelaPlano[]> {
  const { data, error } = await supabase
    .from("vw_obra_parcelas" as never)
    .select("*")
    .eq("obra_id", obraId)
    .order("numero", { ascending: true });
  falha(error);
  return (data ?? []) as unknown as ParcelaPlano[];
}

export async function getResumoParcelas(obraId: string): Promise<ResumoParcelas | null> {
  const { data, error } = await supabase
    .from("vw_obra_parcelas_resumo" as never)
    .select("*")
    .eq("obra_id", obraId)
    .maybeSingle();
  falha(error);
  return (data as unknown as ResumoParcelas) ?? null;
}

export interface ParametrosPlano {
  entradaPct: number | null;
  entradaValor: number | null;
  entradaData: string | null;
  nParcelas: number;
  primeiraData: string | null;
}

// Gera entrada + parcelas mensais (a última absorve o arredondamento). Substitui as parcelas sem pagamento.
export async function gerarParcelas(obraId: string, p: ParametrosPlano): Promise<number> {
  const { data, error } = await supabase.rpc("fn_gerar_parcelas_recursos_proprios" as never, {
    p_obra: obraId,
    p_entrada_pct: p.entradaPct,
    p_entrada_valor: p.entradaValor,
    p_entrada_data: p.entradaData,
    p_n_parcelas: p.nParcelas,
    p_primeira_data: p.primeiraData,
  } as never);
  falha(error);
  return Number(data ?? 0);
}

export async function criarParcela(obraId: string, tipo: "entrada" | "parcela", vencimento: string, valor: number): Promise<void> {
  const { error } = await supabase
    .from("obra_recebimento_parcelas" as never)
    .insert({ obra_id: obraId, tipo, vencimento, valor } as never);
  falha(error);
}

export async function atualizarParcela(id: number, campos: { vencimento?: string; valor?: number }): Promise<void> {
  const { error } = await supabase.from("obra_recebimento_parcelas" as never).update(campos as never).eq("id", id);
  falha(error);
}

export async function excluirParcela(id: number): Promise<void> {
  const { error } = await supabase.from("obra_recebimento_parcelas" as never).delete().eq("id", id);
  falha(error);
}

// Parcela em aberto mais antiga: a tela sugere esta ao registrar um adiantamento
export async function getParcelaSugerida(obraId: string): Promise<number | null> {
  const { data, error } = await supabase.rpc("fn_parcela_aberta_mais_antiga" as never, { p_obra: obraId } as never);
  falha(error);
  return data == null ? null : Number(data);
}

// ── Cronograma calculado no banco (M06a/M06b) ─────────────────────────────────

export async function getCronogramaLinhas(obraId: string): Promise<CronogramaLinha[]> {
  const { data, error } = await supabase
    .from("vw_obra_cronograma_calc" as never)
    .select("*")
    .eq("obra_id", obraId)
    .order("mes_idx", { ascending: true });
  falha(error);
  return (data ?? []) as unknown as CronogramaLinha[];
}

export async function getCronogramaResumo(obraId: string): Promise<CronogramaResumo | null> {
  const { data, error } = await supabase
    .from("vw_obra_cronograma_resumo" as never)
    .select("*")
    .eq("obra_id", obraId)
    .maybeSingle();
  falha(error);
  return (data as unknown as CronogramaResumo) ?? null;
}

// % do mês para n meses: linear (100/n) ou curva S; o último mês absorve a diferença (soma 100)
export async function gerarPercentuais(n: number, modo: "linear" | "s"): Promise<number[]> {
  const { data, error } = await supabase.rpc("fn_cronograma_gerar" as never, { p_n: n, p_modo: modo } as never);
  falha(error);
  return ((data ?? []) as unknown as (number | string)[]).map(Number);
}
