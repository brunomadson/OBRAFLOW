"use client";
import { useState, useEffect, useRef, useCallback } from "react";
import {
  getDocumentos,
  uploadDocumento,
  getDocumentoUrl,
  deleteDocumento,
  marcarJaTenho,
  definirDatasDocumento,
  vincularLinkDocumento,
  substituirMarcado,
  removerMarcado,
} from "@/services/documentos.service";
import { getSituacaoDocs, getGruposDocumento } from "@/services/documentoCatalogo.service";
import { registrarHistorico } from "@/services/historico.service";
import { useAuth } from "@/contexts/AuthContext";
import { usePermissoes } from "@/hooks/usePermissoes";
import { fmtDate } from "@/lib/utils";
import ModalDataDocumento from "./ModalDataDocumento";
import Modal, { ModalHeader } from "@/components/ui/Modal";
import Button from "@/components/ui/Button";
import type { Documento, DocSituacao, DocumentoGrupo, EtapaObra } from "@/types/app.types";
import toast from "react-hot-toast";

// ── Tipos internos (a seção de Medições ainda é fixa; o resto vem do catálogo, M03) ──

interface TipoDoc {
  id: string;
  label: string;
  multiple?: boolean;
  opcional?: boolean;
  accept?: string;
}

// ── Ordem das etapas de obra ──────────────────────────────────────────────────

const ORDEM: EtapaObra[] = [
  "projeto", "licencas", "eng_caixa", "conformidade",
  "contrato", "execucao", "entregue",
];

function gte(atual: EtapaObra | undefined, minima: EtapaObra): boolean {
  // Stand By não está na ORDEM (indexOf = -1) — trata como "ainda não avançou".
  if (!atual || !ORDEM.includes(atual)) return false;
  return ORDEM.indexOf(atual) >= ORDEM.indexOf(minima);
}

const PLS_NUMS = ["01", "02", "03", "04", "05"];

const PLS_TIPOS: TipoDoc[] = [
  { id: "excel", label: "Planilha Excel", accept: ".xlsx,.xls,.ods,.csv" },
  { id: "pdf",   label: "Relatório PDF",  accept: ".pdf" },
  { id: "fotos", label: "Fotos da Medição", multiple: true, accept: "image/*" },
];

// ── Utilitários ───────────────────────────────────────────────────────────────

function fmtBytes(n: number | null): string {
  if (!n) return "—";
  if (n < 1024)        return `${n} B`;
  if (n < 1_048_576)   return `${(n / 1024).toFixed(1)} KB`;
  return `${(n / 1_048_576).toFixed(1)} MB`;
}

function fmtDt(iso: string): string {
  return new Date(iso).toLocaleString("pt-BR", {
    day: "2-digit", month: "2-digit", year: "2-digit",
    hour: "2-digit", minute: "2-digit",
  });
}

// ── Ícones SVG ────────────────────────────────────────────────────────────────

