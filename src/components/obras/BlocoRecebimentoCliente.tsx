"use client";
import { useEffect, useState } from "react";
import toast from "react-hot-toast";
import Button from "@/components/ui/Button";
import Badge from "@/components/ui/Badge";
import CurrencyInput from "@/components/ui/CurrencyInput";
import { FORMAS_PAGAMENTO } from "@/constants/financeiro";
import { usePermissoes } from "@/hooks/usePermissoes";
import { fmtBRL, fmtDate } from "@/lib/utils";
import {
  gerarParcelas, criarParcela, atualizarParcela, excluirParcela,
} from "@/services/recebimento-plano.service";
import { createRecebimento, deleteRecebimento } from "@/services/recebimentos.service";
import type { Obra, ParcelaPlano, ResumoParcelas, Recebimento, StatusParcela } from "@/types/app.types";

const STATUS_LABEL: Record<StatusParcela, string> = {
  a_vencer: "A vencer", paga: "Paga", parcial: "Parcial", atrasada: "Atrasada",
};
const STATUS_COR: Record<StatusParcela, string> = {
  a_vencer: "#64748B", paga: "#10B981", parcial: "#F59E0B", atrasada: "#EF4444",
};

interface Props {
  obra: Obra;
  parcelas: ParcelaPlano[];
  resumo: ResumoParcelas | null;
  adiantamentos: Recebimento[];
  parcelaSugerida: number | null;
  recarregar: () => Promise<void>;
}

