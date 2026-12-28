#!/usr/bin/env python3
"""원고의 숫자(단위 붙은 값)가 원본 텍스트에 있는지 대조한다. 원본에 없는 숫자만 장별로 찍는다. 검수용."""
import re, sys
from pathlib import Path
from bs4 import BeautifulSoup
ROOT = Path(__file__).resolve().parent
src = (ROOT / ".build/source/guide.txt").read_text(encoding="utf-8")
norm = lambda t: re.sub(r"[\s,]", "", t).replace("㎜", "mm").replace("～", "~").replace("∼", "~").replace("–", "~").replace("-", "~")
S = norm(src)
UNIT = r"(?:mm|cm|m|㎡|평|%|도|°C|℃|K|kg|일|시간|분|주|개월|년|회|인치|원|만 ?원|A|V|W|배|장|명|겹|T)"
pat = re.compile(r"\d[\d,\.]*(?:\s?[~\-]\s?\d[\d,\.]*)?\s?" + UNIT)
skip = re.compile(r"^(?:[1-9]|1\d|20)(?:장|회|개|명|번)$")
for f in sorted((ROOT / "src/chapters").glob("*.html")):
    soup = BeautifulSoup(f.read_text(encoding="utf-8"), "html.parser")
    for x in soup.select("section.checklist, .msg, figure"): x.decompose()
    text = soup.get_text(" ")
    miss = []
    for m in pat.finditer(text):
        tok = m.group(0); n = norm(tok)
        if skip.match(n) or n in S: continue
        num = re.match(r"[\d\.~]+", n).group(0)
        if len(num) <= 1: continue
        ctx = re.sub(r"\s+", " ", text[max(0, m.start() - 28): m.end() + 14])
        miss.append((tok, num in S, ctx))
    seen = set(); out = []
    for tok, numok, ctx in miss:
        if tok in seen: continue
        seen.add(tok); out.append(f"   {'·' if numok else '✗'} {tok:<14} … {ctx}")
    if out: print(f.stem, len(out)); print("\n".join(out))
