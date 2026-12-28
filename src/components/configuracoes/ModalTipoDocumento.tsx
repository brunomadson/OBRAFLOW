"use client";
import { useEffect, useState } from "react";
import Modal, { ModalHeader } from "@/components/ui/Modal";
import Button from "@/components/ui/Button";
import { ETAPAS_LEAD, ETAPAS_OBRA } from "@/constants/etapas";
import { useAuth } from "@/contexts/AuthContext";
import {
  atualizarTipoDocumento, criarTipoDocumento, excluirTipoDocumento, tipoDocumentoEmUso,
  slugDeNome, municipiosDeTexto,
} from "@/services/documentoCatalogo.service";
import type { DocumentoGrupo, DocumentoTipo } from "@/types/app.types";
import toast from "react-hot-toast";

const ETAPAS_LEAD_AVISO = ETAPAS_LEAD.filter((e) => e.id !== "reprovada");

function numeroOuNulo(t: string): number | null | "erro" {
  if (t.trim() === "") return null;
  const n = Number(t);
  return Number.isInteger(n) && n > 0 ? n : "erro";
}

// Cria (tipo = null) ou edita um tipo de documento. Tipo que já tem documento não é apagado, só desativado.
export default function ModalTipoDocumento({ tipo, tipos, grupos, grupoInicial, onClose, onSalvo }: {
  tipo: DocumentoTipo | null;
  tipos: DocumentoTipo[];
  grupos: DocumentoGrupo[];
  grupoInicial?: string;
  onClose: () => void;
  onSalvo: () => void;
}) {
  const { profile } = useAuth();
  const criando = tipo === null;
  const [f, setF] = useState({
    nome: tipo?.nome ?? "",
    grupo: tipo?.grupo_slug ?? grupoInicial ?? grupos[0]?.slug ?? "",
    obrigatorio: tipo?.obrigatorio ?? true,
    multiplo: tipo?.multiplo ?? false,
    validade: tipo?.validade_dias != null ? String(tipo.validade_dias) : "",
    avisoLead: tipo?.aviso_etapa_lead ?? "",
    avisoObra: tipo?.aviso_etapa_obra ?? "",
    prazo: tipo?.aviso_prazo_dias != null ? String(tipo.aviso_prazo_dias) : "",
    primeiraMedicao: tipo?.exigido_primeira_medicao ?? false,
    municipios: (tipo?.somente_municipios ?? []).join(", "),
    ativo: tipo?.ativo ?? true,
  });
  const [salvando, setSalvando] = useState(false);
  // null = ainda verificando; se a verificação falhar, trata como "em uso" (só deixa desativar)
  const [emUso, setEmUso] = useState<boolean | null>(criando ? false : null);

  useEffect(() => {
    if (!tipo) return;
    let vivo = true;
    tipoDocumentoEmUso(tipo.id).then((r) => { if (vivo) setEmUso(r); });
    return () => { vivo = false; };
  }, [tipo]);

  const salvar = async () => {
    const validade = numeroOuNulo(f.validade);
    const prazo = numeroOuNulo(f.prazo);
    if (!f.nome.trim()) { toast.error("Informe o nome."); return; }
    if (validade === "erro" || prazo === "erro") {
      toast.error("Validade e prazo precisam ser números inteiros maiores que zero (ou ficar em branco).");
      return;
    }
    const municipios = municipiosDeTexto(f.municipios);
    setSalvando(true);
    try {
      const comuns = {
        nome: f.nome.trim(),
        obrigatorio: f.obrigatorio,
        multiplo: f.multiplo,
        validade_dias: validade,
        aviso_etapa_lead: f.grupo === "pessoal" ? (f.avisoLead || null) : null,
        aviso_etapa_obra: f.avisoObra || null,
        aviso_prazo_dias: prazo,
        exigido_primeira_medicao: f.primeiraMedicao,
        somente_municipios: municipios.length > 0 ? municipios : null,
      };
      if (criando) {
        const ws = profile?.workspace_id;
        if (!ws) { toast.error("Workspace não encontrado."); setSalvando(false); return; }
        const doGrupo = tipos.filter((t) => t.grupo_slug === f.grupo);
        await criarTipoDocumento(ws, {
          ...comuns,
          grupo_slug: f.grupo,
          secao: f.grupo,
          slug: slugDeNome(f.nome, tipos.filter((t) => t.secao === f.grupo).map((t) => t.slug)),
          ordem: doGrupo.reduce((m, t) => Math.max(m, t.ordem), 0) + 1,
          ativo: true,
        });
        toast.success("Documento criado!");
      } else if (tipo) {
        await atualizarTipoDocumento(tipo.id, { ...comuns, ativo: f.ativo });
        toast.success("Documento atualizado!");
      }
      onSalvo();
    } catch (e) { toast.error((e as Error).message || "Erro ao salvar"); }
    finally { setSalvando(false); }
  };

  const excluir = async () => {
    if (!tipo || !confirm('Apagar o documento "' + tipo.nome + '"? Isso não pode ser desfeito.')) return;
    setSalvando(true);
    try {
      await excluirTipoDocumento(tipo.id);
      toast.success("Documento apagado.");
      onSalvo();
    } catch (e) { toast.error((e as Error).message || "Não foi possível apagar"); }
    finally { setSalvando(false); }
  };

  return (
    <Modal onClose={onClose} size="md" zIndex={1100}>
      <ModalHeader
        title={criando ? "Novo documento" : "Editar documento"}
        onClose={onClose}
        subtitle={<span className="text-[12px] text-slate-500">{criando ? "Entra nas fichas de lead e obra" : tipo?.nome}</span>}
      />
      <div className="p-5 space-y-4 overflow-y-auto max-h-[70vh]">
        <div className="grid grid-cols-2 gap-3.5">
          <div>
            <label className="field-label">Nome *</label>
            <input value={f.nome} onChange={(e) => setF({ ...f, nome: e.target.value })} className="input-base" placeholder="Ex.: Licença ambiental" />
          </div>
          <div>
            <label className="field-label">Grupo</label>
            <select value={f.grupo} disabled={!criando} onChange={(e) => setF({ ...f, grupo: e.target.value })} className="input-base">
              {grupos.map((g) => <option key={g.slug} value={g.slug}>{g.nome}</option>)}
            </select>
          </div>
        </div>

        <div className="flex flex-wrap gap-x-6 gap-y-2">
          <label className="flex items-center gap-2 cursor-pointer">
            <input type="checkbox" checked={f.obrigatorio} onChange={(e) => setF({ ...f, obrigatorio: e.target.checked })} className="accent-blue-500" />
            <span className="text-[13px] text-slate-700">Obrigatório <span className="text-slate-400">(desmarcado = opcional, nunca avisa)</span></span>
          </label>
          <label className="flex items-center gap-2 cursor-pointer">
            <input type="checkbox" checked={f.multiplo} onChange={(e) => setF({ ...f, multiplo: e.target.checked })} className="accent-blue-500" />
            <span className="text-[13px] text-slate-700">Aceita vários arquivos</span>
          </label>
        </div>

        <div className="grid grid-cols-2 gap-3.5">
          <div>
            <label className="field-label">Validade (dias da emissão)</label>
            <input type="number" min={1} value={f.validade} placeholder="Não vence" onChange={(e) => setF({ ...f, validade: e.target.value })} className="input-base" />
            <p className="text-[10px] text-slate-400 mt-1">Em branco = não vence. Com validade, o sistema pede a data de emissão ao anexar.</p>
          </div>
          <div>
            <label className="field-label">Lembrete só nos primeiros (dias)</label>
            <input type="number" min={1} value={f.prazo} placeholder="Sempre" onChange={(e) => setF({ ...f, prazo: e.target.value })} className="input-base" />
            <p className="text-[10px] text-slate-400 mt-1">Depois de entrar na etapa de aviso da obra. Em branco = sem limite.</p>
          </div>
          {f.grupo === "pessoal" && (
            <div>
              <label className="field-label">Avisar no lead ao entrar em</label>
              <select value={f.avisoLead} onChange={(e) => setF({ ...f, avisoLead: e.target.value })} className="input-base">
                <option value="">Não avisa</option>
                {ETAPAS_LEAD_AVISO.map((e) => <option key={e.id} value={e.id}>{e.label}</option>)}
              </select>
            </div>
          )}
          <div>
            <label className="field-label">Avisar na obra ao entrar em</label>
            <select value={f.avisoObra} onChange={(e) => setF({ ...f, avisoObra: e.target.value })} className="input-base">
              <option value="">Não avisa</option>
              {ETAPAS_OBRA.map((e) => <option key={e.id} value={e.id}>{e.label}</option>)}
            </select>
            <p className="text-[10px] text-slate-400 mt-1">&quot;Projeto&quot; = pendência desde a criação da obra.</p>
          </div>
        </div>

        <div>
          <label className="field-label">Só para obras nos municípios (opcional)</label>
          <input value={f.municipios} onChange={(e) => setF({ ...f, municipios: e.target.value })} className="input-base"
            placeholder="Ex.: São Domingos do Maranhão, Trizidela do Vale" />
          <p className="text-[10px] text-slate-400 mt-1">Separe por vírgula. Em branco = vale para todas as obras. Acento e maiúscula não importam.</p>
        </div>

        <label className="flex items-center gap-2 cursor-pointer">
          <input type="checkbox" checked={f.primeiraMedicao} onChange={(e) => setF({ ...f, primeiraMedicao: e.target.checked })} className="accent-blue-500" />
          <span className="text-[13px] text-slate-700">Exigido para a 1ª medição <span className="text-slate-400">(lembrete semanal em Execução)</span></span>
        </label>

        {!criando && (
          <div className="rounded-xl border border-slate-200 bg-slate-50 px-4 py-3 space-y-2">
            <label className="flex items-center gap-2 cursor-pointer">
              <input type="checkbox" checked={f.ativo} onChange={(e) => setF({ ...f, ativo: e.target.checked })} className="accent-blue-500" />
              <span className="text-[13px] text-slate-700">Ativo <span className="text-slate-400">(desmarcado = some das fichas, sem perder os arquivos)</span></span>
            </label>
            {emUso === null && <p className="text-[11px] text-slate-400">Verificando se já tem documentos...</p>}
            {emUso === true && (
              <p className="text-[11px] text-slate-500">Este documento já tem arquivos ou marcações &quot;já tenho&quot;: não pode ser apagado, só desativado.</p>
            )}
            {emUso === false && (
              <div className="flex items-center justify-between gap-3">
                <p className="text-[11px] text-slate-500">Ainda não tem nenhum documento: dá para apagar.</p>
                <Button variant="danger" size="sm" loading={salvando} onClick={excluir}>Apagar</Button>
              </div>
            )}
          </div>
        )}

        <div className="flex justify-end gap-2">
          <Button variant="secondary" size="sm" onClick={onClose}>Cancelar</Button>
          <Button size="sm" loading={salvando} onClick={salvar}>{criando ? "Criar documento" : "Salvar"}</Button>
        </div>
      </div>
    </Modal>
  );
}
