"use client";
import { useEffect, useState } from "react";
import { fmtBRL } from "@/lib/utils";
import { getValorExecucao } from "@/services/medicoes.service";
import type { Obra, ValorExecucao } from "@/types/app.types";

// Cálculo do valor de execução aberto, na ficha da obra. É sobre ele que a Caixa calcula o % de cada medição.
//   valor de execução = valor financiado − (% do terreno financiado × terreno da PCI) + subsídio
// Valor em branco desliga a previsão da obra: a lista abaixo diz o que falta (sem número escondido).
export default function BlocoValorExecucao({ obra }: { obra: Obra }) {
  const [v, setV] = useState<ValorExecucao | null>(null);

  useEffect(() => {
    let vivo = true;
    getValorExecucao(obra.id).then((r) => { if (vivo) setV(r); }).catch(() => { if (vivo) setV(null); });
    return () => { vivo = false; };
  }, [obra.id, obra.valor_financiamento, obra.valor_lote, obra.valor_subsidio, obra.modalidade, obra.valor_construcao_pci]);

  if (!v) return null;

  const linha = (rotulo: string, valor: string, forte = false, dica?: string) => (
    <div className={`flex items-baseline justify-between gap-3 py-1 ${forte ? "border-t border-slate-200 pt-2 mt-1" : ""}`}>
      <span className={`text-[12px] ${forte ? "font-bold text-slate-800" : "text-slate-600"}`}>
        {rotulo}{dica && <span className="text-[10px] text-slate-400 ml-1.5">{dica}</span>}
      </span>
      <span className={`text-[13px] tabular-nums ${forte ? "font-extrabold text-emerald-600" : "font-semibold text-slate-800"}`}>{valor}</span>
    </div>
  );

  const pct = v.pct_terreno != null ? `${Number(v.pct_terreno).toLocaleString("pt-BR")}%` : "—";

  return (
    <div className="card p-4">
      <div className="flex items-center justify-between mb-2">
        <p className="text-[11px] font-bold text-slate-500 uppercase tracking-wider">Valor de execução (base da medição)</p>
        {v.valor_construcao_pci != null && Number(v.valor_construcao_pci) > 0 && (
          <span className="text-[11px] text-slate-500">Construção na PCI: <strong>{fmtBRL(v.valor_construcao_pci)}</strong></span>
        )}
      </div>
      {linha("Valor financiado", v.financiado != null && Number(v.financiado) > 0 ? fmtBRL(v.financiado) : "—")}
      {v.terreno_proprio
        ? linha("(−) Terreno", "sem desconto", false, "terreno próprio")
        : linha(`(−) ${pct} do terreno na PCI`,
            v.terreno_pci != null && Number(v.terreno_pci) > 0 && v.abatimento_terreno != null ? `− ${fmtBRL(v.abatimento_terreno)}` : "—",
            false,
            v.terreno_pci != null && Number(v.terreno_pci) > 0 ? `terreno ${fmtBRL(v.terreno_pci)}` : undefined)}
      {linha("(+) Subsídio", v.subsidio != null ? fmtBRL(v.subsidio) : "—")}
      {linha("= Valor de execução", v.valor_execucao != null ? fmtBRL(v.valor_execucao) : "—", true)}
      {!v.calculo_completo && v.faltando.length > 0 && (
        <p className="text-[11px] text-amber-700 bg-amber-50 border border-amber-200 rounded-lg px-3 py-2 mt-2">
          Previsão desligada para esta obra. Falta preencher: <strong>{v.faltando.join(", ")}</strong>.
        </p>
      )}
    </div>
  );
}
