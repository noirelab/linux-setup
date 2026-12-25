# Acesso remoto ao desktop (`longe`)

Guia para um agente refazer tudo depois de uma formatação. Testado de ponta a
ponta em 2026-12-24.

O notebook liga o desktop pela rede, escolhe Linux ou Windows e abre a tela
dele em tela cheia. O desktop tem os dois sistemas em discos separados.

- **Vídeo:** Sunshine no desktop, Moonlight no notebook, sobre Tailscale.
- **Energia:** painel local em http://localhost:4242 (`~/longe`), que manda
  Wake on LAN e fala com o desktop por SSH.
- **`longe`:** só abre o painel no navegador. Lá se escolhe ligar no Linux ou no
  Windows e conectar. `longe conectar` abre o stream direto.
- **Ligar no Windows:** o Wake on LAN sempre cai no Linux; o painel reinicia no
  Windows em seguida, só se o Linux tiver menos de 5 min ligado. A página precisa
  ficar aberta.

- **Telas apagadas:** no Linux, conectar apaga os monitores do desktop antes de
  abrir o stream, e eles continuam apagados ao desconectar. "Acender telas", no
  painel, traz os dois de volta e fecha o stream aberto.

## Regras para o agente

- **Este repositório é público.** IPs, MAC, usuários e o arquivo preenchido
  ficam só em `~/.config/longe/config`. Nada disso entra em código, doc ou
  commit.
- Senhas não passam pela conversa. O login do Sunshine e o `sudo` são digitados
  pelo usuário. O agente não consegue rodar `sudo`: entrega o comando pronto.
- O desktop pode estar em uso por outra pessoa: perguntar antes de reiniciar ou desligar.
- O shell é fish. Para mandar script por SSH, usar `ssh ... bash -s < arquivo`.

## Arquivos

| Onde | O quê |
|---|---|
| `configs/arch/longe/` | painel, `config.exemplo`, comando `longe` |
| `configs/arch/longe/maegor/` | o que roda no Linux do desktop |
| `configs/arch/longe/windows/` | o que roda no Windows do desktop |
| `configs/common/scripts/longe-bloquear` | bloqueio da tela no login automático |
| `configs/arch/hypr/config/autostart.lua` | chama o bloqueio e sobe o Sunshine |
| `configs/arch/hypr/hyprlock.conf` | visual da tela de bloqueio |

O `setup.sh` instala o painel e os pacotes do notebook. O resto é este guia.

## 1. Notebook

1. Rodar o `setup.sh` e aceitar "Deploy remote access panel".
2. Entrar no Tailscale e liberar o uso sem root (é o que permite o Taildrop):
   ```fish
   sudo systemctl enable --now tailscaled
   sudo tailscale up
   sudo tailscale set --operator=$USER
   ```
3. Criar a chave SSH dedicada, sem passphrase, porque o painel roda sem
   ninguém para digitar:
   ```fish
   ssh-keygen -t ed25519 -N '' -C longe -f ~/.ssh/maegor-dev
   ```
4. Preencher `~/.config/longe/config`. Os IPs saem de `tailscale status`; o MAC
   e a rede, de `ip link` e `ip addr` no desktop. Depois:
   `systemctl --user restart longe-web`.

## 2. Desktop, no Linux

1. Instalar e ativar `tailscale`, `openssh`, `sunshine`, `ethtool` e
   `efibootmgr`, `jq` e `curl`. Copiar `maegor/longe-porta` e
   `maegor/longe-tela` para `~/.local/bin/` (executáveis) e pôr duas linhas em `~/.ssh/authorized_keys`: a chave de manutenção, que tem
   senha e abre o terminal, e a do painel, que não tem senha e fica presa ao
   filtro:
   ```
   ssh-ed25519 AAAA... manutencao
   restrict,from="IP_DO_NOTEBOOK",command="$HOME/.local/bin/longe-porta" ssh-ed25519 AAAA... longe
   ```
   Uma linha antiga da chave do painel sem limite, mais acima, valeria no lugar
   desta. Conferir: `teste` responde `longe ok` e `whoami` é recusado. No
   `sshd_config`, `PasswordAuthentication no` e `KbdInteractiveAuthentication no`.
2. Ativar Wake on LAN na BIOS.
3. Copiar `configs/arch/longe/maegor/` para lá e rodar `sudo sh instalar.sh`.
   Instala o `/usr/local/bin/longe-energia`, um sudoers que libera só as três
   ações dele e o Wake on LAN na placa.
