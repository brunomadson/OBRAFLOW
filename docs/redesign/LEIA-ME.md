# Como usar esta pasta com o Claude Code

Esta pasta fica DENTRO do projeto do ObraFlow, em `docs/redesign/`. Assim o Claude Code consegue abrir as imagens e o texto sozinho.

## Conteúdo

- `ESPECIFICACAO.md`: o documento inteiro em texto (prompts, migrations, regras, cálculos). É o que o Claude Code lê.
- `telas/`: uma imagem por tela, com o número da seção no nome (ex.: `5.7-medicoes.png`).
- `ObraFlow_Especificacao_Redesign_v4.pdf`: a mesma coisa em PDF, para você ler.

## O que é novo na v4

Telas 5.23 a 5.31 (Pós-obra, link do cliente, relatório semanal, celular do estagiário, Google Drive), migrations M11 a M14, painéis novos na tela Hoje (5.1) e ajustes na ficha da obra (5.6). Se você já aplicou a v3, continue pela fase 11 do capítulo 7.

## Passo a passo

1. Copie a pasta `docs/redesign/` para a raiz do projeto.
2. (Recomendado) Acrescente ao `CLAUDE.md` do projeto o bloco abaixo, para o Claude Code sempre lembrar das regras:

```
## Redesign em andamento
- A especificação está em docs/redesign/ESPECIFICACAO.md e as telas em docs/redesign/telas/.
- Antes de alterar qualquer tela, abra a imagem correspondente e gere o inventário de botões/ações existentes.
- Nunca remova uma função existente sem aprovação explícita (seção 3.8 da especificação).
- Todo número exibido vem de view ou function do Postgres; nada de calcular no componente.
- O financeiro de Serviços técnicos é separado do de Obras: nenhuma tela, view ou relatório mistura os dois.
- A linha de etapas segue o modelo atual (círculos coloridos), conforme a seção 5.0.
- Pós-obra é página do menu (entre Serviços técnicos e Configurações). Chamado só conclui com todos os reparos feitos, fotos e assinatura do cliente. Custos vão para a obra (categoria Pós-obra / garantia).
- O cliente não tem login: usa links com token + 5 primeiros dígitos do CPF (M12). Rotas públicas nunca expõem custos, pesos ou fotos internas.
- Todo arquivo segue celular → Supabase → Google Drive (M11). A pasta do cliente é movida (não copiada) conforme a etapa; subpastas 01 a 07; nada é apagado no Drive.
- Abas da obra: Resumo, Medições, Cronograma, Relatórios semanais, Documentos, Financeiro, Histórico. Não existe aba Entrega (termos ficam em Documentos, grupo 6).
```

3. No Claude Code, comece com:

```
Leia docs/redesign/ESPECIFICACAO.md, capítulo 2 (Prompt geral), e execute o que ele pede. Não altere nada ainda.
```

4. Depois, uma etapa por vez, na ordem do capítulo 7:

```
Execute o prompt [M01] de docs/redesign/ESPECIFICACAO.md. Mostre o SQL antes de aplicar.
```

```
Execute o prompt [TELA 5.7] de docs/redesign/ESPECIFICACAO.md. Abra a imagem docs/redesign/telas/5.7-medicoes.png antes de começar.
```

Cada prompt de tela já diz qual imagem abrir. Você também pode arrastar ou colar a imagem direto na caixa de mensagem do Claude Code.

## Sobre a imagem

A imagem é a referência de layout, hierarquia, cores com significado e textos. O Claude Code deve adaptar ao estilo e aos componentes que o projeto já usa (ele não copia pixel a pixel). Os números da imagem são exemplos; os reais vêm do banco.

Depois de cada tela pronta, peça: "compare a tela implementada com a imagem docs/redesign/telas/X.png e liste as diferenças".
