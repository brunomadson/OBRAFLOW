"use client";
import { useState, useEffect, useCallback } from "react";
import {
  getObras, getObra, definirInicioObra, createObra, updateObra, deleteObra, registrarLogObra, upsertMedicao, deleteMedicao, ordenarPorNome,
  mudarEtapaObra, pausarObra, retomarObra, prorrogarPausa, encerrarObra, reativarObra, type OpcoesMudarEtapa,
} from "@/services/obras.service";
import { mudarStatusMedicao as mudarStatusMedicaoSvc } from "@/services/medicoes.service";
import { registrarHistorico } from "@/services/historico.service";
import { useAuth } from "@/contexts/AuthContext";
import { ETAPAS_OBRA } from "@/constants/etapas";
import { STATUS_MEDICAO_LABEL } from "@/constants/dominios";
import type { Obra, Medicao, EtapaObra, StatusMedicao, AvisosMedicao } from "@/types/app.types";
import toast from "react-hot-toast";

function labelEtapaObra(etapa: string) {
  return ETAPAS_OBRA.find((e) => e.id === etapa)?.label ?? etapa;
}

// Fire-and-forget, mesmo padrão de dispararEventoPasta em useLeads.ts —
// nunca deve travar nem falhar visivelmente o avanço de etapa por causa
// de uma pasta de Drive.
function dispararMovimentoPastaObra(obraId: string, etapaAnterior: string, novaEtapa: string) {
  fetch(`/api/storage/obras/${obraId}/folder-event`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ etapaAnterior, novaEtapa }),
  }).catch(() => {});
}

