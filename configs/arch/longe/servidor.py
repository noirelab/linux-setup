#!/usr/bin/env python3
"""Painel local para ligar, conectar e trocar o sistema do maegor-dev."""
import hashlib
import hmac
import http.client
import json
import os
import re
import socket
import subprocess
import threading
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

PORTA = 4242
CASA = Path.home()


def ler_config(arquivo):
    try:
        linhas = (l.strip() for l in arquivo.read_text(encoding="utf-8").splitlines())
        pares = (l.split("=", 1) for l in linhas if l and not l.startswith("#"))
        config = {nome.strip(): valor.strip() for nome, valor in pares}
        if len(bytes.fromhex(config["MAC"].replace(":", ""))) != 6:
            raise ValueError("MAC precisa ter 6 pares")
        for nome in ("LINUX_IP", "LINUX_USUARIO", "WINDOWS_IP", "WINDOWS_USUARIO", "BROADCAST", "SSH_CHAVE"):
            config[nome]
        # O ESP é opcional: sem estas duas linhas, só dá para ligar na mesma rede.
        if "ESP_CHAVE" in config and (len(bytes.fromhex(config["ESP_CHAVE"])) != 32
                                      or not re.fullmatch(r"\w{20,64}", config["ESP_TOPICO"])):
            raise ValueError("ESP_CHAVE ou ESP_TOPICO fora do formato")
    except (OSError, KeyError, ValueError) as e:
        raise SystemExit(f"Config inválida em {arquivo}: {e!r}") from None
    return config


# IPs, usuários e MAC ficam fora do código: o repositório é público.
CONFIG = ler_config(Path(os.environ.get("LONGE_CONFIG", CASA / ".config/longe/config")))
# O mesmo PC: cada sistema tem o próprio IP e usuário no Tailscale.
MAQUINAS = {so: (CONFIG[f"{so.upper()}_IP"], CONFIG[f"{so.upper()}_USUARIO"]) for so in ("linux", "windows")}
MAC = CONFIG["MAC"]
BROADCAST = CONFIG["BROADCAST"]
REDE_LOCAL = BROADCAST.rsplit(".", 1)[0] + "."
PAGINA = Path(__file__).with_name("index.html")
UNIDADE = "longe-stream"
SSH = ["ssh", "-i", str(CASA / CONFIG["SSH_CHAVE"]), "-o", "IdentitiesOnly=yes",
       "-o", "BatchMode=yes", "-o", "ConnectTimeout=5", "-o", "StrictHostKeyChecking=accept-new",
       "-o", "ServerAliveInterval=2", "-o", "ServerAliveCountMax=3"]
# maegor/longe-porta responde isto se o Linux já estava ligado quando pediram "Ligar no Windows".
JA_LIGADO = 75

HOSTS = {f"localhost:{PORTA}", f"127.0.0.1:{PORTA}"}
ORIGENS = {f"http://{h}" for h in HOSTS}

trava = threading.Lock()
energia = {"pronta": False, "visto": 0.0}


class Falha(Exception):
    """Erro com mensagem que pode ir para a tela."""
    codigo = 409


class JaLigado(Falha):
    """Recusa definitiva: o painel não tenta de novo."""
    codigo = 412


def rodar(cmd, limite=15):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=limite,
                          stdin=subprocess.DEVNULL)


def ssh_responde(so):
    try:
        with socket.create_connection((MAQUINAS[so][0], 22), 2) as s:
            s.settimeout(2)
            return s.recv(128).startswith(b"SSH-")
    except OSError:
        return False


def sunshine(so):
    """Devolve 'livre', 'ocupado' ou None se não responder."""
    try:
        with urllib.request.urlopen(f"http://{MAQUINAS[so][0]}:47989/serverinfo", timeout=2) as r:
            achado = re.search(rb"<state>(\w+)</state>", r.read(65536))
    except (OSError, http.client.HTTPException):
        return None
    if not achado:
        return None
    return "livre" if achado[1].endswith(b"_FREE") else "ocupado"


