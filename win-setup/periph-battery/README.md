# periph-battery

Widget de taskbar do Windows 11 que mostra a bateria do mouse (Logitech MX Master 4, receiver
Logi Bolt) e do teclado (Aula F99 Pro, dongle 2.4G). Um ícone e a porcentagem por aparelho,
ao lado da bandeja, com a fonte e o tamanho da própria taskbar. Rust, sem dependências
pesadas: `hidapi` e `windows`.

```powershell
cd win-setup\periph-battery
cargo build --release
.\target\release\periph-battery.exe     # botão direito no widget: Sair
```

Para iniciar com o Windows, copie o `.exe` para `%LOCALAPPDATA%\Programs\periph-battery\` e
crie ali um atalho em `shell:startup` apontando para a cópia (fora da pasta do repo, para
quem escreve no repo não trocar o binário que roda no login). Feche o widget antes de
recompilar ou recopiar: o Windows trava a sobrescrita do `.exe` em uso. Só uma instância
roda por vez (mutex `Local\periph-battery-widget`).

## Como lê a bateria

| Aparelho | Fonte | Detalhe |
|---|---|---|
| MX Master 4 | HID++ 2.0 pelo Bolt (`046D:C548`, página `FF00`, usages 1 e 2) | feature `0x1004` (Unified Battery), função 1. O mouse fica num slot de 1 a 6 do receiver (aqui, o 2) e o slot é descoberto por varredura. |
| Aula F99 Pro | feature report `0x06` da interface `FF04` do dongle (`3554:FA09`) | byte 3 como porcentagem |

Armadilhas que custaram tempo:

- O mouse em repouso demora mais de 600 ms para acordar e perde o primeiro pacote. Por isso a
  consulta tenta duas vezes e a varredura se repete até 3 vezes.
- A resposta do HID++ chega pelo report longo (`0x11`), mesmo para pedidos feitos pelo curto
  (`0x10`). É preciso ler das duas interfaces.
- **O byte de bateria do teclado ainda não foi validado.** Foi lido como 100 com a bateria
  cheia (barra do teclado toda verde). Só se confirma quando a carga cair. Se ele ficar preso
  em 100, o campo certo deve estar no canal de comando `FF02` (report `0x13`, 19 bytes).
  Confirmado em 2026-12-28: ficou em 100 com a bateria acabando. O comando certo é o `0x4A`
  (ver `configs/common/scripts/teclado-cor`); este widget ainda não foi corrigido.
- Se o mouse for conectado por outro receiver ou por Bluetooth, os IDs de `hid.rs` mudam.

## Como desenha

Janela em camadas (`WS_EX_LAYERED`) com alfa por pixel, desenhada em GDI+ sobre um bitmap
PARGB. Fundo transparente, texto de 12 px (Segoe UI Variable Text) e ícones Lucide de 16 px
(`mouse`, `keyboard`), escalados pelo DPI do monitor. Uma curva de gama no canal alfa
(`gamma_lut(0.3)`) deixa o peso do texto igual ao da taskbar: medido em pixels, o GDI+ puro
dava ~13% de pixels brancos no texto contra ~43% do relógio.

Comportamento:

- A cada 60 s lê os aparelhos em outra thread (uma leitura por vez); a cada 2 s reposiciona
  e reafirma o `TOPMOST` (a taskbar volta ao topo quando recebe foco e cobriria o widget).
- Uma leitura sem resposta mantém o último valor por até 3 falhas seguidas (mouse em repouso)
  antes de mostrar `--`.
- Esconde-se quando a janela em primeiro plano cobre o monitor inteiro (jogo em tela cheia).
- Abaixo de 20% o aparelho fica em vermelho; carregando, mostra um raio.
- Segue o tema claro ou escuro do Windows.
