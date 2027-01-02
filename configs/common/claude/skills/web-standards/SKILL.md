---
name: web-standards
description: >-
  Padrões globais de web e frontend: stack (Next.js App Router, Tailwind,
  shadcn/ui, Zod, Drizzle, Better Auth), processo de design, tipografia,
  layout, cor, interação, formulários, animação, performance e verificação no
  navegador. Ativar antes de qualquer trabalho de web ou frontend.
---

# Web e frontend

Segurança não está aqui: ativar também a skill `security-standards` sempre que
houver servidor, auth, formulário, upload, API ou pagamento.

## Stack padrão

Se o projeto já tem outra escolha, seguir o projeto.

- Next.js (App Router, TypeScript strict). Server Components por padrão;
  `"use client"` só no menor componente que precisa de estado, efeito ou
  evento, nunca em layout nem na página inteira.
- Tailwind CSS + shadcn/ui (sobre Base UI ou Radix, instalado pela CLI).
- Zod em toda borda de confiança; um schema por entidade, tipo via `z.infer`.
  Forms com React Hook Form + `@hookform/resolvers/zod`, e o mesmo schema
  validado de novo no servidor.
- Dados: Server Components buscam direto. TanStack Query só para dado que
  muda no client (polling, infinite scroll, mutação otimista).
- Banco: Drizzle ORM + drizzle-zod. Projeto com Prisma segue Prisma.
- Auth: Better Auth. Projeto com Auth.js segue Auth.js.
- Antes de escrever componente na mão, olhar o `package.json` e usar o que
  é maduro: Sonner (toast), cmdk (command menu), NumberFlow (números), Vaul
  (drawer; sem manutenção, conferir), `motion`, TanStack Table, TanStack
  Virtual (lista longa), react-day-picker. Componentes prontos só grátis e
  MIT (Beautiful UI, RareUI), adaptados à marca.

## Design: processo

Checagem técnica vem por último e não escolhe a direção. Se o resultado parece genérico, a falha está nos passos 1 a 4.

1. **Contexto.** Quem usa, em que tela, com que frequência, em que
   dispositivo. Ferramenta diária pede densidade, velocidade e teclado;
   landing pede impacto e narrativa. Decidir antes de abrir o editor.
2. **Referências reais.** 2 ou 3 produtos que resolvem problema parecido
   (Linear, Stripe, Vercel, Raycast, Things, os melhores do setor). Escrever
   o que se pega de cada um: grid, densidade, tipografia, um padrão de
   interação. Sem referência, o resultado vira a média da internet.
3. **Direção em 3 linhas.** Tom ("técnico, denso, sóbrio"), fonte (no
   máximo duas) e uma cor de acento. Marca no repo (`DESIGN.md`, tokens,
   logo) manda; sem marca, pedir cores e fontes antes de começar.
4. **Tokens antes de tela.** Cor, raio, espaço, sombra e escala tipográfica
   como variáveis do tema. Componente nunca usa valor solto.
5. **Conteúdo real.** Textos e números plausíveis do domínio, com casos
   extremos: nome de 60 caracteres, valor de 7 dígitos, lista vazia, lista
   com 500 itens. Lorem ipsum esconde os problemas de layout.
6. **Construir, verificar no navegador, auditar** (seção Verificação).

## Landing e marketing

Só para página que apresenta ou vende. App, ERP e painel seguem densos e sem
animação.

1. **Ideia em texto antes do desenho.** Três ideias curtas, com o ponto fraco
   de cada uma. Uma delas é sempre a direta: sem metáfora, mostrando o produto.
   Só desenhar a que o usuário escolher; resposta parcial não é aprovação.
2. **Produto real como protagonista.** A rolagem conta o uso do começo ao fim,
   com telas, textos e dados do projeto. Se o produto é físico, a matéria dele
   faz esse papel. Tela de produto é refeita em HTML, nunca captura cortada.
3. **Teste do assunto.** Tirando texto e logo, alguém do ramo reconhece do que
   se trata? Se não, a direção volta.
4. **Uma coisa por vez.** Um protagonista por cena e texto em espaço próprio,
   nunca sobre imagem movimentada.
5. **Técnica depois da ideia.** 3D e shader só quando a ideia depende de
   matéria, luz ou volume. Se ela continua de pé sem 3D, usar HTML e CSS.
