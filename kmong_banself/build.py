#!/usr/bin/env python3
"""반셀프 인테리어 현장 체크북 빌드.

  python3 build.py            전체 빌드 → out/
  python3 build.py ch01 x1    지정한 원고만 미리보기 → .build/preview/
필요: python(pymupdf, beautifulsoup4, fonttools), node(playwright), Pretendard 글꼴 설치.
원고 규칙은 src/STYLE.md.
"""
import json, os, re, subprocess, sys, unicodedata
from pathlib import Path
import pymupdf as fitz
from bs4 import BeautifulSoup

ROOT = Path(__file__).resolve().parent
SRC, OUT, TMP = ROOT / "src", ROOT / "out", ROOT / ".build"
BOOK = "반셀프 인테리어 현장 체크북"
VERSION = "v1"
FONT_DIR = Path(os.environ.get("PRETENDARD_DIR", str(Path.home() / ".fonts")))
F_REG, F_BOLD = FONT_DIR / "Pretendard-Regular.otf", FONT_DIR / "Pretendard-Bold.otf"

CH = {  # id → (제목, 원고 파일)
    "01": "공사 준비와 실측", "02": "철거", "03": "설비", "04": "전기 1차: 배선과 위치", "05": "창호", "06": "목공",
    "07": "방수·타일", "08": "욕실 도기·수전", "09": "필름·도장", "10": "도배", "11": "바닥: 마루·장판",
    "12": "가구: 주방·수납·중문", "13": "조명·전기 마감", "14": "마감 점검과 입주",
    "X1": "매립수전: 타일 마감면이 깊이를 정한다", "X2": "욕실 거울 조명선: 타일보다 먼저", "X3": "바닥 마감 두께와 문 아래 틈",
    "X4": "가전 모델이 가구·전기·설비를 정한다", "X5": "조명 위치와 도배 순서", "X6": "천장을 닫기 전: 소방·에어컨·전기·목공",
    "X7": "젠다이와 배관: 묻을 것인가 드러낼 것인가",
}
REF_LABEL = {"00": "공사 전체 지도", "A1": "부록 1 기다리는 시간", "A2": "부록 2 용어", "IDX": "증상별 찾아보기", "HOW": "이 책을 쓰는 법"}
REF_LABEL.update({k: f"{k} {v}" for k, v in CH.items()})

PARTS = [
    dict(id="P1", no="PART 1", title="준비", lead="공사는 치수와 기준선에서 시작합니다. 여기서 틀린 값은 모든 공정이 물려받습니다. 철거가 시작되면 되돌릴 수 없으므로, 이 파트의 끝에 첫 번째 멈춤이 있습니다.", ch=["01", "02"]),
    dict(id="P2", no="PART 2", title="숨는 공정", lead="배관, 배선, 창틀 둘레, 벽과 천장 속은 마감이 덮으면 다시 볼 수 없습니다. 이 파트의 일은 하나입니다. 덮이기 전에 보고, 재고, 찍어 두는 것.", ch=["03", "04", "05", "06"]),
    dict(id="P3", no="PART 3", title="마감", lead="눈에 보이는 면을 만드는 공정입니다. 바탕이 고르지 않으면 얇은 마감이 그대로 보여 주고, 덜 마른 위에 올린 마감은 들뜹니다. 기다리는 날을 지우지 않는 것이 이 파트의 중심입니다.", ch=["07", "08", "09", "10", "11", "12", "13", "14"]),
    dict(id="P4", no="PART 4", title="공정이 만나는 지점", lead="반셀프에서 가장 자주 틀어지는 곳은 한 업체의 솜씨가 아니라 두 업체 사이입니다. 턴키 공사에서는 현장 관리자가 이 사이를 맞춥니다. 반셀프에서는 집주인이 합니다. 재시공이 실제로 있었던 일곱 자리를 따로 묶었습니다.", ch=["X1", "X2", "X3", "X4", "X5", "X6", "X7"]),
]


def fname(cid):
    return f"chapters/{'ch' + cid if cid[0].isdigit() else cid.lower()}.html"