function IconUpload() {
  return (
    <svg width="13" height="13" viewBox="0 0 14 14" fill="none">
      <path d="M7 1v8M4 4l3-3 3 3M2 11v.5A.5.5 0 002.5 12h9a.5.5 0 00.5-.5V11"
        stroke="currentColor" strokeWidth="1.3" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}

function IconDownload() {
  return (
    <svg width="12" height="12" viewBox="0 0 12 12" fill="none">
      <path d="M6 1v7M3.5 5.5L6 8l2.5-2.5M1 10v.5A.5.5 0 001.5 11h9a.5.5 0 00.5-.5V10"
        stroke="currentColor" strokeWidth="1.2" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}

function IconTrash() {
  return (
    <svg width="12" height="12" viewBox="0 0 14 14" fill="none">
      <path d="M2 3.5h10M5.5 3.5V2.5a.5.5 0 01.5-.5h2a.5.5 0 01.5.5v1M5.5 6.5v4M8.5 6.5v4M3 3.5l.667 7.5a.5.5 0 00.5.5h5.667a.5.5 0 00.5-.5L11 3.5"
        stroke="currentColor" strokeWidth="1.2" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}

function IconFile() {
  return (
    <svg width="14" height="14" viewBox="0 0 14 14" fill="none">
      <path d="M8 1H3a1 1 0 00-1 1v10a1 1 0 001 1h8a1 1 0 001-1V5L8 1z"
        stroke="currentColor" strokeWidth="1.2" strokeLinecap="round" strokeLinejoin="round" />
      <path d="M8 1v4h4" stroke="currentColor" strokeWidth="1.2" strokeLinecap="round" />
    </svg>
  );
}

// ── FileRow ───────────────────────────────────────────────────────────────────

function FileRow({
  doc, label, onDelete,
}: {
  doc: Documento;
  label?: string;
  onDelete: (doc: Documento) => Promise<void>;
}) {
  const { pode } = usePermissoes();
  const [busy, setBusy] = useState(false);

  const handleDownload = async () => {
    setBusy(true);
    try {
      const url = await getDocumentoUrl(doc.id);
      window.open(url, "_blank");
    } catch {
      toast.error("Erro ao baixar arquivo");
    } finally { setBusy(false); }
  };

  const handleDel = async () => {
    if (!confirm(`Remover "${doc.nome_arquivo}"?`)) return;
    setBusy(true);
    try { await onDelete(doc); }
    catch { toast.error("Erro ao remover"); setBusy(false); }
  };

  return (
    <div className="flex items-center gap-2 py-2 px-3 bg-blue-50 border border-blue-100 rounded-lg">
      <span className="text-blue-400 flex-shrink-0"><IconFile /></span>
      <div className="flex-1 min-w-0">
        <p className="text-[12px] font-semibold text-slate-800 truncate">{label ?? doc.nome_arquivo}</p>
        <p className="text-[10px] text-slate-400 truncate">
          {doc.nome_arquivo} · {fmtBytes(doc.tamanho_bytes)} · {fmtDt(doc.created_at)}
        </p>
      </div>
      <button onClick={handleDownload} disabled={busy}
        title="Baixar" className="text-blue-400 hover:text-blue-600 p-1 disabled:opacity-40 flex-shrink-0">
        <IconDownload />
      </button>
      {pode("documentos", "excluir") && (
        <button onClick={handleDel} disabled={busy}
          title="Remover" className="text-slate-300 hover:text-red-400 p-1 disabled:opacity-40 flex-shrink-0">
          <IconTrash />
        </button>
      )}
    </div>
  );
}

// ── DocTypeRow ─────────────────────────────────────────────────────────────────

function DocTypeRow({
  tipo, docs, leadId, obraId, secao, onUploaded, onDeleted,
}: {
  tipo: TipoDoc;
  docs: Documento[];
  leadId?: string;
  obraId?: string;
  secao: string;
  onUploaded: (doc: Documento) => void;
  onDeleted: (id: string) => void;
}) {
  const { profile } = useAuth();
  const { pode } = usePermissoes();
  const nomeUsuario = profile?.nome ?? "Sistema";
  const inputRef = useRef<HTMLInputElement>(null);
  const [uploading, setUploading] = useState(false);

  const podeCriar = pode("documentos", "criar") && pode(leadId ? "comercial" : "obras", "criar");
  const typeDocs = docs.filter((d) => d.tipo_doc === tipo.id);
  const hasDoc = typeDocs.length > 0;
  const canUpload = (tipo.multiple || !hasDoc) && podeCriar;

  const handleUpload = async (files: FileList | null) => {
    if (!files || files.length === 0) return;
    setUploading(true);
    try {
      for (const file of Array.from(files)) {
        const novo = await uploadDocumento({
          file, lead_id: leadId, obra_id: obraId, secao, tipo_doc: tipo.id,
        });
        onUploaded(novo);
        await registrarHistorico({
          lead_id: leadId ?? null, obra_id: obraId ?? null, servico_id: null,
          tipo: "documento", acao: `anexou o documento "${tipo.label}".`,
          usuario_nome: nomeUsuario, usuario_id: null,
          setor: obraId ? "obras" : "comercial", etapa: null,
        }).catch(() => {});
      }
      toast.success(files.length > 1 ? `${files.length} arquivos enviados!` : "Arquivo enviado!");
    } catch {
      toast.error("Erro ao enviar arquivo");
    } finally {
      setUploading(false);
      if (inputRef.current) inputRef.current.value = "";
    }
  };

  const handleDelete = async (doc: Documento) => {
    await deleteDocumento(doc);
    onDeleted(doc.id);
    await registrarHistorico({
      lead_id: leadId ?? null, obra_id: obraId ?? null, servico_id: null,
      tipo: "documento", acao: `removeu o documento "${tipo.label}".`,
      usuario_nome: nomeUsuario, usuario_id: null,
      setor: obraId ? "obras" : "comercial", etapa: null,
    }).catch(() => {});
  };

  return (
    <div className="mb-3 last:mb-0">
      <div className="flex items-center justify-between mb-1.5">
        <div className="flex items-center gap-1.5">
          <span className="text-[12px] font-semibold text-slate-700">{tipo.label}</span>
          {tipo.opcional && (
            <span className="text-[9px] bg-slate-100 text-slate-400 font-bold px-1.5 py-0.5 rounded uppercase tracking-wider">opcional</span>
          )}
        </div>
        {canUpload && (
          <button
            type="button"
            onClick={() => inputRef.current?.click()}
            disabled={uploading}
            className="flex items-center gap-1 text-[11px] text-blue-500 hover:text-blue-700 font-semibold disabled:opacity-50 transition-colors"
          >
            {uploading ? (
              <span className="text-slate-400">Enviando...</span>
            ) : (
              <><IconUpload /><span>{tipo.multiple && hasDoc ? "Adicionar" : "Enviar"}</span></>
            )}
          </button>
        )}
        <input
          ref={inputRef}
          type="file"
          className="hidden"
          multiple={tipo.multiple}
          accept={tipo.accept ?? "*/*"}
          onChange={(e) => handleUpload(e.target.files)}
        />
      </div>

      <div className="space-y-1">
        {typeDocs.map((doc, idx) => (
          <FileRow
            key={doc.id}
            doc={doc}
            label={tipo.multiple ? `${tipo.label} ${idx + 1}` : undefined}
            onDelete={handleDelete}
          />
        ))}
        {!hasDoc && (
          <div className="py-2 px-3 bg-slate-50 border border-dashed border-slate-200 rounded-lg text-center">
            <p className="text-[11px] text-slate-300">Nenhum arquivo enviado</p>
          </div>
        )}
      </div>
    </div>
  );
}

// ── Accordion ──────────────────────────────────────────────────────────────────

function Accordion({
  numero, titulo, badgeCount, extra, defaultOpen = false, children,
}: {
  numero: string;
  titulo: string;
  badgeCount?: number;
  extra?: React.ReactNode;
  defaultOpen?: boolean;
  children: React.ReactNode;
}) {
  const [open, setOpen] = useState(defaultOpen);

  return (
    <div className="border border-slate-200 rounded-xl overflow-hidden mb-3">
      <button
        type="button"
        onClick={() => setOpen(!open)}
        className="w-full flex items-center justify-between px-4 py-3 bg-white hover:bg-slate-50 transition-colors"
      >
        <div className="flex items-center gap-2.5">
          <span className="w-7 h-7 bg-blue-500 text-white rounded-lg text-[12px] font-bold flex items-center justify-center flex-shrink-0">
            {numero}
          </span>
          <span className="text-[13px] font-bold text-slate-800">{titulo}</span>
          {!!badgeCount && badgeCount > 0 && (
            <span className="text-[10px] bg-emerald-100 text-emerald-700 font-bold px-1.5 py-0.5 rounded-full">
              {badgeCount} arquivo{badgeCount !== 1 ? "s" : ""}
            </span>
          )}
          {extra}
        </div>
        <span className={`text-slate-400 transition-transform duration-200 ${open ? "rotate-180" : ""}`}>
          ▾
        </span>
      </button>
      {open && (
        <div className="px-4 pt-3 pb-4 border-t border-slate-100">
          {children}
        </div>
      )}
    </div>
  );
}

function SubAccordion({
  titulo, badgeCount, children,
}: {
  titulo: string;
  badgeCount?: number;
  children: React.ReactNode;
}) {
  const [open, setOpen] = useState(false);

  return (
    <div className="border border-slate-100 rounded-xl overflow-hidden mb-2 ml-1">
      <button
        type="button"
        onClick={() => setOpen(!open)}
        className="w-full flex items-center justify-between px-3 py-2.5 bg-slate-50 hover:bg-slate-100 transition-colors"
      >
        <div className="flex items-center gap-2">
          <span className="text-[12px] font-bold text-slate-700">{titulo}</span>
          {!!badgeCount && badgeCount > 0 && (
            <span className="text-[10px] bg-emerald-100 text-emerald-700 font-bold px-1.5 py-0.5 rounded-full">
              {badgeCount}
            </span>
          )}
        </div>
        <span className={`text-slate-400 text-[11px] transition-transform duration-200 ${open ? "rotate-180" : ""}`}>
          ▾
        </span>
      </button>
      {open && (
        <div className="px-3 pt-2.5 pb-3 border-t border-slate-100 bg-white">
          {children}
        </div>
      )}
    </div>
  );
}

// ── Documentos do catálogo (M03): situação vem do banco, só como aviso ─────────

const TITULO_SUBSECAO: Record<string, string> = {
  conjuge: "Documentos do Cônjuge",
  dependente_1: "Documentos do Dependente",
};

function dia(iso: string | null | undefined): string {
  if (!iso) return "";
  return new Date(iso).toLocaleDateString("pt-BR", { timeZone: "America/Fortaleza" });
}

function ChipSituacao({ s }: { s: DocSituacao }) {
  if (s.situacao === "enviado") {
    return <span className="text-[10px] font-bold px-1.5 py-0.5 rounded bg-emerald-100 text-emerald-700">✓ Enviado</span>;
  }
  if (s.situacao === "vencido") {
    return <span className="text-[10px] font-bold px-1.5 py-0.5 rounded bg-red-100 text-red-600">Vencido</span>;
  }
  if (!s.obrigatorio) {
    return <span className="text-[10px] font-bold px-1.5 py-0.5 rounded bg-slate-100 text-slate-500">Não enviado</span>;
  }
  return (
    <span className={`text-[10px] font-bold px-1.5 py-0.5 rounded ${s.aviso_agora ? "bg-red-100 text-red-600" : "bg-amber-100 text-amber-700"}`}>
      Faltando
    </span>
  );
}

// "3 de 5 obrigatórios · 0 de 1 opcional" e a cor do grupo: verde (tudo certo), âmbar (falta algo, ainda sem aviso),
// vermelho (falta o que já deveria ter ou há vencido)
function ResumoGrupo({ rows }: { rows: DocSituacao[] }) {
  const obrig = rows.filter((r) => r.obrigatorio);
  const opc = rows.filter((r) => !r.obrigatorio);
  const okObrig = obrig.filter((r) => r.situacao === "enviado").length;
  const okOpc = opc.filter((r) => r.situacao === "enviado").length;
  const vermelho = rows.some((r) => r.situacao === "vencido" || (r.aviso_agora && r.situacao !== "enviado"));
  const ambar = obrig.some((r) => r.situacao !== "enviado");
  const cor = vermelho ? "bg-red-100 text-red-600" : ambar ? "bg-amber-100 text-amber-700" : "bg-emerald-100 text-emerald-700";
  return (
    <span className={`text-[10px] font-bold px-1.5 py-0.5 rounded-full ${cor}`}>
      {okObrig} de {obrig.length} obrigatórios{opc.length > 0 ? ` · ${okOpc} de ${opc.length} opcionais` : ""}
    </span>
  );
}

function LinhaDoc({ s, arquivos, ownerLeadId, ownerObraId, podeVer, onMudou }: {
  s: DocSituacao;
  arquivos: Documento[];
  ownerLeadId?: string;
  ownerObraId?: string;
  podeVer: boolean;
  onMudou: () => void;
}) {
  const { profile } = useAuth();
  const { pode } = usePermissoes();
  const nomeUsuario = profile?.nome ?? "Sistema";
  const inputRef = useRef<HTMLInputElement>(null);
  const [busy, setBusy] = useState(false);
  const [datas, setDatas] = useState<null | { modo: "upload" | "marcar"; files?: File[] }>(null);
  const [linkAberto, setLinkAberto] = useState(false);
  const [link, setLink] = useState("");

  const podeCriar = pode("documentos", "criar") && pode(ownerObraId || !ownerLeadId ? "obras" : "comercial", "criar");
  const podeExcluir = pode("documentos", "excluir");
  const marcado = arquivos.find((a) => a.origem === "marcado");
  const comLink = arquivos.filter((a) => a.origem === "link_drive");
  const comArquivo = arquivos.filter((a) => !a.origem || a.origem === "upload");

  const historico = (acao: string) =>
    registrarHistorico({
      lead_id: ownerLeadId ?? null, obra_id: ownerObraId ?? null, servico_id: null,
      tipo: "documento", acao, usuario_nome: nomeUsuario, usuario_id: null,
      setor: ownerObraId ? "obras" : "comercial", etapa: null,
    }).catch(() => {});

  const executarUpload = async (files: File[], d: { emitido_em: string | null; vence_em: string | null } | null) => {
    setBusy(true);
    try {
      let pendente = marcado;
      for (const file of files) {
        const novo = await uploadDocumento({
          file, lead_id: ownerLeadId, obra_id: ownerObraId, secao: s.secao, tipo_doc: s.slug,
        });
        if (d) await definirDatasDocumento(novo.id, d);
        if (pendente) { await substituirMarcado(pendente, novo); pendente = undefined; }
        await historico(`anexou o documento "${s.nome}".`);
      }
      toast.success(files.length > 1 ? `${files.length} arquivos enviados!` : "Arquivo enviado!");
      onMudou();
    } catch (e) {
      toast.error((e as Error).message || "Erro ao enviar arquivo");
    } finally {
      setBusy(false);
      if (inputRef.current) inputRef.current.value = "";
    }
  };

  const escolheuArquivos = (lista: FileList | null) => {
    if (!lista || lista.length === 0) return;
    const files = Array.from(lista);
    if (s.validade_dias) setDatas({ modo: "upload", files });
    else void executarUpload(files, null);
  };

  const executarMarcar = async (d: { emitido_em: string | null; vence_em: string | null } | null) => {
    setBusy(true);
    try {
      await marcarJaTenho({ lead_id: ownerLeadId, obra_id: ownerObraId, secao: s.secao, tipo_doc: s.slug, ...(d ?? {}) });
      await historico(`marcou o documento "${s.nome}" como já tenho (está no Drive).`);
      toast.success("Marcado como já tenho");
      onMudou();
    } catch (e) {
      toast.error((e as Error).message || "Não foi possível marcar");
    } finally { setBusy(false); }
  };

  const desfazerMarcado = async () => {
    if (!marcado || !confirm(`Desfazer a marcação de "${s.nome}"?`)) return;
    setBusy(true);
    try {
      await removerMarcado(marcado.id);
      await historico(`desfez a marcação "já tenho" do documento "${s.nome}".`);
      onMudou();
    } catch (e) { toast.error((e as Error).message || "Erro ao desfazer"); }
    finally { setBusy(false); }
  };

  const salvarLink = async () => {
    if (!marcado) return;
    if (!/^https?:\/\//i.test(link.trim())) { toast.error("Cole o link completo (começa com https://)."); return; }
    setBusy(true);
    try {
      await vincularLinkDocumento(marcado.id, link.trim());
      await historico(`vinculou o link do Drive ao documento "${s.nome}".`);
      setLinkAberto(false); setLink("");
      onMudou();
    } catch (e) { toast.error((e as Error).message || "Erro ao vincular"); }
    finally { setBusy(false); }
  };

  const excluirArquivo = async (doc: Documento) => {
    await deleteDocumento(doc);
    await historico(`removeu o documento "${s.nome}".`);
    onMudou();
  };

  const temValido = s.situacao === "enviado";
  const mostrarEnviar = podeCriar && !marcado && (s.multiplo || !temValido);
  const mostrarJaTenho = podeCriar && !marcado && s.situacao !== "enviado";

  return (
    <div className="mb-3 last:mb-0">
      <div className="flex items-start justify-between gap-2 mb-1.5">
        <div className="min-w-0">
          <div className="flex items-center gap-1.5 flex-wrap">
            <span className="text-[12px] font-semibold text-slate-700">{s.nome}</span>
            {!s.obrigatorio && (
              <span className="text-[9px] bg-slate-100 text-slate-400 font-bold px-1.5 py-0.5 rounded uppercase tracking-wider">opcional</span>
            )}
            <ChipSituacao s={s} />
          </div>
          <div className="text-[10px] text-slate-400 mt-0.5 space-y-0.5">
            {s.situacao === "enviado" && s.vence_em && <p>Vence em {fmtDate(s.vence_em)}</p>}
            {s.situacao === "vencido" && <p className="text-red-500">Venceu em {fmtDate(s.vence_em)} — envie uma versão nova</p>}
            {s.origem === "marcado" && (
              <p>Já tenho (está no Drive) — marcado{s.marcado_por_nome ? ` por ${s.marcado_por_nome}` : ""}{s.marcado_em ? ` em ${dia(s.marcado_em)}` : ""}</p>
            )}
            {s.origem === "link_drive" && <p>Vinculado ao Drive</p>}
            {s.sem_data && s.situacao !== "faltando" && <p className="text-amber-600">Sem data de emissão informada</p>}
            {s.lembrete_semanal && s.proximo_lembrete && <p className="text-amber-600">Lembrete semanal — próximo em {fmtDate(s.proximo_lembrete)}</p>}
          </div>
        </div>
        <div className="flex items-center gap-2.5 flex-shrink-0">
          {mostrarEnviar && (
            <button type="button" disabled={busy} onClick={() => inputRef.current?.click()}
              className="flex items-center gap-1 text-[11px] text-blue-500 hover:text-blue-700 font-semibold disabled:opacity-50">
              <IconUpload /><span>{s.multiplo && comArquivo.length > 0 ? "Adicionar" : s.situacao === "vencido" ? "Enviar novo" : "Enviar"}</span>
            </button>
          )}
          {mostrarJaTenho && (
            <button type="button" disabled={busy}
              onClick={() => (s.validade_dias ? setDatas({ modo: "marcar" }) : void executarMarcar(null))}
              className="text-[11px] text-slate-500 hover:text-slate-800 font-semibold disabled:opacity-50">
              Já tenho
            </button>
          )}
          {marcado && podeCriar && (
            <>
              <button type="button" disabled={busy} onClick={() => inputRef.current?.click()}
                className="text-[11px] text-blue-500 hover:text-blue-700 font-semibold disabled:opacity-50">Anexar arquivo</button>
              <button type="button" disabled={busy} onClick={() => setLinkAberto(true)}
                className="text-[11px] text-blue-500 hover:text-blue-700 font-semibold disabled:opacity-50">Vincular link</button>
            </>
          )}
          {marcado && podeExcluir && (
            <button type="button" disabled={busy} onClick={desfazerMarcado}
              className="text-[11px] text-slate-400 hover:text-red-500 font-semibold disabled:opacity-50">Desfazer</button>
          )}
        </div>
        <input ref={inputRef} type="file" className="hidden" multiple={s.multiplo}
          onChange={(e) => escolheuArquivos(e.target.files)} />
      </div>

      {podeVer && (
        <div className="space-y-1">
          {comArquivo.map((doc, idx) => (
            <FileRow key={doc.id} doc={doc} label={s.multiplo ? `${s.nome} ${idx + 1}` : undefined} onDelete={excluirArquivo} />
          ))}
          {comLink.map((doc) => (
            <div key={doc.id} className="flex items-center gap-2 py-2 px-3 bg-blue-50 border border-blue-100 rounded-lg">
              <span className="text-blue-400 flex-shrink-0"><IconFile /></span>
              <a href={doc.link_externo ?? "#"} target="_blank" rel="noreferrer"
                className="flex-1 min-w-0 text-[12px] font-semibold text-blue-600 hover:underline truncate">Abrir no Drive</a>
              {podeExcluir && (
                <button type="button" onClick={async () => { if (confirm("Remover o vínculo?")) { await removerMarcado(doc.id); onMudou(); } }}
                  title="Remover" className="text-slate-300 hover:text-red-400 p-1 flex-shrink-0"><IconTrash /></button>
              )}
            </div>
          ))}
        </div>
      )}

      {datas && (
        <ModalDataDocumento
          titulo={s.nome}
          validadeDias={s.validade_dias}
          textoBotao={datas.modo === "upload" ? "Enviar" : "Marcar como já tenho"}
          onClose={() => setDatas(null)}
          onConfirmar={async (d) => {
            const ctx = datas;
            setDatas(null);
            if (ctx.modo === "upload" && ctx.files) await executarUpload(ctx.files, d);
            else await executarMarcar(d);
          }}
        />
      )}

      {linkAberto && (
        <Modal onClose={() => setLinkAberto(false)} size="sm" zIndex={1200}>
          <ModalHeader title="Vincular link do Drive" onClose={() => setLinkAberto(false)} subtitle={<span className="text-[12px] text-slate-500">{s.nome}</span>} />
          <div className="p-5 space-y-4">
            <div>
              <label className="field-label">Link do arquivo no Drive</label>
              <input value={link} onChange={(e) => setLink(e.target.value)} placeholder="https://drive.google.com/..." className="input-base" />
              <p className="text-[11px] text-slate-400 mt-1">O arquivo não é copiado: o sistema guarda só o link.</p>
            </div>
            <div className="flex justify-end gap-2">
              <Button variant="secondary" size="sm" onClick={() => setLinkAberto(false)}>Cancelar</Button>
              <Button size="sm" loading={busy} onClick={salvarLink}>Vincular</Button>
            </div>
          </div>
        </Modal>
      )}
    </div>
  );
}

// ── Componente principal ───────────────────────────────────────────────────────

interface Props {
  leadId?: string;
  obraId?: string;
  etapa?: EtapaObra;
}

export default function AbaDocumentos({ leadId, obraId, etapa }: Props) {
  const { pode } = usePermissoes();
  const podeVer = pode("documentos", "visualizar");
  const [docs, setDocs]       = useState<Documento[]>([]);
  const [sit, setSit]         = useState<DocSituacao[]>([]);
  const [grupos, setGrupos]   = useState<DocumentoGrupo[]>([]);
  const [loading, setLoading] = useState(true);

  const carregar = useCallback(async () => {
    if (!leadId && !obraId) { setLoading(false); return; }
    try {
      const [situacao, gps, arquivos] = await Promise.all([
        getSituacaoDocs({ leadId, obraId }),
        getGruposDocumento(),
        podeVer ? getDocumentos({ lead_id: leadId, obra_id: obraId }) : Promise.resolve([] as Documento[]),
      ]);
      setSit(situacao);
      setGrupos(gps);
      setDocs(arquivos.filter((d) => d.ativo !== false));
    } catch {
      toast.error("Erro ao carregar documentos");
    } finally {
      setLoading(false);
    }
  }, [leadId, obraId, podeVer]);

  useEffect(() => { void carregar(); }, [carregar]);

  const onDeleted = useCallback((id: string) => setDocs((prev) => prev.filter((d) => d.id !== id)), []);
  const onUploaded = useCallback((doc: Documento) => setDocs((prev) => [...prev, doc]), []);

  // Se há lead_id, todos os uploads usam lead_id (garante continuidade Comercial → Obras)
  const uploadLeadId = leadId;
  const uploadObraId = leadId ? undefined : obraId;

  if (loading) {
    return (
      <div className="flex items-center justify-center py-12">
        <p className="text-sm text-slate-400">Carregando documentos...</p>
      </div>
    );
  }

  if (!leadId && !obraId) {
    return (
      <div className="text-center py-12">
        <p className="text-sm text-slate-400">Salve o cadastro primeiro para habilitar documentos.</p>
      </div>
    );
  }

  const idxEtapa = etapa ? ORDEM.indexOf(etapa) : -1;
  // Na obra, cada grupo pode aparecer só a partir de uma etapa (Contrato, Entrega...); no lead só os pessoais
  const grupoVisivel = (g: DocumentoGrupo) =>
    !obraId || !g.aparece_na_etapa_obra || (idxEtapa >= 0 && idxEtapa >= ORDEM.indexOf(g.aparece_na_etapa_obra as EtapaObra));

  const arquivosDe = (s: DocSituacao) => docs.filter((d) => d.secao === s.secao && d.tipo_doc === s.slug);
  const secaoDocs = (id: string) => docs.filter((d) => d.secao === id);

  return (
    <div>
      {etapa === "entregue" && (
        <p className="text-[11px] text-slate-500 bg-slate-50 border border-slate-100 rounded-lg px-3 py-2 mb-3">
          Obra entregue: a situação dos documentos continua visível, mas não gera aviso nem alerta.
        </p>
      )}

      {grupos.filter(grupoVisivel).map((g) => {
        const rows = sit.filter((r) => r.grupo_slug === g.slug);
        if (rows.length === 0) return null;
        const principais = rows.filter((r) => r.secao === g.slug);
        const outras = Array.from(new Set(rows.filter((r) => r.secao !== g.slug).map((r) => r.secao)));
        const linha = (r: DocSituacao) => (
          <LinhaDoc
            key={`${r.secao}-${r.slug}`}
            s={r}
            arquivos={arquivosDe(r)}
            ownerLeadId={uploadLeadId}
            ownerObraId={uploadObraId}
            podeVer={podeVer}
            onMudou={carregar}
          />
        );
        return (
          <Accordion
            key={g.slug}
            numero={String(g.ordem)}
            titulo={g.nome}
            extra={<ResumoGrupo rows={rows} />}
            defaultOpen={g.slug === "pessoal"}
          >
            {principais.map(linha)}
            {outras.map((secao) => (
              <SubAccordion key={secao} titulo={TITULO_SUBSECAO[secao] ?? secao}>
                {rows.filter((r) => r.secao === secao).map(linha)}
              </SubAccordion>
            ))}
          </Accordion>
        );
      })}

      {/* Seção 5 — Medições / PLS (somente a partir de execucao; fica para a M04) */}
      {etapa && gte(etapa, "execucao") && (
        <Accordion
          numero="5"
          titulo="Medições"
          badgeCount={docs.filter((d) => d.secao.startsWith("medicoes_")).length}
        >
          {PLS_NUMS.map((pls) => {
            const secaoId = `medicoes_pls_${pls}`;
            return (
              <SubAccordion key={pls} titulo={`PLS ${pls}`} badgeCount={secaoDocs(secaoId).length}>
                {PLS_TIPOS.map((tipo) => (
                  <DocTypeRow
                    key={tipo.id}
                    tipo={tipo}
                    docs={secaoDocs(secaoId)}
                    leadId={uploadLeadId}
                    obraId={uploadObraId}
                    secao={secaoId}
                    onUploaded={onUploaded}
                    onDeleted={onDeleted}
                  />
                ))}
              </SubAccordion>
            );
          })}
        </Accordion>
      )}
    </div>
  );
}
