// Campos que o usuário realmente mudou num formulário, comparando com a cópia de quando ele foi aberto.
//
// Por que existe: a aba Editar da obra guarda uma cópia da obra de quando abriu. Mandar a cópia inteira de volta
// gravava por cima o que as outras abas salvaram depois (cronograma, composição, etapa, pausa...). Mandando só o
// que mudou na aba Editar, o que foi salvo em outro lugar nunca é sobrescrito.

// Campos que só as suas próprias abas gravam (a aba Editar nunca os envia, mesmo que a cópia esteja diferente)
export const CAMPOS_DE_OUTRAS_ABAS = [
  "cronograma_financeiro", "composicao_custos", "cronograma_atraso_meses", "cronograma_modo",
] as const;

// Campos que vêm de joins ou são calculados pelo banco: nunca são gravados por formulário
const CAMPOS_DO_SISTEMA = [
  "id", "created_at", "updated_at", "log", "medicoes", "correspondente", "historico_etapas", "composicao_inconsistente",
];

const igual = (a: unknown, b: unknown) => JSON.stringify(a ?? null) === JSON.stringify(b ?? null);

export function camposAlterados<T extends object>(
  inicial: Partial<T>,
  atual: Partial<T>,
  ignorar: readonly string[] = [],
): Partial<T> {
  const fora = new Set<string>([...CAMPOS_DO_SISTEMA, ...ignorar]);
  const resultado: Record<string, unknown> = {};
  for (const k of Object.keys(atual)) {
    if (fora.has(k)) continue;
    const a = (atual as Record<string, unknown>)[k];
    const i = (inicial as Record<string, unknown>)[k];
    if (!igual(a, i)) resultado[k] = a;
  }
  return resultado as Partial<T>;
}

// Quais campos do formulário ainda não foram mexidos pelo usuário e já mudaram na obra (salvos em outra aba):
// esses acompanham a obra, para a tela não mostrar um valor velho.
export function camposParaAcompanhar<T extends object>(
  inicial: Partial<T>,
  formulario: Partial<T>,
  obraAtual: Partial<T>,
): Partial<T> {
  const resultado: Record<string, unknown> = {};
  for (const k of Object.keys(obraAtual)) {
    const f = (formulario as Record<string, unknown>)[k];
    const i = (inicial as Record<string, unknown>)[k];
    const o = (obraAtual as Record<string, unknown>)[k];
    if (igual(f, i) && !igual(o, i)) resultado[k] = o;
  }
  return resultado as Partial<T>;
}
