"use client";
import { useState } from "react";
import { formatCurrency, parseCurrency } from "@/utils/currency";
import { cn } from "@/lib/utils";

type Props = {
  value: number | null | undefined;
  className?: string;
  placeholder?: string;
} & (
  // Padrão: campo vazio vira 0. Com permitirVazio: campo vazio vira null ("em branco" ≠ 0).
  | { permitirVazio?: false; onChange: (value: number) => void }
  | { permitirVazio: true; onChange: (value: number | null) => void }
);

// Exibe formatado ("R$ 43.240,00") quando não está em edição; enquanto o
// usuário digita, mostra o texto bruto para não brigar com o cursor. O valor
// entregue ao onChange é sempre um number puro — nada muda no schema/DB.
export default function CurrencyInput({ value, onChange, className, placeholder, permitirVazio }: Props) {
  const [editando, setEditando] = useState<string | null>(null);

  // 0 digitado de propósito aparece como 0 quando o campo aceita vazio.
  const exibido = editando ?? (value ? formatCurrency(value) : value === 0 && permitirVazio ? formatCurrency(0) : "");

  return (
    <input
      type="text"
      inputMode="decimal"
      value={exibido}
      placeholder={placeholder}
      className={cn("input-base", className)}
      onFocus={() => setEditando(value != null && (value || permitirVazio) ? String(value).replace(".", ",") : "")}
      onChange={(e) => setEditando(e.target.value)}
      onBlur={() => {
        const texto = (editando ?? "").trim();
        if (permitirVazio) (onChange as (v: number | null) => void)(texto === "" ? null : parseCurrency(texto));
        else (onChange as (v: number) => void)(parseCurrency(texto));
        setEditando(null);
      }}
    />
  );
}
