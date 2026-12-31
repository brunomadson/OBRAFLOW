"use client";
import { useEffect, useState } from "react";
import toast from "react-hot-toast";
import Button from "@/components/ui/Button";
import { fmtBRL, fmtDate } from "@/lib/utils";
import { gerarPercentuais } from "@/services/recebimento-plano.service";
import type { Obra, CronogramaLinha, CronogramaResumo, EtapaCronogramaMensal } from "@/types/app.types";

const MESES = ["jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez"];

// "2026-06-01" → "jun/26" (sem new Date: dia de calendário, sem fuso)
function rotuloMes(ref: string | null, idx: number | null): string {
  if (ref) {
    const m = ref.match(/^(\d{4})-(\d{2})-/);
    if (m) return `${MESES[Number(m[2]) - 1]}/${m[1].slice(2)}`;
  }
  if (idx == null) return "—";
  return idx < 1 ? "antes do mês 1" : `${idx}º mês`;
}

const moeda = (v: number | null | undefined) => (v == null ? "—" : fmtBRL(v));
const cor = (v: number | null | undefined) => (v != null && v < -0.005 ? "text-red-600" : "");

// O que falta preencher / não fecha, dito pela view (nada é calculado aqui)
function avisosDoResumo(r: CronogramaResumo): string[] {
  const a: string[] = [];
  if (r.data_assinatura_invalida) a.push("A data de assinatura não é uma data válida (aba Editar).");
  if (r.qtd_meses === 0) a.push("Sem cronograma: gere o % do mês abaixo.");
  if (r.lucro_vazio) a.push("Lucro previsto não informado: usando 0 (aba Editar).");
  if (r.composicao_vazia) a.push("Sem composição de custos: a saída prevista fica em branco.");
  else if (Math.abs(r.soma_incidencias - 100) > 0.05) a.push(`A composição de custos soma ${r.soma_incidencias.toFixed(2).replace(".", ",")}%; precisa fechar 100%.`);
  if (r.valor_execucao == null && r.execucao_faltando.length > 0) a.push(`Valor de execução em branco, a entrada da Caixa fica em branco. Falta preencher: ${r.execucao_faltando.join(", ")}.`);
  if (r.lote_pago_nao_informado) a.push("Valor pago ao dono do lote não informado, usando o valor da PCI.");
  if (r.repasse_sem_mes && r.a_pagar_dono_lote != null) a.push(`A pagar ao dono do lote: ${fmtBRL(r.a_pagar_dono_lote)}, sem data do repasse (fora dos meses).`);
  if (r.parcelas_sem_calendario || r.terreno_sem_calendario || r.repasse_sem_calendario) {
    a.push("Sem data de assinatura nem Execução confirmada: informe a data de assinatura (aba Editar) para as parcelas, o terreno e o repasse caírem nos meses.");
  }
  if (r.venda_falta_preencher.length > 0) a.push(`Falta preencher para conferir a venda: ${r.venda_falta_preencher.join(", ")}.`);
  else if (r.diferenca_venda != null && Math.abs(r.diferenca_venda) > 0.005) {
    a.push(`A venda difere da soma de financiado + recursos próprios + subsídio em ${fmtBRL(Math.abs(r.diferenca_venda))} (${r.diferenca_venda > 0 ? "falta" : "sobra"}).`);
  }
  if (r.qtd_meses > 0 && r.soma_pct_meses != null && Math.abs(r.soma_pct_meses - 100) > 0.05) {
    a.push(`Os meses somam ${r.soma_pct_meses.toFixed(2).replace(".", ",")}%; precisam fechar 100%.`);
  }
  return a;
}

interface Props {
  obra: Obra;
  resumo: CronogramaResumo | null;
  linhas: CronogramaLinha[];
  erro: string | null;
  onSave: (data: Partial<Obra>) => Promise<void>;
  recarregar: () => Promise<void>;
}

