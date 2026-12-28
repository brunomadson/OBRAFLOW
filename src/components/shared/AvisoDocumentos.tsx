"use client";
import { useEffect, useState } from "react";
import Modal, { ModalHeader } from "@/components/ui/Modal";
import Button from "@/components/ui/Button";
import { fmtDate } from "@/lib/utils";
import { getDocsFaltantes } from "@/services/documentoCatalogo.service";
import type { DocFaltante } from "@/types/app.types";

// Documento NUNCA trava o processo: faltando ou vencido é só aviso (decisão de 26/12/2026).

const QUEM: Record<string, string> = { conjuge: "Cônjuge", dependente_1: "Dependente" };

function rotulo(f: DocFaltante): string {
  const quem = QUEM[f.secao];
  return `${quem ? quem + ": " : ""}${f.nome}`;
}

export function ListaFaltantes({ itens }: { itens: DocFaltante[] }) {
  return (
    <ul className="space-y-1">
      {itens.map((f, i) => (
        <li key={`${f.tipo_id}-${i}`} className="text-[12px] text-slate-700 flex items-center gap-2">
          <span className={f.situacao === "vencido" ? "text-red-500" : "text-amber-500"}>●</span>
          <span>{rotulo(f)}</span>
          <span className={`text-[10px] font-bold ${f.situacao === "vencido" ? "text-red-500" : "text-amber-600"}`}>
            {f.situacao === "vencido" ? `vencido${f.vence_em ? ` em ${fmtDate(f.vence_em)}` : ""}` : "faltando"}
          </span>
        </li>
      ))}
    </ul>
  );
}

// Aviso dentro de um modal de mudança de etapa (obra). Não bloqueia nada.
export function AvisoDocumentosFaltantes({ obraId, leadId, etapa }: { obraId?: string; leadId?: string; etapa: string }) {
  const [itens, setItens] = useState<DocFaltante[]>([]);
  useEffect(() => {
    let vivo = true;
    getDocsFaltantes({ obraId, leadId, etapaAlvo: etapa })
      .then((r) => { if (vivo) setItens(r); })
      .catch(() => { if (vivo) setItens([]); });
    return () => { vivo = false; };
  }, [obraId, leadId, etapa]);

  if (itens.length === 0) return null;
  return (
    <div className="rounded-xl border border-amber-200 bg-amber-50 px-4 py-3">
      <p className="text-[12px] font-bold text-amber-800 mb-1.5">
        Atenção: {itens.length} documento{itens.length !== 1 ? "s" : ""} faltando ou vencido{itens.length !== 1 ? "s" : ""}
      </p>
      <ListaFaltantes itens={itens} />
      <p className="text-[11px] text-amber-700 mt-2">É só um aviso: você pode avançar do mesmo jeito.</p>
    </div>
  );
}

// Confirmação antes de avançar o lead quando há documento pendente (também só aviso).
export function ModalAvisoDocumentos({ nome, etapaLabel, itens, onCancelar, onAvancar }: {
  nome: string;
  etapaLabel: string;
  itens: DocFaltante[];
  onCancelar: () => void;
  onAvancar: () => void | Promise<void>;
}) {
  const [indo, setIndo] = useState(false);
  return (
    <Modal onClose={onCancelar} size="sm" zIndex={1200}>
      <ModalHeader title={`Avançar para ${etapaLabel}`} onClose={onCancelar} subtitle={<span className="text-[12px] text-slate-500">{nome}</span>} />
      <div className="p-5 space-y-4">
        <div className="rounded-xl border border-amber-200 bg-amber-50 px-4 py-3">
          <p className="text-[12px] font-bold text-amber-800 mb-1.5">
            Faltam {itens.length} documento{itens.length !== 1 ? "s" : ""} para esta etapa
          </p>
          <ListaFaltantes itens={itens} />
        </div>
        <p className="text-[12px] text-slate-500">É só um aviso: o processo não fica travado.</p>
        <div className="flex justify-end gap-2">
          <Button variant="secondary" size="sm" onClick={onCancelar}>Voltar</Button>
          <Button variant="success" size="sm" loading={indo} onClick={async () => { setIndo(true); try { await onAvancar(); } finally { setIndo(false); } }}>
            Avançar mesmo assim
          </Button>
        </div>
      </div>
    </Modal>
  );
}
