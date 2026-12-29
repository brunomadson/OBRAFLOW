"use client";
import { useState, useEffect } from "react";
import { useSearchParams } from "next/navigation";
import { useObras } from "@/hooks/useObras";
import { usePermissoes } from "@/hooks/usePermissoes";
import DashboardObras from "./DashboardObras";
import AbaObras from "./AbaObras";
import AbaMedicoes from "./AbaMedicoes";
import ModalObra from "./ModalObra";
import ListaPendenciasDocs from "@/components/shared/ListaPendenciasDocs";
import ListaExecucaoAConfirmar from "./ListaExecucaoAConfirmar";
import { getExecucaoAConfirmar } from "@/services/medicoes.service";
import { getPendenciasObras } from "@/services/documentoCatalogo.service";
import { SkeletonCard } from "@/components/ui/Skeleton";
import type { EtapaObra } from "@/types/app.types";

type Aba = "dashboard" | "obras" | "medicoes" | "pendencias" | "execucao";

export default function SetorObras() {
  const { obras, loading, salvar, avancarEtapa, pausar, retomar, prorrogar, encerrar, reativar, excluir, salvarMedicao, removerMedicao, mudarStatusMedicao, recarregarObra, reload } = useObras();
  const { pode } = usePermissoes();
  const searchParams = useSearchParams();
  const obraParam = searchParams.get("obra");
  const [aba, setAba]     = useState<Aba>("dashboard");
  const [busca, setBusca] = useState("");

  // Armazena só o ID para que o modal sempre reflita o estado atual das obras
  const [modalObraId, setModalObraId] = useState<string | "nova" | null>(null);

  // Veio de um link de alerta (ex: /obras?obra=xxx) — abre direto a obra.
  const [linkConsumido, setLinkConsumido] = useState(false);
  useEffect(() => {
    if (linkConsumido || !obraParam || obras.length === 0) return;
    if (obras.some((o) => o.id === obraParam)) setModalObraId(obraParam);
    setLinkConsumido(true);
  }, [obraParam, obras, linkConsumido]);

  const modalObra = modalObraId === null
    ? null
    : modalObraId === "nova"
      ? null
      : obras.find((o) => o.id === modalObraId) ?? null;

  // Quantas obras em Execução ainda precisam ter a data de início confirmada (aparece no nome da aba)
  const [qtdExecucao, setQtdExecucao] = useState(0);
  const contarExecucao = () => { getExecucaoAConfirmar().then((r) => setQtdExecucao(r.length)).catch(() => {}); };
  useEffect(() => { contarExecucao(); }, []);

  const tabs: [Aba, string][] = [
    ["dashboard", "Dashboard"],
    ["obras",     "Obras"],
    ["medicoes",  "Medições"],
    ["pendencias", "Pendências de documentos"],
    ["execucao", qtdExecucao > 0 ? "Confirmar Execução (" + qtdExecucao + ")" : "Confirmar Execução"],
  ];

  return (
    <div>
      <div className="bg-white border-b border-slate-100 px-6 flex items-center gap-1">
        {tabs.map(([id, label]) => (
          <button key={id} onClick={() => setAba(id)} className={`tab-btn ${aba === id ? "active" : ""}`}>
            {label}
          </button>
        ))}
        <div className="flex-1" />
        <div className="flex items-center gap-2.5 py-2">
          {aba !== "dashboard" && (
            <input
              value={busca}
              onChange={(e) => setBusca(e.target.value)}
              placeholder="Buscar cliente..."
              className="border border-slate-200 rounded-lg px-3 py-1.5 text-xs text-slate-700 outline-none focus:border-blue-400 w-44"
            />
          )}
          {pode("obras", "criar") && (
            <button onClick={() => setModalObraId("nova")} className="btn-primary text-xs px-3 py-1.5">
              + Nova Obra
            </button>
          )}
        </div>
      </div>

      <div className="p-6 max-w-[1400px] mx-auto">
        {loading ? (
          <div className="grid grid-cols-4 gap-4">
            {[1, 2, 3, 4].map((i) => <SkeletonCard key={i} />)}
          </div>
        ) : (
          <>
            {aba === "dashboard" && <DashboardObras obras={obras} />}
            {aba === "obras" && (
              <AbaObras obras={obras} busca={busca} onEdit={(obra) => setModalObraId(obra.id)} />
            )}
            {aba === "execucao" && (
              <ListaExecucaoAConfirmar onAbrir={(id) => setModalObraId(id)} onMudou={() => { contarExecucao(); void reload(); }} />
            )}
            {aba === "pendencias" && (
              <ListaPendenciasDocs carregar={getPendenciasObras} tipo="obra" busca={busca} onAbrir={(id) => setModalObraId(id)} />
            )}
            {aba === "medicoes" && (
              <AbaMedicoes
                obras={obras}
                onEditMedicao={(obra, _m) => { void _m; setModalObraId(obra.id); }}
                onAbrirObra={(id) => setModalObraId(id)}
              />
            )}
          </>
        )}
      </div>

      {modalObraId !== null && (
        <ModalObra
          obra={modalObra}
          onClose={() => setModalObraId(null)}
          onSave={async (data, op) => { const r = await salvar(data, op); if (r && modalObraId === "nova") setModalObraId(null); return r !== null; }}
          onAvancar={async (id: string, novaEtapa: EtapaObra, op) => {
            const obraObj = obras.find((o) => o.id === id);
            return obraObj ? avancarEtapa(obraObj, novaEtapa, op) : false;
          }}
          onPausar={pausar}
          onRetomar={retomar}
          onProrrogar={prorrogar}
          onEncerrar={encerrar}
          onReativar={reativar}
          onExcluir={async (id: string) => {
            const obraObj = obras.find((o) => o.id === id);
            return obraObj ? excluir(obraObj) : false;
          }}
          onSalvarMedicao={async (obraId, data) => { await salvarMedicao(obraId, data); }}
          onRemoverMedicao={removerMedicao}
          onMudarStatusMedicao={(medicaoId, status, op) => (modalObraId && modalObraId !== "nova" ? mudarStatusMedicao(modalObraId, medicaoId, status, op) : Promise.resolve(null))}
          onRecarregarObra={async () => { if (modalObraId && modalObraId !== "nova") await recarregarObra(modalObraId); }}
        />
      )}
    </div>
  );
}
