"use client";
import { createClient } from "@/lib/supabase/client";
import type { Obra, Medicao, MotivoRetorno } from "@/types/app.types";

const supabase = createClient();

// Nome de exibição da obra — "cliente" é a coluna real e sempre preenchida;
// "nome" existe só por legado e várias obras (ex: as importadas) ficam com
// ele nulo. Ver histórico: obra.nome sumindo em listas/selects do Financeiro.
function nomeObra(o: Pick<Obra, "cliente" | "nome">): string {
  return (o.cliente ?? o.nome ?? "").trim();
}

// Ordem padrão do sistema inteiro: nome da obra A→Z, ignorando acento e
// caixa (ex: "Ana, Álvaro, Bruno..."). Centralizado aqui — todo componente
// que usa getObras()/useObras() herda essa ordenação automaticamente, sem
// precisar ordenar de novo na tela. Exportada pra useObras() reaplicar
// depois de updates otimistas locais (nova obra criada, nome editado etc.).
export function ordenarPorNome(obras: Obra[]): Obra[] {
  return [...obras].sort((a, b) => nomeObra(a).localeCompare(nomeObra(b), "pt-BR", { sensitivity: "base" }));
}

export async function getObras(): Promise<Obra[]> {
  const { data, error } = await supabase
    .from("obras")
    .select("*, log:obra_log(*), historico_etapas:obra_etapa_historico(etapa, entrou_em, saiu_em, direcao), medicoes(*), correspondente:correspondentes(*)");

  if (error) throw error;
  return ordenarPorNome((data ?? []) as unknown as Obra[]);
}

export async function getObra(id: string): Promise<Obra | null> {
  const { data, error } = await supabase
    .from("obras")
    .select("*, log:obra_log(*), historico_etapas:obra_etapa_historico(etapa, entrou_em, saiu_em, direcao), medicoes(*), correspondente:correspondentes(*)")
    .eq("id", id)
    .single();

  if (error) throw error;
  return data as unknown as Obra;
}

export async function createObra(payload: Omit<Obra, "id" | "created_at" | "updated_at" | "log" | "medicoes" | "correspondente">): Promise<Obra> {
  const { data, error } = await supabase
    .from("obras")
    .insert(payload as never)
    .select("*, correspondente:correspondentes(*)")
    .single();

  if (error) throw error;
  return data as unknown as Obra;
}

export async function updateObra(id: string, payload: Partial<Obra>): Promise<Obra> {
  // historico_etapas é um join (não é coluna) e composicao_inconsistente é coluna calculada pelo banco (063):
  // mandar qualquer um dos dois derruba o update inteiro.
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  const { id: _id, created_at, updated_at, log, medicoes, correspondente, historico_etapas, composicao_inconsistente, ...rest } = payload as Obra & { composicao_inconsistente?: boolean };
  const { data, error } = await supabase
    .from("obras")
    .update(rest as never)
    .eq("id", id)
    .select("*, correspondente:correspondentes(*)")
    .single();

  if (error) throw error;
  return data as unknown as Obra;
}

// O que existe ligado à obra (fn_resumo_exclusao_obra, M06c): a tela mostra antes de pedir a confirmação.
export interface ResumoExclusaoObra {
  adiantamentos_qtd: number;
  adiantamentos_valor: number;
  repasses_medicao_qtd: number;
  repasses_medicao_valor: number;
  parcelas_qtd: number;
  parcelas_com_pagamento: number;
  medicoes_qtd: number;
  lancamentos_repasse_qtd: number;
  lancamentos_bloqueiam_qtd: number;
}

export async function getResumoExclusaoObra(id: string): Promise<ResumoExclusaoObra> {
  const { data, error } = await supabase.rpc("fn_resumo_exclusao_obra" as never, { p_obra: id } as never);
  if (error) throw error;
  return data as unknown as ResumoExclusaoObra;
}

// Apaga a obra. obra_log, medicoes, historico, documentos, recebimentos (com o lançamento de cada um),
// alocações e parcelas saem em cascata. Lançamentos manuais ligados à obra continuam BLOQUEANDO a exclusão
// (lancamentos.obra_id não tem ON DELETE): mensagem clara em vez de estourar erro de FK ou apagar o financeiro
// sem querer.
export async function deleteObra(id: string): Promise<void> {
  try {
    const resumo = await getResumoExclusaoObra(id);
    if (resumo.lancamentos_bloqueiam_qtd > 0) {
      throw new Error(`Esta obra tem ${resumo.lancamentos_bloqueiam_qtd} lançamento(s) no Financeiro. Remova ou desvincule esses lançamentos antes de apagar a obra.`);
    }
  } catch (e) {
    if ((e as Error)?.message?.startsWith("Esta obra tem")) throw e;
    // se o resumo falhar, o próprio banco recusa a exclusão com a mensagem real
  }

  const { error } = await supabase.from("obras").delete().eq("id", id);
  if (error) throw error;
}

