---
name: security-standards
description: >-
  Padrões globais de segurança para servidor, API, auth, formulário, upload,
  webhook, pagamento, Supabase e LLM/agentes (OWASP Top 10:2025, ASVS 5.0,
  OWASP LLM). Ativar antes de desenhar ou implementar qualquer código com
  superfície de ataque ou backend.
---

# Segurança

Vale para qualquer código com servidor: web, API, bot, worker, script
exposto, backend Python. Segurança entra no desenho da feature e tem teste;
não é etapa final. Entre conveniência e segurança, segurança, e avisar o
custo. Base: OWASP Top 10:2025, ASVS 5.0 nível 2, OWASP Top 10 para LLM.

## Mapa rápido (OWASP Top 10:2025)

1. Controle de acesso quebrado (inclui SSRF): seção Autorização.
2. Configuração insegura: headers, defaults, debug, CORS.
3. Falhas na cadeia de suprimentos: seção Dependências.
4. Falhas criptográficas: TLS, hash de senha, segredo.
5. Injeção: SQL, shell, HTML, prompt.
6. Design inseguro: rate limit, limites de negócio, modelo de ameaça.
7. Falhas de autenticação: seção Autenticação.
8. Integridade de software e dados: webhooks, desserialização, SRI.
9. Falhas de log e alerta: seção Logs.
10. Má gestão de condições excepcionais: falhar fechado, erro sem vazar.

## Princípios

- Todo input é hostil até ser validado no servidor (Zod, Pydantic), com
  allowlist quando possível. Validação no client é UX.
- Negar por padrão: rota, ação, coluna, bucket e tool nascem fechados.
- Menor privilégio: usuário do banco, token, chave de serviço e tool de
  agente só com o que precisam.
- Falhar fechado: exceção no check de auth, pagamento ou permissão significa
  negado. Transação com rollback em erro, nunca estado pela metade.
- Rate limit não substitui autorização, e autorização não substitui rate
  limit.

## Rate limiting e anti-automação

Toda rota ou ação pública tem limite. Contador em memória não funciona em
serverless nem com várias instâncias: o contador é atômico e compartilhado
(Redis/Upstash, banco).

**Camadas**, da borda para dentro:

1. WAF/firewall da plataforma (Vercel, Cloudflare) nas rotas de auth.
2. Limite do provedor de auth (Better Auth, Supabase Auth).
3. Limite no handler, com chave composta.
4. Cota de consumo por usuário/tenant para o que custa dinheiro.

**Chaves compostas**: rota + IP, rota + userId, rota + tenant,
rota + hash do e-mail/telefone normalizado, ação cara + recurso. Login usa IP
e identificador ao mesmo tempo, para pegar tanto força bruta numa conta
quanto credential stuffing em muitas.

**Ponto de partida** (ajustar com métricas, por ambiente):

- Login: limite por IP + identificador, backoff progressivo e desafio
  (CAPTCHA) depois de falhas. Não bloquear a conta por muito tempo como única
  defesa: isso deixa qualquer um travar a conta dos outros.
- Cadastro: 3 a cada 30 min por IP, com CAPTCHA.
- Reset de senha e magic link: 3/h por identificador e 10/h por IP.
- OTP e 2FA: poucas tentativas por código, cooldown no reenvio.
- Formulário público (contato): 5 a cada 10 min por IP.
- API autenticada: 60 a 120/min por usuário ou API key.
- IA/LLM, exportação, upload, envio de e-mail/SMS: limite por minuto e cota
  diária por usuário/tenant, com alerta de custo.
- Busca e endpoints públicos sem login: cerca de 30/min por IP.

**Implementação**

- Next.js serverless: `@upstash/ratelimit` (`slidingWindow`) no início do
  Route Handler ou da Server Action, antes de qualquer trabalho caro.
- Better Auth: `rateLimit` embutido; em produção usar
  `storage: "secondary-storage"` (Redis) ou `"database"` e `customRules`
  por caminho (`/sign-in/email`, `/sign-up/email`, `/forget-password`).
  Conferir a doc da versão instalada.
- FastAPI: `slowapi` ou `limits` com Redis. Self-hosted: também no proxy
  (Caddy, Nginx `limit_req`).
- IP do cliente: só o que o proxy confiável informa (na Vercel,
  `ipAddress()` de `@vercel/functions`). `X-Forwarded-For` cru é forjável.
- Resposta `429` com `Retry-After` e mensagem genérica; métrica por rota e
  por decisão. Allowlist só para integrações controladas.
- CAPTCHA (Turnstile) em endpoint próprio: o servidor chama o Siteverify com
  a chave secreta, confere `success`, hostname e action, e só então processa.
  Token é de uso único e curto. Chaves de teste só em E2E.

## Autenticação e sessão

- Biblioteca madura de auth; nunca hash, sessão ou JWT feitos à mão.
  Senha com argon2id ou bcrypt (a lib cuida).
- Senha: mínimo 8, recomendar 15+; sem regras de composição; permitir colar
  e gerenciador de senhas; bloquear senhas comuns e vazadas; sem troca
  periódica forçada (só em caso de comprometimento).