// Cronograma físico-financeiro lendo as views do banco (M06). Tela simples; o visual fica para a etapa 5.x.
export default function BlocoCronogramaCalculado({ obra, resumo, linhas, erro, onSave, recarregar }: Props) {
  const [atraso, setAtraso] = useState(String(obra.cronograma_atraso_meses ?? 1));
  const [modo, setModo] = useState<"linear" | "s" | "manual">(obra.cronograma_modo ?? "linear");
  const [numMeses, setNumMeses] = useState("");
  const [pcts, setPcts] = useState<number[]>([]);
  const [busy, setBusy] = useState(false);

  // o editor parte do que o banco calculou (inclusive cronogramas antigos, lidos como % do mês)
  useEffect(() => {
    if (!resumo) return;
    const dosMeses = linhas.filter((l) => l.mes_idx >= 1 && l.mes_idx <= resumo.qtd_meses).map((l) => Number(l.pct_mes));
    setPcts(dosMeses);
    setNumMeses(resumo.qtd_meses > 0 ? String(resumo.qtd_meses) : "");
    setAtraso(String(resumo.atraso));
    setModo(resumo.modo);
  }, [resumo, linhas]);

  const soma = pcts.reduce((s, v) => s + v, 0);
  const somaOk = Math.abs(soma - 100) <= 0.05;

  const gerar = async () => {
    const n = Number(numMeses);
    if (!Number.isInteger(n) || n < 1 || n > 60) { toast.error("Informe a duração em meses (1 a 60)."); return; }
    setBusy(true);
    try {
      setPcts(await gerarPercentuais(n, modo === "s" ? "s" : "linear"));
    } catch (e) { toast.error((e as Error).message); }
    finally { setBusy(false); }
  };

  const salvar = async () => {
    if (pcts.length === 0) { toast.error("Gere o % do mês antes de salvar."); return; }
    setBusy(true);
    try {
      const campos: Partial<Obra> = { id: obra.id, cronograma_atraso_meses: Number(atraso), cronograma_modo: modo };
      let acum = 0;
      const meses: EtapaCronogramaMensal[] = pcts.map((p, i) => {
        acum += p;
        return { mes: i + 1, pctMes: p, pctAcumulado: Math.round(acum * 100) / 100 };
      });
      campos.cronograma_financeiro = meses;
      await onSave(campos);          // o hook mostra o sucesso ou a mensagem real do banco
      await recarregar();
    } finally { setBusy(false); }
  };

  const avisos = resumo ? avisosDoResumo(resumo) : [];

  return (
    <div className="space-y-4">
      <p className="text-[13px] font-bold text-slate-700">Cronograma e fluxo de caixa previsto</p>

      {erro && <p className="text-[11px] text-red-600 bg-red-50 border border-red-200 rounded-lg px-3 py-2">{erro}</p>}

      {resumo && (
        <>
          <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
            {([
              ["Base do lucro", moeda(resumo.base_lucro), ""],
              ["Lucro previsto", moeda(resumo.lucro_previsto), ""],
              ["Custo máximo", moeda(resumo.custo_maximo), ""],
              ["Custo orçado", moeda(resumo.custo_orcado), ""],
              ["Valor de execução", moeda(resumo.valor_execucao), ""],
              ["Capital de giro", moeda(resumo.capital_giro), resumo.capital_giro ? "text-red-600" : ""],
              ["Mês mais apertado", resumo.mes_apertado_idx != null ? rotuloMes(resumo.mes_apertado_ref, resumo.mes_apertado_idx) : "—", ""],
              ["Saldo final de caixa", moeda(resumo.saldo_final_caixa), cor(resumo.saldo_final_caixa)],
              ["Lucro da obra", moeda(resumo.lucro_fim), cor(resumo.lucro_fim)],
              ...(resumo.entrada_terreno != null ? [["Entrada do terreno", moeda(resumo.entrada_terreno), ""]] : []),
              ...(resumo.repasse_dono_lote != null && resumo.repasse_dono_lote > 0
                ? [["A pagar ao dono do lote", moeda(resumo.a_pagar_dono_lote), "text-amber-600"]] : []),
            ] as [string, string, string][]).map(([t, v, c]) => (
              <div key={t} className="card p-2.5 text-center">
                <p className="text-[9px] font-bold text-slate-400 uppercase tracking-wider">{t}</p>
                <p className={"text-[13px] font-extrabold text-slate-800 " + c}>{v}</p>
              </div>
            ))}
          </div>

          {avisos.length > 0 && (
            <ul className="space-y-1">
              {avisos.map((t) => (
                <li key={t} className="text-[11px] text-amber-700 bg-amber-50 border border-amber-200 rounded-lg px-3 py-1.5">{t}</li>
              ))}
            </ul>
          )}
          {resumo.ref_inicio && (
            <p className="text-[10px] text-slate-400">
              Mês 1 = {rotuloMes(resumo.ref_inicio, 1)} ({resumo.origem === "assinatura" ? "mês seguinte à assinatura" : "mês da entrada em Execução confirmada"}).
              {resumo.data_repasse_dono_lote ? ` Repasse ao dono do lote em ${fmtDate(resumo.data_repasse_dono_lote)}.` : ""}
            </p>
          )}
        </>
      )}

      {/* Parâmetros e % do mês */}
      <div className="rounded-xl border border-slate-200 p-3 space-y-3">
        <div className="flex flex-wrap items-end gap-2">
          <div>
            <label className="field-label">Recebimento da Caixa atrasa</label>
            <select value={atraso} onChange={(e) => setAtraso(e.target.value)} className="input-base">
              <option value="0">0 mês</option>
              <option value="1">1 mês (padrão)</option>
              <option value="2">2 meses</option>
            </select>
          </div>
          <div>
            <label className="field-label">Modo</label>
            <select value={modo} onChange={(e) => setModo(e.target.value as "linear" | "s" | "manual")} className="input-base">
              <option value="linear">Linear</option>
              <option value="s">Curva S</option>
              <option value="manual">Manual</option>
            </select>
          </div>
          <div className="w-28">
            <label className="field-label">Duração (meses)</label>
            <input type="number" min={1} max={60} value={numMeses} onChange={(e) => setNumMeses(e.target.value)} className="input-base" />
          </div>
          <Button size="sm" variant="primary" loading={busy} onClick={gerar}>Gerar % do mês</Button>
        </div>

        {pcts.length > 0 && (
          <div>
            <div className="flex flex-wrap gap-2">
              {pcts.map((p, i) => (
                <div key={i} className="w-20">
                  <label className="text-[10px] text-slate-500 font-semibold">{i + 1}º mês</label>
                  <input type="number" min={0} max={100} step={0.01} value={p || ""}
                    onChange={(e) => { setPcts((prev) => prev.map((v, k) => (k === i ? (e.target.value ? Number(e.target.value) : 0) : v))); setModo("manual"); }}
                    className="input-base text-right" />
                </div>
              ))}
            </div>
            <p className={"text-[11px] font-bold mt-1 " + (somaOk ? "text-emerald-600" : "text-red-600")}>
              Soma: {soma.toFixed(2).replace(".", ",")}%{somaOk ? "" : " — precisa dar 100% para salvar"}
            </p>
          </div>
        )}

        <Button size="sm" variant="success" loading={busy} disabled={pcts.length > 0 && !somaOk} onClick={salvar}>Salvar cronograma</Button>
      </div>

      {/* Mês a mês */}
      {linhas.length > 0 && (
        <div className="border border-slate-100 rounded-xl overflow-x-auto">
          <table className="w-full text-[11px]">
            <thead className="bg-slate-50">
              <tr>
                <th className="text-left px-2 py-2 font-bold text-slate-500">Mês</th>
                <th className="text-right px-2 py-2 font-bold text-slate-500">% mês</th>
                <th className="text-right px-2 py-2 font-bold text-slate-500">% acum.</th>
                <th className="text-right px-2 py-2 font-bold text-emerald-600">Entr. Caixa</th>
                <th className="text-right px-2 py-2 font-bold text-emerald-600">Terreno</th>
                <th className="text-right px-2 py-2 font-bold text-emerald-600">Cliente</th>
                <th className="text-right px-2 py-2 font-bold text-red-500">Saída obra</th>
                <th className="text-right px-2 py-2 font-bold text-red-500">Repasse lote</th>
                <th className="text-right px-2 py-2 font-bold text-slate-500">Saldo mês</th>
                <th className="text-right px-2 py-2 font-bold text-blue-600">Saldo acum.</th>
              </tr>
            </thead>
            <tbody>
              {linhas.map((l) => (
                <tr key={l.mes_idx} className={"border-t border-slate-50 " + (l.so_recebe ? "bg-slate-50/50" : "")}>
                  <td className="px-2 py-1.5 font-semibold text-slate-700 whitespace-nowrap">{rotuloMes(l.mes_ref, l.mes_idx)}</td>
                  <td className="px-2 py-1.5 text-right">{l.so_recebe ? "—" : `${Number(l.pct_mes)}%`}</td>
                  <td className="px-2 py-1.5 text-right text-slate-500">{Number(l.pct_acumulado)}%</td>
                  <td className="px-2 py-1.5 text-right text-emerald-600">{moeda(l.entrada_caixa_prevista)}</td>
                  <td className="px-2 py-1.5 text-right text-emerald-600">{l.entrada_terreno_prevista ? fmtBRL(l.entrada_terreno_prevista) : "—"}</td>
                  <td className="px-2 py-1.5 text-right text-emerald-600">{l.entrada_cliente_prevista ? fmtBRL(l.entrada_cliente_prevista) : "—"}</td>
                  <td className="px-2 py-1.5 text-right text-red-500">{moeda(l.saida_obra_prevista)}</td>
                  <td className="px-2 py-1.5 text-right text-red-500">{l.saida_repasse_lote_prevista ? fmtBRL(l.saida_repasse_lote_prevista) : "—"}</td>
                  <td className={"px-2 py-1.5 text-right font-semibold " + cor(l.saldo_mes)}>{moeda(l.saldo_mes)}</td>
                  <td className={"px-2 py-1.5 text-right font-bold text-blue-600 " + cor(l.saldo_acumulado)}>{moeda(l.saldo_acumulado)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      <p className="text-[10px] text-slate-400">
        O comparativo com o Realizado fica no Financeiro por Obra, aba &quot;Orçado × Realizado&quot;.
      </p>
    </div>
  );
}