6. **Avaliar em movimento.** Protótipo com entrada, rolagem, uma transição forte
   e resposta ao mouse. Quadro parado não mostra ritmo.
7. **Não repetir.** Nem o visual do projeto anterior, nem o que o usuário já
   recusou. O que se repete é o raciocínio.

Antes de mandar o link: capturar no tamanho real da janela do usuário e no
navegador dele, além de celular e tela cheia, e ver o primeiro instante do
carregamento (nada desmontado na tela).

## Tipografia

- Escala curta (ex.: 12, 14, 16, 20, 24, 32, 48). Corpo de app 14 a 16px
  com line-height 1.4 a 1.6; títulos grandes com line-height 1.1 a 1.2 e
  tracking levemente negativo.
- Hierarquia por peso e cor (primário, secundário, terciário) antes de
  aumentar tamanho.
- `tabular-nums` em número que se compara (tabela, preço, métrica).
- Texto corrido com 60 a 75 caracteres por linha; títulos com
  `text-wrap: balance` para evitar viúvas.
- Usar `…` (reticências de um caractere), aspas curvas e espaço não
  separável em `10 MB`, `⌘ K`.
- Fonte via `next/font`. Fonte com personalidade quando a marca deixa;
  Inter padrão sem ajuste é um dos sinais de "feito por IA".

## Espaço, layout e cor

- Grade de 4px; espaçamentos só da escala. Mais espaço entre grupos do que
  dentro deles.
- Alinhamento deliberado a poucas linhas verticais; ajuste ótico de 1px
  quando o olho discorda da geometria.
- Larguras máximas definidas; testar em ultra-wide (zoom 50%).
- Densidade coerente com o contexto: app de dados com linhas de 32 a 40px.
- Flex/grid para layout, nunca medir com JS. Filho de flex com `min-w-0`
  para truncar; texto longo com `truncate`, `line-clamp` ou `break-words`.
- Neutros fazem 90% da interface; acento só em ação primária, seleção e
  foco. Semânticas (sucesso, aviso, erro) separadas do acento.
- Status nunca só por cor: ícone ou texto junto.
- Contraste mínimo AA (4.5:1 texto, 3:1 componente); contraste aumenta em
  hover, active e focus.
- Bordas semi-transparentes + sombra em camadas (ambiente + direta) para
  borda nítida. Raios aninhados: filho menor ou igual ao pai.
- Bordas, sombras e cinzas puxados para o matiz do fundo, não cinza neutro.
- Dark mode é paleta própria (fundo não é preto puro, superfícies sobem de
  luminosidade), com `color-scheme: dark` e `<meta name="theme-color">`.

## Interação e estados

- Todo componente com dado tem estado de carregando (skeleton com a forma
  final, sem pular layout), vazio (explica e oferece a ação), denso,
  erro (diz o que houve e como sair) e sucesso. Nenhum beco sem saída.
- Foco visível em tudo (`:focus-visible`), nunca `outline: none` sem
  substituto; elemento fixo não cobre o foco. Modal prende, move e devolve
  o foco.
- Alvo de clique de pelo menos 24px (44px no mobile); label e checkbox
  formam um alvo só. Se parece clicável, é clicável.
- Navegação com `<a>`/`<Link>` (Cmd/Ctrl/clique do meio funcionam), nunca
  `div onClick`. Voltar e avançar restauram o scroll.
- Estado na URL: filtros, abas, paginação, painel aberto. Dá para mandar o
  link.
- Ação destrutiva com confirmação ou janela de desfazer. UI otimista onde
  faz sentido, com rollback em erro.
- Um botão primário por área. Botão diz o que faz ("Emitir nota"), não
  "Enviar"; opção que abre outro passo termina com `…` ("Renomear…").
- Toast e validação inline anunciados com `aria-live="polite"`.
- Tooltip é último recurso: ajuda inline primeiro; primeiro tooltip com
  atraso, os seguintes instantâneos.
- Ícone sozinho tem `aria-label`; decorativo tem `aria-hidden`. HTML
  semântico antes de ARIA; hierarquia de `h1` a `h6`; link "pular para o
  conteúdo"; `<title>` da página reflete o contexto.
- Data, hora e número com `Intl` no locale do usuário (pt-BR: R$, vírgula
  decimal, dd/mm/aaaa).

## Formulários

