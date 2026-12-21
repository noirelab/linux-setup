#!/usr/bin/env python3
"""Lê a bateria do MX Master 4 (Logi Bolt, HID++ 2.0) e do Aula F99 Pro (dongle 2.4G).

Imprime JSON no stdout:
  {"mouse": {"percent": 80, "charging": true}, "keyboard": {"percent": 100, "charging": false}}
"""

from __future__ import annotations

import argparse
from collections.abc import Callable, Iterator
import contextlib
import errno
import fcntl
import glob
import json
import math
import os
import select
import signal
import stat
import sys
import tempfile
import time
from typing import TypedDict

# Logitech Logi Bolt (MX Master 4)
BOLT_HID_ID = "HID_ID=0003:0000046D:0000C548"
BOLT_DESC_PREFIX = bytes.fromhex("0600ff0901")
HIDPP_SHORT = 0x10
HIDPP_LONG = 0x11
HIDPP_ERR_20 = 0xFF
HIDPP_ERR_10 = 0x8F
HIDPP_UNIFIED_BATTERY = 0x1004
SW_ID = 0x07
SLOT_RANGE = range(1, 7)
REQUEST_TIMEOUT_S = 0.30
WAKE_RETRY_DELAY_S = 0.50
MAX_WAKE_ATTEMPTS = 3
MAX_DRAIN_PACKETS = 64
READ_BUF_SIZE = 64

# Compx 2.4G Wireless Receiver (Aula F99 Pro)
# Em modo normal, teclado-cor.service (root) publica apenas a bateria aqui,
# mantendo /dev/hidraw restrito a root.
KBD_STATE_PATH = "/run/teclado-cor/battery.json"
KBD_STATE_MAX_AGE_S = 180
KBD_STATE_MAX_BYTES = 512
KBD_HID_ID = "HID_ID=0003:00003554:0000FA09"
KBD_FEATURE_SIG = bytes.fromhex("0604ff0902a1018506")
KBD_REPORT_ID = 0x06
KBD_REPORT_LEN = 8

# <linux/hidraw.h>: HIDIOCGFEATURE(len) = _IOC(_IOC_WRITE|_IOC_READ, 'H', 0x07, len)
HIDIOCGFEATURE_8 = (3 << 30) | (KBD_REPORT_LEN << 16) | (ord("H") << 8) | 0x07

PROCESS_TIMEOUT_S = 15
_POLL_FATAL = select.POLLERR | select.POLLHUP | select.POLLNVAL


class BatteryInfo(TypedDict):
    percent: int
    charging: bool


class OutputPayload(TypedDict, total=False):
    mouse: BatteryInfo | None
    keyboard: BatteryInfo | None
    mouseError: str
    keyboardError: str


def _hidraw_sort_key(sys_path: str) -> tuple[int, str]:
    name = os.path.basename(sys_path)
    suffix = name.removeprefix("hidraw")
    return (int(suffix), name) if suffix.isdigit() else (10**9, name)


def _find_hidraw(hid_id: str, match_desc: Callable[[bytes], bool]) -> str | None:
    for d in sorted(glob.glob("/sys/class/hidraw/hidraw*"), key=_hidraw_sort_key):
        try:
            with open(f"{d}/device/uevent", encoding="utf-8", errors="ignore") as f:
                if hid_id not in f.read().splitlines():
                    continue
            with open(f"{d}/device/report_descriptor", "rb") as f:
                desc = f.read()
        except OSError:
            continue
        if match_desc(desc):
            return "/dev/" + os.path.basename(d)
    return None


@contextlib.contextmanager
def _open_hidraw(path: str, flags: int) -> Iterator[int]:
    fd = os.open(path, flags | os.O_CLOEXEC | os.O_NOFOLLOW)
    try:
        yield fd
    finally:
        with contextlib.suppress(OSError):
            os.close(fd)


def _cache_paths() -> tuple[str, str]:
    base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    cache_dir = os.path.join(base, "periph-battery")
    return cache_dir, os.path.join(cache_dir, "mouse-slot")


def _load_cached_slot(debug: list[str]) -> int:
    _, slot_path = _cache_paths()
    try:
        fd = os.open(slot_path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC)
    except FileNotFoundError:
        return 0
    except OSError as e:
        debug.append(f"cache load err={e}")
        return 0

    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            return 0
        raw = os.read(fd, 16)
    except OSError as e:
        debug.append(f"cache read err={e}")
        return 0
    finally:
        with contextlib.suppress(OSError):
            os.close(fd)

    try:
        slot = int(raw.decode("ascii").strip())
    except (UnicodeDecodeError, ValueError):
        return 0
    return slot if slot in SLOT_RANGE else 0