def plan():
    """책의 순서. unit: id, kind, title(머리말에 찍힐 제목), src."""
    u = [dict(id="cover", kind="cover", title=None, src="front/cover.html"),
         dict(id="notice", kind="front", title="일러두기", src="front/notice.html"),
         dict(id="toc", kind="toc", title="목차"),
         dict(id="HOW", kind="front", title="이 책을 쓰는 법", src="front/howto.html"),
         dict(id="00", kind="front", title="공사 전체 지도", src="front/map.html")]
    for p in PARTS:
        u.append(dict(id=p["id"], kind="part", title=f"{p['no']} · {p['title']}", part=p))
        for c in p["ch"]:
            u.append(dict(id=c, kind="chapter", title=f"{c} {CH[c]}", src=fname(c)))
            if c[0].isdigit():
                u.append(dict(id=c + "c", kind="checklist", title=f"{c} {CH[c]} · 체크리스트", src=fname(c)))
    u += [dict(id="A1", kind="front", title="부록 1 기다리는 시간", src="back/wait.html"),
          dict(id="A2", kind="front", title="부록 2 용어", src="back/glossary.html"),
          dict(id="IDX", kind="index", title="증상별 찾아보기"),
          dict(id="end", kind="front", title="저작권 안내", src="back/end.html")]
    return u


def soup_of(path):
    return BeautifulSoup((SRC / path).read_text(encoding="utf-8"), "html.parser")


def wrap(body, cls=""):
    return f"""<!doctype html><html lang="ko"><head><meta charset="utf-8">
<link rel="stylesheet" href="file://{SRC / 'style.css'}"></head><body class="{cls}">{body}</body></html>"""


def process(unit, pages, warn):
    """원고 조각 → 완성 HTML. 그림 번호, 다른 장 참조, 쪽 번호를 채운다."""
    s = soup_of(unit["src"])
    if unit["kind"] == "checklist":
        node = s.select_one("section.checklist")
        if node is None:
            warn.append(f"{unit['id']}: 체크리스트 없음"); return wrap("")
        for x in node.select("u"):
            if not x.get_text(strip=True): x.string = "\u2003\u2003"
        memo = s.new_tag("div"); memo["class"] = "cl-memo"
        cap = s.new_tag("b"); cap.string = "보완할 것 · 메모"; memo.append(cap)
        for _ in range(16): memo.append(s.new_tag("i"))
        node.append(memo)
        return wrap(str(node).replace("□", "<span class=\"cb\"></span>"))
    for x in s.select("section.checklist"): x.decompose()
    figs = json.loads((SRC / "figs/manifest.json").read_text(encoding="utf-8"))
    known = {f["id"] for f in figs}
    no = unit["id"]
    label, k = {}, 0
    for f in s.select("figure.fig[data-fig]"):
        fid = f["data-fig"]; k += 1
        label[fid] = f"그림 {no}-{k}"
        if fid not in known: warn.append(f"{unit['id']}: 없는 그림 {fid}"); continue
        cap = f.find("figcaption")
        if cap is None:
            cap = s.new_tag("figcaption"); f.insert(0, cap)
        tag = s.new_tag("span", attrs={"class": "fn"}); tag.string = label[fid]
        cap.insert(0, tag)
        img = s.new_tag("img", src=f"file://{SRC / 'figs' / ('fig-' + fid + '.png')}", alt=cap.get_text(" ", strip=True))
        cap.insert_after(img)
    for a in s.select("a.figref"):
        a.string = label.get(a.get("data-fig"), "그림")
        if a.get("data-fig") not in label: warn.append(f"{unit['id']}: figref {a.get('data-fig')} 대상 없음")
    for a in s.select("a.xref"):
        ref = a.get("data-ref", "")
        if ref not in REF_LABEL: warn.append(f"{unit['id']}: 모르는 참조 {ref}"); continue
        a.clear(); a.append(REF_LABEL[ref] + " ")
        pg = s.new_tag("span", attrs={"class": "pg"}); pg.string = f"(p.{pages.get(ref, 0):d})" if pages else "(p.000)"
        a.append(pg)
    for x in s.select("u"):
        if not x.get_text(strip=True): x.string = "\u2003\u2003"
    return wrap(str(s))


