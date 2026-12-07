# Computer use no CachyOS (Hyprland)

O computer use nativo do Claude Code depende de um módulo Swift e só roda no
macOS. Aqui o agente controla o desktop pelo Bash com o script `cu`
(`configs/common/scripts/cu`, instalado em `~/.local/bin`).

## Requisitos

- `grim` (screenshot), `ydotool` (mouse e teclado), `wl-clipboard`, `hyprctl`.
  O `setup.sh` instala os três primeiros.
- `ydotool.service` como serviço de usuário, habilitado no login (o `setup.sh`
  faz isso ao instalar as units). O usuário precisa de acesso a `/dev/uinput`
  (ACL do grupo/seat; confira com `getfacl /dev/uinput`).

## Comandos

```
cu shot [arquivo]          screenshot do monitor focado (padrão /tmp/cu.png)
cu click X Y [right|middle|double]
cu move X Y
cu type "texto"            cola via clipboard (acento e ABNT2 ok)
cu key ctrl+l              atalho; mods: ctrl shift alt super
cu scroll N                negativo = para cima
cu ws                      lista janelas por workspace (* = ativa)
cu ws N                    vai para o workspace N (aceita r+1, m-1, special:x)
cu focus ALVO              foca janela por endereço, classe ou trecho do título
cu sendto N                manda a janela ativa para o workspace N
```

X e Y são pixels do screenshot. O script converte para a coordenada lógica
global do Hyprland (posição do monitor e escala).

## Fluxo do agente

1. `cu ws` para ver onde está cada janela.
2. `cu focus <app>` (troca de workspace sozinho).
3. `cu shot`, ler a imagem, `cu click`/`cu type`/`cu key`.
4. No fim, `cu focus` de volta na janela do agente.

## Armadilhas

- Hyprland 0.57+ usa dispatch em Lua: `hyprctl dispatch "hl.dsp.cursor.move({x=..,y=..})"`.
  A sintaxe antiga (`movecursor`, `workspace 2`) falha.
- `ydotool mousemove --absolute` erra por causa da aceleração; o cursor é
  posicionado pelo Hyprland e o ydotool só clica.
- `ydotool type` assume layout US e erra no ABNT2; por isso `cu type` cola.
  Efeito colateral: sobrescreve o clipboard. Terminais usam `ctrl+shift+v`.
- Workspaces especiais (`special:minimized`) não têm `id` no JSON, só `name`.
- `cu shot` e os cliques valem para o monitor focado.