export function useObras() {
  const { profile } = useAuth();
  const nomeUsuario = profile?.nome ?? "Sistema";
  const [obras, setObras] = useState<Obra[]>([]);
  const [loading, setLoading] = useState(true);

  const load = useCallback(async () => {
    setLoading(true);
    try {
      const data = await getObras();
      setObras(data);
    } catch {
      toast.error("Erro ao carregar obras");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => { load(); }, [load]);

  const salvar = useCallback(async (obra: Partial<Obra>, op?: { inicioEm?: string | null }): Promise<Obra | null> => {
    try {
      if (obra.id) {
        const atualizada = await updateObra(obra.id, obra);
        setObras((prev) => ordenarPorNome(prev.map((o) => (o.id === atualizada.id ? { ...atualizada, medicoes: obra.medicoes, log: obra.log, historico_etapas: obra.historico_etapas } : o))));
        toast.success("Obra salva!");
        return atualizada;
      } else {
        const nova = await createObra(obra as never);
        await registrarLogObra(nova.id, nova.etapa);
        if (op?.inicioEm) {
          // "Aconteceu em outro dia?": a obra já foi criada; se a data falhar, avisa e segue.
          try {
            await definirInicioObra(nova.id, op.inicioEm);
          } catch (e) {
            toast.error((e as Error).message || "A obra foi criada, mas a data de início da etapa não foi registrada");
          }
        }
        // Relê a obra pronta do banco (histórico de etapas e datas), para a linha do tempo já nascer completa.
        const criada = (await getObra(nova.id).catch(() => null)) ?? nova;
        setObras((prev) => ordenarPorNome([criada, ...prev]));
        toast.success("Obra criada!");
        return nova;
      }
    } catch (err) {
      const msg = (err as { message?: string })?.message;
      toast.error(msg ? `Erro ao salvar obra: ${msg}` : "Erro ao salvar obra");
      return null;
    }
  }, []);

  // As funções do banco mexem em vários campos de uma vez (etapa, datas, histórico):
  // depois de cada ação, relê a obra pronta do banco em vez de adivinhar o resultado.
  const recarregarObra = useCallback(async (id: string) => {
    const atualizada = await getObra(id);
    if (atualizada) setObras((prev) => ordenarPorNome(prev.map((o) => (o.id === id ? atualizada : o))));
  }, []);

  const executar = useCallback(async (obraId: string, acao: () => Promise<void>, sucesso: string): Promise<boolean> => {
    try {
      await acao();
      await recarregarObra(obraId);
      toast.success(sucesso);
      return true;
    } catch (e) {
      toast.error((e as Error).message || "Não foi possível concluir a ação");
      return false;
    }
  }, [recarregarObra]);

  // Mudar de etapa. Ao mudar para Entregue a data da entrega é obrigatória (op.dataEntrega);
  // op.aconteceuEm é opcional (a mudança aconteceu em outro dia). O histórico é gravado pelo banco.
  const avancarEtapa = useCallback(async (obra: Obra, novaEtapa: EtapaObra, op: OpcoesMudarEtapa = {}): Promise<boolean> => {
    const etapaAnterior = obra.etapa;
    const ok = await executar(
      obra.id,
      () => mudarEtapaObra(obra.id, novaEtapa, op),
      `Obra movida para ${labelEtapaObra(novaEtapa)}`
    );
    if (ok) dispararMovimentoPastaObra(obra.id, etapaAnterior, novaEtapa);
    return ok;
  }, [executar]);

  const pausar = useCallback((obra: Obra, a: Parameters<typeof pausarObra>[1]) =>
    executar(obra.id, () => pausarObra(obra.id, a), "Obra pausada"), [executar]);

  const retomar = useCallback((obra: Obra) =>
    executar(obra.id, () => retomarObra(obra.id), "Obra retomada"), [executar]);

  const prorrogar = useCallback((obra: Obra, novaPrevisao: string) =>
    executar(obra.id, () => prorrogarPausa(obra.id, novaPrevisao), "Pausa prorrogada"), [executar]);

  const encerrar = useCallback((obra: Obra, a: Parameters<typeof encerrarObra>[1]) =>
    executar(obra.id, () => encerrarObra(obra.id, a), a.tipo === "desistiu" ? "Registrado: o cliente desistiu" : "Obra cancelada"), [executar]);

  // Abre um lead novo em Simulação para o mesmo cliente. Devolve o id do lead (ou null se falhou).
  const reativar = useCallback(async (obra: Obra): Promise<string | null> => {
    let leadId: string | null = null;
    const ok = await executar(
      obra.id,
      async () => { leadId = await reativarObra(obra.id); },
      "Cliente reativado: novo lead aberto em Simulação (veja no Comercial)"
    );
    return ok ? leadId : null;
  }, [executar]);

  // Status da medição muda SÓ pelo banco (campos obrigatórios, 100% por obra, motivo ao voltar, avisos).
  // Devolve os avisos (valor diferente do esperado, documentos da 1ª medição) ou null se deu erro.
  const mudarStatusMedicao = useCallback(async (
    obraId: string, medicaoId: string, status: StatusMedicao,
    op: Parameters<typeof mudarStatusMedicaoSvc>[2] = {},
  ): Promise<AvisosMedicao | null> => {
    try {
      const obra = obras.find((o) => o.id === obraId);
      const med = obra?.medicoes?.find((m) => m.id === medicaoId);
      const antigo = med?.status;
      const avisos = await mudarStatusMedicaoSvc(medicaoId, status, op);
      await recarregarObra(obraId);
      toast.success("Medição: " + (STATUS_MEDICAO_LABEL[status] ?? status));
      await registrarHistorico({
        obra_id: obraId, lead_id: obra?.lead_id ?? null, servico_id: null,
        tipo: "medicao",
        acao: "alterou o status da Medição \"" + (med?.nome || "Medição") + "\" de \"" + (STATUS_MEDICAO_LABEL[antigo ?? ""] ?? antigo ?? "—") + "\" para \"" + (STATUS_MEDICAO_LABEL[status] ?? status) + "\".",
        usuario_nome: nomeUsuario, usuario_id: null, setor: "obras", etapa: obra?.etapa ?? null,
      }).catch(() => {});
      return avisos;
    } catch (e) {
      toast.error((e as Error).message || "Não foi possível mudar o status da medição");
      return null;
    }
  }, [obras, nomeUsuario, recarregarObra]);

  const excluir = useCallback(async (obra: Obra): Promise<boolean> => {
    try {
      await deleteObra(obra.id);
      setObras((prev) => prev.filter((o) => o.id !== obra.id));
      toast.success("Obra apagada");
      return true;
    } catch (err) {
      toast.error((err as { message?: string })?.message || "Erro ao apagar obra");
      return false;
    }
  }, []);

  const salvarMedicao = useCallback(async (obraId: string, medicao: Partial<Medicao>): Promise<Medicao | null> => {
    const isNova = !medicao.id;
    const obra = obras.find((o) => o.id === obraId);
    const medicaoAntiga = obra?.medicoes?.find((m) => m.id === medicao.id);
    const statusAntigo = medicaoAntiga?.status;

    try {
      const salva = await upsertMedicao({ ...medicao, obra_id: obraId });
      setObras((prev) =>
        prev.map((o) => {
          if (o.id !== obraId) return o;
          const meds = o.medicoes ?? [];
          const existe = meds.find((m) => m.id === salva.id);
          return {
            ...o,
            medicoes: existe
              ? meds.map((m) => (m.id === salva.id ? salva : m))
              : [...meds, salva],
          };
        })
      );
      const nomeMed = salva.nome || "Medição";

      if (isNova) {
        await registrarHistorico({
          obra_id: obraId, lead_id: obra?.lead_id ?? null, servico_id: null,
          tipo: "medicao", acao: `criou a Medição "${nomeMed}".`,
          usuario_nome: nomeUsuario, usuario_id: null, setor: "obras", etapa: obra?.etapa ?? null,
        }).catch(() => {});
      } else {
        // Registra mudança de status se houver
        if (medicao.status && medicao.status !== statusAntigo) {
          const labelAntigo = STATUS_MEDICAO_LABEL[statusAntigo ?? ""] ?? statusAntigo ?? "—";
          const labelNovo = STATUS_MEDICAO_LABEL[medicao.status] ?? medicao.status;
          await registrarHistorico({
            obra_id: obraId, lead_id: obra?.lead_id ?? null, servico_id: null,
            tipo: "medicao",
            acao: `alterou o status da Medição "${nomeMed}" de "${labelAntigo}" para "${labelNovo}".`,
            usuario_nome: nomeUsuario, usuario_id: null, setor: "obras", etapa: obra?.etapa ?? null,
          }).catch(() => {});
        } else {
          await registrarHistorico({
            obra_id: obraId, lead_id: obra?.lead_id ?? null, servico_id: null,
            tipo: "medicao", acao: `atualizou os dados da Medição "${nomeMed}".`,
            usuario_nome: nomeUsuario, usuario_id: null, setor: "obras", etapa: obra?.etapa ?? null,
          }).catch(() => {});
        }
      }

      return salva;
    } catch (err) {
      const msg = (err as { message?: string })?.message ?? "Erro desconhecido";
      toast.error(`Erro ao salvar medição: ${msg}`);
      throw err;
    }
  }, [obras, nomeUsuario]);

  const removerMedicao = useCallback(async (obraId: string, medicaoId: string): Promise<void> => {
    try {
      const obra = obras.find((o) => o.id === obraId);
      const medicao = obra?.medicoes?.find((m) => m.id === medicaoId);
      await deleteMedicao(medicaoId);
      setObras((prev) =>
        prev.map((o) =>
          o.id === obraId
            ? { ...o, medicoes: (o.medicoes ?? []).filter((m) => m.id !== medicaoId) }
            : o
        )
      );
      await registrarHistorico({
        obra_id: obraId, lead_id: obra?.lead_id ?? null, servico_id: null,
        tipo: "medicao", acao: `removeu a Medição "${medicao?.nome ?? "Medição"}".`,
        usuario_nome: nomeUsuario, usuario_id: null, setor: "obras", etapa: obra?.etapa ?? null,
      }).catch(() => {});
      toast.success("Medição removida");
    } catch {
      toast.error("Erro ao remover medição");
    }
  }, [obras, nomeUsuario]);

  return { obras, loading, salvar, avancarEtapa, pausar, retomar, prorrogar, encerrar, reativar, excluir, salvarMedicao, removerMedicao, mudarStatusMedicao, recarregarObra, reload: load };
}