def part_html(p, pages, meta):
    rows = "".join(f"<tr><td>{c}</td><td><b>{CH[c]}</b><br>{meta.get(c, {}).get('oneline', '')}</td><td style='width:42pt;text-align:right'>p.{pages.get(c, 0)}</td></tr>" for c in p["ch"])
    return wrap(f"<section class='part'><div class='pno'>{p['no']}</div><h1>{p['title']}</h1><p class='lead'>{p['lead']}</p><table class='t plain'><tbody>{rows}</tbody></table></section>")


def toc_html(units, pages, meta):
    h = ["<section class='front toc'><h2>목차</h2>"]
    def row(no, title, pg, ds="", cl=""):
        d = f"<div class='ds'><span>{ds}</span><em>{cl}</em></div>" if ds or cl else ""
        return f"<div class='tr'><span class='no'>{no}</span><span class='tt'><span>{title}</span></span><span class='pg'>{pg}</span>{d}</div>"
    h.append(row("", "이 책을 쓰는 법", pages.get("HOW", 0)))
    h.append(row("", "공사 전체 지도: 순서, 여덟 번의 멈춤, 다섯 가지 원칙", pages.get("00", 0)))
    for p in PARTS:
        h.append(f"<div class='tp'>{p['no']} · {p['title']}</div>")
        for c in p["ch"]:
            cl = f"체크리스트 p.{pages.get(c + 'c', 0)}" if c[0].isdigit() else ""
            h.append(row(c, CH[c], pages.get(c, 0), meta.get(c, {}).get("oneline", ""), cl))
    h.append("<div class='tp'>부록</div>")
    h.append(row("", "부록 1. 기다리는 시간", pages.get("A1", 0)))
    h.append(row("", "부록 2. 용어", pages.get("A2", 0)))
    h.append(row("", "증상별 찾아보기", pages.get("IDX", 0)))
    h.append("</section>")
    return wrap("".join(h))


CHO = "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"
MERGE = {"ㄲ": "ㄱ", "ㄸ": "ㄷ", "ㅃ": "ㅂ", "ㅆ": "ㅅ", "ㅉ": "ㅈ"}


