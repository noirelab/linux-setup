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
cu find "texto"                      OCR da janela ativa, imprime "X Y texto"
cu click "texto" | X Y [right|middle|double]
cu wait "texto" [segundos]           espera o texto aparecer
cu move X Y / cu type "texto" / cu key ctrl+l / cu scroll N
cu ws / cu ws N / cu focus ALVO / cu sendto N
```

X Y são pixels da última imagem capturada (`shot` ou `find`); o script guarda
o recorte em `$XDG_RUNTIME_DIR/cu.state` e converte para a coordenada global
do Hyprland.

## Fluxo do agente (barato primeiro)

1. `cu ws` e `cu focus <app>` (texto, quase sem custo).
2. Se o alvo tem texto visível: `cu click "Salvar"`, `cu wait "Pronto"`.
   OCR custa ~0,5 s numa janela comum e poucos tokens.
3. Só olhar a imagem quando precisar: `cu shot` (janela, ~65 ms) ou
   `cu shot --full --half` para se orientar (~700 tokens contra ~1.800).
4. Encadear passos numa chamada só com `&&` (cada chamada é uma rodada do agente).
5. Páginas web: preferir a extensão do navegador, que lê o DOM.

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
