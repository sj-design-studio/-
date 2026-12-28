#!/usr/bin/env python3
"""조립 전 단위 PDF(.build/pdf)에서 쪽마다 내용이 차지한 높이 비율을 잰다. 빈 곳이 큰 쪽을 찾는 검수용."""
import json, sys
from pathlib import Path
import pymupdf as fitz
ROOT = Path(__file__).resolve().parent
P = json.loads((ROOT / ".build/pages.json").read_text())
tot = used = 0; low = []; img = 0.0
for uid, start in P["pages"].items():
    d = fitz.open(ROOT / ".build/pdf" / f"{uid}.pdf")
    for i, pg in enumerate(d):
        H = pg.rect.height; top, bot = 22 * 72 / 25.4, H - 19 * 72 / 25.4
        ys = [b[3] for b in pg.get_text("blocks")] + [x["rect"].y1 for x in pg.get_drawings()] + [pg.get_image_bbox(im).y1 for im in pg.get_images(full=True)]
        y = max([v for v in ys if v <= bot + 2] or [top])
        f = max(0, min(1, (y - top) / (bot - top)))
        tot += 1; used += f
        W = pg.rect.width - 34 * 72 / 25.4
        img += sum(abs(pg.get_image_bbox(im)) for im in pg.get_images(full=True)) / (W * (bot - top))
        last = i == len(d) - 1
        if f < 0.55 and uid not in ("cover",) and not uid.startswith("P"): low.append((uid, start + i, round(f, 2), "끝쪽" if last else "중간"))
print(f"쪽 {tot} · 평균 채움 {used / tot:.0%} · 아래 빈 비율 {1 - used / tot:.0%} · 그림 면적 {img / tot:.0%} · 합 {1 - used / tot + img / tot:.0%}")
for x in low: print(*x)
