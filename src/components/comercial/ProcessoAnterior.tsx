"use client";
import { useEffect, useState } from "react";
import { ETAPAS_LEAD } from "@/constants/etapas";
import { fmtDateTime } from "@/lib/utils";
import { getHistorico } from "@/services/historico.service";
import { getProcessoAnterior, type ProcessoAnterior as Dados } from "@/services/leads.service";
import type { Historico, Lead } from "@/types/app.types";

// Bloco "Processo anterior" da aba Histórico de um lead reativado: mostra o histórico
// completo do processo antigo (entrada, etapas, pausa, encerramento e motivo) e leva a ele.
export default function ProcessoAnterior({ lead, onAbrirLead }: { lead: Lead; onAbrirLead: (lead: Lead) => void }) {
  const [dados, setDados] = useState<Dados | null>(null);
  const [itens, setItens] = useState<Historico[]>([]);
  const [carregando, setCarregando] = useState(true);

  useEffect(() => {
    let vivo = true;
    (async () => {
      try {
        const d = await getProcessoAnterior(lead);
        if (!vivo) return;
        setDados(d);
        if (d?.anterior) setItens(await getHistorico({ lead_id: d.anterior.id }));
        else if (d?.obraAnterior) setItens(await getHistorico({ obra_id: d.obraAnterior.id }));
      } catch { /* sem o bloco; o histórico do lead atual continua aparecendo */ }
      finally { if (vivo) setCarregando(false); }
    })();
    return () => { vivo = false; };
  }, [lead]);

  if (carregando || !dados || (!dados.anterior && !dados.obraAnterior)) return null;

  const ordenados = [...itens].sort((a, b) => a.created_at.localeCompare(b.created_at));
  const etapaParou = (e: string | null) => ETAPAS_LEAD.find((x) => x.id === e)?.label ?? e ?? "—";

  return (
    <div className="mb-5 rounded-xl border border-slate-200 bg-slate-50 p-4">
      <div className="flex items-start justify-between gap-3 mb-3">
        <div>
          <p className="text-[11px] font-bold uppercase tracking-wider text-slate-500">Processo anterior</p>
          {dados.anterior && (
            <p className="text-[12px] text-slate-600 mt-0.5">
              Lead {dados.anterior.encerramento_tipo === "cancelado" ? "cancelado" : "encerrado (desistiu)"}, parou em{" "}
              <strong>{etapaParou(dados.anterior.etapa_guardada)}</strong>.
            </p>
          )}
          {dados.obraAnterior && (
            <p className="text-[12px] text-slate-600 mt-0.5">
              Obra encerrada de <strong>{dados.obraAnterior.cliente}</strong>.
            </p>
          )}
        </div>
        {dados.anterior && (
          <button type="button" onClick={() => onAbrirLead(dados.anterior as Lead)}
            className="text-[12px] font-semibold text-blue-600 hover:underline whitespace-nowrap">
            Abrir lead antigo →
          </button>
        )}
        {dados.obraAnterior && (
          <a href={`/obras?obra=${dados.obraAnterior.id}`}
            className="text-[12px] font-semibold text-blue-600 hover:underline whitespace-nowrap">
            Abrir obra antiga →
          </a>
        )}
      </div>
      {ordenados.length === 0 ? (
        <p className="text-[12px] text-slate-400">Sem registros no histórico do processo anterior.</p>
      ) : (
        <ul className="space-y-1.5">
          {ordenados.map((h) => (
            <li key={h.id} className="text-[12px] text-slate-700 flex gap-2">
              <span className="text-slate-400 whitespace-nowrap">{fmtDateTime(h.created_at)}</span>
              <span><strong>{h.usuario_nome}</strong> {h.acao}</span>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
