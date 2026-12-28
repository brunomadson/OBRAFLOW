"use client";
import { useState } from "react";
import Modal, { ModalHeader } from "@/components/ui/Modal";
import Button from "@/components/ui/Button";
import { fmtDate, hojeBR } from "@/lib/utils";
import { AvisoDocumentosFaltantes } from "@/components/shared/AvisoDocumentos";
import type { MotivoRetorno, Obra } from "@/types/app.types";
import toast from "react-hot-toast";

// Modais da seção 5.31 da especificação: Pausar, Encerrar, Reativar e a mudança
// de etapa (que pede a data da entrega em Entregue e aceita "aconteceu em outro dia").
// As regras valem no banco (migrations 063/064); a tela só avisa antes, com as mesmas regras.

function Campo({ label, children, dica }: { label: string; children: React.ReactNode; dica?: string }) {
  return (
    <div>
      <label className="field-label">{label}</label>
      {children}
      {dica && <p className="text-[11px] text-slate-400 mt-1">{dica}</p>}
    </div>
  );
}

function CampoData({ label, value, onChange, min, max, dica }: {
  label: string; value: string; onChange: (v: string) => void; min?: string; max?: string; dica?: string;
}) {
  return (
    <Campo label={label} dica={dica}>
      <input type="date" value={value} min={min} max={max} onChange={(e) => onChange(e.target.value)} className="input-base" />
    </Campo>
  );
}

function Rodape({ onCancel, children }: { onCancel: () => void; children: React.ReactNode }) {
  return (
    <div className="flex justify-end gap-2 pt-1">
      <Button variant="secondary" size="sm" onClick={onCancel}>Cancelar</Button>
      {children}
    </div>
  );
}

/* ───────────────────────────── Pausar ────────────────────────────────────── */

export function ModalPausar({ nome, entidade = "obra", motivos, onClose, onConcluido, onConfirmar }: {
  nome: string;
  entidade?: "obra" | "lead";
  motivos: MotivoRetorno[];
  onClose: () => void;
  onConcluido: () => void;
  onConfirmar: (a: { motivoId: number; detalhe?: string; previsao?: string | null; desde?: string | null }) => Promise<boolean>;
}) {
  const hoje = hojeBR();
  const [motivoId, setMotivoId] = useState("");
  const [detalhe, setDetalhe] = useState("");
  const [previsao, setPrevisao] = useState("");
  const [desde, setDesde] = useState(hoje);
  const [salvando, setSalvando] = useState(false);

  const confirmar = async () => {
    if (!motivoId) { toast.error("Escolha o motivo da pausa."); return; }
    if (!desde || desde > hoje) { toast.error("A data de início da pausa não pode ser futura."); return; }
    if (previsao && previsao < hoje) { toast.error("A previsão para retomar não pode ser no passado."); return; }
    setSalvando(true);
    try {
      const ok = await onConfirmar({ motivoId: Number(motivoId), detalhe, previsao: previsao || null, desde });
      if (ok) onConcluido();
    } finally { setSalvando(false); }
  };

  return (
    <Modal onClose={onClose} size="sm" zIndex={1100}>
      <ModalHeader title="Pausar o processo" onClose={onClose} subtitle={<span className="text-[12px] text-slate-500">{nome}</span>} />
      <div className="p-5 space-y-4">
        <Campo label="Motivo *">
          <select value={motivoId} onChange={(e) => setMotivoId(e.target.value)} className="input-base">
            <option value="">Selecione</option>
            {motivos.map((m) => <option key={m.id} value={m.id}>{m.nome}</option>)}
          </select>
        </Campo>
        <Campo label="Detalhe">
          <textarea value={detalhe} onChange={(e) => setDetalhe(e.target.value)} rows={3} className="input-base resize-none"
            placeholder="O que falta para continuar" />
        </Campo>
        <div className="grid grid-cols-2 gap-3">
          <CampoData label="Desde quando" value={desde} onChange={setDesde} max={hoje} dica="Padrão: hoje." />
          <CampoData label="Previsão para retomar" value={previsao} onChange={setPrevisao} min={hoje} />
        </div>
        <p className="text-[11px] text-slate-500 bg-slate-50 rounded-lg px-3 py-2">
          {entidade === "lead"
            ? "O lead fica na etapa atual e não gera alertas enquanto estiver pausado."
            : "A obra fica na etapa atual. O tempo pausado não conta como atraso da etapa."}
        </p>
        <Rodape onCancel={onClose}>
          <Button size="sm" loading={salvando} onClick={confirmar} className="!bg-amber-500 hover:!bg-amber-600">Pausar</Button>
        </Rodape>
      </div>
    </Modal>
  );
}

/* ───────────────────────────── Encerrar ──────────────────────────────────── */

