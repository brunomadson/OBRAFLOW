"use client";
import { useEffect, useMemo, useState } from "react";
import Badge from "@/components/ui/Badge";
import { ETAPAS_LEAD, ETAPAS_OBRA } from "@/constants/etapas";
import { fmtDate } from "@/lib/utils";
import type { PendenciaDoc } from "@/types/app.types";

const QUEM: Record<string, string> = { conjuge: "Cônjuge", dependente_1: "Dependente" };

// Lista de pendências de documentos (só aviso, nunca trava). Agrupa por obra ou lead.
export default function ListaPendenciasDocs({ carregar, tipo, onAbrir, busca = "" }: {
  carregar: () => Promise<PendenciaDoc[]>;
  tipo: "obra" | "lead";
  onAbrir: (id: string) => void;
  busca?: string;
}) {
  const [itens, setItens] = useState<PendenciaDoc[] | null>(null);
  const [erro, setErro] = useState(false);

  useEffect(() => {
    let vivo = true;
    carregar()
      .then((r) => { if (vivo) setItens(r); })
      .catch(() => { if (vivo) { setErro(true); setItens([]); } });
    return () => { vivo = false; };
  }, [carregar]);

  const grupos = useMemo(() => {
    const mapa = new Map<string, { id: string; cliente: string; etapa: string; docs: PendenciaDoc[] }>();
    for (const p of itens ?? []) {
      const id = (tipo === "obra" ? p.obra_id : p.lead_id) ?? "";
      if (!id) continue;
      if (busca && !p.cliente.toLowerCase().includes(busca.toLowerCase())) continue;
      if (!mapa.has(id)) mapa.set(id, { id, cliente: p.cliente, etapa: p.etapa, docs: [] });
      mapa.get(id)!.docs.push(p);
    }
    return Array.from(mapa.values()).sort((a, b) => b.docs.length - a.docs.length || a.cliente.localeCompare(b.cliente));
  }, [itens, tipo, busca]);

  if (itens === null) return <p className="text-sm text-slate-400">Carregando pendências...</p>;
  if (erro) return <p className="text-sm text-red-500">Não foi possível carregar as pendências.</p>;

  const etapas = tipo === "obra" ? ETAPAS_OBRA : ETAPAS_LEAD;

  if (grupos.length === 0) {
    return (
      <div className="text-center py-16 text-slate-400">
        <p className="text-3xl mb-3">✅</p>
        <p className="font-semibold">Nenhum documento pendente</p>
        <p className="text-xs mt-1">Documento faltando ou vencido aparece aqui quando a etapa de aviso chega. É só aviso: nunca trava.</p>
      </div>
    );
  }

  return (
    <div>
      <p className="text-[12px] text-slate-500 mb-3">
        {grupos.length} {tipo === "obra" ? "obra" : "lead"}{grupos.length !== 1 ? "s" : ""} com documento pendente. É só aviso: nada fica travado.
      </p>
      <div className="grid grid-cols-3 gap-3">
        {grupos.map((g) => {
          const etapa = etapas.find((e) => e.id === g.etapa);
          return (
            <button
              key={g.id}
              type="button"
              onClick={() => onAbrir(g.id)}
              className="card p-4 text-left hover:shadow-card-hover transition-shadow"
            >
              <div className="flex items-start justify-between gap-2 mb-2">
                <p className="text-[13px] font-bold text-slate-900 leading-tight">{g.cliente}</p>
                {etapa && <Badge color={etapa.cor}>{etapa.label}</Badge>}
              </div>
              <ul className="space-y-1">
                {g.docs.slice(0, 6).map((d, i) => (
                  <li key={`${d.tipo_id}-${i}`} className="text-[11px] text-slate-600 flex items-center gap-1.5">
                    <span className={d.situacao === "vencido" ? "text-red-500" : "text-amber-500"}>●</span>
                    <span className="truncate">{QUEM[d.secao] ? `${QUEM[d.secao]}: ` : ""}{d.nome}</span>
                    <span className={`text-[10px] font-bold ${d.situacao === "vencido" ? "text-red-500" : "text-amber-600"}`}>
                      {d.situacao === "vencido" ? `vencido${d.vence_em ? ` ${fmtDate(d.vence_em)}` : ""}` : "faltando"}
                    </span>
                    {d.lembrete_semanal && d.proximo_lembrete && (
                      <span className="text-[10px] text-slate-400">· lembrete {fmtDate(d.proximo_lembrete)}</span>
                    )}
                  </li>
                ))}
                {g.docs.length > 6 && <li className="text-[10px] text-slate-400">+ {g.docs.length - 6} documento{g.docs.length - 6 !== 1 ? "s" : ""}</li>}
              </ul>
            </button>
          );
        })}
      </div>
    </div>
  );
}
