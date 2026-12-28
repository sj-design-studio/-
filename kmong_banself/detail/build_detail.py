#!/usr/bin/env python3
"""크몽 등록용 이미지 만들기. 먼저 `python3 build.py` 로 책을 만든 뒤 실행한다.

  python3 detail/build_detail.py

만드는 것 (out/kmong/):
  메인이미지_652x488.png (+ @2x)
  상세페이지/상세_01.png … (가로 652px 기준 @2x = 1304px, 구역별)  + 상세페이지_전체.png
  미리보기/미리보기_1_목차.png … (목차 1 + 본문 4)
"""
import json, re, subprocess, sys
from pathlib import Path
import pymupdf as fitz
from bs4 import BeautifulSoup
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
import build as B  # noqa: E402

D, TMP, OUT = ROOT / "detail", ROOT / ".build" / "detail", ROOT / "out" / "kmong"
AS = TMP / "assets"
BOOK_PDF = ROOT / "out" / f"반셀프_인테리어_현장체크북_{B.VERSION}.pdf"

# 상세페이지·미리보기에 쓸 쪽 (장 id, 그 장 안에서 몇 번째 쪽)
PICK = dict(b1=("07", 0), b2=("07", 3), cl="07c")
PREVIEW = [("toc", 0, "목차"), ("03", 0, "본문_03설비"), ("07", 3, "본문_07방수타일"), ("07c", 0, "체크리스트_07"), ("X2", 0, "본문_X2욕실거울조명선")]
ELEM = dict(ask=("03", "ol.ask"), stop=("07", ".stop-box"), sym=("11", "table.symptom"))
EW = dict(ask=500, stop=500, sym=540)
MSG_FROM = ("07", 0)   # (장, 그 장의 몇 번째 .msg)

PACKAGES = [
    dict(nm="STANDARD", title="전자책", hot=False, items=[
        ("반셀프 인테리어 현장 체크북 PDF", "공정 14개, 공정이 만나는 지점 7곳, 부록, 증상별 찾아보기", False)]),
    dict(nm="DELUXE", title="전자책 + 현장 도구 3종", hot=True, items=[
        ("반셀프 인테리어 현장 체크북 PDF", "", False),
        ("공정별 체크리스트 인쇄용 PDF", "14쪽. 워터마크 없이 체크리스트만 모았습니다", True),
        ("공정표·기록 엑셀", "공정표, 업체·계약, 변경 기록, 보완 요청, 사진 목록 시트", True),
        ("업체에 보내는 글 모음", "휴대폰에서 바로 복사해 쓰는 텍스트 파일", True)]),
    dict(nm="PREMIUM", title="전자책 + 현장 도구 3종 + 공정표 서면 검토", hot=False, items=[
        ("DELUXE 구성 전체", "", False),
        ("내 공정표 서면 검토 1회", "작성한 공정표를 보내 주시면 순서와 기다리는 날, 빠진 확인 항목을 글로 짚어 드립니다", True)]),
]


def pages():
    return json.loads((ROOT / ".build" / "pages.json").read_text(encoding="utf-8"))


def page_png(doc, pno, path, width=1100):
    pg = doc[pno - 1]
    z = width / pg.rect.width
    pg.get_pixmap(matrix=fitz.Matrix(z, z), alpha=False).save(path)


def chapter_soup(cid):
    return BeautifulSoup((ROOT / "src" / B.fname(cid)).read_text(encoding="utf-8"), "html.parser")


def stats():
    asks = msgs = 0
    for cid in B.CH:
        s = chapter_soup(cid)
        asks += len(s.select("ol.ask > li")); msgs += len(s.select(".msg"))
    _, sym = B.collect_meta()
    return asks, msgs, len(sym)


def msg_html(cid, k):
    s = chapter_soup(cid); m = s.select(".msg")[k]
    for u in m.select("u"):
        if not u.get_text(strip=True): u.string = ""
    return m.get("data-to", ""), m.get("data-when", ""), "".join(str(p) for p in m.find_all("p"))