def sondar():
    """Devolve (sistema, ssh, sunshine) do sistema que responder."""
    with ThreadPoolExecutor(4) as ex:
        pedidos = [(so, ex.submit(ssh_responde, so), ex.submit(sunshine, so)) for so in MAQUINAS]
        for so, ssh, sun in pedidos:
            if ssh.result() or sun.result():
                return so, ssh.result(), sun.result()
    return "desligado", False, None


def ssh_cmd(so, comando):
    ip, usuario = MAQUINAS[so]
    return [*SSH, f"{usuario}@{ip}", comando]


def na_mesma_rede():
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect((BROADCAST[:-3] + "1", 9))  # UDP: só escolhe a rota, não envia nada
            return s.getsockname()[0].startswith(REDE_LOCAL)
    except OSError:
        return False


def energia_pronta():
    """No Linux, o ajudante está instalado e liberado no maegor? Reconfere a cada 30 s até dar certo."""
    if not energia["pronta"] and time.monotonic() - energia["visto"] > 30:
        energia["visto"] = time.monotonic()
        try:
            energia["pronta"] = rodar(ssh_cmd("linux", "pronto"), 8).returncode == 0
        except subprocess.TimeoutExpired:
            pass
    return energia["pronta"]


def transmitindo():
    return rodar(["systemctl", "--user", "is-active", "-q", UNIDADE]).returncode == 0


def estado():
    so, ssh, sun = sondar()
    local = na_mesma_rede()
    return {"sistema": so, "sunshine": sun, "mesma_rede": local, "pode_ligar": local or "ESP_CHAVE" in CONFIG,
            "energia_pronta": ssh and (so == "windows" or energia_pronta()),
            "transmitindo": transmitindo()}


def pacote_magico(mac):
    return b"\xff" * 6 + bytes.fromhex(mac.replace(":", "")) * 16


def avisar_esp(acao):
    """Manda ao ESP32 de casa um pedido assinado. O ntfy.sh não vê IP nem MAC do maegor."""
    texto = f"{acao}.{int(time.time())}"
    assinatura = hmac.new(bytes.fromhex(CONFIG["ESP_CHAVE"]), texto.encode(), hashlib.sha256).hexdigest()
    with urllib.request.urlopen(f"https://ntfy.sh/{CONFIG['ESP_TOPICO']}",
                                f"{texto}.{assinatura}".encode(), timeout=8) as r:
        r.read(4096)


def ligar():
    local = na_mesma_rede()
    if not local and "ESP_CHAVE" not in CONFIG:
        raise Falha("Este notebook está fora da rede do maegor. Ligar de fora depende do ESP.")
    if "ESP_CHAVE" in CONFIG:
        # Vai pelos dois caminhos: outra rede pode ter a mesma faixa de IP da de casa.
        try:
            avisar_esp("ligar")
        except (OSError, http.client.HTTPException) as e:
            print("esp:", type(e).__name__, flush=True)
            if not local:
                raise Falha("Não consegui mandar o pedido ao ESP. Confira a internet deste notebook.") from None
    if not local:
        return
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
        for _ in range(3):
            s.sendto(pacote_magico(MAC), (BROADCAST, 9))


def conectar():
    if transmitindo():
        raise Falha("O stream já está aberto.")
    # systemd-run tira o Moonlight do serviço do painel: reiniciar o painel não derruba o stream.
    r = rodar(["systemd-run", "--user", "--collect", "-q", f"--unit={UNIDADE}",
               str(CASA / ".local/bin/longe"), "conectar"])
    if r.returncode:
        print("conectar:", r.stderr.strip(), flush=True)
        raise Falha("Não consegui abrir o Moonlight.")


