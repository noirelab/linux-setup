function claude-local --description 'Claude Code no modelo local (Basalt); precisa do basalt-up rodando'
    set -l ctx (curl -sf --max-time 5 http://127.0.0.1:8080/health | string match -rg '"max_context": ?(\d+)')
    if test -z "$ctx"
        echo 'claude-local: o servidor local não respondeu em 127.0.0.1:8080. Rode basalt-up em outro terminal.' >&2
        return 1
    end

    # As variáveis valem só para este processo. CLAUDE_CODE_MAX_CONTEXT_TOKENS é o
    # contexto real do servidor: sem ele o Claude Code assume 1M e não compacta.
    env ANTHROPIC_BASE_URL=http://127.0.0.1:8080 \
        ANTHROPIC_AUTH_TOKEN=local \
        ANTHROPIC_API_KEY= \
        ANTHROPIC_DEFAULT_HAIKU_MODEL=basalt-local \
        CLAUDE_CODE_MAX_CONTEXT_TOKENS=$ctx \
        claude --settings '{"env":{"CLAUDE_CODE_ATTRIBUTION_HEADER":"0"}}' --model basalt-local $argv
end