4. O usuário cria o login do Sunshine em https://localhost:47990. Escolher o
   monitor em `output_name`, no `sunshine.conf`.
5. Parear, a partir do notebook, e digitar o PIN na aba PIN do Sunshine:
   ```fish
   moonlight pair IP_DO_LINUX --pin 1234
   ```
6. No Limine, deixar o Linux como `default_entry` e `remember_last_entry: no`.
   Reiniciar pelo painel depende disso para cair sempre no Linux.

### Login automático com bloqueio

No Linux o Sunshine só sobe depois que a sessão gráfica abre. Então o SDDM
entra sozinho e o `hyprlock` bloqueia no mesmo segundo.

1. Conferir que `~/.local/bin/longe-bloquear` existe, é executável e é chamado
   no topo do `autostart.lua`.
2. Só então rodar `sudo sh autologin.sh`. Para desfazer:
   `sudo sh autologin.sh desfazer`.

Se o `hyprlock` falhar, a sessão é encerrada em vez de ficar aberta. Quem
digita a senha no SDDM não é bloqueado de novo. O bloqueio do Noctalia não
serve aqui: ele demora a subir e deixaria a tela aberta por alguns segundos.

### Telas apagadas durante o stream

`longe-tela apagar` cria uma tela virtual (`LONGE`) no Hyprland, reinicia o
Sunshine apontado para ela e desativa os monitores, que entram em espera por
falta de sinal. `longe-tela acender` desfaz. O painel chama os dois pelo filtro
da chave, como `telas-apagar` e `telas-acender`.

- O `sunshine.conf` não muda: o desvio é um drop-in em `/run`, que some no
  reboot. Com as telas apagadas, outro aparelho pareado (a TV) recebe a tela
  virtual.
- Com outro stream aberto, `apagar` recusa em vez de derrubá-lo.
- Se algo falha, o script reacende tudo, e o `longe` avisa e não abre o stream.
- Os nomes dos monitores ficam no topo do script (`FISICOS` e `PRINCIPAL`).
- Recarregar a config do Hyprland reacende os monitores. Conectar de novo apaga.

## 3. Desktop, no Windows

1. O usuário instala o Tailscale e entra na mesma conta. O Windows aparece como
   outra máquina, com outro IP.
2. Mandar os dois scripts pelo Taildrop (cai em Downloads):
   ```fish
   tailscale file cp ~/longe/windows/preparar-windows.ps1 ~/longe/windows/longe-porta.ps1 NOME_DO_WINDOWS:
   ```
3. O usuário roda no PowerShell **como administrador**. Mandar a linha já
   preenchida num `.txt` pelo Taildrop evita digitação:
   ```powershell
   powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\Downloads\preparar-windows.ps1" -Notebook IP_DO_NOTEBOOK -Mac AA-BB-CC-DD-EE-FF -Chave "ssh-ed25519 AAAA... longe" -Manutencao "ssh-ed25519 AAAA... manutencao"
   ```
   Ele cuida do Tailscale antes do login, Sunshine, Inicialização Rápida,
   suspensão, Wake on LAN e SSH (só com chave e só vindo do notebook). A chave
   do painel fica presa ao `longe-porta.ps1`: só desliga, reinicia e troca de
   sistema. O terminal abre só com a de manutenção, que precisa ter senha.
   Conferir: `ssh ... teste` responde `longe ok` e `ssh ... whoami` é recusado.
4. O usuário cria o login do Sunshine lá logo em seguida, porque até então
   qualquer um que alcance a página pode criar; parear como no Linux.
5. Preencher `WINDOWS_IP` e `WINDOWS_USUARIO` na config e reiniciar o painel.

O Windows não precisa de login automático: lá o Sunshine é um serviço e mostra
a tela de login pelo stream.

## 4. ESP32, para ligar de fora de casa

Fica numa tomada da casa do desktop, sempre ligado. Só sabe mandar o Wake on
LAN. Serve ESP32, S2, S3, C3 ou C6, com cabo USB que passe dados.

1. Uma vez só, liberar a porta USB e reiniciar a sessão:
   `sudo usermod -aG uucp $USER`.
2. Com o ESP32 no USB do notebook: `~/longe/esp32/gravar`. O usuário digita o
   nome e a senha do Wi-Fi da casa (só 2,4 GHz). O script apaga a placa, grava
   o MicroPython e o programa, e testa pela internet sem ligar o desktop.
3. Tirar do USB e ligar num carregador de celular, na casa do desktop.