// Plano de recebimento dos recursos próprios do cliente + registro de adiantamentos (M06b).
// Tela simples: o visual fica para a etapa 5.x. Todos os números vêm das views do banco.
export default function BlocoRecebimentoCliente({ obra, parcelas, resumo, adiantamentos, parcelaSugerida, recarregar }: Props) {
  const { pode } = usePermissoes();
  const podeCriar = pode("financeiro", "criar");
  const podeEditar = pode("financeiro", "editar");
  const podeExcluir = pode("financeiro", "excluir");
  const [busy, setBusy] = useState(false);

  // edição linha a linha
  const [edits, setEdits] = useState<Record<number, { vencimento: string; valor: number | null }>>({});
  useEffect(() => {
    setEdits(Object.fromEntries(parcelas.map((p) => [p.parcela_id, { vencimento: p.vencimento, valor: p.valor }])));
  }, [parcelas]);

  // gerar plano
  const [entradaTipo, setEntradaTipo] = useState<"pct" | "valor">("pct");
  const [entradaPct, setEntradaPct] = useState("");
  const [entradaValor, setEntradaValor] = useState<number | null>(null);
  const [entradaData, setEntradaData] = useState("");
  const [nParcelas, setNParcelas] = useState("");
  const [primeiraData, setPrimeiraData] = useState("");

  // incluir parcela
  const [novaTipo, setNovaTipo] = useState<"entrada" | "parcela">("parcela");
  const [novaData, setNovaData] = useState("");
  const [novoValor, setNovoValor] = useState<number | null>(null);

  // adiantamento
  const [adValor, setAdValor] = useState<number | null>(null);
  const [adData, setAdData] = useState("");
  const [adForma, setAdForma] = useState<string>(FORMAS_PAGAMENTO[0]);
  const [adParcela, setAdParcela] = useState("");
  useEffect(() => { setAdParcela(parcelaSugerida != null ? String(parcelaSugerida) : ""); }, [parcelaSugerida]);

  const executar = async (fn: () => Promise<void>, ok: string) => {
    setBusy(true);
    try {
      await fn();
      toast.success(ok);
      await recarregar();
    } catch (e) {
      toast.error((e as Error).message || "Erro");
    } finally { setBusy(false); }
  };

  const temRecursos = (resumo?.recursos_proprios ?? 0) > 0;

  const gerar = () => {
    const n = Number(nParcelas || 0);
    if (parcelas.length > 0 && !window.confirm("Gerar de novo substitui as parcelas atuais (nenhuma pode ter pagamento). Continuar?")) return;
    void executar(async () => {
      await gerarParcelas(obra.id, {
        entradaPct: entradaTipo === "pct" && entradaPct !== "" ? Number(entradaPct) : null,
        entradaValor: entradaTipo === "valor" ? (entradaValor ?? 0) : null,
        entradaData: entradaData || null,
        nParcelas: n,
        primeiraData: primeiraData || null,
      });
    }, "Plano gerado!");
  };

  const incluir = () => {
    if (!novaData || !novoValor || novoValor <= 0) { toast.error("Informe a data e o valor da parcela."); return; }
    void executar(async () => {
      await criarParcela(obra.id, novaTipo, novaData, novoValor);
      setNovaData(""); setNovoValor(null);
    }, "Parcela incluída!");
  };

  const salvarLinha = (p: ParcelaPlano) => {
    const e = edits[p.parcela_id];
    if (!e || !e.vencimento || !e.valor || e.valor <= 0) { toast.error("Informe a data e o valor."); return; }
    void executar(() => atualizarParcela(p.parcela_id, { vencimento: e.vencimento, valor: e.valor ?? 0 }), "Parcela salva!");
  };

  const excluirLinha = (p: ParcelaPlano) => {
    if (!window.confirm(`Excluir a parcela ${p.numero} (${fmtBRL(p.valor)})?`)) return;
    void executar(() => excluirParcela(p.parcela_id), "Parcela excluída!");
  };

  const registrarAdiantamento = () => {
    if (!adValor || adValor <= 0) { toast.error("Informe o valor do adiantamento."); return; }
    if (!adData) { toast.error("Informe a data em que o cliente pagou."); return; }
    void executar(async () => {
      await createRecebimento({
        obra_id: obra.id, origem_tipo: "recursos_proprios", medicao_id: null, valor: adValor, data: adData,
        descricao: "", forma_pagamento: adForma, obs: null,
        parcela_id: adParcela ? Number(adParcela) : null,
      });
      setAdValor(null); setAdData("");
    }, "Adiantamento registrado!");
  };

  const excluirAdiantamento = (r: Recebimento) => {
    if (!window.confirm(`Excluir o adiantamento de ${fmtBRL(r.valor)}? O lançamento de entrada também é apagado e as parcelas que ele abateu reabrem.`)) return;
    void executar(() => deleteRecebimento(r), "Adiantamento excluído!");
  };

  const abertas = parcelas.filter((p) => p.saldo > 0.005);

  return (
    <div className="space-y-4">
      <div>
        <p className="text-[13px] font-bold text-slate-700">Recebimento do cliente (recursos próprios)</p>
        <p className="text-[11px] text-slate-400">Entrada e parcelas que o cliente paga fora do financiamento. O plano entra no cronograma no mês do vencimento.</p>
      </div>

      {/* Totais (vindos do banco) */}
      <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
        {[
          ["Recursos próprios", resumo?.recursos_proprios != null ? fmtBRL(resumo.recursos_proprios) : "—", "text-slate-800"],
          ["Recebido do cliente", fmtBRL(resumo?.recebido_cliente ?? 0), "text-emerald-600"],
          ["A receber do cliente", resumo?.a_receber_cliente != null ? fmtBRL(resumo.a_receber_cliente) : "—", "text-amber-600"],
          ["Parcelas atrasadas", resumo && resumo.qtd_atrasadas > 0 ? `${resumo.qtd_atrasadas} · ${fmtBRL(resumo.valor_atrasado)}` : "nenhuma", resumo && resumo.qtd_atrasadas > 0 ? "text-red-600" : "text-slate-400"],
        ].map(([t, v, c]) => (
          <div key={t} className="card p-2.5 text-center">
            <p className="text-[9px] font-bold text-slate-400 uppercase tracking-wider">{t}</p>
            <p className={"text-[13px] font-extrabold " + c}>{v}</p>
          </div>
        ))}
      </div>

      {!temRecursos && (
        <p className="text-[11px] text-amber-700 bg-amber-50 border border-amber-200 rounded-lg px-3 py-2">
          Informe os <strong>recursos próprios</strong> da obra na aba Editar para montar o plano de recebimento.
        </p>
      )}
      {resumo?.diferenca_plano != null && Math.abs(resumo.diferenca_plano) > 0.005 && (
        <p className="text-[11px] text-amber-700 bg-amber-50 border border-amber-200 rounded-lg px-3 py-2">
          A soma das parcelas ({fmtBRL(resumo.soma_parcelas)}) está <strong>{fmtBRL(Math.abs(resumo.diferenca_plano))}</strong>{" "}
          {resumo.diferenca_plano > 0 ? "acima" : "abaixo"} dos recursos próprios ({fmtBRL(resumo.recursos_proprios ?? 0)}). É só um aviso.
        </p>
      )}

      {/* Parcelas */}
      {parcelas.length === 0 ? (
        <p className="text-slate-400 text-[12px] text-center py-3">Nenhum plano. Gere abaixo ou inclua as parcelas uma a uma.</p>
      ) : (
        <div className="border border-slate-100 rounded-xl overflow-x-auto">
          <table className="w-full text-[11px]">
            <thead className="bg-slate-50">
              <tr>
                <th className="text-left px-2 py-2 font-bold text-slate-500">#</th>
                <th className="text-left px-2 py-2 font-bold text-slate-500">Tipo</th>
                <th className="text-left px-2 py-2 font-bold text-slate-500">Vencimento</th>
                <th className="text-right px-2 py-2 font-bold text-slate-500">Valor</th>
                <th className="text-right px-2 py-2 font-bold text-slate-500">Pago</th>
                <th className="text-right px-2 py-2 font-bold text-slate-500">Saldo</th>
                <th className="text-left px-2 py-2 font-bold text-slate-500">Status</th>
                <th className="px-2 py-2" />
              </tr>
            </thead>
            <tbody>
              {parcelas.map((p) => {
                const e = edits[p.parcela_id] ?? { vencimento: p.vencimento, valor: p.valor };
                const sujo = e.vencimento !== p.vencimento || e.valor !== p.valor;
                return (
                  <tr key={p.parcela_id} className="border-t border-slate-50">
                    <td className="px-2 py-1.5 font-semibold text-slate-700">{p.numero}</td>
                    <td className="px-2 py-1.5 text-slate-600">{p.tipo === "entrada" ? "Entrada" : "Parcela"}</td>
                    <td className="px-2 py-1.5">
                      <input type="date" value={e.vencimento} disabled={!podeEditar}
                        onChange={(ev) => setEdits((prev) => ({ ...prev, [p.parcela_id]: { ...e, vencimento: ev.target.value } }))}
                        className="border border-slate-200 rounded px-1 py-0.5" />
                    </td>
                    <td className="px-2 py-1.5 w-28">
                      <CurrencyInput permitirVazio value={e.valor} className="text-right"
                        onChange={(v) => setEdits((prev) => ({ ...prev, [p.parcela_id]: { ...e, valor: v } }))} />
                    </td>
                    <td className="px-2 py-1.5 text-right text-emerald-600">{fmtBRL(p.pago)}</td>
                    <td className="px-2 py-1.5 text-right font-semibold text-slate-700">{fmtBRL(p.saldo)}</td>
                    <td className="px-2 py-1.5">
                      <Badge color={STATUS_COR[p.status]}>{STATUS_LABEL[p.status]}</Badge>
                      {p.status === "atrasada" && <span className="ml-1 text-[10px] text-red-500">{p.dias_atraso}d</span>}
                    </td>
                    <td className="px-2 py-1.5 whitespace-nowrap text-right">
                      {sujo && podeEditar && (
                        <button type="button" disabled={busy} onClick={() => salvarLinha(p)} className="text-blue-600 hover:underline text-[11px] font-bold mr-2">Salvar</button>
                      )}
                      {podeExcluir && (
                        <button type="button" disabled={busy} onClick={() => excluirLinha(p)} className="text-red-600 hover:underline text-[11px] font-bold">Excluir</button>
                      )}
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}

      {/* Incluir parcela */}
      {podeCriar && (
        <div className="flex flex-wrap items-end gap-2">
          <div>
            <label className="field-label">Tipo</label>
            <select value={novaTipo} onChange={(e) => setNovaTipo(e.target.value as "entrada" | "parcela")} className="input-base">
              <option value="parcela">Parcela</option>
              <option value="entrada">Entrada</option>
            </select>
          </div>
          <div>
            <label className="field-label">Vencimento</label>
            <input type="date" value={novaData} onChange={(e) => setNovaData(e.target.value)} className="input-base" />
          </div>
          <div className="w-32">
            <label className="field-label">Valor</label>
            <CurrencyInput permitirVazio value={novoValor} onChange={setNovoValor} />
          </div>
          <Button size="sm" variant="secondary" loading={busy} onClick={incluir}>+ Incluir parcela</Button>
        </div>
      )}

      {/* Gerar plano */}
      {podeCriar && temRecursos && (
        <div className="rounded-xl border border-slate-200 bg-slate-50 p-3 space-y-2">
          <p className="text-[12px] font-bold text-slate-700">Gerar plano</p>
          <div className="flex flex-wrap items-end gap-2">
            <div>
              <label className="field-label">Entrada em</label>
              <select value={entradaTipo} onChange={(e) => setEntradaTipo(e.target.value as "pct" | "valor")} className="input-base">
                <option value="pct">%</option>
                <option value="valor">R$</option>
              </select>
            </div>
            <div className="w-28">
              <label className="field-label">Entrada</label>
              {entradaTipo === "pct"
                ? <input type="number" min={0} max={100} step={0.01} value={entradaPct} onChange={(e) => setEntradaPct(e.target.value)} className="input-base" placeholder="0" />
                : <CurrencyInput permitirVazio value={entradaValor} onChange={setEntradaValor} />}
            </div>
            <div>
              <label className="field-label">Data da entrada</label>
              <input type="date" value={entradaData} onChange={(e) => setEntradaData(e.target.value)} className="input-base" />
            </div>
            <div className="w-24">
              <label className="field-label">Nº de parcelas</label>
              <input type="number" min={0} max={60} value={nParcelas} onChange={(e) => setNParcelas(e.target.value)} className="input-base" placeholder="0" />
            </div>
            <div>
              <label className="field-label">Data da 1ª parcela</label>
              <input type="date" value={primeiraData} onChange={(e) => setPrimeiraData(e.target.value)} className="input-base" />
            </div>
            <Button size="sm" variant="primary" loading={busy} onClick={gerar}>Gerar plano</Button>
          </div>
          <p className="text-[10px] text-slate-400">O restante (recursos próprios − entrada) é dividido em parcelas mensais; a última absorve o arredondamento. Depois você pode editar cada parcela.</p>
        </div>
      )}

      {/* Adiantamento do cliente */}
      <div className="rounded-xl border border-slate-200 p-3 space-y-2">
        <p className="text-[12px] font-bold text-slate-700">Registrar adiantamento do cliente</p>
        {podeCriar ? (
          <div className="flex flex-wrap items-end gap-2">
            <div className="w-32">
              <label className="field-label">Valor</label>
              <CurrencyInput permitirVazio value={adValor} onChange={setAdValor} />
            </div>
            <div>
              <label className="field-label">Data do pagamento</label>
              <input type="date" value={adData} onChange={(e) => setAdData(e.target.value)} className="input-base" />
            </div>
            <div>
              <label className="field-label">Forma</label>
              <select value={adForma} onChange={(e) => setAdForma(e.target.value)} className="input-base">
                {FORMAS_PAGAMENTO.map((f) => <option key={f}>{f}</option>)}
              </select>
            </div>
            {abertas.length > 0 && (
              <div>
                <label className="field-label">Parcela que quita</label>
                <select value={adParcela} onChange={(e) => setAdParcela(e.target.value)} className="input-base">
                  <option value="">Automático (a mais antiga em aberto)</option>
                  {abertas.map((p) => (
                    <option key={p.parcela_id} value={p.parcela_id}>
                      {p.numero} · {p.tipo === "entrada" ? "entrada" : "parcela"} · venc. {fmtDate(p.vencimento)} · saldo {fmtBRL(p.saldo)}
                    </option>
                  ))}
                </select>
              </div>
            )}
            <Button size="sm" variant="primary" loading={busy} onClick={registrarAdiantamento}>Registrar</Button>
          </div>
        ) : (
          <p className="text-[11px] text-slate-400">Sem permissão para registrar no Financeiro.</p>
        )}
        <p className="text-[10px] text-slate-400">
          O que passar do saldo da parcela escolhida abate as próximas em aberto, por vencimento. O banco cria o lançamento de entrada.
          {parcelas.length === 0 ? " Sem plano, o adiantamento fica registrado sem parcela." : ""}
        </p>

        {adiantamentos.length > 0 && (
          <ul className="space-y-1">
            {adiantamentos.map((r) => (
              <li key={r.id} className="flex items-center justify-between text-[12px] bg-white border border-slate-100 rounded-lg px-3 py-1.5">
                <span className="text-slate-600">{fmtDate(r.data)}{r.forma_pagamento ? " · " + r.forma_pagamento : ""}</span>
                <span className="flex items-center gap-3">
                  <strong className="text-emerald-600">{fmtBRL(r.valor)}</strong>
                  {podeExcluir && (
                    <button type="button" disabled={busy} onClick={() => excluirAdiantamento(r)} className="text-red-600 hover:underline text-[11px] font-bold">Excluir</button>
                  )}
                </span>
              </li>
            ))}
          </ul>
        )}
      </div>
    </div>
  );
}
