"use client";
import { useEffect, useState } from "react";
import Badge from "@/components/ui/Badge";
import { ETAPAS_LEAD } from "@/constants/etapas";
import { fmtDate } from "@/lib/utils";
import { getMotivos } from "@/services/obras.service";
import type { Lead, MotivoRetorno } from "@/types/app.types";

// Leads encerrados (desistiu / cancelado): ficam fora do funil, dos KPIs e dos alertas.
// Aqui dá para ver o motivo, quando lembrar de procurar o cliente e reativar.
export default function TabelaEncerrados({ leads, onEdit }: { leads: Lead[]; onEdit: (lead: Lead) => void }) {
  const [motivos, setMotivos] = useState<MotivoRetorno[]>([]);
  const [mostrarReativados, setMostrarReativados] = useState(false);
  useEffect(() => { getMotivos("encerramento").then(setMotivos).catch(() => {}); }, []);

  const reativados = leads.filter((l) => l.reativado_lead_id).length;
  const lista = mostrarReativados ? leads : leads.filter((l) => !l.reativado_lead_id);

  const filtro = (
    <label className="flex items-center gap-2 cursor-pointer mb-3 w-fit">
      <input type="checkbox" checked={mostrarReativados} onChange={(e) => setMostrarReativados(e.target.checked)} className="accent-blue-500" />
      <span className="text-xs text-slate-600">Mostrar reativados ({reativados})</span>
    </label>
  );

  if (lista.length === 0) {
    return (
      <div>
        {filtro}
        <div className="text-center py-16 text-slate-400">
          <p className="font-semibold">Nenhum lead encerrado</p>
        </div>
      </div>
    );
  }

  const dia = (iso: string | null) =>
    iso ? new Date(iso).toLocaleDateString("pt-BR", { timeZone: "America/Fortaleza" }) : "—";

  return (
    <div>
    {filtro}
    <div className="card overflow-x-auto">
      <table className="w-full text-[12px]">
        <thead>
          <tr className="text-left text-[10px] uppercase tracking-wider text-slate-400 border-b border-slate-100">
            <th className="px-4 py-3">Cliente</th>
            <th className="px-4 py-3">Cidade</th>
            <th className="px-4 py-3">O que aconteceu</th>
            <th className="px-4 py-3">Motivo</th>
            <th className="px-4 py-3">Parou em</th>
            <th className="px-4 py-3">Encerrado em</th>
            <th className="px-4 py-3">Lembrar em</th>
          </tr>
        </thead>
        <tbody>
          {lista.map((l) => (
            <tr key={l.id} onClick={() => onEdit(l)} className="border-b border-slate-50 hover:bg-slate-50 cursor-pointer">
              <td className="px-4 py-2.5 font-semibold text-slate-800">
                {l.nome}
                {l.reativado_lead_id && <span className="ml-2 text-[10px] font-bold text-emerald-600">reativado</span>}
              </td>
              <td className="px-4 py-2.5 text-slate-500">{l.cidade ?? "—"}</td>
              <td className="px-4 py-2.5">
                <Badge color="#64748B">{l.encerramento_tipo === "cancelado" ? "Cancelado" : "Desistiu"}</Badge>
              </td>
              <td className="px-4 py-2.5 text-slate-600">{motivos.find((m) => m.id === l.motivo_encerramento_id)?.nome ?? "não informado"}</td>
              <td className="px-4 py-2.5 text-slate-600">{ETAPAS_LEAD.find((e) => e.id === l.etapa_guardada)?.label ?? l.etapa_guardada ?? "—"}</td>
              <td className="px-4 py-2.5 text-slate-600">{dia(l.encerrada_em)}</td>
              <td className="px-4 py-2.5 text-slate-600">{l.lembrar_em ? fmtDate(l.lembrar_em) : "—"}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
    </div>
  );
}
