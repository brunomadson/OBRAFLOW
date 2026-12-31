"use client";
import { useCallback, useEffect, useState } from "react";
import {
  getParcelas, getResumoParcelas, getCronogramaLinhas, getCronogramaResumo, getParcelaSugerida,
} from "@/services/recebimento-plano.service";
import { getRecebimentos } from "@/services/recebimentos.service";
import type { ParcelaPlano, ResumoParcelas, CronogramaLinha, CronogramaResumo, Recebimento } from "@/types/app.types";

// Tudo o que a aba Cronograma da obra mostra, lido das views do banco (nada é calculado na tela).
// `versao` muda quando a obra é salva (updated_at): relê as views.
export function useCronogramaObra(obraId: string, versao: string | null | undefined) {
  const [parcelas, setParcelas] = useState<ParcelaPlano[]>([]);
  const [resumoParcelas, setResumoParcelas] = useState<ResumoParcelas | null>(null);
  const [linhas, setLinhas] = useState<CronogramaLinha[]>([]);
  const [resumo, setResumo] = useState<CronogramaResumo | null>(null);
  const [adiantamentos, setAdiantamentos] = useState<Recebimento[]>([]);
  const [parcelaSugerida, setParcelaSugerida] = useState<number | null>(null);
  const [carregando, setCarregando] = useState(true);
  const [erro, setErro] = useState<string | null>(null);

  const recarregar = useCallback(async () => {
    try {
      const [p, rp, l, r, rec, sug] = await Promise.all([
        getParcelas(obraId),
        getResumoParcelas(obraId),
        getCronogramaLinhas(obraId),
        getCronogramaResumo(obraId),
        getRecebimentos(obraId),
        getParcelaSugerida(obraId),
      ]);
      setParcelas(p);
      setResumoParcelas(rp);
      setLinhas(l);
      setResumo(r);
      setAdiantamentos(rec.filter((x) => x.origem_tipo === "recursos_proprios"));
      setParcelaSugerida(sug);
      setErro(null);
    } catch (e) {
      setErro((e as Error).message || "Erro ao carregar o cronograma");
    } finally {
      setCarregando(false);
    }
  }, [obraId]);

  useEffect(() => { void recarregar(); }, [recarregar, versao]);

  return { parcelas, resumoParcelas, linhas, resumo, adiantamentos, parcelaSugerida, carregando, erro, recarregar };
}
