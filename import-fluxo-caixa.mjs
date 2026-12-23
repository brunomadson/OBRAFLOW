import fs from "node:fs";
import { parse } from "csv-parse/sync";
import { sb } from "./supabase-admin.mjs";

const WORKSPACE_ID = "88d8716f-083e-44bd-91f3-a391cda59d66";
const COMMIT = process.argv.includes("--commit");

// Confirmado com o usuário: mesma pessoa/obra apesar da grafia diferente no Notion.
const ALIASES_OBRA = {
  "BRUNA KAUANNY": "BRUNA KAWANNY",
  "KAIO FELIPE": "KAIO",
};

const ALIASES_BANCO = {
  "NUBANK - PJ": "NUBANK-PJ",
};

// Usado para Categorias (múltiplos valores "NOME (link.md), NOME2 (link2.md)" — nomes sem parênteses internos).
function extrairNomes(campo) {
  const out = [];
  const re = /([^(),]+)\s*\([^)]*\)/g;
  let m;
  while ((m = re.exec(campo || ""))) out.push(m[1].trim());
  return out;
}

// Usado para Obra/Banco (valor único "NOME (link)" — o nome em si pode conter parênteses,
// ex. "Stephanye (Mirlene) (https://...)". Remove só o ÚLTIMO grupo entre parênteses (o link).
function extrairNomeUnico(campo) {
  const m = /^(.+)\s\([^()]*\)$/.exec((campo || "").trim());
  return m ? m[1].trim() : (campo || "").trim();
}

function parseValor(campo) {
  const limpo = (campo || "").replace(/[R$\s]/g, "").replace(/\./g, "").replace(",", ".");
  const n = parseFloat(limpo);
  return Number.isFinite(n) ? n : null;
}

function parseData(campo) {
  const [d, m, y] = (campo || "").split("/");
  if (!d || !m || !y) return null;
  return `${y}-${m.padStart(2, "0")}-${d.padStart(2, "0")}`;
}

const raw = fs.readFileSync("import-data/fluxo-de-caixa-financeiro-all.csv", "utf8").replace(/^﻿/, "");
const rows = parse(raw, { columns: true, skip_empty_lines: true });

const { data: obras, error: errObras } = await sb.from("obras").select("id, cliente").eq("workspace_id", WORKSPACE_ID);
if (errObras) throw errObras;
const obraPorNome = new Map();
for (const o of obras) if (o.cliente) obraPorNome.set(o.cliente.trim().toUpperCase(), o.id);

const { data: contas, error: errContas } = await sb.from("contas_bancarias").select("id, nome").eq("workspace_id", WORKSPACE_ID);
if (errContas) throw errContas;
const contaPorNome = new Map();
for (const c of contas) contaPorNome.set(c.nome.trim().toUpperCase(), c.id);

const lancamentos = [];
const semObraNaoEncontrada = new Set();
const semContaNaoEncontrada = new Set();
let ignoradasSemValor = 0;

for (const r of rows) {
  const valor = parseValor(r["Valor Unitário"]);
  if (valor === null) {
    ignoradasSemValor++;
    continue;
  }

  const categorias = extrairNomes(r["Categorias"]).join(", ");
  const obraNomeBruto = extrairNomeUnico(r["Obra"]);
  const bancoNomeBruto = extrairNomeUnico(r["Banco"]);

  let obra_id = null;
  if (obraNomeBruto) {
    const chave = obraNomeBruto.toUpperCase();
    const chaveFinal = ALIASES_OBRA[chave] || chave;
    obra_id = obraPorNome.get(chaveFinal) ?? null;
    if (!obra_id) semObraNaoEncontrada.add(obraNomeBruto);
  }

  let conta_bancaria_id = null;
  if (bancoNomeBruto) {
    const chave = bancoNomeBruto.toUpperCase();
    const chaveFinal = ALIASES_BANCO[chave] || chave;
    conta_bancaria_id = contaPorNome.get(chaveFinal) ?? null;
    if (!conta_bancaria_id) semContaNaoEncontrada.add(bancoNomeBruto);
  }

  const texto = (r["Texto"] || "").trim();
  const obs = (r["OBS:"] || "").trim();

  lancamentos.push({
    tipo: r["Transação"] === "Entrada" ? "entrada" : "saida",
    categoria: categorias || "Outros",
    descricao: texto || categorias || "Lançamento",
    valor,
    data: parseData(r["Data da Transação"]),
    forma_pagamento: (r["Forma de Pagamento"] || "").trim() || null,
    status_pagamento: r["Efetivado"] === "Yes" ? "pago" : "pendente",
    obra_id,
    conta_bancaria_id,
    obs: obs || null,
    workspace_id: WORKSPACE_ID,
  });
}

const totalEntrada = lancamentos.filter(l => l.tipo === "entrada").reduce((s, l) => s + l.valor, 0);
const totalSaida = lancamentos.filter(l => l.tipo === "saida").reduce((s, l) => s + l.valor, 0);
const comObra = lancamentos.filter(l => l.obra_id).length;
const comConta = lancamentos.filter(l => l.conta_bancaria_id).length;
const pagos = lancamentos.filter(l => l.status_pagamento === "pago").length;

console.log("=== RESUMO ===");
console.log("Linhas no CSV:", rows.length);
console.log("Ignoradas (sem valor / placeholder):", ignoradasSemValor);
console.log("Lançamentos a importar:", lancamentos.length);
console.log("  Entradas:", lancamentos.filter(l => l.tipo === "entrada").length, "-> R$", totalEntrada.toFixed(2));
console.log("  Saídas:  ", lancamentos.filter(l => l.tipo === "saida").length, "-> R$", totalSaida.toFixed(2));
console.log("  Pagos (Efetivado=Yes):", pagos, "| Pendentes:", lancamentos.length - pagos);
console.log("  Vinculados a obra:", comObra, "/", lancamentos.length);
console.log("  Vinculados a conta bancária:", comConta, "/", lancamentos.length);
console.log("Nomes de Obra não encontrados na tabela obras:", [...semObraNaoEncontrada]);
console.log("Nomes de Banco não encontrados na tabela contas_bancarias:", [...semContaNaoEncontrada]);

if (!COMMIT) {
  console.log("\n[DRY-RUN] Nenhum lançamento foi gravado. Rode com --commit para gravar.");
  console.log("\nAmostra (3 primeiros):");
  console.log(JSON.stringify(lancamentos.slice(0, 3), null, 2));
  process.exit(0);
}

const CHUNK = 100;
for (let i = 0; i < lancamentos.length; i += CHUNK) {
  const lote = lancamentos.slice(i, i + CHUNK);
  const { error } = await sb.from("lancamentos").insert(lote);
  if (error) throw error;
  console.log(`Gravado lote ${i / CHUNK + 1} (${lote.length} lançamentos)`);
}

console.log("\nConcluído.");
