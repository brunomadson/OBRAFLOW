"use client";
import { useEffect, useState } from "react";
import Button from "@/components/ui/Button";
import { useAuth } from "@/contexts/AuthContext";
import { usePermissoes } from "@/hooks/usePermissoes";
import { CHAVE_PCT_TERRENO, getConfigNumero, salvarConfigNumero } from "@/services/medicoes.service";
import toast from "react-hot-toast";

// % do terreno que a Caixa financia (padrão 80). Entra no valor de execução de cada obra:
//   valor de execução = financiado − (% × terreno na PCI) + subsídio
export default function CartaoPctTerreno() {
  const { profile } = useAuth();
  const { pode } = usePermissoes();
  const podeEditar = pode("configuracoes", "editar");
  const [valor, setValor] = useState("");
  const [salvando, setSalvando] = useState(false);

  useEffect(() => {
    getConfigNumero(CHAVE_PCT_TERRENO).then((v) => setValor(v != null ? String(v) : "")).catch(() => {});
  }, []);

  const salvar = async () => {
    const ws = profile?.workspace_id;
    if (!ws) { toast.error("Workspace não encontrado."); return; }
    const n = valor.trim() === "" ? null : Number(valor);
    if (n !== null && (!Number.isFinite(n) || n < 0 || n > 100)) { toast.error("Informe um percentual entre 0 e 100 (ou deixe em branco)."); return; }
    setSalvando(true);
    try {
      await salvarConfigNumero(ws, CHAVE_PCT_TERRENO, n,
        "Percentual do valor do terreno (PCI) que a Caixa financia; é descontado do financiado para chegar ao valor de execução");
      toast.success("Salvo!");
    } catch (e) { toast.error((e as Error).message || "Erro ao salvar"); }
    finally { setSalvando(false); }
  };

  return (
    <div className="card p-5 mb-4">
      <p className="text-[13px] font-bold text-slate-900 mb-1">Medições: valor de execução</p>
      <p className="text-[11px] text-slate-400 mb-3">
        A Caixa calcula o % de cada medição sobre o <strong>valor de execução</strong> da obra:
        valor financiado − (% abaixo × valor do terreno na PCI) + subsídio. Em obra de terreno próprio, o terreno vale 0.
        Em branco desliga a previsão e a conferência de valor em todas as obras.
      </p>
      <div className="flex items-center gap-2">
        <label className="text-[13px] text-slate-700 font-medium">% do terreno financiado pela Caixa</label>
        <input type="number" min={0} max={100} step={0.01} value={valor} placeholder="80" disabled={!podeEditar}
          onChange={(e) => setValor(e.target.value)} className="input-base w-24 text-center" />
        <span className="text-xs text-slate-400">%</span>
        {podeEditar && <Button size="sm" variant="secondary" loading={salvando} onClick={salvar}>Salvar</Button>}
      </div>
    </div>
  );
}