def _save_cached_slot(slot: int, debug: list[str]) -> None:
    cache_dir, slot_path = _cache_paths()
    tmp_path: str | None = None
    try:
        os.makedirs(cache_dir, mode=0o700, exist_ok=True)
        with tempfile.NamedTemporaryFile(
            mode="w",
            encoding="ascii",
            dir=cache_dir,
            prefix=".slot-",
            delete=False,
        ) as f:
            tmp_path = f.name
            f.write(f"{slot}\n")
        os.chmod(tmp_path, 0o600)
        os.replace(tmp_path, slot_path)
        tmp_path = None
    except OSError as e:
        debug.append(f"cache save err={e}")
    finally:
        if tmp_path is not None:
            with contextlib.suppress(OSError):
                os.unlink(tmp_path)


def _drain(fd: int) -> None:
    poller = select.poll()
    poller.register(fd, select.POLLIN)
    for _ in range(MAX_DRAIN_PACKETS):
        try:
            events = poller.poll(0)
        except OSError:
            return
        if not events:
            return
        _, mask = events[0]
        if mask & _POLL_FATAL:
            return
        try:
            data = os.read(fd, READ_BUF_SIZE)
        except BlockingIOError:
            return
        except OSError:
            return
        if not data:
            return


def _hidpp_request_once(
    fd: int, idx: int, feat: int, func: int, params: tuple[int, int, int]
) -> bytes | None:
    fs = ((func & 0x0F) << 4) | SW_ID
    msg = bytes([HIDPP_SHORT, idx, feat, fs, params[0], params[1], params[2]])
    _drain(fd)
    try:
        if os.write(fd, msg) != len(msg):
            return None
    except OSError:
        return None

    poller = select.poll()
    poller.register(fd, select.POLLIN)
    deadline = time.monotonic() + REQUEST_TIMEOUT_S
    while True:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            return None
        timeout_ms = max(1, int(remaining * 1000))
        try:
            events = poller.poll(timeout_ms)
        except OSError:
            return None
        if not events:
            continue
        _, mask = events[0]
        if mask & _POLL_FATAL:
            return None
        try:
            r = os.read(fd, READ_BUF_SIZE)
        except BlockingIOError:
            continue
        except OSError:
            return None
        if not r:
            return None
        if len(r) >= 7 and r[0] in (HIDPP_SHORT, HIDPP_LONG) and r[1] == idx:
            if r[2] in (HIDPP_ERR_20, HIDPP_ERR_10) and r[3] == feat and r[4] == fs:
                return None
            if r[2] == feat and r[3] == fs:
                return r


def _hidpp_request(
    fd: int, idx: int, feat: int, func: int, params: tuple[int, int, int] = (0, 0, 0)
) -> bytes | None:
    # Dispositivo em repouso perde o primeiro pacote ao acordar: tenta 2 vezes.
    r = _hidpp_request_once(fd, idx, feat, func, params)
    if r is not None:
        return r
    return _hidpp_request_once(fd, idx, feat, func, params)


def _unified_battery(fd: int, idx: int, debug: list[str]) -> BatteryInfo | None:
    hi = (HIDPP_UNIFIED_BATTERY >> 8) & 0xFF
    lo = HIDPP_UNIFIED_BATTERY & 0xFF
    r = _hidpp_request(fd, idx, 0x00, 0, (hi, lo, 0))
    if not r or r[4] == 0:
        return None
    feat = r[4]
    b = _hidpp_request(fd, idx, feat, 1)
    if not b:
        return None
    debug.append(f"mouse slot={idx} feat=0x{feat:02x} raw={b.hex(' ')}")
    # b[4] = % de carga, b[6] = status (0 descarregando, 1 e 2 carregando, 3 cheia)
    return {
        "percent": min(b[4], 100),
        "charging": b[6] in (1, 2),
    }


