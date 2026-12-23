// backup-antes-de-migration.mjs
// Exporta as tabelas que uma migration pode tocar para JSON, FORA do repositório
// (por padrão em <pasta do usuário>\ObraFlowBackups\), com contagem de linhas de
// cada uma conferida contra o banco. Rodar ANTES de aplicar a migration.
//
//   node --env-file=.env.local backup-antes-de-migration.mjs
//   node --env-file=.env.local backup-antes-de-migration.mjs --dry     (só conta, não grava)
//   node --env-file=.env.local backup-antes-de-migration.mjs --pasta "D:\\Backups"
//   node --env-file=.env.local backup-antes-de-migration.mjs --rotulo pre-M05
//
// Diferenças em relação ao backup-manual.mjs:
//  * PAGINA (a API devolve no máximo 1.000 linhas por consulta; o outro script
//    cortaria leads, historico e lead_log);
//  * inclui clientes, recebimentos e servicos;
//  * confere cada tabela (linhas exportadas = linhas no banco) e aborta com erro
//    se alguma não bater;
//  * recusa gravar dentro do repositório (os arquivos têm dado real de cliente).
//
// Não é um dump binário do Postgres: é uma rede de segurança para "apaguei ou
// corrompi uma tabela". Inclui TODOS os registros, inclusive os sem workspace.

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import crypto from "node:crypto";
import { sb } from "./supabase-admin.mjs";

const TABELAS = ["lancamentos", "obras", "leads", "clientes", "medicoes", "recebimentos", "servicos", "config"];
const PAGINA = 1000;

const args = process.argv.slice(2);
const dry = args.includes("--dry");
const arg = (nome) => {
  const i = args.indexOf(nome);
  return i >= 0 ? args[i + 1] : null;
};
const rotulo = arg("--rotulo") ?? "backup";
const raiz = path.resolve(arg("--pasta") ?? path.join(os.homedir(), "ObraFlowBackups"));
const repo = path.resolve(process.cwd());

if (raiz === repo || raiz.startsWith(repo + path.sep)) {
  console.error(`\n❌ A pasta de destino (${raiz}) está dentro do repositório. Escolha uma pasta fora dele (--pasta).\n`);
  process.exit(1);
}

const carimbo = new Date().toISOString().replace(/:/g, "-").slice(0, 19);
const destino = path.join(raiz, `${rotulo}-${carimbo}`);

async function contar(tabela) {
  const { count, error } = await sb.from(tabela).select("*", { count: "exact", head: true });
  if (error) throw new Error(`${tabela}: ${error.message}`);
  return count ?? 0;
}

async function exportar(tabela) {
  const linhas = [];
  for (let de = 0; ; de += PAGINA) {
    const { data, error } = await sb.from(tabela).select("*").order("id", { ascending: true }).range(de, de + PAGINA - 1);
    if (error) throw new Error(`${tabela}: ${error.message}`);
    linhas.push(...data);
    if (data.length < PAGINA) break;
  }
  return linhas;
}

console.log(`\n💾  ${dry ? "SIMULAÇÃO (nada é gravado)" : "Backup"} — ${carimbo}`);
console.log(`    destino: ${destino}\n`);

if (!dry) fs.mkdirSync(destino, { recursive: true });

const manifesto = { criado_em: new Date().toISOString(), rotulo, tabelas: {} };
let falhou = false;
let totalLinhas = 0;
let totalBytes = 0;

for (const tabela of TABELAS) {
  const noBanco = await contar(tabela);
  let exportadas = noBanco;
  let bytes = 0;
  let sha = null;

  if (!dry) {
    const linhas = await exportar(tabela);
    exportadas = linhas.length;
    const texto = JSON.stringify(linhas, null, 1);
    bytes = Buffer.byteLength(texto);
    sha = crypto.createHash("sha256").update(texto).digest("hex");
    fs.writeFileSync(path.join(destino, `${tabela}.json`), texto);
  }

  const confere = exportadas === noBanco;
  if (!confere) falhou = true;
  totalLinhas += exportadas;
  totalBytes += bytes;
  manifesto.tabelas[tabela] = { linhas_no_banco: noBanco, linhas_exportadas: exportadas, bytes, sha256: sha };
  console.log(`  ${confere ? "✓" : "✗"} ${tabela.padEnd(14)} no banco: ${String(noBanco).padStart(5)}   exportadas: ${String(exportadas).padStart(5)}${dry ? "" : `   ${(bytes / 1024).toFixed(1)} KB`}`);
}

if (!dry) fs.writeFileSync(path.join(destino, "manifesto.json"), JSON.stringify(manifesto, null, 2));

console.log(`\n  total: ${totalLinhas} linhas${dry ? "" : `, ${(totalBytes / 1024).toFixed(1)} KB`}`);
if (falhou) {
  console.error("\n❌ Alguma tabela não bateu. NÃO aplique a migration até resolver.\n");
  process.exit(2);
}
console.log(dry ? "\n✅ Simulação ok: todas as tabelas foram contadas.\n" : `\n✅ Backup completo e conferido em:\n   ${destino}\n   (fora do git; guarde uma cópia em outro lugar se quiser)\n`);
