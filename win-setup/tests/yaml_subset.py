"""Parser mínimo de YAML (o subconjunto usado no config.yaml do GlazeWM) -> JSON no stdout.

Sem dependências (o PyYAML não vem com o Python). Aceita: mapas e listas em bloco por
indentação, listas/mapas em linha ([a, 'b'], { equals: 'x' }), strings com aspas simples ou
duplas, true/false/números e comentários. Qualquer coisa fora disso é erro (código 1), o que
também serve de checagem de sintaxe.

Uso: python yaml_subset.py config.yaml
"""
import json
import re
import sys


class YamlError(Exception):
    pass


def strip_comment(line):
    out, quote = [], None
    for i, ch in enumerate(line):
        if quote:
            out.append(ch)
            if ch == quote:
                quote = None
        elif ch in "'\"":
            quote = ch
            out.append(ch)
        elif ch == '#' and (i == 0 or line[i - 1] in ' \t'):
            break
        else:
            out.append(ch)
    if quote:
        raise YamlError('aspas sem fechar: ' + line)
    return ''.join(out).rstrip()


def parse_scalar(s):
    s = s.strip()
    if s == '':
        return None
    if s[0] in "'\"":
        q = s[0]
        if len(s) < 2 or s[-1] != q:
            raise YamlError('string mal fechada: ' + s)
        body = s[1:-1]
        return body.replace("''", "'") if q == "'" else json.loads('"' + body + '"')
    if s in ('true', 'false'):
        return s == 'true'
    if s in ('null', '~'):
        return None
    if re.fullmatch(r'-?\d+', s):
        return int(s)
    if re.fullmatch(r'-?\d+\.\d+', s):
        return float(s)
    if s[0] in '[{':
        return parse_flow(s)
    if s[0] in '&*!|>%@`':
        raise YamlError('recurso de YAML não suportado: ' + s)
    return s


def split_flow(body):
    items, depth, quote, cur = [], 0, None, []
    for ch in body:
        if quote:
            cur.append(ch)
            if ch == quote:
                quote = None
            continue
        if ch in "'\"":
            quote = ch
        elif ch in '[{':
            depth += 1
        elif ch in ']}':
            depth -= 1
        if ch == ',' and depth == 0:
            items.append(''.join(cur))
            cur = []
        else:
            cur.append(ch)
    if ''.join(cur).strip():
        items.append(''.join(cur))
    if depth != 0 or quote:
        raise YamlError('colchetes/chaves desbalanceados: ' + body)
    return items


def parse_flow(s):
    s = s.strip()
    if s.startswith('[') and s.endswith(']'):
        return [parse_scalar(x) for x in split_flow(s[1:-1])]
    if s.startswith('{') and s.endswith('}'):
        d = {}
        for item in split_flow(s[1:-1]):
            k, sep, v = item.partition(':')
            if not sep:
                raise YamlError('item de mapa sem ":": ' + item)
            d[parse_scalar(k)] = parse_scalar(v)
        return d
    raise YamlError('valor em linha inválido: ' + s)


def key_value(text):
    m = re.match(r"^('(?:[^']|'')*'|\"[^\"]*\"|[^:'\"]+):(\s+(.*))?$", text)
    if not m:
        return None
    return parse_scalar(m.group(1)), (m.group(3) or '')


def parse(lines, idx, indent):
    """Lê um bloco (mapa ou lista) que começa em lines[idx] com a indentação dada."""
    if idx >= len(lines):
        return None, idx
    first_ind, first = lines[idx]
    if first.startswith('- ') or first == '-':
        result = []
        while idx < len(lines) and lines[idx][0] == indent and (lines[idx][1].startswith('- ') or lines[idx][1] == '-'):
            rest = lines[idx][1][2:].strip()
            idx += 1
            if rest == '':
                val, idx = parse(lines, idx, lines[idx][0]) if idx < len(lines) and lines[idx][0] > indent else (None, idx)
                result.append(val)
                continue
            kv = key_value(rest) if not rest.startswith(('[', '{', "'", '"')) else None
            if kv is None:
                result.append(parse_scalar(rest))
                continue
            # item de lista que é um mapa: a 1ª chave está na linha do "- "
            item_indent = indent + 2
            lines.insert(idx, (item_indent, rest))
            val, idx = parse(lines, idx, item_indent)
            result.append(val)
        return result, idx
    result = {}
    while idx < len(lines) and lines[idx][0] == indent:
        text = lines[idx][1]
        if text.startswith('- '):
            raise YamlError('lista misturada com mapa na linha: ' + text)
        kv = key_value(text)
        if kv is None:
            raise YamlError('linha inválida: ' + text)
        k, v = kv
        if k in result:
            raise YamlError('chave duplicada: %s' % k)
        idx += 1
        if v == '':
            if idx < len(lines) and (lines[idx][0] > indent or (lines[idx][0] == indent and lines[idx][1].startswith('- '))):
                result[k], idx = parse(lines, idx, lines[idx][0])
            else:
                result[k] = None
        else:
            result[k] = parse_scalar(v)
    if idx < len(lines) and lines[idx][0] > indent:
        raise YamlError('indentação inesperada: ' + lines[idx][1])
    return result, idx


def load(text):
    lines = []
    for raw in text.splitlines():
        if '\t' in raw[: len(raw) - len(raw.lstrip())]:
            raise YamlError('tab na indentação: ' + raw)
        s = strip_comment(raw)
        if s.strip():
            lines.append((len(s) - len(s.lstrip(' ')), s.strip()))
    if not lines:
        return None
    data, idx = parse(lines, 0, lines[0][0])
    if idx != len(lines):
        raise YamlError('sobrou conteúdo a partir de: ' + lines[idx][1])
    return data


if __name__ == '__main__':
    try:
        with open(sys.argv[1], encoding='utf-8-sig') as fh:
            print(json.dumps(load(fh.read()), ensure_ascii=False))
    except YamlError as e:
        print('YAML inválido: %s' % e, file=sys.stderr)
        sys.exit(1)