export async function registrarLogObra(obraId: string, etapa: string): Promise<void> {
  const { error } = await supabase
    .from("obra_log")
    .insert({ obra_id: obraId, etapa } as never);
  if (error) throw error;
}

// ─── Pausar / Encerrar / Reativar / Mudar de etapa (M02, migrations 063 e 064) ────
// Toda a regra (permissão, datas, histórico) está nas funções do banco; aqui só chamamos.
// As mensagens de erro do banco já vêm em português e são mostradas como estão.
async function chamar<T>(fn: string, args: Record<string, unknown>): Promise<T> {
  const { data, error } = await supabase.rpc(fn as never, args as never);
  if (error) throw new Error(error.message);
  return data as T;
}

export async function getMotivos(contexto: MotivoRetorno["contexto"]): Promise<MotivoRetorno[]> {
  const { data, error } = await supabase
    .from("motivos_retorno")
    .select("id, contexto, nome, ordem, ativo")
    .eq("contexto", contexto)
    .eq("ativo", true)
    .order("ordem");
  if (error) throw error;
  return (data ?? []) as unknown as MotivoRetorno[];
}

export interface OpcoesMudarEtapa {
  dataEntrega?: string | null;   // obrigatória ao mudar para Entregue (AAAA-MM-DD)
  aconteceuEm?: string | null;   // opcional: a mudança aconteceu em outro dia
  motivoId?: number | null;
  obs?: string | null;
}

export async function mudarEtapaObra(obraId: string, etapa: string, op: OpcoesMudarEtapa = {}): Promise<void> {
  await chamar("fn_mudar_etapa_obra", {
    p_obra: obraId, p_etapa: etapa,
    p_motivo: op.motivoId ?? null, p_obs: op.obs ?? null,
    p_data_entrega: op.dataEntrega ?? null, p_aconteceu_em: op.aconteceuEm ?? null,
  });
}

export async function pausarObra(obraId: string, a: { motivoId: number; detalhe?: string; previsao?: string | null; desde?: string | null }): Promise<void> {
  await chamar("fn_pausar_obra", {
    p_obra: obraId, p_motivo: a.motivoId, p_detalhe: a.detalhe ?? null,
    p_previsao: a.previsao || null, p_desde: a.desde || null,
  });
}

export async function retomarObra(obraId: string): Promise<void> {
  await chamar("fn_retomar_obra", { p_obra: obraId });
}

export async function prorrogarPausa(obraId: string, novaPrevisao: string): Promise<void> {
  await chamar("fn_prorrogar_pausa", { p_obra: obraId, p_nova_previsao: novaPrevisao });
}

export async function encerrarObra(obraId: string, a: { tipo: "desistiu" | "cancelado"; motivoId: number; detalhe?: string; lembrarMeses?: number | null; em?: string | null }): Promise<void> {
  await chamar("fn_encerrar_obra", {
    p_obra: obraId, p_tipo: a.tipo, p_motivo: a.motivoId, p_detalhe: a.detalhe ?? null,
    p_lembrar_meses: a.lembrarMeses ?? null, p_em: a.em || null,
  });
}

// Abre um processo novo (lead em Simulação) para o mesmo cliente; devolve o id do lead.
export async function reativarObra(obraId: string): Promise<string> {
  const r = await chamar<{ lead_id: string }>("fn_reativar_obra", { p_obra: obraId });
  return r.lead_id;
}

// "Aconteceu em": data real em que a obra entrou na etapa inicial (só logo na criação).
export async function definirInicioObra(obraId: string, data: string): Promise<void> {
  await chamar("fn_definir_inicio_obra", { p_obra: obraId, p_data: data });
}

// Histórico do Cliente (Sprint 13.1) — todas as obras já vinculadas a esse
// cliente_id, independente da etapa.
export async function getObrasPorCliente(clienteId: string): Promise<Obra[]> {
  const { data, error } = await supabase
    .from("obras")
    .select("id, cliente, nome, etapa, created_at")
    .eq("cliente_id", clienteId)
    .order("created_at", { ascending: false });
  if (error) throw error;
  return (data ?? []) as unknown as Obra[];
}

// ─── Medições ─────────────────────────────────────────────────────────────────
export async function upsertMedicao(medicao: Partial<Medicao> & { obra_id: string }): Promise<Medicao> {
  // Nunca enviar campos gerenciados pelo DB
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  const { id, created_at, updated_at, ...fields } = medicao as Medicao;

  if (id) {
    const { data, error } = await supabase
      .from("medicoes")
      .update(fields as never)
      .eq("id", id)
      .select()
      .single();
    if (error) throw error;
    return data as unknown as Medicao;
  } else {
    const { data, error } = await supabase
      .from("medicoes")
      .insert(fields as never)
      .select()
      .single();
    if (error) throw error;
    return data as unknown as Medicao;
  }
}

export async function deleteMedicao(id: string): Promise<void> {
  const { error } = await supabase.from("medicoes").delete().eq("id", id);
  if (error) throw error;
}