export function ModalEncerrar({ nome, motivos, onClose, onConcluido, onConfirmar }: {
  nome: string;
  motivos: MotivoRetorno[];
  onClose: () => void;
  onConcluido: () => void;
  onConfirmar: (a: { tipo: "desistiu" | "cancelado"; motivoId: number; detalhe?: string; lembrarMeses?: number | null; em?: string | null }) => Promise<boolean>;
}) {
  const hoje = hojeBR();
  const [tipo, setTipo] = useState<"desistiu" | "cancelado">("desistiu");
  const [motivoId, setMotivoId] = useState("");
  const [detalhe, setDetalhe] = useState("");
  const [lembrar, setLembrar] = useState("6");
  const [em, setEm] = useState(hoje);
  const [salvando, setSalvando] = useState(false);

  const confirmar = async () => {
    if (!motivoId) { toast.error("Escolha o motivo do encerramento."); return; }
    if (!em || em > hoje) { toast.error("A data do encerramento não pode ser futura."); return; }
    setSalvando(true);
    try {
      const ok = await onConfirmar({
        tipo, motivoId: Number(motivoId), detalhe,
        lembrarMeses: tipo === "desistiu" && lembrar !== "nao" ? Number(lembrar) : null,
        em,
      });
      if (ok) onConcluido();
    } finally { setSalvando(false); }
  };

  const Opcao = ({ valor, titulo, texto }: { valor: "desistiu" | "cancelado"; titulo: string; texto: string }) => (
    <button
      type="button"
      onClick={() => setTipo(valor)}
      className={`w-full text-left rounded-xl border-2 px-4 py-3 transition-colors ${
        tipo === valor ? "border-blue-400 bg-blue-50" : "border-slate-200 bg-white hover:border-slate-300"
      }`}
    >
      <p className="text-[13px] font-bold text-slate-800">{titulo}</p>
      <p className="text-[11px] text-slate-500">{texto}</p>
    </button>
  );

  return (
    <Modal onClose={onClose} size="sm" zIndex={1100}>
      <ModalHeader title="Encerrar o processo" onClose={onClose} subtitle={<span className="text-[12px] text-slate-500">{nome}</span>} />
      <div className="p-5 space-y-4">
        <div>
          <label className="field-label">O que aconteceu</label>
          <div className="space-y-2">
            <Opcao valor="desistiu" titulo="Desistiu" texto="Pode voltar um dia. Escolha quando lembrar." />
            <Opcao valor="cancelado" titulo="Cancelado" texto="Definitivo (ex.: pediu para cancelar a aprovação na Caixa). Sem lembrete." />
          </div>
        </div>
        <Campo label="Motivo *">
          <select value={motivoId} onChange={(e) => setMotivoId(e.target.value)} className="input-base">
            <option value="">Selecione</option>
            {motivos.map((m) => <option key={m.id} value={m.id}>{m.nome}</option>)}
          </select>
        </Campo>
        {tipo === "desistiu" && (
          <Campo label="Lembrar de procurar o cliente em">
            <select value={lembrar} onChange={(e) => setLembrar(e.target.value)} className="input-base">
              <option value="3">3 meses</option>
              <option value="6">6 meses</option>
              <option value="12">1 ano</option>
              <option value="nao">Não lembrar</option>
            </select>
          </Campo>
        )}
        <Campo label="Detalhe">
          <textarea value={detalhe} onChange={(e) => setDetalhe(e.target.value)} rows={2} className="input-base resize-none" />
        </Campo>
        <CampoData label="Quando aconteceu" value={em} onChange={setEm} max={hoje} dica="Padrão: hoje." />
        <p className="text-[11px] text-slate-500 bg-slate-50 rounded-lg px-3 py-2">
          Encerrado sai das contagens, do funil e dos alertas e fica no relatório &quot;perdidos por motivo&quot;.
          Dá para reativar depois.
        </p>
        <Rodape onCancel={onClose}>
          <Button variant="danger" size="sm" loading={salvando} onClick={confirmar}>Encerrar</Button>
        </Rodape>
      </div>
    </Modal>
  );
}

/* ───────────────────── Mudar de etapa / Entregue ─────────────────────────── */

