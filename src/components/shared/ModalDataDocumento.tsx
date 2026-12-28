"use client";
import { useState } from "react";
import Modal, { ModalHeader } from "@/components/ui/Modal";
import Button from "@/components/ui/Button";
import { fmtDate, hojeBR } from "@/lib/utils";
import toast from "react-hot-toast";

// Soma dias a uma data AAAA-MM-DD sem passar por fuso (new Date("AAAA-MM-DD") mostraria o dia anterior no Brasil).
function somarDias(dia: string, dias: number): string {
  const [a, m, d] = dia.split("-").map(Number);
  const t = new Date(Date.UTC(a, m - 1, d + dias));
  return t.toISOString().slice(0, 10);
}

// Pedido da data de um documento que vence (ex.: Inteiro teor, Certidão de ônus).
// A validade conta da EMISSÃO; se o documento já traz o vencimento, dá para informar direto.
export default function ModalDataDocumento({ titulo, validadeDias, onClose, onConfirmar, textoBotao = "Confirmar" }: {
  titulo: string;
  validadeDias: number | null;
  onClose: () => void;
  onConfirmar: (datas: { emitido_em: string | null; vence_em: string | null }) => Promise<void> | void;
  textoBotao?: string;
}) {
  const hoje = hojeBR();
  const [emitido, setEmitido] = useState("");
  const [vence, setVence] = useState("");
  const [salvando, setSalvando] = useState(false);

  const calculado = emitido && !vence && validadeDias ? somarDias(emitido, validadeDias) : null;

  const confirmar = async () => {
    if (!emitido && !vence) { toast.error("Informe a data de emissão (ou a de vencimento)."); return; }
    if (emitido && emitido > hoje) { toast.error("A data de emissão não pode ser futura."); return; }
    if (emitido && vence && vence < emitido) { toast.error("O vencimento não pode ser anterior à emissão."); return; }
    setSalvando(true);
    try {
      await onConfirmar({ emitido_em: emitido || null, vence_em: vence || null });
    } finally { setSalvando(false); }
  };

  return (
    <Modal onClose={onClose} size="sm" zIndex={1200}>
      <ModalHeader title="Data do documento" onClose={onClose} subtitle={<span className="text-[12px] text-slate-500">{titulo}</span>} />
      <div className="p-5 space-y-4">
        <p className="text-[12px] text-slate-600 bg-slate-50 rounded-lg px-3 py-2">
          Este documento vence{validadeDias ? ` ${validadeDias} dias depois da emissão` : ""}. Informe a data de
          <strong> emissão</strong> (o vencimento é calculado) ou, se o documento já trouxer, o <strong>vencimento</strong>.
        </p>
        <div>
          <label className="field-label">Data de emissão</label>
          <input type="date" value={emitido} max={hoje} onChange={(e) => setEmitido(e.target.value)} className="input-base" />
        </div>
        <div>
          <label className="field-label">Data de vencimento (opcional)</label>
          <input type="date" value={vence} min={emitido || undefined} onChange={(e) => setVence(e.target.value)} className="input-base" />
          {calculado && <p className="text-[11px] text-slate-400 mt-1">Vence em {fmtDate(calculado)}.</p>}
        </div>
        <div className="flex justify-end gap-2 pt-1">
          <Button variant="secondary" size="sm" onClick={onClose}>Cancelar</Button>
          <Button size="sm" loading={salvando} onClick={confirmar}>{textoBotao}</Button>
        </div>
      </div>
    </Modal>
  );
}
