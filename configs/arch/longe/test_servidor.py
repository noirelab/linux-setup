"""Rodar: python3 -m unittest. Nenhum teste fala com o maegor."""
import http.client
import os
import threading
import unittest
from http.server import ThreadingHTTPServer
from pathlib import Path
from subprocess import CompletedProcess
from unittest.mock import patch

os.environ["LONGE_CONFIG"] = str(Path(__file__).with_name("config.exemplo"))
import servidor as s  # noqa: E402  (lê a config ao importar)
from esp32 import main as esp  # noqa: E402

BOA = f"http://localhost:{s.PORTA}"


class Testes(unittest.TestCase):
    def setUp(self):
        self.chamadas = []
        falsas = {n: (lambda n=n: self.chamadas.append(n)) for n in s.ACOES}
        p = patch.dict(s.ACOES, falsas)
        p.start()
        self.addCleanup(p.stop)
        self.srv = ThreadingHTTPServer(("127.0.0.1", 0), s.Painel)
        threading.Thread(target=self.srv.serve_forever, daemon=True).start()
        self.addCleanup(self.srv.server_close)
        self.addCleanup(self.srv.shutdown)

    def pedir(self, metodo, rota, host=f"localhost:{s.PORTA}", origem=None):
        c = http.client.HTTPConnection("127.0.0.1", self.srv.server_port)
        h = {"Host": host} | ({"Origin": origem} if origem else {})
        c.request(metodo, rota, headers=h)
        codigo = c.getresponse().status
        c.close()
        return codigo

    def test_pagina_pode_agir(self):
        self.assertEqual(self.pedir("POST", "/api/desligar", origem=BOA), 200)
        self.assertEqual(self.chamadas, ["desligar"])

    def test_outros_nao_agem(self):
        for origem in (None, "null", "https://mal.example", "http://localhost:3000"):
            self.assertEqual(self.pedir("POST", "/api/desligar", origem=origem), 403)
        self.assertEqual(self.pedir("POST", "/api/desligar", host="mal.example", origem=BOA), 403)
        self.assertEqual(self.pedir("GET", "/", host="mal.example"), 403)
        self.assertEqual(self.pedir("GET", "/api/desligar"), 404)
        self.assertEqual(self.pedir("POST", "/api/formatar", origem=BOA), 404)
        self.assertEqual(self.chamadas, [])

    def test_um_pedido_por_vez(self):
        with s.trava:
            self.assertEqual(self.pedir("POST", "/api/desligar", origem=BOA), 429)

    def test_sistema(self):
        def com(ssh, sun):
            return (patch.object(s, "ssh_responde", lambda so: so == ssh),
                    patch.object(s, "sunshine", lambda so: "livre" if so == sun else None))
        for ssh, sun, esperado in (("linux", "linux", ("linux", True, "livre")),
                                   ("windows", None, ("windows", True, None)),
                                   (None, "windows", ("windows", False, "livre")),
                                   (None, None, ("desligado", False, None))):
            a, b = com(ssh, sun)
            with a, b:
                self.assertEqual(s.sondar(), esperado)

    def test_energia_usa_o_sistema_ligado(self):
        for so in ("linux", "windows"):
            with patch.object(s, "sondar", return_value=(so, True, None)), \
                 patch.object(s, "rodar", return_value=CompletedProcess([], 0, "", "")) as r:
                s.pedir_energia("windows")
            self.assertEqual(r.call_args[0][0][-1], "windows")
            self.assertIn("@" + s.MAQUINAS[so][0], r.call_args[0][0][-2])
        with patch.object(s, "sondar", return_value=("desligado", False, None)), self.assertRaises(s.Falha):
            s.pedir_energia("desligar")

    def test_ligar_com_e_sem_esp(self):
        esp = {"ESP_TOPICO": "t" * 24, "ESP_CHAVE": "ab" * 32}
        for tem, local, falha_esp, avisa, pacotes, erro in (
                (False, True, False, 0, 3, False), (False, False, False, 0, 0, True),
                (True, True, False, 1, 3, False), (True, False, False, 1, 0, False),
                (True, True, True, 1, 3, False), (True, False, True, 1, 0, True)):
            with self.subTest(tem=tem, local=local, falha=falha_esp), \
                 patch.dict(s.CONFIG, esp if tem else {}), \
                 patch.object(s, "na_mesma_rede", return_value=local), \
                 patch.object(s, "avisar_esp", side_effect=OSError if falha_esp else None) as a, \
                 patch.object(s.socket, "socket") as so:
                if erro:
                    self.assertRaises(s.Falha, s.ligar)
                else:
                    s.ligar()
                self.assertEqual(a.call_count, avisa)
                self.assertEqual(so.return_value.__enter__.return_value.sendto.call_count, pacotes)

    def test_esp_so_aceita_pedido_assinado_e_novo(self):
        with patch.dict(s.CONFIG, {"ESP_TOPICO": "t" * 24, "ESP_CHAVE": "ab" * 32}), \
             patch.object(s.time, "time", return_value=1000), patch.object(s.urllib.request, "urlopen") as u:
            u.return_value.__enter__.return_value.read.return_value = b""
            s.avisar_esp("ligar")
        pedido, chave = u.call_args[0][1], bytes.fromhex("ab" * 32)
        self.assertEqual(esp.conferir(pedido + b"\n", chave, 1030, 0), ("ligar", 1000))
        for linha, k, agora, ultimo in ((pedido, chave, 1061, 0), (pedido, chave, 939, 0), (pedido, chave, 1001, 1000),
                                        (pedido, bytes(32), 1001, 0), (pedido.replace(b"1000", b"1001"), chave, 1001, 0),
                                        (pedido[:-1], chave, 1001, 0), (b"ligar.1000.", chave, 1001, 0),
                                        (b"\n", chave, 1001, 0), (b"desligar.1000.x", chave, 1001, 0)):
            self.assertIsNone(esp.conferir(linha, k, agora, ultimo))

    def test_esp_acorda_o_mac_certo(self):
        with patch.object(esp.socket, "socket") as so, patch.object(esp.time, "sleep"):
            esp.acordar("aa:bb:cc:dd:ee:ff", "192.168.5.7", "255.255.252.0")
        self.assertEqual(so.return_value.sendto.call_args[0], (s.pacote_magico("aa:bb:cc:dd:ee:ff"), ("192.168.7.255", 9)))

    def test_acender_telas(self):
        def com(so, ssh, codigo, erro=""):
            return (patch.object(s, "sondar", return_value=(so, ssh, None)),
                    patch.object(s, "rodar", return_value=CompletedProcess([], codigo, "", erro)))
        a, b = com("linux", True, 0)
        with a, b as r:
            s.acender_telas()
        self.assertEqual(r.call_args[0][0][-1], "telas-acender")
        self.assertIn("@" + s.MAQUINAS["linux"][0], r.call_args[0][0][-2])
        for so, ssh, chamou in (("windows", True, False), ("linux", False, False),
                                ("desligado", False, False), ("linux", True, True)):
            a, b = com(so, ssh, 1, "DP-1 não voltou")
            with a, b as r, self.assertRaises(s.Falha) as erro:
                s.acender_telas()
            self.assertEqual(r.called, chamou)
        self.assertIn("DP-1 não voltou", str(erro.exception))

    def test_windows_apos_ligar(self):
        def com(so, codigo):
            return (patch.object(s, "sondar", return_value=(so, True, None)),
                    patch.object(s, "rodar", return_value=CompletedProcess([], codigo, "", "")))
        a, b = com("linux", 0)
        with a, b as r:
            s.pedir_energia("windows-apos-ligar")
        self.assertEqual(r.call_args[0][0][-1], "windows-apos-ligar")
        # 412 é definitivo; com 409 o painel tenta de novo.
        for so, codigo, chamou, http in (("linux", s.JA_LIGADO, True, 412), ("linux", 1, True, 409),
                                         ("windows", 0, False, 409)):
            a, b = com(so, codigo)
            with a, b as r, self.assertRaises(s.Falha) as erro:
                s.pedir_energia("windows-apos-ligar")
            self.assertEqual((r.called, erro.exception.codigo), (chamou, http))

    def test_sunshine_respondendo_lixo(self):
        with patch.object(s.urllib.request, "urlopen", side_effect=http.client.BadStatusLine("x")):
            self.assertIsNone(s.sunshine("linux"))

    def test_config_malformada(self):
        for texto in ("MAC\n", "MAC=aa:bb\n", "MAC=aa:bb:cc:dd:ee:ff\n"):
            with patch.object(Path, "read_text", return_value=texto), self.assertRaises(SystemExit):
                s.ler_config(Path("x"))

    def test_pacote_magico(self):
        p = s.pacote_magico("aa:bb:cc:dd:ee:ff")
        self.assertEqual((len(p), p[:12]), (102, b"\xff" * 6 + b"\xaa\xbb\xcc\xdd\xee\xff"))

    @patch.object(s, "sondar", lambda: ("linux", True, None))
    def test_energia_distingue_queda_de_recusa(self):
        def com(codigo, erro):
            return patch.object(s, "rodar", return_value=CompletedProcess([], codigo, "", erro))
        with com(255, "Connection to x closed by remote host."):
            s.pedir_energia("desligar")
        for codigo, erro in ((1, "sudo: a password is required"), (255, "Permission denied"),
                            (255, "kex_exchange_identification: Connection closed by remote host"),
                            (255, "Connection closed by 100.x.y.z port 22")):
            with com(codigo, erro), self.assertRaises(s.Falha):
                s.pedir_energia("desligar")


if __name__ == "__main__":
    unittest.main()
