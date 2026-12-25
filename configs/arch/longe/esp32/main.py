# Roda no ESP32 (MicroPython). Fica na tomada de casa e liga o maegor quando chega um pedido assinado.
# O ntfy.sh só entrega o recado: sem a chave, quem descobrir o tópico não liga nada.
import binascii
import hashlib
import json
import socket
import time

SERVIDOR = "ntfy.sh"
VALIDADE = 60       # s: pedido mais velho ou adiantado que isso é ignorado
SILENCIO = 100      # s: o ntfy manda uma linha vazia a cada 45 s; sem nada, a conexão morreu
ACERTO = 6 * 3600   # s: de quanto em quanto tempo refaz a conexão e acerta o relógio, que deriva
CAO = 240           # s: travou por mais que isso, reinicia sozinho
# O relógio do ESP32 conta a partir de 2000, não de 1970.
EPOCA = 946684800 if time.gmtime(0)[0] == 2000 else 0


def hmac(chave, texto):
    chave = chave + bytes(64 - len(chave))
    dentro = hashlib.sha256(bytes(b ^ 0x36 for b in chave) + texto).digest()
    return binascii.hexlify(hashlib.sha256(bytes(b ^ 0x5C for b in chave) + dentro).digest())


def conferir(linha, chave, agora, ultimo):
    """Devolve (acao, instante) de um pedido válido e novo, ou None."""
    partes = linha.strip().split(b".")
    if len(partes) != 3 or partes[0] not in (b"ligar", b"teste"):
        return None
    certa = hmac(chave, partes[0] + b"." + partes[1])
    if len(certa) != len(partes[2]):
        return None
    diferenca = 0
    for a, b in zip(certa, partes[2]):
        diferenca |= a ^ b
    if diferenca:
        return None
    instante = int(partes[1])   # só depois da assinatura: daqui em diante o texto é nosso
    if abs(agora - instante) > VALIDADE or instante <= ultimo:
        return None
    return partes[0].decode(), instante


def acordar(mac, ip, mascara):
    pacote = b"\xff" * 6 + binascii.unhexlify(mac.replace(":", "")) * 16
    todos = ".".join(str(int(i) | (255 ^ int(m))) for i, m in zip(ip.split("."), mascara.split(".")))
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.setsockopt(socket.SOL_SOCKET, getattr(socket, "SO_BROADCAST", 0x20), 1)
        for _ in range(5):
            s.sendto(pacote, socket.getaddrinfo(todos, 9)[0][-1])
            time.sleep(0.2)
    finally:
        s.close()


def escutar(cfg, rede, cao, visto):
    """Fica na conexão até ela cair ou dar a hora de acertar o relógio.

    visto["ultimo"] é o instante do último pedido aceito. Sobrevive a erro no meio, senão ele valeria duas vezes.
    """
    import ssl
    s = socket.socket()
    try:
        s.settimeout(SILENCIO)
        s.connect(socket.getaddrinfo(SERVIDOR, 443, 0, socket.SOCK_STREAM)[0][-1])
        # ponytail: sem conferir o certificado; a assinatura já barra pedido falso. Interceptar só impediria de ligar.
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        ctx.verify_mode = ssl.CERT_NONE
        t = ctx.wrap_socket(s, server_hostname=SERVIDOR)
        # since: pega o pedido que chegou enquanto a conexão estava caída.
        t.write("GET /{}/raw?since={}s HTTP/1.0\r\nHost: {}\r\nUser-Agent: longe\r\n\r\n".format(
            cfg["topico"], VALIDADE, SERVIDOR).encode())
        if b" 200" not in t.readline():
            raise OSError("o ntfy recusou")
        while t.readline() not in (b"\r\n", b""):
            pass
        print("longe: pronto")
        inicio = time.time()
        while time.time() - inicio < ACERTO:
            linha = t.readline(256)
            if not linha:
                return
            cao()
            pedido = conferir(linha, binascii.unhexlify(cfg["chave"]), time.time() + EPOCA, visto["ultimo"])
            if pedido:
                acao, visto["ultimo"] = pedido
                if acao == "ligar":
                    acordar(cfg["mac"], *rede.ifconfig()[:2])
                print("longe:", acao, "ok")
    finally:
        s.close()


def principal():
    import machine
    import network
    import ntptime
    with open("config.json") as f:
        cfg = json.load(f)
    cao = machine.WDT(timeout=CAO * 1000).feed
    rede = network.WLAN(network.STA_IF)
    visto = {"ultimo": 0}
    hora = None
    while True:
        try:
            if not rede.isconnected():
                print("longe: entrando no wi-fi")
                rede.active(False)
                rede.active(True)
                rede.connect(cfg["wifi"], cfg["senha"])
                for _ in range(30):
                    if rede.isconnected():
                        break
                    time.sleep(1)
                else:
                    raise OSError("sem wi-fi")
                print("longe: wi-fi ok")
            if hora is None or time.time() - hora >= ACERTO:
                try:
                    ntptime.settime()
                    hora = time.time()
                except OSError:
                    if hora is None:   # sem hora nenhuma não dá para conferir pedido
                        raise
                    print("longe: relógio não acertado")
            cao()
            escutar(cfg, rede, cao, visto)
        except Exception as e:   # queda de rede é rotina: tenta de novo para sempre
            print("longe: erro", repr(e))
        time.sleep(5)


if __name__ == "__main__":
    principal()
