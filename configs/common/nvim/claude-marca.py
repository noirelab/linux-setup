#!/usr/bin/env python3
"""Grifa linhas no Neovim e mostra um balão com comentário.

Uso: claude-marca.py ARQUIVO INICIO FIM "comentário"
     claude-marca.py --limpar
"""
import json
import os
import subprocess
import sys

servidor = os.environ.get("NVIM")
if not servidor:
    sys.exit("Fora do Neovim: variável NVIM não definida")

if sys.argv[1:] == ["--limpar"]:
    expressao = "luaeval('ClaudeLimpa()')"
elif len(sys.argv) == 5:
    arquivo, inicio, fim, texto = sys.argv[1:]
    argumentos = json.dumps(
        [os.path.abspath(arquivo), int(inicio), int(fim), texto], ensure_ascii=False
    )
    expressao = f"luaeval('ClaudeMarca(_A[1], _A[2], _A[3], _A[4])', {argumentos})"
else:
    sys.exit(__doc__)

resultado = subprocess.run(
    ["nvim", "--server", servidor, "--remote-expr", expressao],
    capture_output=True,
    text=True,
    timeout=3,
)
if resultado.stdout.strip() != "1":
    sys.exit(f"Neovim recusou: {resultado.stderr.strip()}")