def initial(t):
    c = t.lstrip("“\"'(‘")[0]
    if "가" <= c <= "힣":
        i = CHO[(ord(c) - 0xAC00) // 588]; return MERGE.get(i, i)
    return "A-Z·숫자"


def index_html(entries):
    strip = lambda t: t.lstrip("“\"'(‘ ")
    entries = sorted(entries, key=lambda e: (initial(e[0]) != "A-Z·숫자", strip(e[0])))
    h = ["<section class='front index'><h1>증상별 찾아보기</h1><p class='lead'>현장에서 보이는 증상으로 찾습니다. 괄호는 그 내용이 실린 장입니다.</p><div class='cols'>"]
    cur = None
    for text, cid, pg in entries:
        ini = initial(text)
        if ini != cur:
            cur = ini; h.append(f"<h3>{ini}</h3>")
        h.append(f"<div class='ir'><span>{text} <em>({cid})</em></span><b>{pg}</b></div>")
    h.append("</div></section>")
    return wrap("".join(h))


def render(jobs):
    jf = TMP / f"jobs-{os.getpid()}.json"; jf.write_text(json.dumps(jobs), encoding="utf-8")
    subprocess.run(["node", str(ROOT / "render.js"), str(jf)], check=True)


def collect_meta():
    meta, sym = {}, []
    for cid in CH:
        p = SRC / fname(cid)
        if not p.exists(): continue
        s = BeautifulSoup(p.read_text(encoding="utf-8"), "html.parser")
        sec = s.select_one("section.chapter, section.xchapter")
        meta[cid] = dict(oneline=(sec.get("data-oneline", "") if sec else ""))
        for tr in s.select("table.symptom tbody tr"):
            td = tr.find("td")
            if td: sym.append((re.sub(r"\s+", " ", td.get_text(" ", strip=True)), cid))
        for h4 in s.select(".case > h4"):
            sym.append((re.sub(r"\s+", " ", h4.get_text(" ", strip=True)), cid))
    return meta, sym


def find_page(pdf, needle, start):
    """증상 문구가 실린 쪽(그 장에서 마지막으로 나오는 쪽). 못 찾으면 장의 첫 쪽."""
    norm = lambda t: re.sub(r"[“”\"'‘’\s]", "", t)
    key, last = norm(needle)[:9], 0
    with fitz.open(pdf) as d:
        for i, pg in enumerate(d):
            if key and key in norm(pg.get_text()): last = i
    return start + last


def build_units(units, pages, meta, sym_pages, warn):
    jobs = []
    for u in units:
        html_p, pdf_p = TMP / "html" / f"{u['id']}.html", TMP / "pdf" / f"{u['id']}.pdf"
        if u["kind"] == "toc": html = toc_html(units, pages, meta)
        elif u["kind"] == "part": html = part_html(u["part"], pages, meta)
        elif u["kind"] == "index": html = index_html(sym_pages)
        else:
            if not (SRC / u["src"]).exists():
                warn.append(f"{u['id']}: 원고 없음 {u['src']}"); html = wrap(f"<section class='front'><h1>{u['title']}</h1><p>(원고 없음)</p></section>")
            else: html = process(u, pages, warn)
        html_p.write_text(html, encoding="utf-8")
        jobs.append(dict(html=str(html_p), pdf=str(pdf_p)))
    render(jobs)
    counts = {}
    for u in units:
        with fitz.open(TMP / "pdf" / f"{u['id']}.pdf") as d: counts[u["id"]] = len(d)
    return counts


def starts(units, counts):
    pages, n = {}, 1
    for u in units:
        pages[u["id"]] = n; n += counts[u["id"]]
    return pages, n - 1


def stamp(doc, spans, wm=True):
    """spans: [(first, last, title, kind)] 1-based. 머리말, 쪽 번호, 워터마크를 찍는다."""
    reg, bold = fitz.Font(fontfile=str(F_REG)), fitz.Font(fontfile=str(F_BOLD))
    gray, ink = (0.48, 0.5, 0.54), (0.086, 0.094, 0.114)
    for first, last, title, kind in spans:
        for n in range(first, last + 1):
            pg = doc[n - 1]; W, H = pg.rect.width, pg.rect.height; L, R = 17 * 72 / 25.4, W - 17 * 72 / 25.4
            if kind == "cover": continue
            pg.insert_font(fontname="pre", fontfile=str(F_REG)); pg.insert_font(fontname="preb", fontfile=str(F_BOLD))
            if wm:
                txt, fs = "SJ DESIGN STUDIO", 46
                tw = bold.text_length(txt, fs); c = fitz.Point(W / 2, H / 2)
                pg.insert_text(fitz.Point(c.x - tw / 2, c.y + fs / 3), txt, fontname="preb", fontsize=fs, color=(0.2, 0.2, 0.25), fill_opacity=0.035, morph=(c, fitz.Matrix(-32)), overlay=False)
            if kind != "part":
                y = 13.2 * 72 / 25.4
                pg.insert_text(fitz.Point(L, y), BOOK, fontname="pre", fontsize=7.6, color=gray)
                if title:
                    pg.insert_text(fitz.Point(R - bold.text_length(title, 7.6), y), title, fontname="preb", fontsize=7.6, color=ink)
                pg.draw_line(fitz.Point(L, y + 4.2), fitz.Point(R, y + 4.2), color=gray, width=0.5)
            yb = H - 9.5 * 72 / 25.4
            s = str(n)
            pg.insert_text(fitz.Point(W / 2 - bold.text_length(s, 9) / 2, yb), s, fontname="preb", fontsize=9, color=ink)
            pg.insert_text(fitz.Point(L, yb), "© SJ DESIGN STUDIO", fontname="pre", fontsize=6.6, color=gray)
            t2 = "구매자 개인 열람용 · 무단 복제와 배포 금지"
            pg.insert_text(fitz.Point(R - reg.text_length(t2, 6.6), yb), t2, fontname="pre", fontsize=6.6, color=gray)


def save(doc, path, title, lock=True):
    doc.set_metadata(dict(title=title, author="SJ DESIGN STUDIO", subject="반셀프 인테리어 공정별 확인 기준과 체크리스트", creator="SJ DESIGN STUDIO"))
    doc.subset_fonts()
    kw = dict(garbage=4, deflate=True)
    if lock:
        pw = os.environ.get("BOOK_OWNER_PW") or (TMP / "owner_pw.txt").read_text().strip()
        kw.update(encryption=fitz.PDF_ENCRYPT_AES_256, owner_pw=pw, user_pw="",
                  permissions=fitz.PDF_PERM_PRINT | fitz.PDF_PERM_PRINT_HQ | fitz.PDF_PERM_COPY | fitz.PDF_PERM_ACCESSIBILITY)  # 인쇄·복사 허용(요청 글을 옮겨 쓰도록), 편집 금지
    doc.save(path, **kw)


def main():
    for d in (OUT, TMP / "html", TMP / "pdf", TMP / "preview"): d.mkdir(parents=True, exist_ok=True)
    pwf = TMP / "owner_pw.txt"
    if not pwf.exists():
        import secrets; pwf.write_text(secrets.token_urlsafe(12))
    units = plan(); warn = []
    args = sys.argv[1:]
    if args:  # 미리보기
        sel = [u for u in units if any(a.lower() in (fname(u["id"].rstrip("c")).split("/")[-1], u["id"].lower(), u.get("src", "")) or a.lower() == Path(u.get("src", "")).stem for a in args)]
        counts = build_units(sel, {}, collect_meta()[0], [], warn)
        out = fitz.open()
        for u in sel:
            with fitz.open(TMP / "pdf" / f"{u['id']}.pdf") as d: out.insert_pdf(d)
        p = TMP / "preview" / ("_".join(args) + ".pdf"); out.save(p)
        print("preview:", p, counts); print("\n".join("WARN " + w for w in warn)); return
    meta, sym = collect_meta()
    counts = build_units(units, {}, meta, [(t, c, 0) for t, c in sym], warn)
    for it in range(4):
        pages, total = starts(units, counts)
        sym_pages = [(t, c, find_page(TMP / "pdf" / f"{c}.pdf", t, pages[c])) for t, c in sym]
        warn = []
        new = build_units(units, pages, meta, sym_pages, warn)
        if new == counts: break
        counts = new
    pages, total = starts(units, counts)
    # 합치기
    book, spans, toc = fitz.open(), [], []
    for u in units:
        with fitz.open(TMP / "pdf" / f"{u['id']}.pdf") as d: book.insert_pdf(d)
        spans.append((pages[u["id"]], pages[u["id"]] + counts[u["id"]] - 1, u["title"] if u["kind"] not in ("part",) else None, u["kind"]))
        if u["kind"] == "part": toc.append([1, u["title"], pages[u["id"]]])
        elif u["kind"] == "chapter": toc.append([2, u["title"], pages[u["id"]]])
        elif u["kind"] == "checklist": toc.append([3, "체크리스트", pages[u["id"]]])
        elif u["kind"] != "cover": toc.append([1, u["title"], pages[u["id"]]])
    stamp(book, spans)
    book.set_toc(toc)
    name = f"반셀프_인테리어_현장체크북_{VERSION}.pdf"
    save(book, OUT / name, BOOK)
    # 체크리스트 묶음
    cl, cspans = fitz.open(), []
    for u in units:
        if u["kind"] == "checklist":
            if counts[u["id"]] != 1: warn.append(f"{u['id']}: 체크리스트가 {counts[u['id']]}쪽")
            with fitz.open(TMP / "pdf" / f"{u['id']}.pdf") as d: cl.insert_pdf(d)
            cspans.append((len(cl), len(cl), u["title"], "checklist"))
    if len(cl):
        stamp(cl, cspans, wm=False)
        save(cl, OUT / f"반셀프_공정별_체크리스트_인쇄용_{VERSION}.pdf", "반셀프 공정별 체크리스트(인쇄용)")
    (TMP / "pages.json").write_text(json.dumps(dict(pages=pages, counts=counts, total=total), ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"완료: {name} · {total}쪽 · 체크리스트 {len(cl)}쪽")
    body = total - sum(counts[i] for i in ("cover", "toc"))
    print(f"표지·목차 제외 {body}쪽")
    for w in warn: print("WARN", w)


if __name__ == "__main__":
    main()
