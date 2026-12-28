"use client";
import { createClient } from "@/lib/supabase/client";
import type {
  DocumentoGrupo, DocumentoTipo, DocSituacao, DocFaltante, PendenciaDoc,
} from "@/types/app.types";

const supabase = createClient();

// Toda a regra (permissão, workspace, datas) está nas funções do banco (migration 067);
// aqui só chamamos. As mensagens de erro do banco já vêm em português.
async function chamar<T>(fn: string, args: Record<string, unknown>): Promise<T> {
  const { data, error } = await supabase.rpc(fn as never, args as never);
  if (error) throw new Error(error.message);
  return (data ?? []) as T;
}

interface Alvo { leadId?: string | null; obraId?: string | null; etapaAlvo?: string | null }

// Situação de cada documento de um lead ou de uma obra. Para obra, o lead de origem é resolvido pelo banco.
export function getSituacaoDocs({ leadId, obraId, etapaAlvo }: Alvo): Promise<DocSituacao[]> {
  return chamar<DocSituacao[]>("fn_docs_situacao", {
    p_lead: obraId ? null : leadId ?? null,
    p_obra: obraId ?? null,
    p_etapa_alvo: etapaAlvo ?? null,
  });
}

// O que falta (ou venceu) ao entrar em etapaAlvo. Só informa: nunca trava.
export function getDocsFaltantes({ leadId, obraId, etapaAlvo }: Alvo): Promise<DocFaltante[]> {
  return chamar<DocFaltante[]>("fn_docs_faltantes", {
    p_lead: obraId ? null : leadId ?? null,
    p_obra: obraId ?? null,
    p_etapa_alvo: etapaAlvo ?? null,
  });
}

export async function getGruposDocumento(): Promise<DocumentoGrupo[]> {
  const { data, error } = await supabase
    .from("documento_grupos")
    .select("slug, nome, ordem, aparece_na_etapa_obra")
    .order("ordem");
  if (error) throw error;
  return (data ?? []) as unknown as DocumentoGrupo[];
}

export async function getTiposDocumento(): Promise<DocumentoTipo[]> {
  const { data, error } = await supabase
    .from("documento_tipos")
    .select("*")
    .order("ordem");
  if (error) throw error;
  return (data ?? []) as unknown as DocumentoTipo[];
}

export async function atualizarTipoDocumento(id: number, patch: Partial<DocumentoTipo>): Promise<void> {
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  const { id: _id, grupo_slug, secao, slug, ...campos } = patch as DocumentoTipo;
  const { error } = await supabase.from("documento_tipos").update(campos as never).eq("id", id);
  if (error) throw error;
}

export async function atualizarGrupoDocumento(slug: string, patch: Partial<DocumentoGrupo>): Promise<void> {
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  const { slug: _slug, ordem, ...campos } = patch as DocumentoGrupo;
  const { error } = await supabase.from("documento_grupos").update(campos as never).eq("slug", slug);
  if (error) throw error;
}

// ── Criar, apagar e saber se um tipo já está em uso (migration 068) ───────────

// Texto sem acento, minúsculo e sem espaço sobrando (mesma regra de fn_norm_texto, usada nos municípios)
export function normalizarTexto(t: string): string {
  return t.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase().replace(/\s+/g, " ").trim();
}

export function municipiosDeTexto(texto: string): string[] {
  return Array.from(new Set(texto.split(/[,;\n]/).map(normalizarTexto).filter(Boolean)));
}

// Código estável do tipo (documentos.tipo_doc), sem repetir os que já existem na mesma seção
export function slugDeNome(nome: string, existentes: string[]): string {
  const base = normalizarTexto(nome).replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "").slice(0, 40) || "documento";
  let slug = base;
  for (let i = 2; existentes.includes(slug); i++) slug = base + "_" + i;
  return slug;
}

export async function criarTipoDocumento(
  workspaceId: string,
  t: Omit<DocumentoTipo, "id" | "condicao">,
): Promise<void> {
  const { error } = await supabase
    .from("documento_tipos")
    .insert({ ...t, condicao: null, workspace_id: workspaceId } as never);
  if (error) throw new Error(error.message);
}

export async function excluirTipoDocumento(id: number): Promise<void> {
  const { error } = await supabase.from("documento_tipos").delete().eq("id", id);
  if (error) throw new Error(error.message);
}

// Se a verificação falhar, devolve true: por segurança só deixa desativar, nunca apagar.
export async function tipoDocumentoEmUso(id: number): Promise<boolean> {
  const { data, error } = await supabase.rpc("fn_tipo_documento_em_uso" as never, { p_tipo_id: id } as never);
  if (error) return true;
  return data === true;
}

// Chaves de configuração (tabela configuracoes) usadas por esta tela
export const CHAVE_LEMBRETE_MEDICAO = "docs_lembrete_primeira_medicao_dias";
export const CHAVE_LIMITE_ARMAZENAMENTO = "armazenamento_limite_mb";

export async function getConfigDocumentos(): Promise<Record<string, number | null>> {
  const { data, error } = await supabase
    .from("configuracoes")
    .select("chave, valor")
    .in("chave", [CHAVE_LEMBRETE_MEDICAO, CHAVE_LIMITE_ARMAZENAMENTO]);
  if (error) throw error;
  const r: Record<string, number | null> = { [CHAVE_LEMBRETE_MEDICAO]: null, [CHAVE_LIMITE_ARMAZENAMENTO]: null };
  for (const l of (data ?? []) as unknown as { chave: string; valor: number | null }[]) r[l.chave] = l.valor;
  return r;
}

export async function salvarConfigDocumento(workspaceId: string, chave: string, valor: number | null, descricao: string): Promise<void> {
  const { error } = await supabase
    .from("configuracoes")
    .upsert({ workspace_id: workspaceId, chave, valor, descricao } as never, { onConflict: "workspace_id,chave" });
  if (error) throw error;
}

// Pendências (listas): documentos faltando/vencidos cuja etapa de aviso já chegou
export async function getPendenciasObras(): Promise<PendenciaDoc[]> {
  const { data, error } = await supabase
    .from("vw_docs_pendencias_obras" as never)
    .select("*")
    .order("cliente");
  if (error) throw error;
  return (data ?? []) as unknown as PendenciaDoc[];
}

export async function getPendenciasLeads(): Promise<PendenciaDoc[]> {
  const { data, error } = await supabase
    .from("vw_docs_pendencias_leads" as never)
    .select("*")
    .order("cliente");
  if (error) throw error;
  return (data ?? []) as unknown as PendenciaDoc[];
}
