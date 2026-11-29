#!/usr/bin/env python3
"""The project's icon (icon.svg): the title screen's "R4GE" (data/menu/title_logo_r4ge_hd.png,
one of the project's own files) black on the game's yellow, on two lines, R4 above GE (each centred, LINE_GAP apart), as
vector paths: cut down to SIZE pixels wide, its ink's outlines followed along the pixels' edges and simplified
(Douglas-Peucker, TOL px). The R4 icon before it: icon_r4.svg. Needs ffmpeg and numpy.
python3 tools/icon.py"""
import os
import subprocess

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "data/menu/title_logo_r4ge_hd.png")
OUT = os.path.join(ROOT, "icon.svg")
SPLIT = 2942                       # the logo's column between the 4 and the G (the 4 ends at 2889, 106 px before the G: 2889 + 106 / 2)
LINE_GAP = 160                     # between the two lines (the logo's pixels)
SIZE = 600                         # the two lines' width when traced
TOL = 0.9
MIN_AREA = 0.01                    # outlines smaller than this share of the R4's box (the TM) left out
VIEW = 128
MARGIN = 8                         # the R4's margin in the icon
YELLOW = "#ffbd00"                 # TitleScreen.YELLOW
INK = "#050200"                    # TitleScreen.INK


def main() -> None:
    w, h = map(int, subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "stream=width,height",
            "-of", "csv=p=0", SRC]).decode().strip().split(","))
    raw = subprocess.check_output(["ffmpeg", "-loglevel", "error", "-i", SRC, "-f", "rawvideo", "-pix_fmt", "ya8", "-"])
    a = np.frombuffer(raw, np.uint8).reshape(h, w, 2)[:, :, 1]
    # the two lines, each cut to its ink's columns, R4 above GE, centred
    lines = []
    for part in (a[:, :SPLIT], a[:, SPLIT:]):
        cols = np.nonzero(part.max(0) > 127)[0]
        lines.append(part[:, cols[0]:cols[-1] + 1])
    lw = max(ln.shape[1] for ln in lines)
    stack = np.zeros((2 * h + LINE_GAP, lw), np.uint8)
    for i, ln in enumerate(lines):
        x0 = (lw - ln.shape[1]) // 2
        stack[i * (h + LINE_GAP):i * (h + LINE_GAP) + h, x0:x0 + ln.shape[1]] = ln
    th = round(stack.shape[0] * SIZE / lw)
    small = subprocess.run(["ffmpeg", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "gray", "-s",
            "%dx%d" % (lw, stack.shape[0]), "-i", "-", "-vf", "scale=%d:%d:flags=area" % (SIZE, th), "-f", "rawvideo",
            "-pix_fmt", "gray", "-"], input=stack.tobytes(), capture_output=True, check=True).stdout
    ink = np.frombuffer(small, np.uint8).reshape(th, SIZE) > 127
    loops = [simplify(lp, TOL) for lp in outlines(ink)]
    loops = [lp for lp in loops if abs(area(lp)) >= MIN_AREA * SIZE * th]
    pts = np.concatenate(loops)
    lo, hi = pts.min(0), pts.max(0)
    k = (VIEW - 2 * MARGIN) / (hi - lo).max()
    off = (VIEW - (hi - lo) * k) / 2.0 - lo * k
    d = " ".join("M" + " ".join("%.2f,%.2f" % tuple(p * k + off) for p in lp) + "Z" for lp in loops)
    with open(OUT, "w") as f:
        f.write('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">'
                '<rect width="%d" height="%d" rx="20" fill="%s"/><path fill="%s" d="%s"/></svg>\n'
                % (VIEW, VIEW, VIEW, VIEW, VIEW, VIEW, YELLOW, INK, d))
    print(OUT, len(loops), "outlines", sum(len(lp) for lp in loops), "points")


def outlines(ink: np.ndarray) -> list:
    """The ink's outlines along the pixels' edges, each a closed loop (the ink on its right: holes turn the other
    way, the path's nonzero fill leaves them out)."""
    h, w = ink.shape
    pad = np.pad(ink, 1)
    nxt = {}
    for y, x in zip(*np.nonzero(ink)):
        if not pad[y, x + 1]:
            nxt.setdefault((x, y), []).append((x + 1, y))
        if not pad[y + 1, x + 2]:
            nxt.setdefault((x + 1, y), []).append((x + 1, y + 1))
        if not pad[y + 2, x + 1]:
            nxt.setdefault((x + 1, y + 1), []).append((x, y + 1))
        if not pad[y + 1, x]:
            nxt.setdefault((x, y + 1), []).append((x, y))
    loops = []
    while nxt:
        start = next(iter(nxt))
        lp, p = [], start
        while True:
            lp.append(p)
            ends = nxt[p]
            q = ends.pop()
            if not ends:
                del nxt[p]
            p = q
            if p == start:
                break
        loops.append(np.array(lp, float))
    return loops


def simplify(lp: np.ndarray, tol: float) -> np.ndarray:
    # split the loop at its two farthest points, each half Douglas-Peucker
    far = int(np.argmax(((lp - lp[0]) ** 2).sum(1)))
    a = dp(np.vstack([lp[:far + 1]]), tol)
    b = dp(np.vstack([lp[far:], lp[:1]]), tol)
    return np.vstack([a[:-1], b[:-1]])


def dp(pts: np.ndarray, tol: float) -> np.ndarray:
    if len(pts) < 3:
        return pts
    a, b = pts[0], pts[-1]
    ab = b - a
    n = np.hypot(*ab)
    rel = pts - a
    dist = np.abs(ab[0] * rel[:, 1] - ab[1] * rel[:, 0]) / n if n > 0 else np.hypot(rel[:, 0], rel[:, 1])
    i = int(np.argmax(dist))
    if dist[i] <= tol:
        return np.array([a, b])
    return np.vstack([dp(pts[:i + 1], tol)[:-1], dp(pts[i:], tol)])


def area(lp: np.ndarray) -> float:
    x, y = lp[:, 0], lp[:, 1]
    return 0.5 * float(np.dot(x, np.roll(y, -1)) - np.dot(y, np.roll(x, -1)))


if __name__ == "__main__":
    main()
