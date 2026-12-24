#!/usr/bin/env python3
"""Write an sRGB ICC profile whose VCGT squeezes output into a sub-range.

The HDMI LG UltraGear treats its input as limited range (16-235) and its
Black Level menu is locked, while the NVIDIA driver on Wayland sends full
range and has no switch for it. Squeezing the output to 16-235 here undoes
the monitor's stretch, so blacks and whites match the DisplayPort monitor.

usage: hdmi-range-icc.py OUT.icc [BLACK=16] [WHITE=235] [GAMMA=1.0]
BLACK/WHITE are 8-bit levels; GAMMA > 1 darkens midtones, < 1 lifts them.
"""
import struct
import sys


def s15(v):
    return struct.pack(">i", round(v * 65536))


def xyz(x, y, z):
    return b"XYZ " + bytes(4) + s15(x) + s15(y) + s15(z)


def curv(gamma):
    return b"curv" + bytes(4) + struct.pack(">IH", 1, round(gamma * 256)) + bytes(2)


def desc(text):
    t = text.encode() + b"\0"
    return b"desc" + bytes(4) + struct.pack(">I", len(t)) + t + bytes(4 + 4 + 2 + 1 + 67)


def vcgt(black, white, gamma):
    ramp = b"".join(
        struct.pack(">H", round(65535 * (black + (white - black) * (i / 255) ** gamma) / 255))
        for i in range(256)
    )
    return b"vcgt" + bytes(4) + struct.pack(">IHHH", 0, 3, 256, 2) + ramp * 3


def profile(black, white, gamma):
    trc = curv(2.2)
    tags = [
        (b"desc", desc(f"HDMI range {black}-{white} g{gamma}")),
        (b"cprt", b"text" + bytes(4) + b"No copyright\0"),
        (b"wtpt", xyz(0.9642, 1.0, 0.8249)),
        # sRGB colorants, D50-adapted: no gamut change, only the VCGT ramp acts
        (b"rXYZ", xyz(0.4361, 0.2225, 0.0139)),
        (b"gXYZ", xyz(0.3851, 0.7169, 0.0971)),
        (b"bXYZ", xyz(0.1431, 0.0606, 0.7141)),
        (b"rTRC", trc),
        (b"gTRC", trc),
        (b"bTRC", trc),
        (b"vcgt", vcgt(black, white, gamma)),
    ]
    offset = 128 + 4 + 12 * len(tags)
    table, data = b"", b""
    for sig, body in tags:
        body += bytes(-len(body) % 4)
        table += sig + struct.pack(">II", offset + len(data), len(body))
        data += body
    size = offset + len(data)
    header = (
        struct.pack(">I", size) + b"lcms" + struct.pack(">I", 0x02100000)
        + b"mntrRGB XYZ " + bytes(12) + b"acsp" + b"APPL" + bytes(4)
        + bytes(8) + bytes(8) + bytes(4) + s15(0.9642) + s15(1.0) + s15(0.8249)
        + bytes(4) + bytes(16) + bytes(28)
    )
    assert len(header) == 128
    return header + struct.pack(">I", len(tags)) + table + data


if __name__ == "__main__":
    out = sys.argv[1]
    black = float(sys.argv[2]) if len(sys.argv) > 2 else 16
    white = float(sys.argv[3]) if len(sys.argv) > 3 else 235
    gamma = float(sys.argv[4]) if len(sys.argv) > 4 else 1.0
    with open(out, "wb") as f:
        f.write(profile(black, white, gamma))
