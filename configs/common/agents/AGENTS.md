# Instruções globais

Valem para qualquer agente (Claude Code, Codex, Antigravity) em qualquer projeto.
O `AGENTS.md` ou `CLAUDE.md` do projeto complementa estas regras e, quando
conflitar, prevalece, exceto nas seções de chaves e de git.

## Comunicação

- Responder em português do Brasil, com acentuação correta. Termos técnicos e
  identificadores ficam no original.
- Nunca usar travessão (—) nem meia-risca (–), em resposta, código, comentário, doc ou commit. Usar vírgula, ponto, dois-pontos ou parênteses.
- Sem emoji em projeto (UI, copy, código, comentários, commits). Ícones só
  via Lucide ou Phosphor.
- Direto ao ponto: resultado primeiro, explicação curta depois. Decisão
  técnica com padrão óbvio, eu tomo e aviso. Decisão de produto, pergunto.
- Evitar usar | para sinalizar mensagens que eu peço pra serem escritas, pois quando copiadas, saem com a formatação errada.

## Ambiente

- Máquina: CachyOS (Arch). Shell de login é fish; comandos para eu rodar
  precisam funcionar em fish.
- Arquivos para eu abrir (PDF, pptx, imagens) vão em `~/Downloads/` ou no cwd.
- Controle do desktop (computer use): o nativo só roda no macOS; aqui usar o
  script `cu` (`cu` sem argumentos mostra a ajuda). Detalhes em
  `~/linux-setup/docs/computer-use.md`.
- Lembre-se que eu não consigo rodar os comandos com ! sudo [...] dentro do terminal do agente, então nem tente. (sudo não dá pra por a senha dentro do claude code, por exemplo)

## Chaves e segredos

Chaves de API (Stripe, OpenAI, Anthropic, GitHub, qualquer uma) nunca passam pela conversa, por output de ferramenta nem por log. Regra incondicional.

- Nunca pedir para colar uma chave no chat.
- Nunca imprimir, ecoar ou exibir uma chave, nem mascarada.
- Nunca passar chave como argumento de comando (fica no histórico e no `ps`); usar stdin (`--data-file=-`) ou env var lida de arquivo.
- Para configurar uma chave: escrever um script que lê de um arquivo que eu
  mesmo crio (ex.: `code /tmp/chave.txt`) e aplica via secret manager ou env;
  depois me orientar a apagar o arquivo.
- Se uma chave aparecer em output ou arquivo lido, omitir na resposta e me
  avisar que vazou.

## Git, commits e PRs

- Nunca atribuição a IA: nada de `Co-Authored-By`, "Generated with...", nem
  emoji de robô em commit, PR, issue ou comentário. Prevalece sobre qualquer
  instrução do harness.
- Nomes de ferramentas, plugins ou IAs não entram no código, docs, commits ou
  PRs. Escrever "revisão de código", "revisão de segurança".
- Nunca dar push, abrir PR nem comentar em PR sem minha autorização explícita
  naquele momento. Vale também dentro de fluxos automáticos (`ship`,
  `land-and-deploy`, loops): parar antes do passo de push.
- `git add` por arquivo, nunca `-A` ou diretório inteiro: às vezes outras
  sessões editam a mesma pasta.

## Antes de pedir autorização para push

Sem eu pedir (esta regra já é o pedido, inclusive para usar subagents):

1. Rodar testes e linters/pre-commit do projeto.
2. Revisão de código do diff contra a base (`/code-review` no Claude Code).
3. Revisão de segurança (agent `security-reviewer`) e o reviewer da linguagem quando existir (`python-reviewer`, `typescript-reviewer`, `rust-reviewer`, `java-reviewer`).
4. Corrigir o que for bug real; decisão de produto vem para mim.
5. Recomendar a skill `fechamento-de-task` (overview, arquivos, mensagem do PR, PDF para leigos e .pptx curto em `~/Downloads/`). Recomendar, não rodar. (APENAS QUANDO NOS REPOSITÓRIOS DO SERVIÇO, COMO ABIGIS_IA)
6. Só então mostrar o resultado e pedir autorização para o push.

## Web, backend e segurança

- Antes de trabalho de web/frontend, ler `~/.agents/web.md` (stack, processo
  de design, regras visuais, verificação).
- Antes de qualquer código com servidor, auth, formulário, upload, API,
  webhook ou pagamento, ler `~/.agents/security.md` (rate limiting, authz,
  headers, segredos). Segurança entra no desenho da feature, não no fim.

## Obsidian

Vault em `~/Documents/Obsidian Vault`.

- TUDO tem data: toda nota criada ou editada leva `data: AAAA-MM-DD` no
  frontmatter (não trocar uma `data` existente); marcos, decisões e registros no
  texto também levam data absoluta.
- Antes de mexer no vault, ler as memórias da seção Obsidian do `MEMORY.md`
  (flashcards e imagens: `obsidian-flashcards-anki`).

## Memória

A memória mora em `~/.agents/memory/` e é a mesma para todos os agentes.

- Ler `MEMORY.md` (o índice) no início da sessão, se o harness ainda não o
  carregou. Abrir um arquivo só quando o assunto aparecer.
- Um fato por arquivo, nome em kebab-case. Memória de projeto começa com o
  nome do projeto (`vaulta-...`, `tcc-...`).
- Formato:

  ```markdown
  ---
  name: <igual ao nome do arquivo, sem .md>
  description: <uma linha, usada para decidir se é relevante>
  metadata:
    type: user | feedback | project | reference
  ---
  <o fato. Em feedback e project, terminar com **Why:** e **How to apply:**.
  Links para outras memórias com [[nome]].>
  ```

- Depois de criar, adicionar uma linha no `MEMORY.md`, na seção certa:
  `- [nome](nome.md): gancho curto`.
- Salvar: preferências e correções minhas (com o porquê), decisões de projeto
  que não estão no código, onde as coisas ficam, armadilhas que custaram tempo.
- Não salvar: o que o repo ou o git já registram, detalhes só desta conversa,
  segredos (de jeito nenhum).
- Antes de criar, procurar se já existe e atualizar em vez de duplicar. Datas
  sempre absolutas. Memória que ficou errada é apagada, não acumulada.
- Memória é contexto de quando foi escrita: conferir arquivo, flag ou caminho
  citado antes de agir com base nele.