export function ModalMudarEtapa({ obra, destino, onClose, onConcluido, onConfirmar }: {
  obra: Obra;
  destino: { id: string; label: string };
  onClose: () => void;
  onConcluido: () => void;
  onConfirmar: (op: { dataEntrega?: string | null; aconteceuEm?: string | null }) => Promise<boolean>;
}) {
  const hoje = hojeBR();
  const entrega = destino.id === "entregue";
  const [dataEntrega, setDataEntrega] = useState(hoje);
  const [outroDia, setOutroDia] = useState(false);
  const [aconteceuEm, setAconteceuEm] = useState(hoje);
  const [salvando, setSalvando] = useState(false);

  const confirmar = async () => {
    if (entrega) {
      if (!dataEntrega) { toast.error("Informe a data da entrega."); return; }
      if (dataEntrega > hoje) { toast.error("A data da entrega não pode ser futura."); return; }
      if (obra.data_inicio && dataEntrega < obra.data_inicio) {
        toast.error(`A data da entrega não pode ser anterior à data de início da obra (${fmtDate(obra.data_inicio)}).`);
        return;
      }
    }
    if (outroDia && aconteceuEm > hoje) { toast.error("A data em que a mudança aconteceu não pode ser futura."); return; }
    setSalvando(true);
    try {
      const ok = await onConfirmar({
        dataEntrega: entrega ? dataEntrega : null,
        aconteceuEm: outroDia && aconteceuEm !== hoje ? aconteceuEm : null,
      });
      if (ok) onConcluido();
    } finally { setSalvando(false); }
  };

  return (
    <Modal onClose={onClose} size="sm" zIndex={1100}>
      <ModalHeader title={`Mover para ${destino.label}`} onClose={onClose} subtitle={<span className="text-[12px] text-slate-500">{obra.cliente}</span>} />
      <div className="p-5 space-y-4">
        <AvisoDocumentosFaltantes obraId={obra.id} etapa={destino.id} />
        {entrega && (
          <CampoData
            label="Data da entrega *"
            value={dataEntrega}
            onChange={setDataEntrega}
            min={obra.data_inicio ?? undefined}
            max={hoje}
            dica="Padrão: hoje. A garantia do Pós-obra conta a partir dela."
          />
        )}
        <div>
          <label className="flex items-center gap-2 cursor-pointer">
            <input type="checkbox" checked={outroDia} onChange={(e) => setOutroDia(e.target.checked)} className="accent-blue-500" />
            <span className="text-xs text-slate-700">Aconteceu em outro dia?</span>
          </label>
          {outroDia && (
            <div className="mt-2">
              <CampoData
                label="Em que dia a mudança aconteceu"
                value={aconteceuEm}
                onChange={setAconteceuEm}
                max={hoje}
                dica="Vira o início da etapa no histórico."
              />
            </div>
          )}
        </div>
        <Rodape onCancel={onClose}>
          <Button variant="success" size="sm" loading={salvando} onClick={confirmar}>Mover para {destino.label}</Button>
        </Rodape>
      </div>
    </Modal>
  );
}

/* ───────────────────────────── Reativar ──────────────────────────────────── */

export function ModalReativar({ nome, cpf, onClose, onConcluido, onConfirmar }: {
  nome: string;
  cpf: string | null;
  onClose: () => void;
  onConcluido: () => void;
  onConfirmar: () => Promise<boolean>;
}) {
  const [salvando, setSalvando] = useState(false);
  const semCpf = !(cpf ?? "").trim();

  const confirmar = async () => {
    setSalvando(true);
    try {
      const ok = await onConfirmar();
      if (ok) onConcluido();
    } finally { setSalvando(false); }
  };

  return (
    <Modal onClose={onClose} size="sm" zIndex={1100}>
      <ModalHeader title="Reativar o cliente" onClose={onClose} subtitle={<span className="text-[12px] text-slate-500">{nome}</span>} />
      <div className="p-5 space-y-4">
        <p className="text-[13px] text-slate-700">
          Abre um <strong>processo novo</strong> para o mesmo cliente: um lead em <strong>Simulação</strong>, com o cadastro já preenchido.
          O processo antigo continua guardado no histórico.
        </p>
        {semCpf && (
          <p className="text-[12px] text-amber-700 bg-amber-50 border border-amber-200 rounded-lg px-3 py-2">
            Falta o CPF deste cliente (obrigatório na Simulação). Preencha na aba <strong>Editar</strong> antes de reativar.
          </p>
        )}
        <Rodape onCancel={onClose}>
          <Button variant="success" size="sm" loading={salvando} disabled={semCpf} onClick={confirmar}>Reativar</Button>
        </Rodape>
      </div>
    </Modal>
  );
}

/* ───────────────────────────── Prorrogar a pausa ─────────────────────────── */

export function ModalProrrogar({ nome, onClose, onConcluido, onConfirmar }: {
  nome: string;
  onClose: () => void;
  onConcluido: () => void;
  onConfirmar: (novaPrevisao: string) => Promise<boolean>;
}) {
  const hoje = hojeBR();
  const [previsao, setPrevisao] = useState("");
  const [salvando, setSalvando] = useState(false);

  const confirmar = async () => {
    if (!previsao || previsao < hoje) { toast.error("Informe uma data que não esteja no passado."); return; }
    setSalvando(true);
    try {
      const ok = await onConfirmar(previsao);
      if (ok) onConcluido();
    } finally { setSalvando(false); }
  };

  return (
    <Modal onClose={onClose} size="sm" zIndex={1100}>
      <ModalHeader title="Prorrogar a pausa" onClose={onClose} subtitle={<span className="text-[12px] text-slate-500">{nome}</span>} />
      <div className="p-5 space-y-4">
        <CampoData label="Nova previsão para retomar" value={previsao} onChange={setPrevisao} min={hoje} />
        <Rodape onCancel={onClose}>
          <Button size="sm" loading={salvando} onClick={confirmar}>Prorrogar</Button>
        </Rodape>
      </div>
    </Modal>
  );
}
