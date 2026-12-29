"use client";
import { useCallback, useEffect, useState } from "react";
import Modal, { ModalHeader } from "@/components/ui/Modal";
import Button from "@/components/ui/Button";
import CurrencyInput from "@/components/ui/CurrencyInput";
import StatusBadgeMedicao from "@/components/shared/StatusBadgeMedicao";
import { usePermissoes } from "@/hooks/usePermissoes";
import { STATUS_MEDICAO_LABEL, STATUS_MEDICAO_COR } from "@/constants/dominios";
import { FORMAS_PAGAMENTO } from "@/constants/financeiro";
import { fmtBRL, fmtDate, hojeBR } from "@/lib/utils";
import { getMotivos } from "@/services/obras.service";
import {
  getValorExecucao, getMedicao, getHistoricoMedicao, getResumoMedicaoObra, type DadosMudancaStatus,
} from "@/services/medicoes.service";
import { getRecebimentos, createRecebimento, deleteRecebimento } from "@/services/recebimentos.service";
import { getContasBancarias } from "@/services/contas-bancarias.service";
import type {
  Medicao, StatusMedicao, AvisosMedicao, ValorExecucao, MotivoRetorno, Recebimento, ContaBancaria,
  MedicaoHistoricoLinha,
} from "@/types/app.types";
import toast from "react-hot-toast";

const ORDEM: StatusMedicao[] = ["a_solicitar", "solicitada", "laudo_emitido", "liberada", "repassada"];
// 30 → "30%", 12.5 → "12,5%"
const fmtPct = (n: number) => `${String(Math.round(n * 100) / 100).replace(".", ",")}%`;

const DESTINOS: StatusMedicao[] = ["a_solicitar", "solicitada", "laudo_emitido", "liberada"];

function fmtDH(iso: string) {
  return new Date(iso).toLocaleString("pt-BR", {
    day: "2-digit", month: "2-digit", year: "numeric", hour: "2-digit", minute: "2-digit",
    timeZone: "America/Fortaleza",
  });
}

interface Props {
  obraId: string;
  obraCliente: string;
  medicao: Partial<Medicao> | null;
  onClose: () => void;
  onSave: (obraId: string, data: Partial<Medicao>) => Promise<void>;
  onDelete?: (obraId: string, medicaoId: string) => Promise<void>;
  // Mudança de status pelo banco (campos obrigatórios, 100% por obra, motivo ao voltar, avisos)
  onMudarStatus: (medicaoId: string, status: StatusMedicao, op?: {
    motivoId?: number | null; obs?: string | null; dados?: DadosMudancaStatus;
  }) => Promise<AvisosMedicao | null>;
  onRecarregar: () => Promise<void> | void;
}