O painel publica um pedido assinado (HMAC, vale 60 s) num tópico aleatório do
ntfy.sh, e o ESP32 fica conectado a ele. Não abre porta no roteador, e o ntfy não
recebe IP nem MAC. O tópico e a chave ficam em `~/.config/longe/config`. Trocou
o Wi-Fi: rodar o `gravar` de novo.

A senha do Wi-Fi e a chave ficam sem cifra na memória do ESP32. Se ele for
levado, trocar a senha do Wi-Fi, apagar as linhas `ESP_` da config e gravar outro.

## 5. Conferir

Pelo painel, com o desktop livre e alguém por perto:

| Teste | Tempo visto |
|---|---|
| Windows para Linux | 78 s |
| Linux para Windows | 54 a 60 s |
| Desligar pelo Linux e ligar pela rede | 45 s |
| Desligar pelo Windows e ligar pela rede | 51 s |

Depois de cada boot, o painel deve mostrar o Sunshine pronto. No Linux, a tela
precisa estar bloqueada: `hyprctl locked` responde `true`. Os testes do código
rodam com `python3 -m unittest` em `~/longe` e não falam com o desktop.

## Armadilhas

- **`efibootmgr -a -b` (versão 18)** responde "not found" para uma entrada de
  boot inativa, mesmo com ela na lista. O `longe-energia` liga o bit de ativa
  direto na variável, em `/sys/firmware/efi/efivars`.
- **OpenSSH do Windows:** `Add-WindowsCapability` ficou parado no Windows
  Update. O script instala pelo `winget` (`Microsoft.OpenSSH.Preview`).
- **Apagar os LG por DDC** (`ddcutil setvcp D6 4`) funciona, mas só o botão
  físico liga de novo, e o DP-1 some do sistema. Por isso a tela virtual.
- **`graphical-session.target`** não é alcançado sem UWSM, e o Sunshine depende
  dele. Por isso o `autostart.lua` inicia o serviço explicitamente.
- **Moonlight "Failed to connect"** depois de perder o pareamento: apagar a
  seção `[hosts]` do `Moonlight.conf` e parear de novo.
- **Disco cheio** zera o `sunshine_state.json`, e o login e o pareamento se
  perdem. Em btrfs, apagar arquivo só libera espaço depois de remover os
  snapshots.
- **Taildrop** responde "access denied" sem o `--operator` do passo 1.

- **Hora errada ao trocar de sistema:** o Linux guarda a hora da placa-mãe em
  UTC e o Windows, em hora local. O script põe o Windows em UTC
  (`RealTimeIsUniversal`). Não usar `timedatectl set-local-rtc 1` no Linux.
- **Luz da placa-mãe acesa com o PC desligado:** na BIOS da ASUS, em Advanced >
  Onboard Devices Configuration > LED lighting, desligar a opção "When system is
  in sleep, hibernate or soft off states". Se ela não aparecer, pôr antes "When
  system is in working state" em All On. Não ligar o ErP: ele desativa o Wake
  on LAN.

## Se o notebook for perdido ou roubado

Quem tiver a config também consegue ligar o desktop pelo ESP32: apagar as linhas
`ESP_` e gravar o ESP32 de novo a partir do notebook novo.

A chave do painel só desliga, reinicia e troca de sistema, mas o Moonlight já
está pareado e mostra a tela do desktop. Nesta ordem:

1. Remover o notebook em https://login.tailscale.com/admin/machines.
2. Apagar as chaves do notebook no desktop: `~/.ssh/authorized_keys` no Linux e
   `C:\ProgramData\ssh\administrators_authorized_keys` no Windows.
3. Desparear o notebook no Sunshine, nos dois sistemas.

Depois de atualizar o OpenSSH no Windows, rodar o `preparar-windows.ps1` de
novo: o instalador pode recriar a regra de firewall aberta.

## Limites

- No Windows os monitores não são apagados: o `longe` conecta como antes. Com
  os dois desligados no botão antes do boot, o stream abre normalmente.
- No boot, os monitores acendem antes de o Linux subir. Para ligar o PC no
  escuro, desligar os dois no botão antes: o Linux sobe, bloqueia e transmite
  assim mesmo. Para voltar a usá-los, ligar no botão e clicar em "Acender telas".
- Wake on LAN só funciona na mesma rede. Ligar de fora de casa depende do
  ESP32, da internet de lá e do ntfy.sh.
- Ligar pela rede sempre cai no Linux. "Ligar no Windows" faz dois boots, então
  demora mais.
