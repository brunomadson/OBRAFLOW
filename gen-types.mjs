// gen-types.mjs
// Regenera src/types/database.types.ts a partir do esquema REAL do Supabase
// (OpenAPI do PostgREST), sem precisar da CLI nem de token de acesso.
// Rodar depois de cada migration:
//   node --env-file=.env.local gen-types.mjs
//
// O que reflete: tabelas, colunas, nulidade, valores padrão, chaves
// estrangeiras, views (nomes vw_*) e funções públicas. O que NÃO reflete:
// restrições CHECK (viram string) — as uniões estreitas ficam em src/types/app.types.ts.
// Nota: views vêm do esquema como "tabelas"; aqui toda vw_* é gerada em Views (só leitura).
// Retorno das funções: a API não informa; manter o mapa RETORNO_FUNCOES abaixo
// atualizado quando criar função pública nova (o padrão é Json).

import fs from "node:fs";

const url = process.env.SUPABASE_URL;
const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
if (!url || !key) {
  console.error("Faltam SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY. Rode com: node --env-file=.env.local gen-types.mjs");
  process.exit(1);
}

const RETORNO_FUNCOES = {
  cfg: "number | null",
  hoje_br: "string",
  get_my_workspace_id: "string",
  get_workspace_access_status: "string",
  has_feature: "boolean",
  has_permission: "boolean",
  is_saas_admin: "boolean",
  is_workspace_owner: "boolean",
  pode_documento: "boolean",
  pode_documento_storage: "boolean",
  rls_auto_enable: "undefined",
  seed_cargos_padrao: "undefined",
};

// Funções sobrecarregadas: a API só mostra uma assinatura; aqui valem as duas.
const ARGS_FUNCOES = {
  cfg: "{ p_chave: string; p_workspace_id?: string }",
};

const res = await fetch(`${url}/rest/v1/`, { headers: { apikey: key, Authorization: `Bearer ${key}` } });
if (!res.ok) { console.error("Falha ao ler o esquema:", res.status); process.exit(1); }
const spec = await res.json();

function scalar(f, p) {
  if (f === "jsonb" || f === "json" || (!f && !p.type)) return "Json";
  if (["integer", "bigint", "smallint", "numeric", "double precision", "real", "int4", "int8", "float8"].includes(f) || p.type === "integer" || p.type === "number") return "number";
  if (f === "boolean" || p.type === "boolean") return "boolean";
  return "string";
}
function tsType(p) {
  if (p.type === "array" || /\[\]$/.test(p.format || "")) {
    const f = (p.items && p.items.format) || (p.format || "").replace("[]", "");
    return `(${scalar(f, p.items || {})})[]`;
  }
  return scalar(p.format, p);
}

const L = [];
L.push('export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[];', "");
L.push("// GERADO por gen-types.mjs a partir do esquema real do Supabase. Não editar à mão.");
L.push("// Restrições CHECK (ex.: status) aparecem como string; as uniões estreitas ficam em app.types.ts.", "");
L.push("export type Database = {", "  public: {", "    Tables: {");

const ehView = (n) => n.startsWith("vw_");

for (const name of Object.keys(spec.definitions).filter((n) => !ehView(n)).sort()) {
  const d = spec.definitions[name];
  const req = new Set(d.required || []);
  const cols = Object.entries(d.properties);
  L.push(`      ${name}: {`, "        Row: {");
  for (const [c, p] of cols) L.push(`          ${c}: ${tsType(p)}${req.has(c) ? "" : " | null"};`);
  L.push("        };", "        Insert: {");
  for (const [c, p] of cols) {
    const opcional = !req.has(c) || p.default !== undefined;
    L.push(`          ${c}${opcional ? "?" : ""}: ${tsType(p)}${req.has(c) ? "" : " | null"};`);
  }
  L.push("        };", "        Update: {");
  for (const [c, p] of cols) L.push(`          ${c}?: ${tsType(p)}${req.has(c) ? "" : " | null"};`);
  L.push("        };", "        Relationships: [");
  for (const [c, p] of cols) {
    const m = (p.description || "").match(/<fk table='(\w+)' column='(\w+)'\/>/);
    if (m) {
      L.push("          {", `            foreignKeyName: "${name}_${c}_fkey";`, `            columns: ["${c}"];`, "            isOneToOne: false;", `            referencedRelation: "${m[1]}";`, `            referencedColumns: ["${m[2]}"];`, "          },");
    }
  }
  L.push("        ];", "      };");
}

L.push("    };", "    Views: {");
for (const name of Object.keys(spec.definitions).filter(ehView).sort()) {
  const d = spec.definitions[name];
  const req = new Set(d.required || []);
  L.push(`      ${name}: {`, "        Row: {");
  for (const [c, p] of Object.entries(d.properties)) L.push(`          ${c}: ${tsType(p)}${req.has(c) ? "" : " | null"};`);
  L.push("        };", "        Relationships: [];", "      };");
}
L.push("    };", "    Functions: {");
for (const p of Object.keys(spec.paths).filter((x) => x.startsWith("/rpc/")).sort()) {
  const fn = p.slice(5);
  const post = spec.paths[p].post || {};
  const body = (post.parameters || []).find((x) => x.in === "body");
  const props = (body && body.schema && body.schema.properties) || {};
  const reqd = new Set((body && body.schema && body.schema.required) || []);
  const args = ARGS_FUNCOES[fn] ?? (Object.keys(props).length
    ? "{ " + Object.entries(props).map(([k, v]) => `${k}${reqd.has(k) ? "" : "?"}: ${scalar(v.format, v)}`).join("; ") + " }"
    : "Record<PropertyKey, never>");
  L.push(`      ${fn}: { Args: ${args}; Returns: ${RETORNO_FUNCOES[fn] ?? "Json"} };`);
}
L.push("    };", "    Enums: { [_ in never]: never };", "    CompositeTypes: { [_ in never]: never };", "  };", "};");

fs.writeFileSync("src/types/database.types.ts", L.join("\n") + "\n");
console.log(`database.types.ts gerado: ${Object.keys(spec.definitions).length} tabelas.`);