def pedir_energia(acao):
    so, ssh, _ = sondar()
    if not ssh:
        raise Falha("O maegor não responde por SSH.")
    if acao == "windows-apos-ligar" and so != "linux":
        raise Falha("O maegor já está no Windows.")
    try:
        # A chave só fala com longe-porta (Linux) e longe-porta.ps1 (Windows), que recebem o nome da ação.
        r = rodar(ssh_cmd(so, acao))
    except subprocess.TimeoutExpired:
        raise Falha("Sem confirmação do maegor. Confira se ele reiniciou ou desligou.") from None
    if acao == "windows-apos-ligar" and r.returncode == JA_LIGADO:
        raise JaLigado("O maegor já estava ligado no Linux, talvez com alguém usando. Para trocar, use Reiniciar no Windows.")
    # 255 com a conexão caindo no meio é esperado: a máquina já está desligando.
    # Queda durante o kex é antes do comando, então não conta.
    caiu = (r.returncode == 255 and "kex_exchange" not in r.stderr
            and re.search(r"closed by remote host|not responding", r.stderr))
    if r.returncode and not caiu:
        print(f"{acao}:", r.stderr.strip(), flush=True)
        raise Falha("O maegor recusou o pedido. Veja o log com: journalctl --user -u longe-web")


def acender_telas():
    so, ssh, _ = sondar()
    if so != "linux" or not ssh:
        raise Falha("Só dá para acender as telas com o maegor ligado no Linux.")
    try:
        r = rodar(ssh_cmd("linux", "telas-acender"), 50)
    except subprocess.TimeoutExpired:
        raise Falha("Sem confirmação do maegor. Confira se as telas acenderam.") from None
    if r.returncode:
        print("acender-telas:", r.stderr.strip(), flush=True)
        raise Falha("As telas não acenderam direito. " + r.stderr.strip()[:300])


ACOES = {
    "ligar": ligar,
    "conectar": conectar,
    "acender-telas": acender_telas,
    "reiniciar": lambda: pedir_energia("reiniciar"),
    "windows": lambda: pedir_energia("windows"),
    "windows-apos-ligar": lambda: pedir_energia("windows-apos-ligar"),
    "desligar": lambda: pedir_energia("desligar"),
}


class Painel(BaseHTTPRequestHandler):
    def responder(self, codigo, corpo, tipo="application/json"):
        if not isinstance(corpo, bytes):
            corpo = json.dumps(corpo).encode()
        self.send_response(codigo)
        self.send_header("Content-Type", f"{tipo}; charset=utf-8")
        self.send_header("Content-Length", str(len(corpo)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Content-Security-Policy",
                         "default-src 'none'; style-src 'unsafe-inline'; "
                         "script-src 'self'; connect-src 'self'; img-src data:; "
                         "base-uri 'none'; form-action 'none'; frame-ancestors 'none'")
        self.end_headers()
        self.wfile.write(corpo)

    def host_ok(self):
        # Barra DNS rebinding: um site que aponte o próprio domínio para 127.0.0.1.
        return self.headers.get("Host") in HOSTS

    def do_GET(self):
        if not self.host_ok():
            return self.responder(403, {"erro": "Origem recusada."})
        if self.path == "/":
            return self.responder(200, PAGINA.read_bytes(), "text/html")
        if self.path == "/painel.js":
            return self.responder(200, PAGINA.with_name("painel.js").read_bytes(), "text/javascript")
        if self.path == "/api/estado":
            try:
                return self.responder(200, estado())
            except Exception as e:
                print("estado:", repr(e), flush=True)
                return self.responder(500, {"erro": "Não consegui ler o estado."})
        self.responder(404, {"erro": "Não existe."})

    def do_POST(self):
        # Só a própria página pode agir: sites abertos no navegador têm outra Origin.
        if not self.host_ok() or self.headers.get("Origin") not in ORIGENS:
            return self.responder(403, {"erro": "Origem recusada."})
        acao = ACOES.get(self.path.removeprefix("/api/")) if self.path.startswith("/api/") else None
        if not acao:
            return self.responder(404, {"erro": "Não existe."})
        if not trava.acquire(blocking=False):
            return self.responder(429, {"erro": "Já há um pedido em andamento."})
        try:
            acao()
            print("ação:", self.path, flush=True)
            self.responder(200, {"ok": True})
        except Falha as e:
            self.responder(e.codigo, {"erro": str(e)})
        except Exception as e:
            print(self.path, repr(e), flush=True)
            self.responder(500, {"erro": "O pedido falhou."})
        finally:
            trava.release()

    def log_message(self, *_):
        pass


if __name__ == "__main__":
    print(f"http://localhost:{PORTA}", flush=True)
    ThreadingHTTPServer(("127.0.0.1", PORTA), Painel).serve_forever()
