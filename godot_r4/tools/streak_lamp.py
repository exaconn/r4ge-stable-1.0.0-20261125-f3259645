#!/usr/bin/env python3
"""The lamps of the menus' light streaks (GlowLayer): the game's own picture, the 8-bit TIM of R4.BIN loaded at VRAM
352, 112 (64 x 48 pixels) with its palette at 896, 506 (found by those, the first of its two copies), the texture page
0xa5 / clut 0x7eb8 of the menu backdrop's streaks (FUN_8005456c: its u 0x40 + 16 n, v 0x70..0xa0): four lamps 16 x 48
side by side, a bright core growing from the first to the last in a soft grey glow, drawn by the game tinted with the
streak's colour and added (semi-transparency mode 1). Written as data/menu/streak_lamp.png (RGB, grey, opaque).
Needs ffmpeg.
python3 tools/streak_lamp.py <lab: the folder with extract/disc/R4.BIN>"""
import os
import struct
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "data/menu/streak_lamp.png")
CLUT = (896, 506)
IMAGE = (352, 112, 32, 48)          # x, y (16-bit units), width (16-bit units: 64 pixels of 8 bits), height


def find(d: bytes) -> int:
    pos = 0
    while True:
        pos = d.find(b"\x10\x00\x00\x00\x09\x00\x00\x00", pos)
        if pos < 0:
            raise SystemExit("the streaks' TIM was not found")
        ln, cx, cy = struct.unpack_from("<IHH", d, pos + 8)
        img = struct.unpack_from("<4H", d, pos + 8 + ln + 4)
        if (cx, cy) == CLUT and img == IMAGE:
            return pos
        pos += 4


def main() -> None:
    d = open(os.path.join(sys.argv[1], "extract/disc/R4.BIN"), "rb").read()
    pos = find(d)
    o = pos + 8
    ln, _, _, cw, ch = struct.unpack_from("<IHHHH", d, o)
    pal = struct.unpack_from("<%dH" % (cw * ch), d, o + 12)
    o += ln
    _, _, _, iw, ih = struct.unpack_from("<IHHHH", d, o)
    w, h = iw * 2, ih
    rgb = bytearray()
    for b in d[o + 12:o + 12 + w * h]:
        c = pal[b]
        rgb += bytes([(c & 31) * 255 // 31, (c >> 5 & 31) * 255 // 31, (c >> 10 & 31) * 255 // 31])
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "%dx%d" % (w, h),
            "-i", "-", OUT], input=bytes(rgb), check=True)
    print(OUT, w, h, "(R4.BIN offset %d)" % pos)


if __name__ == "__main__":
    main()
