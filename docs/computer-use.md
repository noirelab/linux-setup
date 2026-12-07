# Computer use no CachyOS (Hyprland)

O computer use nativo do Claude Code depende de um módulo Swift e só roda no
macOS. Aqui o agente controla o desktop pelo Bash com o script `cu`
(`configs/common/scripts/cu`, instalado em `~/.local/bin`).

## Requisitos

- `grim`, `ydotool`, `wl-clipboard`, `tesseract` + `tesseract-data-por`, `hyprctl`.
- `ydotool.service` como serviço de usuário, habilitado no login (o `setup.sh`
  faz isso ao instalar as units). O usuário precisa de acesso a `/dev/uinput`
  (ACL do grupo/seat; confira com `getfacl /dev/uinput`).

## Comandos

`cu` sem argumentos mostra a ajuda. Resumo:

```
cu shot [--full] [--half] [arquivo]  janela ativa em JPEG; --full = monitor, --half = meia resolução
cu tree [--all]                      botões/campos/links da janela ativa via acessibilidade (AT-SPI)
cu find "texto"                      OCR da janela ativa, imprime "X Y texto"
cu click "texto" | X Y [right|middle|double]   por nome: acessibilidade primeiro, OCR se não achar
cu wait "texto" [segundos]           espera o texto aparecer
cu move X Y / cu type "texto" / cu key ctrl+l / cu scroll N
cu ws / cu ws N / cu focus ALVO / cu sendto N
```

X Y são pixels da última imagem capturada (`shot` ou `find`); o script guarda
o recorte em `$XDG_RUNTIME_DIR/cu.state` e converte para a coordenada global
do Hyprland.

## Fluxo do agente (barato primeiro)

1. `cu ws` e `cu focus <app>` (texto, quase sem custo).
2. Se o alvo tem nome ou texto visível: `cu tree` para ver os controles e
   `cu click "Salvar"`, `cu wait "Pronto"`. Pela acessibilidade: ~60 ms para
   ler a árvore, ~0,3 s por clique, nome exato. Sem árvore (kitty, Electron),
   cai para OCR: ~0,5 a 1,4 s, com erros de leitura.
3. Só olhar a imagem quando precisar: `cu shot` (janela, ~65 ms) ou
   `cu shot --full --half` para se orientar. Custo de imagem =
   ceil(w/28) x ceil(h/28) tokens: tela cheia ~2.690, `--half` ~700, e cada
   imagem é reenviada nas rodadas seguintes.
4. Encadear passos numa chamada só com `&&` (cada chamada é uma rodada do agente).
5. Páginas web: preferir a extensão do navegador, que lê o DOM.

## Acessibilidade (AT-SPI)

Os apps só expõem a árvore quando `org.a11y.Status.IsEnabled` está ligado no
bus de acessibilidade. O `autostart.lua` do Hyprland liga no login:

```
busctl --user set-property org.a11y.Bus /org/a11y/bus org.a11y.Status IsEnabled b true
```

Apps já abertos antes disso precisam ser reabertos. Cobertura:

- GTK e Qt: sim.
- Firefox: sim depois de reiniciar; o perfil tem `user.js` com
  `user_pref("accessibility.force_disabled", -1);` (o repo não gerencia o
  perfil do Firefox, criar à mão em máquina nova).
- Electron/Chromium: só com `--force-renderer-accessibility`.
- kitty e outros terminais: não; usar OCR.

Ações nativas do AT-SPI (`do_action`) são assíncronas; o `cu` clica pelo mouse
na posição do elemento para manter a ordem dos passos.

## Trava de segurança

`click`, `type`, `key`, `find`, `wait`, `move` e `scroll` recusam agir quando a
janela ativa é o terminal do próprio agente (detectado pela cadeia de PIDs).
Sem isso, um foco que falhou faz o agente digitar no próprio prompt e enviar
mensagens como se fosse o usuário (aconteceu no teste). `CU_SELF=1` libera.

## Armadilhas

- Hyprland 0.57+ usa dispatch em Lua: `hyprctl dispatch "hl.dsp.cursor.move({x=..,y=..})"`.
  A sintaxe antiga (`movecursor`, `workspace 2`) falha.
- `ydotool mousemove --absolute` erra por causa da aceleração; o cursor é
  posicionado pelo Hyprland e o ydotool só clica.
- `ydotool type` assume layout US e erra no ABNT2; por isso `cu type` cola.
  Efeito colateral: sobrescreve o clipboard. Terminais usam `ctrl+shift+v`.
- Workspaces especiais (`special:minimized`) não têm `id` no JSON, só `name`.
- `cu shot` e os cliques valem para o monitor focado.
- OCR (tesseract, `por`) em escala 1: ~30% mais rápido que na escala nativa;
  0,75 já erra letras. Tempo cresce com a quantidade de texto na janela.
- `--psm` e número de threads do tesseract quase não mudam o tempo.
- RapidOCR (ONNX) foi testado em 2026-12-07 e perdeu: 1,2 a 1,8 s por imagem
  mais ~1 s de carga do modelo por chamada, contra 0,4 a 1,3 s do tesseract.
- Servidores MCP prontos para Hyprland (hypruse, hypr-cua-mcp,
  computer-use-linux) fazem o mesmo, mas somam as definições das ferramentas
  em toda mensagem; o `cu` via Bash não custa nada parado.
- O `cu` usa `/usr/bin/python3` de propósito: precisa do `gi` (python-gobject)
  do sistema, que um Python de conda/venv no PATH não tem.