export default function ModalMedicao({ obraId, obraCliente, medicao, onClose, onSave, onDelete, onMudarStatus, onRecarregar }: Props) {
  const { pode } = usePermissoes();
  const hoje = hojeBR();
  const [atual, setAtual] = useState<Partial<Medicao> | null>(medicao);
  const isNew = !atual?.id;

  const [form, setForm] = useState({
    nome: medicao?.nome ?? "",
    pct: medicao?.pct_solicitada != null ? String(medicao.pct_solicitada) : "",
  });
  const [salvando, setSalvando] = useState(false);

  const [valorExec, setValorExec] = useState<ValorExecucao | null>(null);
  const [motivos, setMotivos] = useState<MotivoRetorno[]>([]);
  const [historico, setHistorico] = useState<MedicaoHistoricoLinha[]>([]);
  const [repasses, setRepasses] = useState<Recebimento[]>([]);
  const [contas, setContas] = useState<ContaBancaria[]>([]);
  const [avisos, setAvisos] = useState<AvisosMedicao | null>(null);

  // mudança de status
  const [destino, setDestino] = useState<StatusMedicao | null>(null);
  const [f, setF] = useState({
    pctSol: "", envio: hoje, dataLaudo: hoje, numLaudo: "",
    pctLib: "", valorLib: undefined as number | undefined, dataLib: hoje, valorEditado: false,
    motivoId: "", obs: "",
  });

  // novo repasse
  const [rep, setRep] = useState({ valor: undefined as number | undefined, data: hoje, forma: "", conta: "" });

  const status = (atual?.status ?? "a_solicitar") as StatusMedicao;
  const liberada = status === "liberada" || status === "repassada";

  const esperadoPara = useCallback((pct: number): number | null => {
    const ve = valorExec?.valor_execucao;
    return ve != null && pct > 0 ? Math.round(pct * Number(ve)) / 100 : null;
  }, [valorExec]);

  // carregamentos
  useEffect(() => { getValorExecucao(obraId).then(setValorExec).catch(() => setValorExec(null)); }, [obraId]);
  const [saldoAMedir, setSaldoAMedir] = useState<number | null>(null);
  useEffect(() => { getResumoMedicaoObra(obraId).then((r) => setSaldoAMedir(r ? Number(r.saldo_a_medir) : null)).catch(() => setSaldoAMedir(null)); }, [obraId]);
  useEffect(() => { getMotivos("medicao").then(setMotivos).catch(() => {}); }, []);
  useEffect(() => { getContasBancarias().then(setContas).catch(() => {}); }, []);

  const recarregarTudo = useCallback(async () => {
    const id = atual?.id;
    if (!id) return;
    try {
      const [m, h, r] = await Promise.all([
        getMedicao(id),
        getHistoricoMedicao(id),
        getRecebimentos(obraId),
      ]);
      if (m) setAtual(m);
      setHistorico(h);
      setRepasses(r.filter((x) => x.medicao_id === id && x.origem_tipo === "medicao"));
    } catch { /* a tela segue com o que já tem */ }
    await onRecarregar();
  }, [atual?.id, obraId, onRecarregar]);

  useEffect(() => { void recarregarTudo(); }, [atual?.id]); // eslint-disable-line react-hooks/exhaustive-deps

  // Depois de uma mudança de status o banco pode ter ajustado a % solicitada: o formulário acompanha
  useEffect(() => {
    if (!atual?.id) return;
    setForm({ nome: atual.nome ?? "", pct: atual.pct_solicitada != null ? String(atual.pct_solicitada) : "" });
  }, [atual?.id, atual?.nome, atual?.pct_solicitada]);

  const liberado = Number(atual?.valor_liberado ?? 0);
  const repassado = repasses.reduce((s, r) => s + Number(r.valor), 0);
  const aReceber = Math.max(liberado - repassado, 0);

  // ── Dados básicos ─────────────────────────────────────────────────────────
  const salvarDados = async () => {
    if (!form.nome.trim()) { toast.error("Informe a descrição da medição (ex.: PLS 01)"); return; }
    const pct = form.pct ? Number(form.pct) : null;
    if (pct != null && (pct <= 0 || pct > 100)) { toast.error("A % solicitada precisa estar entre 0 e 100."); return; }
    setSalvando(true);
    try {
      const dados: Partial<Medicao> = { nome: form.nome.trim(), pct_solicitada: pct };
      if (!isNew) dados.id = atual!.id;
      if (isNew) dados.status = "a_solicitar";
      await onSave(obraId, dados);
      toast.success(isNew ? "Medição criada!" : "Medição salva!");
      if (isNew) onClose(); else await recarregarTudo();
    } catch { /* o hook já mostrou o erro */ }
    finally { setSalvando(false); }
  };

  // ── Mudança de status ─────────────────────────────────────────────────────
  const escolherDestino = (s: StatusMedicao) => {
    setAvisos(null);
    setDestino(s);
    const pct = atual?.pct_solicitada != null ? String(atual.pct_solicitada) : "";
    const pctLib = atual?.pct_liberada != null ? String(atual.pct_liberada) : pct;
    const sug = pctLib ? esperadoPara(Number(pctLib)) : null;
    setF({
      pctSol: pct, envio: atual?.data_envio_caixa ?? hoje, dataLaudo: atual?.data_laudo ?? hoje, numLaudo: atual?.numero_laudo ?? "",
      pctLib, valorLib: atual?.valor_liberado ?? sug ?? undefined, dataLib: atual?.data_liberacao ?? hoje,
      valorEditado: atual?.valor_liberado != null, motivoId: "", obs: "",
    });
  };

  const voltando = destino != null && ORDEM.indexOf(destino) < ORDEM.indexOf(status);

  const confirmarStatus = async () => {
    if (!destino || !atual?.id) return;
    const dados: DadosMudancaStatus = {};
    if (destino === "solicitada") {
      const p = Number(f.pctSol);
      if (!p || p <= 0 || p > 100) { toast.error("Informe a % solicitada (entre 0 e 100)."); return; }
      if (f.envio > hoje) { toast.error("A data de envio não pode ser futura."); return; }
      dados.pct_solicitada = p; dados.data_envio_caixa = f.envio || hoje;
    } else if (destino === "laudo_emitido") {
      if (f.dataLaudo > hoje) { toast.error("A data do laudo não pode ser futura."); return; }
      dados.data_laudo = f.dataLaudo || hoje; dados.numero_laudo = f.numLaudo || null;
    } else if (destino === "liberada") {
      const p = Number(f.pctLib);
      if (!p || p <= 0 || p > 100) { toast.error("Informe a % liberada (entre 0 e 100)."); return; }
      if (!f.valorLib || f.valorLib <= 0) { toast.error("Informe o valor que realmente caiu na conta do cliente."); return; }
      if (!f.dataLib || f.dataLib > hoje) { toast.error("Informe a data da liberação (não pode ser futura)."); return; }
      dados.pct_liberada = p; dados.valor_liberado = f.valorLib; dados.data_liberacao = f.dataLib;
    }
    if (voltando) {
      if (!f.motivoId) { toast.error("Escolha o motivo para voltar o status."); return; }
      const nomeMotivo = motivos.find((m) => String(m.id) === f.motivoId)?.nome;
      if (nomeMotivo === "Outro" && !f.obs.trim()) { toast.error("Descreva o motivo na observação."); return; }
    }
    setSalvando(true);
    try {
      const av = await onMudarStatus(atual.id, destino, {
        motivoId: voltando ? Number(f.motivoId) : null, obs: f.obs || null, dados,
      });
      if (av) {
        setAvisos(av);
        setDestino(null);
        await recarregarTudo();
      }
    } finally { setSalvando(false); }
  };

  // ── Repasses ──────────────────────────────────────────────────────────────
  const registrarRepasse = async () => {
    if (!atual?.id) return;
    const valor = rep.valor ?? 0;
    if (valor <= 0) { toast.error("Informe o valor repassado pelo cliente."); return; }
    if (!rep.data || rep.data > hoje) { toast.error("Informe a data do repasse (não pode ser futura)."); return; }
    setSalvando(true);
    try {
      await createRecebimento({
        obra_id: obraId, origem_tipo: "medicao", medicao_id: atual.id, valor, data: rep.data,
        descricao: "Repasse " + (atual.numero_pls ?? atual.nome ?? "da medição") + " — " + obraCliente,
        forma_pagamento: rep.forma || null, obs: null, conta_bancaria_id: rep.conta || null,
      });
      toast.success("Repasse registrado!");
      setRep({ valor: undefined, data: hoje, forma: "", conta: "" });
      await recarregarTudo();
    } catch (e) {
      toast.error((e as { message?: string })?.message || "Erro ao registrar o repasse");
    } finally { setSalvando(false); }
  };

  const excluirRepasse = async (r: Recebimento) => {
    if (!confirm("Excluir este repasse? O lançamento de entrada também é apagado.")) return;
    setSalvando(true);
    try {
      await deleteRecebimento(r);
      toast.success("Repasse excluído.");
      await recarregarTudo();
    } catch (e) {
      toast.error((e as { message?: string })?.message || "Erro ao excluir o repasse");
    } finally { setSalvando(false); }
  };

  const excluirMedicao = async () => {
    if (!atual?.id || !onDelete) return;
    if (!confirm("Excluir esta medição?")) return;
    setSalvando(true);
    try { await onDelete(obraId, atual.id); toast.success("Medição removida."); onClose(); }
    finally { setSalvando(false); }
  };

  const esperadoSol = form.pct ? esperadoPara(Number(form.pct)) : null;
  const esperadoLib = f.pctLib ? esperadoPara(Number(f.pctLib)) : null;
  const difLib = esperadoLib && f.valorLib ? ((f.valorLib - esperadoLib) / esperadoLib) * 100 : null;

  return (
    <Modal onClose={onClose} size="md">
      <ModalHeader
        title={isNew ? "Nova Medição" : (atual?.nome || "Medição")}
        onClose={onClose}
        subtitle={<span className="flex items-center gap-2 text-xs text-slate-400">{obraCliente}{!isNew && <StatusBadgeMedicao status={status} />}</span>}
      />
      <div className="p-5 space-y-4 overflow-y-auto max-h-[75vh]">

        {/* Dados */}
        <div className="grid grid-cols-2 gap-3">
          <div className="col-span-2">
            <label className="field-label">Descrição da medição</label>
            <input value={form.nome} onChange={(e) => setForm({ ...form, nome: e.target.value })}
              className="input-base" placeholder="Ex.: PLS 01" />
          </div>
          <div>
            <label className="field-label">% solicitada</label>
            <div className="relative">
              <input type="number" min={0} max={100} step={0.01} value={form.pct}
                onChange={(e) => setForm({ ...form, pct: e.target.value })} className="input-base pr-8" placeholder="0" />
              <span className="absolute right-3 top-1/2 -translate-y-1/2 text-slate-400 font-bold text-sm">%</span>
            </div>
          </div>
          <div>
            <label className="field-label">Previsão do valor</label>
            <div className="input-base bg-slate-50 flex items-center text-[13px] font-bold text-slate-700">
              {esperadoSol != null ? fmtBRL(esperadoSol) : <span className="text-[11px] font-normal text-slate-400">desligada nesta obra</span>}
            </div>
          </div>
        </div>
        {isNew && saldoAMedir != null && (
          <p className="text-[11px] text-slate-500">Saldo a medir da obra: <strong>{fmtPct(saldoAMedir)}</strong></p>
        )}
        {esperadoSol == null && valorExec && !valorExec.calculo_completo && valorExec.faltando.length > 0 && (
          <p className="text-[11px] text-amber-700 bg-amber-50 border border-amber-200 rounded-lg px-3 py-2">
            Previsão desligada: falta preencher na obra <strong>{valorExec.faltando.join(", ")}</strong>.
          </p>
        )}
        {atual?.pct_liberada != null && (
          <p className="text-[12px] font-semibold text-slate-700">
            Solicitado {atual.pct_solicitada != null ? fmtPct(Number(atual.pct_solicitada)) : "—"} · Liberado {fmtPct(Number(atual.pct_liberada))}
          </p>
        )}
        {esperadoSol != null && valorExec?.valor_execucao != null && (
          <p className="text-[11px] text-slate-400">
            {form.pct}% × valor de execução {fmtBRL(valorExec.valor_execucao)} = previsão de {fmtBRL(esperadoSol)} (só previsão; vale o valor que cair).
          </p>
        )}

        {/* Status */}
        {!isNew && (
          <div className="border-t border-slate-100 pt-4">
            <p className="text-[11px] font-bold text-slate-400 uppercase tracking-wide mb-2">Status</p>
            <div className="flex flex-wrap gap-1.5 mb-3">
              {ORDEM.map((s, i) => {
                const ativo = s === status;
                const cor = STATUS_MEDICAO_COR[s];
                return (
                  <span key={s} className="rounded-lg px-2.5 py-1 text-[11px] font-bold border-2"
                    style={ativo ? { borderColor: cor, backgroundColor: cor + "22", color: cor } : { borderColor: "#E2E8F0", color: i < ORDEM.indexOf(status) ? "#64748B" : "#CBD5E1" }}>
                    {STATUS_MEDICAO_LABEL[s]}
                  </span>
                );
              })}
            </div>

            {repasses.length === 0 && status !== "repassada" && pode("obras", "editar") && (
              <div className="flex flex-wrap gap-2">
                {DESTINOS.filter((s) => s !== status).map((s) => {
                  const volta = ORDEM.indexOf(s) < ORDEM.indexOf(status);
                  return (
                    <button key={s} type="button" onClick={() => escolherDestino(s)}
                      className={"rounded-lg px-3 py-1.5 text-xs font-bold border transition-colors cursor-pointer " + (destino === s ? "border-blue-500 bg-blue-50 text-blue-600" : "border-slate-200 text-slate-600 hover:border-slate-300")}>
                      {volta ? "↩ Voltar para " : "→ "}{STATUS_MEDICAO_LABEL[s]}
                    </button>
                  );
                })}
              </div>
            )}
            {repasses.length > 0 && (
              <p className="text-[11px] text-slate-500">
                {status === "repassada" ? "Repassada é automático: nasce do repasse completo do cliente. " : ""}
                Para voltar, exclua os repasses.
              </p>
            )}

            {destino && (
              <div className="mt-3 rounded-xl border border-slate-200 bg-slate-50 p-4 space-y-3">
                <p className="text-[12px] font-bold text-slate-700">{voltando ? "Voltar para " : "Mudar para "}{STATUS_MEDICAO_LABEL[destino]}</p>

                {destino === "solicitada" && (
                  <div className="grid grid-cols-2 gap-3">
                    <div><label className="field-label">% solicitada *</label>
                      <input type="number" min={0} max={100} step={0.01} value={f.pctSol} onChange={(e) => setF({ ...f, pctSol: e.target.value })} className="input-base" /></div>
                    <div><label className="field-label">Data de envio à Caixa</label>
                      <input type="date" max={hoje} value={f.envio} onChange={(e) => setF({ ...f, envio: e.target.value })} className="input-base" /></div>
                  </div>
                )}
                {destino === "laudo_emitido" && (
                  <div className="grid grid-cols-2 gap-3">
                    <div><label className="field-label">Data do laudo</label>
                      <input type="date" max={hoje} value={f.dataLaudo} onChange={(e) => setF({ ...f, dataLaudo: e.target.value })} className="input-base" /></div>
                    <div><label className="field-label">Nº do laudo</label>
                      <input value={f.numLaudo} onChange={(e) => setF({ ...f, numLaudo: e.target.value })} className="input-base" placeholder="Opcional" /></div>
                  </div>
                )}
                {destino === "liberada" && (
                  <div className="space-y-3">
                    <div className="grid grid-cols-3 gap-3">
                      <div><label className="field-label">% liberada *</label>
                        <input type="number" min={0} max={100} step={0.01} value={f.pctLib}
                          onChange={(e) => {
                            const pct = e.target.value;
                            const sug = pct ? esperadoPara(Number(pct)) : null;
                            setF({ ...f, pctLib: pct, valorLib: f.valorEditado ? f.valorLib : (sug ?? f.valorLib) });
                          }} className="input-base" /></div>
                      <div><label className="field-label">Valor que caiu (R$) *</label>
                        <CurrencyInput value={f.valorLib} onChange={(v) => setF({ ...f, valorLib: v || undefined, valorEditado: true })} placeholder="0,00" /></div>
                      <div><label className="field-label">Data da liberação *</label>
                        <input type="date" max={hoje} value={f.dataLib} onChange={(e) => setF({ ...f, dataLib: e.target.value })} className="input-base" /></div>
                    </div>
                    {esperadoLib != null ? (
                      <p className="text-[11px] text-slate-500">
                        Esperado para {f.pctLib}%: <strong>{fmtBRL(esperadoLib)}</strong> (já sugerido no campo; o valor informado é o que vale para repasse e financeiro).
                        {difLib != null && Math.abs(difLib) > 2 && (
                          <span className="block text-amber-700 mt-1">
                            Atenção: o valor informado difere {difLib > 0 ? "+" : ""}{difLib.toLocaleString("pt-BR", { maximumFractionDigits: 2 })}% do esperado. É só aviso: pode confirmar.
                          </span>
                        )}
                      </p>
                    ) : (
                      <p className="text-[11px] text-slate-400">Conferência desligada: faltam valores na obra para calcular o esperado.</p>
                    )}
                  </div>
                )}
                {voltando && (
                  <div className="grid grid-cols-2 gap-3">
                    <div><label className="field-label">Motivo *</label>
                      <select value={f.motivoId} onChange={(e) => setF({ ...f, motivoId: e.target.value })} className="input-base">
                        <option value="">Selecione</option>
                        {motivos.map((m) => <option key={m.id} value={m.id}>{m.nome}</option>)}
                      </select></div>
                    <div><label className="field-label">Observação</label>
                      <input value={f.obs} onChange={(e) => setF({ ...f, obs: e.target.value })} className="input-base" placeholder={'Obrigatória se o motivo for "Outro"'} /></div>
                  </div>
                )}
                <div className="flex justify-end gap-2">
                  <Button variant="secondary" size="sm" onClick={() => setDestino(null)}>Cancelar</Button>
                  <Button variant="success" size="sm" loading={salvando} onClick={confirmarStatus}>Confirmar</Button>
                </div>
              </div>
            )}

            {avisos && (avisos.valor || (avisos.documentos && avisos.documentos.length > 0)) && (
              <div className="mt-3 rounded-xl border border-amber-200 bg-amber-50 px-4 py-3 space-y-2">
                {avisos.valor && (
                  <p className="text-[12px] text-amber-800">
                    <strong>Valor diferente do esperado.</strong> Esperado {fmtBRL(avisos.valor.esperado)}, informado {fmtBRL(avisos.valor.informado)}
                    {" "}({avisos.valor.diferenca_pct > 0 ? "+" : ""}{Number(avisos.valor.diferenca_pct).toLocaleString("pt-BR")}%). Vale o informado.
                  </p>
                )}
                {avisos.documentos && avisos.documentos.length > 0 && (
                  <p className="text-[12px] text-amber-800">
                    <strong>1ª medição da obra:</strong> ainda falta(m) {avisos.documentos.map((d) => d.nome).join(", ")}. É só aviso: a medição seguiu normalmente.
                  </p>
                )}
              </div>
            )}
          </div>
        )}

        {/* Repasses */}
        {!isNew && liberada && (
          <div className="border-t border-slate-100 pt-4">
            <p className="text-[11px] font-bold text-slate-400 uppercase tracking-wide mb-2">Repasses do cliente</p>
            <div className="grid grid-cols-3 gap-2 mb-3">
              {[["Liberado", liberado, "text-slate-800"], ["Repassado", repassado, "text-emerald-600"], ["A receber", aReceber, aReceber > 0.01 ? "text-amber-600" : "text-slate-400"]].map(([r, v, c]) => (
                <div key={r as string} className="card p-2.5 text-center">
                  <p className="text-[9px] font-bold text-slate-400 uppercase tracking-wider">{r as string}</p>
                  <p className={"text-[13px] font-extrabold " + (c as string)}>
                    {fmtBRL(v as number)}{r === "Liberado" && atual?.pct_liberada != null ? " · " + fmtPct(Number(atual.pct_liberada)) : ""}
                  </p>
                </div>
              ))}
            </div>
            <p className="text-[11px] text-slate-500 mb-2">A Caixa liberou o dinheiro para o <strong>cliente</strong>. Só o que o cliente <strong>repassa</strong> para a empresa é receita.</p>
            {repasses.length > 0 && (
              <ul className="space-y-1 mb-3">
                {repasses.map((r) => (
                  <li key={r.id} className="flex items-center justify-between text-[12px] bg-white border border-slate-100 rounded-lg px-3 py-1.5">
                    <span className="text-slate-600">{fmtDate(r.data)}{r.forma_pagamento ? " · " + r.forma_pagamento : ""}</span>
                    <span className="flex items-center gap-3">
                      <strong className="text-emerald-600">{fmtBRL(r.valor)}</strong>
                      {pode("financeiro", "excluir") && (
                        <button type="button" onClick={() => excluirRepasse(r)} className="text-red-600 hover:text-red-700 hover:underline text-[11px] font-bold">Excluir</button>
                      )}
                    </span>
                  </li>
                ))}
              </ul>
            )}
            {aReceber > 0.01 && pode("financeiro", "criar") && (
              <div className="rounded-xl border border-slate-200 bg-slate-50 p-4 space-y-3">
                <p className="text-[12px] font-bold text-slate-700">Registrar repasse</p>
                <div className="grid grid-cols-2 gap-3">
                  <div><label className="field-label">Valor repassado (R$)</label>
                    <CurrencyInput value={rep.valor ?? aReceber} onChange={(v) => setRep({ ...rep, valor: v || undefined })} /></div>
                  <div><label className="field-label">Data</label>
                    <input type="date" max={hoje} value={rep.data} onChange={(e) => setRep({ ...rep, data: e.target.value })} className="input-base" /></div>
                  <div><label className="field-label">Forma de pagamento</label>
                    <select value={rep.forma} onChange={(e) => setRep({ ...rep, forma: e.target.value })} className="input-base">
                      <option value="">Selecione</option>
                      {FORMAS_PAGAMENTO.map((x) => <option key={x}>{x}</option>)}
                    </select></div>
                  <div><label className="field-label">Conta</label>
                    <select value={rep.conta} onChange={(e) => setRep({ ...rep, conta: e.target.value })} className="input-base">
                      <option value="">Sem conta</option>
                      {contas.filter((c) => c.ativo).map((c) => <option key={c.id} value={c.id}>{c.nome}</option>)}
                    </select></div>
                </div>
                <div className="flex justify-end">
                  <Button size="sm" loading={salvando} onClick={registrarRepasse}>Registrar repasse</Button>
                </div>
              </div>
            )}
          </div>
        )}

        {/* Histórico */}
        {historico.length > 0 && (
          <div className="border-t border-slate-100 pt-4">
            <p className="text-[11px] font-bold text-slate-400 uppercase tracking-wide mb-2">Histórico de status</p>
            <div className="space-y-2">
              {historico.map((h) => {
                const cor = STATUS_MEDICAO_COR[h.para] ?? "#94A3B8";
                return (
                  <div key={h.id} className="flex items-start gap-2.5">
                    <div className="w-2 h-2 rounded-full flex-shrink-0 mt-1.5" style={{ background: cor }} />
                    <div className="min-w-0">
                      <p className="text-[12px] font-bold" style={{ color: cor }}>
                        {h.de ? (STATUS_MEDICAO_LABEL[h.de] ?? h.de) + " → " : ""}{STATUS_MEDICAO_LABEL[h.para] ?? h.para}
                      </p>
                      {(h.motivo?.nome || h.observacao) && (
                        <p className="text-[11px] text-slate-500">{[h.motivo?.nome, h.observacao].filter(Boolean).join(" — ")}</p>
                      )}
                    </div>
                    <span className="text-[11px] text-slate-400 ml-auto whitespace-nowrap">{fmtDH(h.em)}</span>
                  </div>
                );
              })}
            </div>
          </div>
        )}

        {/* Ações */}
        <div className="flex justify-between gap-2 pt-2">
          {!isNew && onDelete && pode("obras", "excluir") && (
            <Button variant="danger" size="sm" onClick={excluirMedicao} loading={salvando} disabled={repasses.length > 0}
              title={repasses.length > 0 ? "Exclua os repasses antes de excluir a medição" : undefined}>
              Excluir
            </Button>
          )}
          <div className="flex gap-2 ml-auto">
            <Button variant="secondary" size="sm" onClick={onClose}>Fechar</Button>
            <Button variant="primary" size="sm" onClick={salvarDados} loading={salvando}>{isNew ? "Criar medição" : "Salvar dados"}</Button>
          </div>
        </div>
      </div>
    </Modal>
  );
}