def read_mouse(debug: list[str]) -> tuple[BatteryInfo | None, str | None]:
    """Lê a bateria do MX Master 4 via receptor Logi Bolt (HID++ 2.0)."""
    path = _find_hidraw(
        BOLT_HID_ID,
        lambda desc: desc.startswith(BOLT_DESC_PREFIX) and b"\x85\x11" in desc,
    )
    if not path:
        return None, "not_found"
    debug.append(f"mouse path={path}")

    try:
        with _open_hidraw(path, os.O_RDWR | os.O_NONBLOCK) as fd:
            cached = _load_cached_slot(debug)
            # Mouse em repouso leva mais de 600 ms para acordar: repete a varredura ate 3 vezes.
            for attempt in range(MAX_WAKE_ATTEMPTS):
                if attempt == 0 and cached:
                    slots = [cached] + [i for i in SLOT_RANGE if i != cached]
                else:
                    slots = list(SLOT_RANGE)
                for idx in slots:
                    res = _unified_battery(fd, idx, debug)
                    if res is not None:
                        if idx != cached:
                            _save_cached_slot(idx, debug)
                        return res, None
                if attempt < MAX_WAKE_ATTEMPTS - 1:
                    time.sleep(WAKE_RETRY_DELAY_S)
            return None, "no_response"
    except OSError as e:
        debug.append(f"mouse open err={e}")
        err = "permission_denied" if e.errno in (errno.EACCES, errno.EPERM) else "open_failed"
        return None, err


def _read_keyboard_state_file(debug: list[str]) -> tuple[BatteryInfo | None, str | None]:
    try:
        fd = os.open(KBD_STATE_PATH, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC)
    except FileNotFoundError:
        return None, "service_unavailable"
    except OSError as e:
        debug.append(f"keyboard state open err={e}")
        return None, "service_unavailable"

    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            return None, "invalid_report"
        raw = os.read(fd, KBD_STATE_MAX_BYTES)
    except OSError as e:
        debug.append(f"keyboard state read err={e}")
        return None, "service_unavailable"
    finally:
        with contextlib.suppress(OSError):
            os.close(fd)

    try:
        data = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as e:
        debug.append(f"keyboard state json err={e}")
        return None, "invalid_report"

    if not isinstance(data, dict):
        return None, "invalid_report"

    pct = data.get("percent")
    charging = data.get("charging", False)
    updated_at = data.get("updatedAt")
    if (
        isinstance(pct, bool)
        or not isinstance(pct, int)
        or not (0 <= pct <= 100)
        or not isinstance(charging, bool)
    ):
        return None, "invalid_report"

    if isinstance(updated_at, bool) or not isinstance(updated_at, (int, float)) or not math.isfinite(updated_at):
        return None, "invalid_report"

    age = time.time() - float(updated_at)
    debug.append(f"keyboard state={KBD_STATE_PATH} percent={pct} age={age:.1f}s")
    if age > KBD_STATE_MAX_AGE_S:
        return None, "stale_reading"

    return {"percent": pct, "charging": charging}, None


def read_keyboard(debug: list[str]) -> tuple[BatteryInfo | None, str | None]:
    """Lê a bateria do Aula F99 Pro via /run/teclado-cor/battery.json (fallback hidraw)."""
    res, state_err = _read_keyboard_state_file(debug)
    if res is not None:
        return res, None

    path = _find_hidraw(KBD_HID_ID, lambda desc: KBD_FEATURE_SIG in desc)
    if not path:
        return None, "not_found"
    debug.append(f"keyboard path={path}")

    try:
        with _open_hidraw(path, os.O_RDONLY | os.O_NONBLOCK) as fd:
            buf = bytearray(KBD_REPORT_LEN)
            buf[0] = KBD_REPORT_ID
            try:
                n = fcntl.ioctl(fd, HIDIOCGFEATURE_8, buf, True)
            except OSError as e:
                debug.append(f"keyboard ioctl err={e}")
                return None, "ioctl_failed"
            debug.append(f"keyboard n={n} raw={bytes(buf[: max(0, n)]).hex(' ')}")
            if n >= 4 and buf[0] == KBD_REPORT_ID and buf[3] <= 100:
                return {"percent": buf[3], "charging": False}, None
            return None, "invalid_report"
    except OSError as e:
        debug.append(f"keyboard open err={e}")
        if e.errno in (errno.EACCES, errno.EPERM):
            return None, state_err or "service_unavailable"
        return None, "open_failed"


def main() -> int:
    """Executa a leitura dos periféricos e imprime o JSON no stdout."""
    parser = argparse.ArgumentParser(description="Lê bateria do mouse e do teclado.")
    parser.add_argument("--debug", action="store_true", help="Imprime diagnóstico no stderr.")
    args = parser.parse_args()

    signal.alarm(PROCESS_TIMEOUT_S)

    debug: list[str] = []
    mouse, mouse_err = read_mouse(debug)
    keyboard, keyboard_err = read_keyboard(debug)

    out: OutputPayload = {
        "mouse": mouse,
        "keyboard": keyboard,
    }
    if mouse_err:
        out["mouseError"] = mouse_err
    if keyboard_err:
        out["keyboardError"] = keyboard_err

    if args.debug:
        for line in debug:
            print(line, file=sys.stderr)

    print(json.dumps(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
