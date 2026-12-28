"use client";
import { useCallback, useEffect, useState } from "react";
import Button from "@/components/ui/Button";
import Badge from "@/components/ui/Badge";
import ModalTipoDocumento from "./ModalTipoDocumento";
import ProgressBar from "@/components/ui/ProgressBar";
import { ETAPAS_LEAD, ETAPAS_OBRA } from "@/constants/etapas";
import { useAuth } from "@/contexts/AuthContext";
import { usePermissoes } from "@/hooks/usePermissoes";
import {
  getGruposDocumento, getTiposDocumento, atualizarGrupoDocumento,
  getConfigDocumentos, salvarConfigDocumento, CHAVE_LEMBRETE_MEDICAO, CHAVE_LIMITE_ARMAZENAMENTO,
} from "@/services/documentoCatalogo.service";
import type { DocumentoGrupo, DocumentoTipo } from "@/types/app.types";
import toast from "react-hot-toast";

const ETAPAS_LEAD_AVISO = ETAPAS_LEAD.filter((e) => e.id !== "reprovada");
const nomeEtapaObra = (slug: string | null) => (slug ? ETAPAS_OBRA.find((e) => e.id === slug)?.label ?? slug : null);
const nomeEtapaLead = (slug: string | null) => (slug ? ETAPAS_LEAD.find((e) => e.id === slug)?.label ?? slug : null);

interface Uso { usedMb: number; limitMb: number | null; percentUsed: number | null }

