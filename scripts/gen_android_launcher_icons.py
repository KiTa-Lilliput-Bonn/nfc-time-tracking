#!/usr/bin/env python3
"""
Erzeugt android/app/src/main/res/mipmap-*/ic_launcher.png
mit derselben Kreisring-Geometrie wie nfc-time-tracking-server/web/public/app-icon.svg
bzw. scripts/gen-tray-ico.py (#42b883, Ring analog r≈14, Strichstärke 2 im 32×32-Raster).
"""
from __future__ import annotations

import math
import struct
import zlib
from pathlib import Path

# RGB wie im Server-app-icon.svg
R, G, B = 0x42, 0xB8, 0x83


def ring_rgba(x: float, y: float, size: int) -> tuple[int, int, int, int]:
    cx = (size - 1) * 0.5
    cy = (size - 1) * 0.5
    d = math.hypot(x - cx, y - cy)
    scale = size / 32.0
    r_inner = 13.0 * scale
    r_outer = 15.0 * scale
    if r_inner <= d <= r_outer:
        return R, G, B, 255
    return 255, 255, 255, 255


def png_rgba(path: Path, size: int) -> None:
    rows: list[bytes] = []
    for y in range(size):
        line = bytearray()
        for x in range(size):
            r, g, b, a = ring_rgba(x + 0.5, y + 0.5, size)
            line.extend((r, g, b, a))
        rows.append(bytes(line))

    raw = b"".join(b"\x00" + row for row in rows)

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    idat = zlib.compress(raw, 9)
    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", idat)
        + chunk(b"IEND", b"")
    )
    path.write_bytes(png)


def main() -> None:
    root = Path(__file__).resolve().parents[1]
    res = root / "android" / "app" / "src" / "main" / "res"
    mapping = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, px in mapping.items():
        out = res / folder / "ic_launcher.png"
        png_rgba(out, px)
        print(f"wrote {out} ({px}×{px})")


if __name__ == "__main__":
    main()
