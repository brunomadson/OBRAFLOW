"use client";
import { createClient } from "@/lib/supabase/client";
import type { Recebimento, OrigemRecebimento, Lancamento } from "@/types/app.types";

const supabase = createClient();

export async function getRecebimentos(obraId?: string): Promise<Recebimento[]> {
  let query = supabase.from("recebimentos").select("*").order("data", { ascending: false });
  if (obraId) query = query.eq("obra_id", obraId);
  const { data, error } = await query;
  if (error) throw error;
  return (data ?? []) as Recebimento[];
}

export interface NovoRecebimento {
  obra_id: string;
  origem_tipo: OrigemRecebimento;
  medicao_id: string | null;
  valor: number;
  data: string;
  descricao: string;
  forma_pagamento: string | null;
  obs: string | null;
  conta_bancaria_id?: string | null;
  // Adiantamento do cliente: parcela que ele quita (o que passar abate as próximas em aberto; migration 074)
  parcela_id?: number | null;
}

// Registra o repasse do cliente. O BANCO cria o lançamento de entrada (pago, na data do repasse, 100% na obra,
// categoria "Medição Caixa" ou "Adiantamento cliente"), confere que a soma não passa do liberado e leva a
// medição a "repassada" (migration 070). Aqui só gravamos o recebimento e lemos de volta o lançamento criado.
export async function createRecebimento(input: NovoRecebimento): Promise<{ recebimento: Recebimento; lancamento: Lancamento }> {
  const { data, error } = await supabase
    .from("recebimentos")
    .insert({
      obra_id: input.obra_id,
      origem_tipo: input.origem_tipo,
      medicao_id: input.medicao_id,
      valor: input.valor,
      data: input.data,
      forma_pagamento: input.forma_pagamento,
      obs: input.obs,
      conta_bancaria_id: input.conta_bancaria_id ?? null,
      parcela_id: input.parcela_id ?? null,
    } as never)
    .select()
    .single();
  if (error) throw new Error(error.message);
  const recebimento = data as Recebimento;

  const { data: l, error: e2 } = await supabase.from("lancamentos").select("*").eq("id", recebimento.lancamento_id as string).single();
  if (e2) throw new Error(e2.message);
  return { recebimento, lancamento: l as unknown as Lancamento };
}

// Excluir o repasse apaga o lançamento de entrada e devolve a medição para "liberada" (tudo no banco)
export async function deleteRecebimento(recebimento: Recebimento): Promise<void> {
  const { error } = await supabase.from("recebimentos").delete().eq("id", recebimento.id);
  if (error) throw new Error(error.message);
}