// ── Armazenamento (o que o ObraFlow anexou) e lembrete semanal ──────────────────
function CartaoGerais({ podeEditar }: { podeEditar: boolean }) {
  const { profile } = useAuth();
  const [uso, setUso] = useState<Uso | null>(null);
  const [limite, setLimite] = useState("");
  const [lembrete, setLembrete] = useState("");
  const [salvando, setSalvando] = useState<null | "limite" | "lembrete">(null);

  const carregar = useCallback(async () => {
    try {
      const [u, cfg] = await Promise.all([
        fetch("/api/storage/usage").then((r) => r.json()) as Promise<Uso>,
        getConfigDocumentos(),
      ]);
      setUso(u);
      setLimite(cfg[CHAVE_LIMITE_ARMAZENAMENTO] != null ? String(cfg[CHAVE_LIMITE_ARMAZENAMENTO]) : "");
      setLembrete(cfg[CHAVE_LEMBRETE_MEDICAO] != null ? String(cfg[CHAVE_LEMBRETE_MEDICAO]) : "");
    } catch { /* cartão simplesmente não mostra os números */ }
  }, []);
  useEffect(() => { void carregar(); }, [carregar]);

  const salvar = async (qual: "limite" | "lembrete") => {
    const ws = profile?.workspace_id;
    if (!ws) { toast.error("Workspace não encontrado."); return; }
    const texto = qual === "limite" ? limite : lembrete;
    const valor = texto.trim() === "" ? null : Number(texto);
    if (valor !== null && (!Number.isFinite(valor) || valor <= 0)) { toast.error("Informe um número maior que zero (ou deixe em branco)."); return; }
    setSalvando(qual);
    try {
      if (qual === "limite") {
        await salvarConfigDocumento(ws, CHAVE_LIMITE_ARMAZENAMENTO, valor, "Limite (MB) usado para avisar o espaço ocupado pelos arquivos anexados");
      } else {
        await salvarConfigDocumento(ws, CHAVE_LEMBRETE_MEDICAO, valor,
          "Intervalo (dias) do lembrete de CNO, SCPO e Alvará faltando com a obra em Execução, até a 1ª medição ser solicitada");
      }
      toast.success("Salvo!");
      await carregar();
    } catch (e) { toast.error((e as Error).message || "Erro ao salvar"); }
    finally { setSalvando(null); }
  };

  const pct = uso?.percentUsed ?? (uso?.limitMb ? Math.min(100, (uso.usedMb / uso.limitMb) * 100) : 0);
  const cor = pct >= 90 ? "#EF4444" : pct >= 80 ? "#F59E0B" : "#10B981";

  return (
    <div className="grid grid-cols-2 gap-4 mb-5">
      <div className="card p-5">
        <p className="text-[13px] font-bold text-slate-900 mb-1">Espaço usado pelos arquivos</p>
        <p className="text-[11px] text-slate-400 mb-3">
          Só o que o ObraFlow anexou (documento marcado como &quot;já tenho&quot; ou com link não ocupa espaço). O consumo total do
          projeto está no painel do Supabase: no plano Free são 1 GB de arquivos e 50 MB por arquivo.
        </p>
        {uso ? (
          <>
            <div className="flex items-baseline justify-between mb-1.5">
              <p className="text-[20px] font-extrabold text-slate-900">{uso.usedMb.toLocaleString("pt-BR", { maximumFractionDigits: 1 })} MB</p>
              <p className="text-[12px] text-slate-500">de {uso.limitMb ? `${uso.limitMb.toLocaleString("pt-BR")} MB` : "—"}{uso.limitMb ? ` (${pct.toLocaleString("pt-BR", { maximumFractionDigits: 1 })}%)` : ""}</p>
            </div>
            <ProgressBar value={pct} color={cor} height={6} />
          </>
        ) : (
          <p className="text-sm text-slate-400">Carregando...</p>
        )}
        <div className="flex items-center gap-2 mt-4">
          <label className="text-[12px] text-slate-600 whitespace-nowrap">Limite (MB)</label>
          <input type="number" min={1} value={limite} placeholder="1024" disabled={!podeEditar}
            onChange={(e) => setLimite(e.target.value)} className="input-base w-28 text-center" />
          {podeEditar && <Button size="sm" variant="secondary" loading={salvando === "limite"} onClick={() => salvar("limite")}>Salvar</Button>}
        </div>
        <p className="text-[10px] text-slate-400 mt-1">Em branco usa 1024 MB (1 GB). Aparece um aviso a partir de 80%.</p>
      </div>

      <div className="card p-5">
        <p className="text-[13px] font-bold text-slate-900 mb-1">Lembrete semanal: CNO, SCPO e Alvará</p>
        <p className="text-[11px] text-slate-400 mb-3">
          Com a obra em Execução e algum desses documentos faltando, o sistema lembra a cada N dias, a partir da entrada em
          Execução, até a 1ª medição ser solicitada. É só lembrete: nunca trava.
        </p>
        <div className="flex items-center gap-2">
          <label className="text-[12px] text-slate-600 whitespace-nowrap">A cada</label>
          <input type="number" min={1} value={lembrete} placeholder="7" disabled={!podeEditar}
            onChange={(e) => setLembrete(e.target.value)} className="input-base w-24 text-center" />
          <span className="text-xs text-slate-400">dias</span>
          {podeEditar && <Button size="sm" variant="secondary" loading={salvando === "lembrete"} onClick={() => salvar("lembrete")}>Salvar</Button>}
        </div>
        <p className="text-[10px] text-slate-400 mt-1">Em branco desliga o lembrete.</p>
      </div>
    </div>
  );
}

