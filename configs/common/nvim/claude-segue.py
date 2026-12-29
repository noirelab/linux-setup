#!/usr/bin/env python3
"""Hook PostToolUse: mostra no Neovim o arquivo que o Claude acabou de editar.

Só age quando o Claude roda no terminal de dentro do Neovim ($NVIM definido).
"""
import json
import os
import subprocess
import sys

servidor = os.environ.get("NVIM")
if not servidor:
    sys.exit(0)

entrada = json.load(sys.stdin).get("tool_input", {})
caminho = entrada.get("file_path") or entrada.get("notebook_path")
if not caminho:
    sys.exit(0)

# Arquivos internos do agent (memória, settings, rascunhos) não puxam a tela
internos = [os.path.expanduser(p) for p in ("~/.claude/", "~/.agents/")] + ["/tmp/"]
# Exceção: planos são escritos para o usuário revisar
planos = os.path.expanduser("~/.claude/plans/")
absoluto = os.path.abspath(caminho)
if absoluto.startswith(tuple(internos)) and not absoluto.startswith(planos):
    sys.exit(0)

trecho = entrada.get("new_string") or ""
if not trecho and entrada.get("edits"):
    trecho = entrada["edits"][0].get("new_string", "")
primeira = next((l for l in trecho.splitlines() if l.strip()), "")

argumentos = json.dumps([caminho, primeira], ensure_ascii=False)
expressao = f"luaeval('ClaudeSegue(_A[1], _A[2])', {argumentos})"
try:
    subprocess.run(
        ["nvim", "--server", servidor, "--remote-expr", expressao],
        capture_output=True,
        timeout=3,
    )
except subprocess.TimeoutExpired:
    print("Neovim não respondeu a tempo", file=sys.stderr)