- Label em todo campo; `type`, `inputmode`, `name` e `autocomplete`
  corretos (o gerenciador de senha e o preenchimento automático funcionam).
- Nunca bloquear colar. Aceitar digitação livre e validar depois; remover
  espaços nas pontas.
- Enter envia; em textarea, Cmd/Ctrl+Enter. Botão de enviar habilitado até a
  requisição começar, então desabilita com spinner mantendo o texto.
- Erro inline ao lado do campo; ao enviar, foco no primeiro erro.
- Input no mobile com fonte de 16px ou mais (evita zoom do iOS). Nunca
  desabilitar zoom.
- Aviso ao sair com alterações não salvas.
- Spellcheck desligado em e-mail, código e usuário. Placeholder com exemplo
  terminado em `…`.

## Animação

- Telas de sistema (app, ERP, dashboard, painel): nenhuma transição nem
  animação; mudança de estado instantânea. Remover as classes de animação
  que o shadcn/Radix trazem.
- Landing e marketing: uma sequência contínua com um protagonista, não
  efeitos soltos por seção (ver Landing e marketing). CSS primeiro, depois
  `motion`; GSAP + ScrollTrigger para storytelling de scroll, Lenis para
  smooth scroll.
- Animar só `transform` e `opacity`; nunca `transition: all`, listar as
  propriedades. Microinteração de 150 a 300ms, interrompível, com
  `transform-origin` correto.
- Sempre respeitar `prefers-reduced-motion`. Movimento automático de mais de
  5s ao lado de conteúdo tem pausa.
- 3D (React Three Fiber + drei) só quando é parte real da proposta, com
  `dynamic(..., { ssr: false })` e fallback estático no mobile fraco.

## Cara de IA: evitar

- Gradiente roxo/azul de fundo, texto com gradiente, glassmorphism sem
  motivo, glow em tudo.
- Grade de 3 ou 4 cards idênticos com ícone em círculo, título e 2 linhas.
- Hero centralizado genérico ("Revolucione seu fluxo") com dois botões.
- Raio grande e sombra forte em tudo; tudo com o mesmo peso visual.
- Emoji como ícone, ícones de estilos misturados, badge sem razão.
- shadcn sem customização (raio, paleta e fonte padrão).
- Seção que existe porque "toda landing tem": logos falsos, depoimentos e
  números inventados.

## Performance

- Dados em paralelo (`Promise.all`), não em cascata; `Suspense` com
  skeleton por seção.
- Biblioteca pesada (gráfico, editor, mapa, 3D) via `dynamic`.
- `next/image` com dimensões (evita CLS); acima da dobra com prioridade, o
  resto lazy. Fonte com `next/font`.
- Lista com mais de 50 itens virtualizada. Inputs não controlados quando
  possível; vigiar re-render (React DevTools, React Scan).
- Mutação responde em menos de 500ms ou mostra progresso.
- Vídeo curto em vez de GIF (`autoplay muted loop playsinline`).
- Metas: LCP < 2.5s, INP < 200ms, CLS < 0.1.

## Verificação antes de dizer que está pronto

1. Abrir no navegador (browser/MCP disponível) e tirar screenshot em 375, 768 e
   1440px (mais ultra-wide se for landing), claro e escuro se houver. Olhar
   de verdade: alinhamento, quebra, texto cortado, contraste, overflow.
2. Forçar os estados: vazio, erro, carregando, conteúdo enorme.
3. Percorrer o fluxo principal só com teclado.
4. Console sem erro nem warning de hydration.
5. Lighthouse no fluxo principal (performance, acessibilidade, boas
   práticas) e throttling de CPU/rede uma vez.
6. Acabamento, no código e na tela:
   - nenhuma cor, raio ou sombra solta fora dos tokens;
   - seleção de texto, cursor de digitação, barra de rolagem e anel de foco
     nas cores do projeto, não no padrão do navegador;
   - slider, arrasto e faixa rolável funcionam no toque, sem travar a rolagem
     da página (`touch-action`);
   - `will-change` só no que está animando; desfoque grande ou em tela cheia
     só se continuar fluido na máquina do usuário;
   - conteúdo visível mesmo se o script falhar;
   - sem cards aninhados, borda lateral colorida, rótulo pequeno acima de
     todo título nem seção numerada sem ordem real.
7. Entregar com os screenshots.
