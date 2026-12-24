#!/usr/bin/env python3
"""Eventos do Google Calendar para o calendario do Hub.

Le os enderecos secretos iCal de ~/.config/noctalia/gcal.urls (um por linha),
guarda cada .ics em cache por 10 minutos e imprime os eventos do mes pedido:
uma linha JSON {"date": "AAAA-MM-DD", "time": "HH:MM" ou "", "title": ...} por dia.
Agenda que nao pode ser atualizada vira uma linha {"warning": ...}.
O endereco nunca vai para argv nem para a saida: ele da acesso a agenda.
"""
import hashlib
import http.client
import json
import os
import sys
import tempfile
import time
import urllib.request
from datetime import date, datetime, timedelta
from pathlib import Path

import icalendar
import recurring_ical_events

URLS = Path.home() / ".config/noctalia/gcal.urls"
CACHE = Path.home() / ".cache/noctalia-hub"
MAX_AGE = 600
DAY = timedelta(days=1)


def load(url):
    """Devolve (agenda ou None, se esta atualizada)."""
    # nome pelo hash: trocar ou reordenar enderecos nao mistura agendas
    path = CACHE / f"gcal-{hashlib.sha256(url.encode()).hexdigest()[:16]}.ics"
    if not path.exists() or time.time() - path.stat().st_mtime > MAX_AGE:
        try:
            with urllib.request.urlopen(url, timeout=10) as r:
                data = r.read()
            cal = icalendar.Calendar.from_ical(data)  # so guarda o que e agenda de verdade
            fd, tmp = tempfile.mkstemp(dir=CACHE)  # 0600
            with os.fdopen(fd, "wb") as f:
                f.write(data)
            os.replace(tmp, path)
            return cal, True
        except (OSError, ValueError, http.client.HTTPException):
            pass  # nunca mostrar a excecao: ela pode conter o endereco
        fresh = False
    else:
        fresh = True
    try:
        return icalendar.Calendar.from_ical(path.read_bytes()), fresh
    except (OSError, ValueError):
        return None, False


def local_day(value):
    if isinstance(value, datetime):
        return (value.astimezone() if value.tzinfo else value).date()
    return value


def month_events(cal, first, after):
    # Um dia de folga: a janela e avaliada no fuso do evento, o filtro abaixo no local
    for ev in recurring_ical_events.of(cal).between(first - DAY, after + DAY):
        if str(ev.get("STATUS", "")).upper() == "CANCELLED":
            continue
        start = ev["DTSTART"].dt
        end = ev["DTEND"].dt if "DTEND" in ev else start
        title = str(ev.get("SUMMARY", "Sem título"))
        day = begin = local_day(start)
        hour = ""
        if isinstance(start, datetime):
            hour = (start.astimezone() if start.tzinfo else start).strftime("%H:%M")
        # O fim e exclusivo: quem termina a meia-noite nao ocupa o dia seguinte
        last = max(begin, local_day(end - (timedelta(microseconds=1) if isinstance(end, datetime) else DAY)))
        while day <= last:
            if first <= day < after:
                yield {"date": day.isoformat(), "time": hour if day == begin else "", "title": title}
            day += DAY


def main(year, month):
    first = date(year, month, 1)
    after = date(year + month // 12, month % 12 + 1, 1)
    lines = [l.strip() for l in URLS.read_text().splitlines()]
    CACHE.mkdir(parents=True, exist_ok=True, mode=0o700)
    CACHE.chmod(0o700)
    out, stale = [], 0
    for url in (l for l in lines if l and not l.startswith("#")):
        cal, fresh = load(url)
        stale += not fresh
        if cal:
            out.extend(month_events(cal, first, after))
    out.sort(key=lambda e: (e["date"], e["time"] != "", e["time"]))
    if stale:
        print(json.dumps({"warning": f"{stale} agenda(s) sem atualizar"}))
    for e in out:
        print(json.dumps(e, ensure_ascii=False))


if __name__ == "__main__":
    main(int(sys.argv[1]), int(sys.argv[2]))
