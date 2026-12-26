"use client";
import { createClient } from "@/lib/supabase/client";
import type { Lead } from "@/types/app.types";

const supabase = createClient();

export async function getLeads(): Promise<Lead[]> {
  const { data, error } = await supabase
    .from("leads")
    .select("*, log:lead_log(*), responsavel:profiles!leads_responsavel_id_fkey(id,nome,cargo), correspondente:correspondentes(*)")
    .order("updated_at", { ascending: false });

  if (error) throw error;
  return (data ?? []) as unknown as Lead[];
}

export async function getLead(id: string): Promise<Lead | null> {
  const { data, error } = await supabase
    .from("leads")
    .select("*, log:lead_log(*), responsavel:profiles!leads_responsavel_id_fkey(id,nome,cargo), correspondente:correspondentes(*)")
    .eq("id", id)
    .single();

  if (error) throw error;
  return data as unknown as Lead;
}

export async function createLead(payload: Omit<Lead, "id" | "created_at" | "updated_at" | "log" | "responsavel" | "correspondente">): Promise<Lead> {
  const { data, error } = await supabase
    .from("leads")
    .insert(payload as never)
    .select()
    .single();

  if (error) throw error;
  return data as unknown as Lead;
}

export async function updateLead(id: string, payload: Partial<Lead>): Promise<Lead> {
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  const { id: _id, created_at, updated_at, log, responsavel, correspondente, ...rest } = payload as Lead;
  const { data, error } = await supabase
    .from("leads")
    .update(rest as never)
    .eq("id", id)
    .select()
    .single();

  if (error) throw error;
  return data as unknown as Lead;
}

// Histórico do Cliente (Sprint 13.1) — todos os leads já vinculados a esse
// cliente_id, independente da etapa.
export async function getLeadsPorCliente(clienteId: string): Promise<Lead[]> {
  const { data, error } = await supabase
    .from("leads")
    .select("id, nome, etapa, created_at")
    .eq("cliente_id", clienteId)
    .order("created_at", { ascending: false });
  if (error) throw error;
  return (data ?? []) as unknown as Lead[];
}

export async function registrarLogLead(
  leadId: string,
  etapa: string,
  dadosExtras: Record<string, unknown> = {}
): Promise<void> {
  const { error } = await supabase.from("lead_log").insert({
    lead_id: leadId,
    etapa,
    dados_extras: dadosExtras,
  } as never);
  if (error) throw error;
}

// ─── Pausar / Encerrar / Reativar (M02c, migration 065) ───────────────────────
// Toda a regra (permissão, datas, histórico) está nas funções do banco; aqui só chamamos.
async function chamar<T>(fn: string, args: Record<string, unknown>): Promise<T> {
  const { data, error } = await supabase.rpc(fn as never, args as never);
  if (error) throw new Error(error.message);
  return data as T;
}

export async function pausarLead(leadId: string, a: { motivoId: number; detalhe?: string; previsao?: string | null; desde?: string | null }): Promise<void> {
  await chamar("fn_pausar_lead", {
    p_lead: leadId, p_motivo: a.motivoId, p_detalhe: a.detalhe ?? null,
    p_previsao: a.previsao || null, p_desde: a.desde || null,
  });
}

export async function retomarLead(leadId: string): Promise<void> {
  await chamar("fn_retomar_lead", { p_lead: leadId });
}

export async function prorrogarPausaLead(leadId: string, novaPrevisao: string): Promise<void> {
  await chamar("fn_prorrogar_pausa_lead", { p_lead: leadId, p_nova_previsao: novaPrevisao });
}

export async function encerrarLead(leadId: string, a: { tipo: "desistiu" | "cancelado"; motivoId: number; detalhe?: string; lembrarMeses?: number | null; em?: string | null }): Promise<void> {
  await chamar("fn_encerrar_lead", {
    p_lead: leadId, p_tipo: a.tipo, p_motivo: a.motivoId, p_detalhe: a.detalhe ?? null,
    p_lembrar_meses: a.lembrarMeses ?? null, p_em: a.em || null,
  });
}

// Abre um lead novo em Simulação para o mesmo cliente; devolve o id do lead novo.
export async function reativarLead(leadId: string): Promise<string> {
  const r = await chamar<{ lead_id: string }>("fn_reativar_lead", { p_lead: leadId });
  return r.lead_id;
}

// ─── Processo anterior de um lead reativado (migration 066) ───────────────────
export interface ObraAnterior {
  id: string;
  cliente: string;
  etapa_guardada: string | null;
  lead_id: string | null;
  created_at: string;
}

export interface ProcessoAnterior {
  anterior: Lead | null;            // o lead encerrado de onde este veio
  obraAnterior: ObraAnterior | null; // ou a obra encerrada de onde este veio
  primeiraEntrada: string | null;   // quando o cliente entrou pela primeira vez (início da cadeia)
}

async function getObraResumo(id: string): Promise<ObraAnterior | null> {
  const { data } = await supabase
    .from("obras")
    .select("id, cliente, etapa_guardada, lead_id, created_at")
    .eq("id", id)
    .maybeSingle();
  return (data as unknown as ObraAnterior) ?? null;
}

// Sobe a cadeia (lead reativado -> lead/obra encerrado -> ...) até o primeiro contato do cliente.
export async function getProcessoAnterior(lead: Lead): Promise<ProcessoAnterior | null> {
  if (!lead.lead_anterior_id && !lead.obra_anterior_id) return null;

  let anterior: Lead | null = null;
  let obraAnterior: ObraAnterior | null = null;
  if (lead.lead_anterior_id) anterior = await getLead(lead.lead_anterior_id).catch(() => null);
  else if (lead.obra_anterior_id) obraAnterior = await getObraResumo(lead.obra_anterior_id);

  let primeira: string | null = null;
  let atual: Lead | null = anterior;
  let obra: ObraAnterior | null = obraAnterior;
  for (let i = 0; i < 10; i++) {
    if (atual) {
      primeira = atual.log?.find((l) => l.etapa === "leads")?.created_at ?? atual.created_at;
      if (atual.lead_anterior_id) { atual = await getLead(atual.lead_anterior_id).catch(() => null); continue; }
      if (atual.obra_anterior_id) { obra = await getObraResumo(atual.obra_anterior_id); atual = null; continue; }
      break;
    }
    if (obra) {
      if (obra.lead_id) { atual = await getLead(obra.lead_id).catch(() => null); obra = null; if (atual) continue; }
      else { primeira = obra.created_at; }
    }
    break;
  }
  return { anterior, obraAnterior, primeiraEntrada: primeira };
}