- MFA disponível; obrigatório para admin e para quem mexe em dinheiro.
- Sessão: token de CSPRNG, novo token a cada login e reautenticação,
  totalmente inválido após logout ou expiração. Cookie `HttpOnly`, `Secure`,
  `SameSite=Lax` ou `Strict`. Token nunca em `localStorage` nem em URL.
- Sem enumeração: mesma mensagem e tempo parecido para conta que existe e
  que não existe (login, cadastro, reset).
- E-mail como identidade: normalizar sempre do mesmo jeito (trim, Unicode,
  domínio em minúsculas) em cadastro, login, reset, convite e busca. Troca
  de e-mail é troca de identidade: reautenticar, confirmar o novo e avisar
  o antigo.
- Reset: token aleatório, uso único, expira em minutos, derruba as outras
  sessões ao trocar a senha.
- Ação sensível (e-mail, senha, MFA, apagar conta, pagamento, papel)
  exige reautenticação recente.
- Redirect de OAuth e de login: allowlist exata, sem wildcard; PKCE quando
  suportado. Sem contas padrão (`admin`, `root`).

## Autorização (o furo mais comum)

- Sessão **e** permissão checadas no servidor, junto do dado, em toda
  Server Action, Route Handler, RPC e job. Server Action exportada é
  endpoint POST público, e a checagem da página não a protege.
- Middleware/proxy e layout servem para redirecionar, não são fronteira de
  segurança.
- Data Access Layer: módulo com `import "server-only"` que recebe a sessão,
  aplica o filtro de dono/tenant e devolve DTO mínimo (só os campos que a UI
  usa, nunca o registro inteiro do banco). Componente não acessa o banco
  direto. React taint (`experimental.taint`) é defesa extra, não substitui.
- IDOR: toda query filtra pelo dono (`where id = ? and orgId = ?` com o
  `orgId` da sessão). Nunca confiar em `userId`, `orgId`, `role`, `price`
  ou `status` vindos do client. Update não pode trocar dono nem tenant.
- IDs públicos não sequenciais (UUID/ULID) ajudam, mas não substituem a
  checagem.
- Teste automatizado obrigatório em multi-tenant: A tenta ler, editar e
  apagar recurso de B e recebe 404/403.

## Entrada, saída e injeção

- SQL só parametrizado (ORM ou placeholders). Nunca montar string.
- Shell: evitar; se inevitável, lista de argumentos, sem interpolação.
  Nada de `eval`, `new Function`, `pickle`/`yaml.load` com dado externo.
- HTML: React já escapa; `dangerouslySetInnerHTML` só com DOMPurify.
  Markdown renderizado com sanitização. `href` de usuário só `http(s)`.
- Mass assignment: gravar só campos do schema (`.pick()`/`.strict()`), nunca
  o body inteiro.
- Redirect com URL do usuário (`?next=`): só caminho relativo ou allowlist.
- Nada sensível em URL ou query string (vai parar em log e Referer).

## SSRF e chamadas externas

- URL vinda do usuário (preview, import, webhook de saída): allowlist de
  domínios, ou bloqueio de IPs privados, loopback, link-local e metadados de
  nuvem (`169.254.169.254`), checado depois de resolver o DNS e a cada
  redirect. Timeout e tamanho máximo de resposta.
- Resposta de API externa é input: validar com schema.

## Uploads e storage

- Limite de tamanho no servidor; tipo pelo conteúdo (magic bytes), não pela
  extensão nem pelo `Content-Type`.
- Nome gerado (UUID); o original só como metadado.
- Bucket privado, URL assinada de validade curta. SVG/HTML de usuário nunca
  servidos do domínio principal.
- Reprocessar imagens (remove EXIF/GPS e payload embutido).

## CSRF, CORS e headers

- Server Actions já checam a origem. Route Handler que usa cookie e muda
  estado confere `Origin` ou usa token CSRF. GET nunca muda estado.
- CORS com lista explícita de origens; nunca `*` com credenciais.
- Headers: `Content-Security-Policy` montada a partir dos recursos realmente
  usados (nonce, sem `unsafe-inline` em script, `frame-ancestors`),
  `Strict-Transport-Security` (depois de HTTPS total),
  `X-Content-Type-Options: nosniff`,
  `Referrer-Policy: strict-origin-when-cross-origin`, `Permissions-Policy`
  mínima. Script de CDN com SRI.
- Produção sem modo debug, sem stack trace, sem listagem de diretório, sem
  rota de admin ou docs de API (`/docs`, `/graphql` playground) abertas.

## Segredos e configuração

- Segredo só no servidor: nada sensível em `NEXT_PUBLIC_*` nem em bundle;
  módulo com segredo importa `server-only`. Conferir o build do client.
- Env vars validadas com Zod no boot; app não sobe com config faltando.
- `.env*` no `.gitignore`, `.env.example` sem valores. Secret scanning
  (gitleaks ou similar) no pre-commit e no CI.
