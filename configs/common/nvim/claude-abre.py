#!/usr/bin/env python3
"""Mostra no Neovim, ao lado do Claude, uma página, imagem, PDF ou arquivo.

Uso: claude-abre.py ALVO   (3000, localhost:3000/rota, https://..., foto.png, doc.pdf, pagina.html)
"""
import json
import os
import subprocess
import sys

servidor = os.environ.get("NVIM")
if not servidor:
    sys.exit("Fora do Neovim: variável NVIM não definida")
if len(sys.argv) != 2:
    sys.exit(__doc__)

alvo = sys.argv[1]
if os.path.exists(alvo):
    alvo = os.path.abspath(alvo)
expressao = f"luaeval('ClaudeAbre(_A[1])', {json.dumps([alvo], ensure_ascii=False)})"
resultado = subprocess.run(
    ["nvim", "--server", servidor, "--remote-expr", expressao],
    capture_output=True,
    text=True,
    timeout=10,
)
if resultado.stdout.strip() != "1":
    sys.exit(f"Neovim recusou: {resultado.stderr.strip()}")
