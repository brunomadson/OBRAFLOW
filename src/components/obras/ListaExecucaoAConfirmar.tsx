"use client";
import { useCallback, useEffect, useState } from "react";
import Button from "@/components/ui/Button";
import { fmtDate, hojeBR } from "@/lib/utils";
import { getExecucaoAConfirmar, confirmarInicioExecucao } from "@/services/medicoes.service";
import type { ExecucaoAConfirmar } from "@/types/app.types";
import toast from "react-hot-toast";

// Obras em Execução cuja data de entrada veio do lote importado (antes de 17/07/2026): o "A solicitar" automático
// não conta dias a partir dela. Aqui você informa a data real do início da Execução de cada obra.
export default function ListaExecucaoAConfirmar({ onMudou, onAbrir }: { onMudou: () => void; onAbrir: (obraId: string) => void }) {
  const [itens, setItens] = useState<ExecucaoAConfirmar[] | null>(null);
  const [datas, setDatas] = useState<Record<string, string>>({});
  const [salvando, setSalvando] = useState<string | null>(null);
  const hoje = hojeBR();

  const carregar = useCallback(async () => {
    try { setItens(await getExecucaoAConfirmar()); } catch { setItens([]); }
  }, []);
  useEffect(() => { void carregar(); }, [carregar]);

  const confirmar = async (it: ExecucaoAConfirmar) => {
    const d = datas[it.obra_id];
    if (!d) { toast.error("Informe a data de início da Execução."); return; }
    if (d > hoje) { toast.error("A data não pode ser futura."); return; }
    setSalvando(it.obra_id);
    try {
      await confirmarInicioExecucao(it.obra_id, d);
      toast.success("Data confirmada!");
      await carregar();
      onMudou();
    } catch (e) {
      toast.error((e as Error).message || "Não foi possível confirmar a data");
    } finally { setSalvando(null); }
  };

  if (itens === null) return <p className="text-sm text-slate-400">Carregando...</p>;

  if (itens.length === 0) {
    return (
      <div className="text-center py-16 text-slate-400">
        <p className="text-3xl mb-3">✅</p>
        <p className="font-semibold">Nenhuma data de Execução para confirmar</p>
      </div>
    );
  }

  return (
    <div className="max-w-3xl">
      <p className="text-[12px] text-slate-500 mb-3">
        {itens.length} obra{itens.length !== 1 ? "s" : ""} em Execução com a data de início vinda da importação. Enquanto a data não for confirmada,
        a obra <strong>não gera alerta de &quot;medição a solicitar&quot;</strong>. Informe o dia em que a Execução começou de verdade.
      </p>
      <div className="card divide-y divide-slate-50">
        {itens.map((it) => (
          <div key={it.obra_id} className="flex items-center gap-3 px-4 py-3">
            <div className="flex-1 min-w-0">
              <button type="button" onClick={() => onAbrir(it.obra_id)} className="text-[13px] font-bold text-slate-900 hover:underline text-left truncate">
                {it.cliente}
              </button>
              <p className="text-[11px] text-slate-400">Data atual (da importação): {fmtDate(it.entrou_em)}</p>
            </div>
            <input type="date" max={hoje} value={datas[it.obra_id] ?? ""} onChange={(e) => setDatas({ ...datas, [it.obra_id]: e.target.value })}
              className="input-base w-40" />
            <Button size="sm" loading={salvando === it.obra_id} onClick={() => confirmar(it)}>Confirmar</Button>
          </div>
        ))}
      </div>
    </div>
  );
}