def main():
    for d in (AS, OUT / "상세페이지", OUT / "미리보기"): d.mkdir(parents=True, exist_ok=True)
    P = pages(); pg, total = P["pages"], P["total"]
    meta, _ = B.collect_meta()
    asks, msgs, syms = stats()
    doc = fitz.open(BOOK_PDF)
    page_png(doc, 1, AS / "p-cover.png")
    page_png(doc, pg[PICK["b1"][0]] + PICK["b1"][1], AS / "p-b1.png")
    page_png(doc, pg[PICK["b2"][0]] + PICK["b2"][1], AS / "p-b2.png")
    page_png(doc, pg[PICK["cl"]], AS / "p-cl.png")
    # 체크리스트 쪽은 아래 빈 곳을 잘라 쓴다(바닥글 위에서 내용이 끝나는 줄을 찾는다)
    from PIL import ImageChops
    im = Image.open(AS / "p-cl.png").convert("RGB"); W, H = im.size
    body = im.crop((0, 0, W, int(H * 0.93)))
    box = ImageChops.difference(body, Image.new("RGB", body.size, "white")).point(lambda v: 255 if v > 40 else 0).getbbox()
    im.crop((0, 0, W, min(H, box[3] + int(W * 0.06)))).save(AS / "p-clc.png")
    Image.open(ROOT / "src/figs/fig-나-1.png").save(AS / "fig-map.png")
    # 본문 부품은 책보다 좁은 폭으로 찍어, 휴대폰 화면에서도 글자가 읽히게 한다
    jobs = []
    for name, (cid, sel) in ELEM.items():
        jobs.append(dict(html=str(ROOT / ".build/html" / f"{cid}.html"), png=str(AS / f"e-{name}.png"), width=EW.get(name, 520), scale=2, selector=sel))
    jf = TMP / "jobs-elem.json"; jf.write_text(json.dumps(jobs)); subprocess.run(["node", str(ROOT / "render.js"), str(jf)], check=True)

    cross = "".join(f"<li><i>{c}</i><b>{B.CH[c]}</b><span>{meta.get(c, {}).get('oneline', '')}</span></li>" for c in B.PARTS[3]["ch"])
    toc = []
    for p in B.PARTS:
        toc.append(f"<div class='pt'>{p['no']} · {p['title']}</div>")
        for c in p["ch"]:
            toc.append(f"<div class='row'><i>{c}</i><b>{B.CH[c]}</b><em>p.{pg[c]}</em></div>")
    toc.append("<div class='pt'>부록</div>")
    for k, t in (("A1", "기다리는 시간: 굳고 마르는 날, 미리 잡을 날"), ("A2", "용어 풀이"), ("IDX", "증상별 찾아보기")):
        toc.append(f"<div class='row'><i></i><b>{t}</b><em>p.{pg[k]}</em></div>")
    pk = []
    for p in PACKAGES:
        li = "".join(f"<li class='{'plus' if plus else ''}'>{t}{'<small>' + d + '</small>' if d else ''}</li>" for t, d, plus in p["items"])
        pk.append(f"<div class='{'hot' if p['hot'] else ''}'><div class='nm'>{p['nm']}</div><h3>{p['title']}</h3><ul>{li}</ul></div>")
    to, when, body = msg_html(*MSG_FROM)
    rep = {"TOTAL": str(total), "ASKS": str(asks), "MSGS": str(msgs), "SYMS": str(syms), "CROSS": cross, "TOC": "".join(toc), "PACKAGES": "".join(pk),
           "B1_LABEL": f"{PICK['b1'][0]} {B.CH[PICK['b1'][0]]}", "ASK_LABEL": f"{ELEM['ask'][0]} {B.CH[ELEM['ask'][0]]}",
           "STOP_LABEL": f"{ELEM['stop'][0]} {B.CH[ELEM['stop'][0]]}", "SYM_LABEL": f"{ELEM['sym'][0]} {B.CH[ELEM['sym'][0]]}",
           "CL_LABEL": f"{PICK['cl'][:2]} {B.CH[PICK['cl'][:2]]}", "MSG_TO": to, "MSG_WHEN": when, "MSG_BODY": body,
           "MSG_LABEL": f"{MSG_FROM[0]} {B.CH[MSG_FROM[0]]}"}
    html = (D / "detail.html").read_text(encoding="utf-8")
    for k, v in rep.items(): html = html.replace("{{" + k + "}}", v)
    left = re.findall(r"\{\{\w+\}\}", html)
    if left: print("WARN 채우지 못한 자리:", left)
    (TMP / "detail.html").write_text(html, encoding="utf-8")
    (TMP / "main.html").write_text((D / "main.html").read_text(encoding="utf-8"), encoding="utf-8")

    n = len(BeautifulSoup(html, "html.parser").select("section.s"))
    jobs = [dict(html=str(TMP / "detail.html"), png=str(TMP / f"s{i:02d}.png"), width=652, scale=2, selector=f"#s{i}") for i in range(1, n + 1)]
    jobs.append(dict(html=str(TMP / "main.html"), png=str(OUT / "메인이미지_652x488@2x.png"), width=652, height=488, scale=2, fullPage=False))
    jobs.append(dict(html=str(TMP / "main.html"), png=str(OUT / "메인이미지_652x488.png"), width=652, height=488, scale=1, fullPage=False))
    jf = TMP / "jobs-detail.json"; jf.write_text(json.dumps(jobs)); subprocess.run(["node", str(ROOT / "render.js"), str(jf)], check=True)

    # 구역을 이어 붙여 9장 이하, 장당 세로 3000px(1배 기준) 이하로 묶는다
    for f in (OUT / "상세페이지").glob("*.png"): f.unlink()
    ims = [Image.open(TMP / f"s{i:02d}.png").convert("RGB") for i in range(1, n + 1)]
    LIMIT = 3000 * 2
    groups, cur, h = [], [], 0
    for im in ims:
        if cur and h + im.height > LIMIT: groups.append(cur); cur, h = [], 0
        cur.append(im); h += im.height
    if cur: groups.append(cur)
    for k, g in enumerate(groups, 1):
        sheet = Image.new("RGB", (g[0].width, sum(i.height for i in g)), "#fff"); y = 0
        for i in g: sheet.paste(i, (0, y)); y += i.height
        sheet.save(OUT / "상세페이지" / f"상세_{k:02d}.png", optimize=True)
        sheet.resize((652, round(sheet.height / 2)), Image.LANCZOS).save(OUT / "상세페이지" / f"상세_{k:02d}_652px.jpg", quality=90)
    full = Image.new("RGB", (ims[0].width, sum(i.height for i in ims)), "#fff"); y = 0
    for i in ims: full.paste(i, (0, y)); y += i.height
    full.resize((652, round(full.height / 2)), Image.LANCZOS).save(OUT / "상세페이지_전체_652px.jpg", quality=88)
    print(f"상세페이지: 구역 {n}개 → {len(groups)}장, 전체 세로 {full.height // 2}px(652px 기준)")
    if len(groups) > 9: print("WARN 상세 이미지가 9장을 넘습니다")

    for f in (OUT / "미리보기").glob("*.png"): f.unlink()
    for k, (cid, off, name) in enumerate(PREVIEW, 1):
        page_png(doc, pg[cid] + off, OUT / "미리보기" / f"미리보기_{k}_{name}.png", width=1240)
    print(f"미리보기 {len(PREVIEW)}장 · 질문 {asks} · 요청 글 {msgs} · 증상 {syms} · 전체 {total}쪽")

    # 등록 지시서
    import datetime, zipfile
    nref = nreal = 0
    for cid in B.CH:
        t = (ROOT / "src" / B.fname(cid)).read_text(encoding="utf-8")
        nref += t.count('class="b ref"'); nreal += t.count('class="case real"')
    lines = ["이 책을 쓰는 법 · p.%d" % pg["HOW"], "공사 전체 지도: 순서, 여덟 번의 멈춤, 다섯 가지 원칙 · p.%d" % pg["00"]]
    for p in B.PARTS:
        lines += ["", f"{p['no']}. {p['title']}"]
        for c in p["ch"]:
            cl = f" (체크리스트 p.{pg[c + 'c']})" if c + "c" in pg else ""
            lines.append(f"  {c} {B.CH[c]} · p.{pg[c]}{cl}")
    lines += ["", "부록", f"  부록 1. 기다리는 시간 · p.{pg['A1']}", f"  부록 2. 용어 · p.{pg['A2']}", f"  증상별 찾아보기 · p.{pg['IDX']}"]
    counts = P["counts"]
    brief = (D / "brief.md").read_text(encoding="utf-8")
    fill = {"TODAY": datetime.date.today().isoformat(), "VERSION": B.VERSION, "TOTAL": str(total), "MSGS": str(msgs), "ASKS": str(asks), "SYMS": str(syms),
            "SIZE_BOOK": f"{BOOK_PDF.stat().st_size / 1e6:.1f}", "NDETAIL": f"{len(groups):02d}", "NREF": str(nref), "NREAL": str(nreal),
            "BODY": str(total - counts["cover"] - counts["toc"]), "TOC_TEXT": "\n".join(lines)}
    for k, v in fill.items(): brief = brief.replace("{{" + k + "}}", v)
    left = re.findall(r"\{\{\w+\}\}", brief)
    if left: print("WARN 지시서에 채우지 못한 자리:", left)
    (OUT / "크몽_등록_지시서.md").write_text(brief, encoding="utf-8")
    extras = [ROOT / "out" / f"반셀프_공정별_체크리스트_인쇄용_{B.VERSION}.pdf", ROOT / "out" / f"반셀프_공정표_기록_템플릿_{B.VERSION}.xlsx", ROOT / "out" / f"반셀프_업체에_보내는_글_모음_{B.VERSION}.txt"]
    with zipfile.ZipFile(OUT / "DELUXE_추가파일.zip", "w", zipfile.ZIP_DEFLATED) as z:
        for f in extras:
            if f.exists(): z.write(f, f.name)
            else: print("WARN 추가 파일 없음:", f.name)
    print("지시서와 DELUXE 묶음 완료")


if __name__ == "__main__":
    main()