// ── Aba principal ──────────────────────────────────────────────────────────────
export default function AbaDocumentosConfig() {
  const { pode } = usePermissoes();
  const podeEditar = pode("configuracoes", "editar");
  const [grupos, setGrupos] = useState<DocumentoGrupo[]>([]);
  const [tipos, setTipos] = useState<DocumentoTipo[]>([]);
  const [loading, setLoading] = useState(true);
  // editando: tipo em edição; novoNoGrupo: abre o modal de criação já no grupo clicado
  const [editando, setEditando] = useState<DocumentoTipo | null>(null);
  const [novoNoGrupo, setNovoNoGrupo] = useState<string | null>(null);

  const carregar = useCallback(async () => {
    try {
      const [g, t] = await Promise.all([getGruposDocumento(), getTiposDocumento()]);
      setGrupos(g);
      setTipos(t);
    } catch { toast.error("Erro ao carregar os documentos"); }
    finally { setLoading(false); }
  }, []);
  useEffect(() => { void carregar(); }, [carregar]);

  const mudarGrupo = async (g: DocumentoGrupo, etapa: string) => {
    try {
      await atualizarGrupoDocumento(g.slug, { aparece_na_etapa_obra: etapa || null });
      toast.success("Grupo atualizado!");
      await carregar();
    } catch (e) { toast.error((e as Error).message || "Erro ao salvar"); }
  };

  if (loading) return <p className="text-sm text-slate-400">Carregando...</p>;

  return (
    <div className="max-w-5xl">
      <CartaoGerais podeEditar={podeEditar} />

      <p className="text-[12px] text-slate-500 mb-3">
        Documento faltando ou vencido é <strong>só aviso</strong>: nunca trava o processo. Aqui você define a validade, se é
        obrigatório e em que etapa o sistema começa a avisar.
      </p>

      {grupos.map((g) => (
        <div key={g.slug} className="card p-5 mb-4">
          <div className="flex items-center justify-between gap-3 mb-3">
            <p className="text-[13px] font-bold text-slate-900">{g.ordem}. {g.nome}</p>
            <div className="flex items-center gap-3">
              {podeEditar && (
                <Button size="sm" variant="secondary" onClick={() => setNovoNoGrupo(g.slug)}>+ Novo documento</Button>
              )}
              {g.slug !== "pessoal" && (
              <div className="flex items-center gap-2">
                <span className="text-[11px] text-slate-400">Aparece na obra a partir de</span>
                <select value={g.aparece_na_etapa_obra ?? ""} disabled={!podeEditar}
                  onChange={(e) => void mudarGrupo(g, e.target.value)} className="input-base !py-1 !text-[12px] w-36">
                  <option value="">Sempre</option>
                  {ETAPAS_OBRA.map((e) => <option key={e.id} value={e.id}>{e.label}</option>)}
                </select>
              </div>
              )}
            </div>
          </div>
          <div className="divide-y divide-slate-50">
            {tipos.filter((t) => t.grupo_slug === g.slug).map((t) => (
              <div key={t.id} className={`flex items-center justify-between gap-3 py-2 ${t.ativo ? "" : "opacity-50"}`}>
                <div className="min-w-0">
                  <p className="text-[12px] font-semibold text-slate-700 flex items-center gap-1.5 flex-wrap">
                    {t.nome}
                    {t.secao !== t.grupo_slug && <span className="text-[10px] text-slate-400 font-normal">({t.secao === "conjuge" ? "cônjuge" : "dependente"})</span>}
                    {!t.obrigatorio && <Badge color="#64748B">opcional</Badge>}
                    {!t.ativo && <Badge color="#94A3B8">inativo</Badge>}
                    {t.exigido_primeira_medicao && <Badge color="#8B5CF6">1ª medição</Badge>}
                  </p>
                  <p className="text-[10px] text-slate-400 mt-0.5">
                    {t.validade_dias ? `Vence ${t.validade_dias} dias após a emissão` : "Não vence"}
                    {" · "}
                    {t.obrigatorio
                      ? [
                          t.aviso_etapa_lead ? `avisa no lead em ${nomeEtapaLead(t.aviso_etapa_lead)}` : null,
                          t.aviso_etapa_obra ? `avisa na obra em ${nomeEtapaObra(t.aviso_etapa_obra)}` : null,
                        ].filter(Boolean).join(" · ") || "sem etapa de aviso (defina aqui)"
                      : "nunca avisa"}
                    {t.aviso_prazo_dias ? ` · lembrete por ${t.aviso_prazo_dias} dias` : ""}
                    {t.somente_municipios?.length ? ` · só em ${t.somente_municipios.join(", ")}` : ""}
                  </p>
                </div>
                {podeEditar && <Button size="sm" variant="secondary" onClick={() => setEditando(t)}>Editar</Button>}
              </div>
            ))}
          </div>
        </div>
      ))}

      {(editando || novoNoGrupo) && (
        <ModalTipoDocumento
          tipo={editando}
          tipos={tipos}
          grupos={grupos}
          grupoInicial={novoNoGrupo ?? undefined}
          onClose={() => { setEditando(null); setNovoNoGrupo(null); }}
          onSalvo={() => { setEditando(null); setNovoNoGrupo(null); void carregar(); }}
        />
      )}
    </div>
  );
}