- Segredo vazado é rotacionado, não só apagado do histórico.
- Manuseio de chaves na conversa: ver `AGENTS.md`.

## Pagamentos e webhooks

- Preço, desconto e quantidade calculados no servidor a partir do banco.
- Webhook: assinatura verificada com o corpo cru, timestamp velho rejeitado,
  processamento idempotente (guardar o id do evento).
- Acesso ou produto liberado só pelo webhook confirmado, não pelo redirect
  de sucesso.

## Erros, logs e alertas

- Para o usuário: mensagem genérica e id de erro. Detalhe só no log.
- Logar com quem, o quê, quando e de onde: tentativas de login, falhas de
  autorização, mudanças de papel/MFA/e-mail, exportação, exclusão,
  pagamento, uso de rota admin. Log estruturado, protegido contra injeção
  de log, enviado para fora da máquina.
- Nunca logar: senha, token de acesso ou refresh, cookie, header
  `Authorization`, chave, OTP, link de reset ou magic link, documento,
  cartão.
- Alertas: pico de 401/403/429, falhas de login por IP e por conta,
  criação anormal de contas, tentativa de acesso cruzado, custo de API paga.

## Dependências e cadeia de suprimentos

- Lockfile commitado; CI instala com `pnpm i --frozen-lockfile` / `npm ci`.
- Scripts de instalação bloqueados por padrão: pnpm 10+ já bloqueia (liberar
  só o necessário em `onlyBuiltDependencies`); npm com `ignore-scripts=true`
  no `.npmrc`.
- Atraso para versões recém-publicadas: pnpm `minimumReleaseAge` (1440 ou
  mais, em minutos); npm recente tem `min-release-age`. Isso barra a maioria
  dos pacotes sequestrados, que são removidos em horas.
- `pnpm audit` / `npm audit`, `pip-audit`, `cargo audit` antes de push;
  alta ou crítica é bug. Pacote novo: conferir manutenção, downloads e nome
  exato (typosquatting). Evitar dependência via git.
- GitHub Actions com versão fixada por SHA e `permissions` mínimas.
- Next.js e React no último patch. Em dez/2025 houve RCE sem autenticação
  em React Server Components (CVE-2025-55182 / CVE-2025-66478), seguido de
  DoS e vazamento de código. App que ficou exposto sem patch precisa
  rotacionar segredos. Acompanhar nextjs.org/blog e react.dev/blog.

## Supabase

- No client só a chave anon/publishable. `service_role` só no servidor, em
  módulo admin separado.
- RLS ligado em toda tabela do schema exposto, políticas por dono/tenant e
  testadas com dois usuários. `grant` mínimo; schemas internos não expostos.
- Funções `security definer` com `search_path` fixo e checagem própria;
  views com `security_invoker`. Storage com policies, bucket privado.
- Admin exige MFA (`aal2`) também na RLS, não só na UI.

## LLM e agentes

Vale para chatbot, RAG, copiloto, agente com tools e servidor MCP.

- Prompt injection é inevitável; limitar o estrago. Conteúdo de usuário,
  documento, página web e resultado de tool é dado, nunca instrução; vai
  delimitado e com menos privilégio que o system prompt.
- Saída do modelo é input não confiável: validar com schema estrito; nunca
  direto em SQL, shell, `eval`, HTML ou chamada de tool sem validação.
- Tools com menor privilégio e escopo do usuário que pediu, não da app.
  Argumento de tool validado no servidor. Ação irreversível ou externa
  (pagar, enviar e-mail, apagar, deploy) pede confirmação humana.
- Egress restrito: o agente não acessa domínio arbitrário (evita exfiltrar
  dados por URL).
- RAG: busca filtrada pela permissão de quem pergunta, índice separado por
  tenant; documento ingerido é potencialmente hostil; citar a fonte.
- System prompt sem segredo, chave ou regra de autorização (assumir que vaza).
- Memória persistente de agente pode ser envenenada: validar o que entra.
- Custo: limite de tokens, de chamadas de tool e de tempo por requisição,
  cota por usuário, alerta de gasto.
- Modelos: `safetensors`, nunca `pickle`/`.pt` de origem desconhecida.
  Servidor MCP de terceiros é dependência: revisar, fixar versão.

## Testes mínimos de segurança

- Autorização: anônimo bloqueado; A acessa o seu; A não acessa nem altera B;
  update não troca dono; papel sem permissão recebe 403.
- Rate limit: N+1 requisições dão 429; depois da janela volta a funcionar.
- CAPTCHA: token ausente, inválido e reutilizado falham.
- Validação: payload com campo extra, tipo errado e tamanho excessivo é
  rejeitado.
- Segredos: bundle do client sem segredo; logs sem token.
- Webhook: assinatura inválida e evento repetido não têm efeito.

## Checklist antes do push

Além do agent `security-reviewer`, conferir na mão o que a feature tocou:
rate limit, autorização com filtro de dono, validação no servidor, DTO
mínimo, segredo fora do client, headers, logs limpos, testes acima. O que
não se aplica, ignorar; o que se aplica e ficou de fora, avisar.
