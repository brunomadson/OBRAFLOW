"use client";
import { useMemo, useState } from "react";
import CardObra from "./CardObra";
import { ETAPAS_OBRA } from "@/constants/etapas";
import type { Obra } from "@/types/app.types";

interface Props {
  obras: Obra[];
  busca: string;
  onEdit: (obra: Obra) => void;
}

export default function AbaObras({ obras, busca, onEdit }: Props) {
  const [etapaFiltro, setEtapaFiltro] = useState<string>("todas");

  // Encerradas só aparecem no filtro "Encerradas"; nas demais e nas contagens ficam de fora.
  const ativas    = useMemo(() => obras.filter((o) => !o.encerrada), [obras]);
  const pausadas  = useMemo(() => ativas.filter((o) => o.pausada), [ativas]);
  const [mostrarReativadas, setMostrarReativadas] = useState(false);
  // Reativadas (já viraram lead novo) saem da lista padrão de encerradas.
  const encerradas = useMemo(() => obras.filter((o) => o.encerrada && (mostrarReativadas || !o.reativado_lead_id)), [obras, mostrarReativadas]);
  const reativadas = useMemo(() => obras.filter((o) => o.encerrada && o.reativado_lead_id).length, [obras]);

  const filtradas = useMemo(() => {
    return obras.filter((o) => {
      const matchBusca = (o.cliente ?? "").toLowerCase().includes(busca.toLowerCase()) ||
        (o.cidade ?? "").toLowerCase().includes(busca.toLowerCase());
      let matchEtapa: boolean;
      if (etapaFiltro === "encerradas") matchEtapa = !!o.encerrada && (mostrarReativadas || !o.reativado_lead_id);
      else if (etapaFiltro === "pausadas") matchEtapa = !o.encerrada && !!o.pausada;
      else if (etapaFiltro === "todas") matchEtapa = !o.encerrada;
      else matchEtapa = !o.encerrada && o.etapa === etapaFiltro;
      return matchBusca && matchEtapa;
    });
  }, [obras, busca, etapaFiltro, mostrarReativadas]);

  return (
    <div>
      <div className="flex gap-2 mb-4 flex-wrap">
        <button
          onClick={() => setEtapaFiltro("todas")}
          className={`border-[1.5px] rounded-lg px-3 py-1 text-xs font-bold cursor-pointer transition-colors ${
            etapaFiltro === "todas" ? "border-blue-500 bg-blue-50 text-blue-500" : "border-slate-200 text-slate-500 hover:border-slate-300"
          }`}
        >
          Todas ({ativas.length})
        </button>
        {ETAPAS_OBRA.map((e) => {
          const c = ativas.filter((o) => o.etapa === e.id).length;
          return (
            <button
              key={e.id}
              onClick={() => setEtapaFiltro(e.id)}
              className={`border-[1.5px] rounded-lg px-3 py-1 text-xs font-bold cursor-pointer transition-colors ${
                etapaFiltro === e.id ? "border-blue-500 bg-blue-50 text-blue-500" : "border-slate-200 text-slate-500 hover:border-slate-300"
              }`}
            >
              {e.label} ({c})
            </button>
          );
        })}
        <button
          onClick={() => setEtapaFiltro("pausadas")}
          className={`border-[1.5px] rounded-lg px-3 py-1 text-xs font-bold cursor-pointer transition-colors ${
            etapaFiltro === "pausadas" ? "border-amber-500 bg-amber-50 text-amber-600" : "border-slate-200 text-slate-500 hover:border-slate-300"
          }`}
        >
          Pausadas ({pausadas.length})
        </button>
        <button
          onClick={() => setEtapaFiltro("encerradas")}
          className={`border-[1.5px] rounded-lg px-3 py-1 text-xs font-bold cursor-pointer transition-colors ${
            etapaFiltro === "encerradas" ? "border-slate-500 bg-slate-100 text-slate-600" : "border-slate-200 text-slate-500 hover:border-slate-300"
          }`}
        >
          Encerradas ({encerradas.length})
        </button>
      </div>
      {etapaFiltro === "encerradas" && (
        <label className="flex items-center gap-2 cursor-pointer mb-3 w-fit">
          <input type="checkbox" checked={mostrarReativadas} onChange={(e) => setMostrarReativadas(e.target.checked)} className="accent-blue-500" />
          <span className="text-xs text-slate-600">Mostrar reativadas ({reativadas})</span>
        </label>
      )}
      {filtradas.length === 0 ? (
        <div className="text-center py-16 text-slate-400">
          <p className="text-3xl mb-3">🏗</p>
          <p className="font-semibold">Nenhuma obra encontrada</p>
        </div>
      ) : (
        <div className="grid grid-cols-4 gap-3">
          {filtradas.map((o) => (
            <CardObra key={o.id} obra={o} onClick={onEdit} />
          ))}
        </div>
      )}
    </div>
  );
}
