# ObraFlow — guia para o Claude

SaaS de gestão de obras e serviços técnicos, multitenant por workspace. O primeiro cliente é a Concretize Engenharia.

## Stack

- Next.js 16 (App Router), React 19, TypeScript, Tailwind 3
- Supabase: Auth, Postgres com RLS, Storage
- PDFs com `@react-pdf/renderer`; monitoramento com Sentry; formulários com react-hook-form + zod
- Deploy na Vercel (branch `main`). Repositório: github.com/brunomadson/OBRAFLOW

## Comandos

- `npm run dev` — servidor local
- `npm run type-check` — `tsc --noEmit`; rode antes de todo commit
- `npm run lint` (`eslint src`, config em `eslint.config.mjs`) / `npm run build`
- `npm run rbac-test`, `npm run security-test` — testes contra o Supabase (usam `.env.local`)
- `node --env-file=.env.local gen-types.mjs` — regenera `src/types/database.types.ts` a partir do banco real. Rode depois de **cada** migration aplicada.
- Scripts avulsos (`seed-*`, `check-*`, `backfill-*`, `reset-*`) rodam com:
  `node --env-file=.env.local <script>.mjs`
- Husky + lint-staged rodam só o eslint nos .ts/.tsx do commit (`.husky/pre-commit`, com `lint-staged --relative` e o eslint chamado direto pelo `node`: o atalho `eslint.cmd` travava no Windows por causa do espaço em "APLICATIVO OBRA"; se o hook travar, não mate o processo sem antes conferir `git stash list`, porque o lint-staged guarda seu trabalho num stash e só devolve ao terminar). O prettier não roda no commit: 141 arquivos antigos não seguem o padrão e seriam reformatados. Não pule os hooks.

## Banco de dados

- As migrations ficam em `supabase/migrations/NNN_nome.sql`, numeradas em sequência.
  Elas **não são aplicadas automaticamente**: o usuário cola o SQL no SQL Editor do
  Supabase. Ao criar uma migration, mostre o SQL completo na resposta e escreva-a de
  forma idempotente (`if not exists`).
- Antes de afirmar que uma migration está aplicada, confira no banco (um select pelo
  `supabase-admin.mjs`).
- Todo dado é isolado por `workspace_id`. As políticas de RLS usam
  `get_my_workspace_id()` e `has_permission(setor, acao)`. Nenhuma tabela nova fica
  sem RLS.
- A permissão na tela (`usePermissoes().pode(setor, acao)`) só esconde botão. Quem
  garante a segurança é a RLS.
- `supabase-admin.mjs` usa service_role e **só** pode ser usado em scripts Node.
  Nunca importe de dentro de `src/`.
- Workspace da Concretize (produção): `88d8716f-083e-44bd-91f3-a391cda59d66`.
- `lancamentos.obra_id` não tem `ON DELETE`. Apagar obra com lançamentos manuais é
  bloqueado em `deleteObra`. Recebimentos (adiantamentos e repasses), alocações e
  parcelas saem junto com a obra, e a tela avisa o que existe antes de confirmar
  (`fn_resumo_exclusao_obra`, M06c).
- O financeiro importado do Notion **não** faz parte do sistema. Não recrie esse
  import. Os lançamentos são feitos à mão.

## Deploy

- O push em `main` publica na Vercel. Só faça `git push` quando o usuário pedir.
- Faça commit só quando o usuário pedir. Mensagens em português, no imperativo, com
  uma linha de resumo e uma lista do que mudou.
- Ao publicar algo que depende de migration, avise o usuário para aplicar a migration
  **antes** do deploy.

## Convenções do código

- Nunca coloque chave, senha ou token em arquivo versionado. Segredos ficam em
  `.env.local` (ignorado pelo git).
- Datas do banco vêm como `AAAA-MM-DD`. Formate sempre com `fmtDate()` de
  `src/lib/utils.ts`. **Nunca** use `new Date("AAAA-MM-DD")` para exibir, porque no
  Brasil (UTC-3) isso mostra o dia anterior.
- Obras são ordenadas por nome, A→Z, via `ordenarPorNome` (já aplicado em
  `getObras`).
- Etapas de obra, lead e serviço ficam em `src/constants/etapas.ts`. A etapa da obra
  é texto livre no banco, sem constraint. "Stand By" deixou de ser etapa: foi substituído por Pausar/Encerrar/Reativar (M02, 5.31), com colunas `pausada` e `encerrada` na obra. Datas (entrega, "desde quando") são informadas pelo usuário; nada grava a data do dia sozinho.
- Dados passam por `services/` (acesso ao Supabase) e `hooks/` (estado). Componentes
  não chamam o Supabase direto.
- Reaproveite os componentes de `src/components/ui/` (Button, Modal, Badge,
  CurrencyInput) e as classes `input-base`, `field-label` e `card`.
- Textos de tela em português do Brasil.
- Arquivos temporários e de teste não vão para o repositório. Os CSVs de `import-data/`
  têm dados pessoais e estão no `.gitignore`.

## Redesign em andamento

- A especificação está em `docs/redesign/ESPECIFICACAO.md` e as telas em `docs/redesign/telas/`.
- Antes de alterar qualquer tela, abra a imagem correspondente e gere o inventário de botões/ações existentes.
- Nunca remova uma função existente sem aprovação explícita (seção 3.8 da especificação).
- Todo número exibido vem de view ou function do Postgres; nada de calcular no componente.
- O financeiro de Serviços técnicos é separado do de Obras: nenhuma tela, view ou relatório mistura os dois.
- A linha de etapas segue o modelo atual (círculos coloridos), conforme a seção 5.0.
- Pós-obra é página do menu (entre Serviços técnicos e Configurações). Chamado só conclui com todos os reparos feitos, fotos e assinatura do cliente. Custos vão para a obra (categoria Pós-obra / garantia).
- O cliente não tem login: usa links com token + 5 primeiros dígitos do CPF (M12). Rotas públicas nunca expõem custos, pesos ou fotos internas.
- Todo arquivo segue celular → Supabase → Google Drive (M11). A pasta do cliente é movida (não copiada) conforme a etapa; subpastas 01 a 07; nada é apagado no Drive.
- Abas da obra: Resumo, Medições, Cronograma, Relatórios semanais, Documentos, Financeiro, Histórico. Não existe aba Entrega (termos ficam em Documentos, grupo 6).
- Os nomes M01–M14 da especificação são etapas lógicas: cada uma vira uma ou mais migrations em supabase/migrations/NNN_nome.sql, seguindo a numeração atual, idempotentes, e o SQL é mostrado para eu colar no SQL Editor.
- O SQL da especificação não tem workspace_id: toda tabela nova recebe workspace_id e RLS com get_my_workspace_id() e has_permission(). As funções públicas do link do cliente (M12) descobrem o workspace pelo token, nunca por parâmetro.
- Onde a especificação supõe tabela de etapas (etapas_obra com id), adapte ao modelo atual (etapas como texto + src/constants/etapas.ts). Se for preciso mudar o modelo, proponha antes.
- Onde a especificação diz "Edge Function", use o que o projeto já usa no servidor (rota de API do Next.js ou Edge Function do Supabase), seguindo a integração atual com o Google Drive. A service_role nunca vai para o navegador.
