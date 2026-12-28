#!/usr/bin/env python3
"""전자책과 함께 드리는 현장 도구 만들기 (책 원고에서 뽑는다).

  python3 extras/build_extras.py
→ out/반셀프_업체에_보내는_글_모음_v1.txt
→ out/반셀프_공정표_기록_템플릿_v1.xlsx   (만든 뒤 수식 재계산은 xlsx 스킬의 recalc.py 로 확인)
"""
import re, sys
from pathlib import Path
from bs4 import BeautifulSoup, NavigableString
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from openpyxl.formatting.rule import FormulaRule
from openpyxl.worksheet.datavalidation import DataValidation
from openpyxl.utils import get_column_letter as L

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
import build as B  # noqa: E402

OUT = ROOT / "out"
FONT = "맑은 고딕"
INK, RED, SOFT, YEL = "16181D", "C8201A", "F3F4F6", "FFF7CC"
thin = Side(style="thin", color="C9CCD3")
BORDER = Border(left=thin, right=thin, top=thin, bottom=thin)


def soup(cid):
    p = ROOT / "src" / B.fname(cid)
    return BeautifulSoup(p.read_text(encoding="utf-8"), "html.parser") if p.exists() else None


def text_of(node):
    """<u></u> → ____, <br> → 줄바꿈, 배지는 [현장]처럼."""
    out = []
    for x in node.descendants:
        if isinstance(x, NavigableString):
            if x.parent.name == "u" and not x.strip(): continue
            out.append(str(x))
        elif x.name == "br": out.append("\n")
        elif x.name == "u" and not x.get_text(strip=True): out.append("____")
    t = "".join(out)
    t = re.sub(r"[ \t]+", " ", t)
    return re.sub(r" ?\n ?", "\n", t).strip()


def cell_text(td):
    t = td.get_text(" ", strip=True)
    return re.sub(r"\s+", " ", t)


# ---------- 1. 업체에 보내는 글 모음 ----------
def messages():
    lines = ["반셀프 인테리어 현장 체크북 — 업체에 보내는 글 모음", "",
             "쓰는 법", "· ____ 는 빈칸입니다. 내 현장의 값(치수, 날짜, 제품 이름)을 채워 보냅니다.",
             "· 문자나 메신저에 그대로 붙여 넣어 쓰도록 만들었습니다. 보낸 글과 받은 답은 지우지 말고 남겨 둡니다.",
             "· 대괄호 안은 책에서 이 글이 실린 장, 받는 곳, 보내는 때입니다.", "",
             "© SJ DESIGN STUDIO · 구매자 개인 사용. 다시 배포하거나 판매할 수 없습니다.", ""]
    n = 0
    for cid in B.CH:
        s = soup(cid)
        if s is None: continue
        for m in s.select(".msg"):
            n += 1
            lines += ["", "─" * 34, f"[{cid} {B.CH[cid]}] {m.get('data-to', '')} · {m.get('data-when', '')}", ""]
            lines += [text_of(p) for p in m.find_all("p")]
    p = OUT / f"반셀프_업체에_보내는_글_모음_{B.VERSION}.txt"
    p.write_text("\r\n".join("\n".join(lines).split("\n")) + "\r\n", encoding="utf-8-sig")
    return n, p


# ---------- 2. 공정표·기록 엑셀 ----------
def head(ws, row, titles, widths=None, fill=INK):
    for i, t in enumerate(titles, 1):
        c = ws.cell(row=row, column=i, value=t)
        c.font = Font(name=FONT, bold=True, color="FFFFFF", size=10); c.fill = PatternFill("solid", fgColor=fill)
        c.alignment = Alignment(horizontal="center", vertical="center", wrap_text=True); c.border = BORDER
    ws.row_dimensions[row].height = 30
    if widths:
        for i, w in enumerate(widths, 1): ws.column_dimensions[L(i)].width = w


def body(ws, r1, r2, ncol, inputs=()):
    for r in range(r1, r2 + 1):
        for c in range(1, ncol + 1):
            x = ws.cell(row=r, column=c)
            x.font = Font(name=FONT, size=10); x.border = BORDER
            x.alignment = Alignment(vertical="center", wrap_text=True)
            if c in inputs: x.fill = PatternFill("solid", fgColor=YEL)


def title(ws, text, sub):
    ws["A1"] = text; ws["A1"].font = Font(name=FONT, bold=True, size=15)
    ws["A2"] = sub; ws["A2"].font = Font(name=FONT, size=9.5, color="4A4F59")
    ws.row_dimensions[1].height = 26
    ws.sheet_view.showGridLines = False


STAGES = [  # (공정, 책에서 볼 곳, 기다리는 날 참고, 덮이기 전 멈춤)
    ("공사 준비·실측", "01", "공사 신고는 착공 한 달 전부터, 동의서는 일주일 전, 보양은 하루 전까지", ""),
    ("철거", "02", "", "① 철거 전: 남길 것·뜯을 것·묻을 위치 표시"),
    ("설비·방수", "03 · 07", "방수 바른 뒤 하루. 담수 시험 시간은 업체에 물어 적기(하루 이상/24시간/48시간 정도)", "② 방수 전과 뒤: 누수 확인 사진, 담수 시험"),
    ("시스템에어컨 배관 (해당할 때)", "03 · X6", "냉매 배관 누설 검사 24시간. 천장 덮는 날 이틀 전에 시작", ""),
    ("창호", "05", "제작 기간은 발주처에 확인(2~3주 / 약 1주일)", ""),
    ("전기 1차: 배선", "04", "", ""),
    ("목공", "06", "", "③ 천장·벽을 닫기 전: 소방, 에어컨, 전선, 보강"),
    ("필름", "09", "프라이머가 마른 뒤에 붙임(제품 설명서)", ""),
    ("타일", "07", "붙인 뒤 하루, 줄눈 넣은 뒤 하루", "④ 타일 붙이기 전: 매립수전 깊이, 전선 위치, 나누기"),
    ("욕실 도기·수전", "08", "실리콘 친 뒤 하루", ""),
    ("탄성코트·도장", "09", "칠과 칠 사이는 제품의 재도장 시간", ""),
    ("마루", "11", "접착 뒤 하루. 그 뒤 양생은 업체에 물어 적기", "⑤ 바닥 깔기 전: 평탄, 건조, 문 아래 높이"),
    ("도배", "10", "여름 2~3일, 겨울은 일주일 가까이 천천히 말림", "⑥ 도배 전: 조명 구멍 위치와 배선"),
    ("장판 (마루 대신일 때)", "11 · X3", "", ""),
    ("가구", "12", "제작 1~2주(실측 뒤). 상판은 하부장을 놓은 뒤 다시 실측", "⑦ 가구 놓기 전: 가전 모델과 가구 도면 대조"),
    ("조명·전기 마감", "13", "도배가 마른 뒤. 시점은 조명·도배 업체에 함께 확인", ""),
    ("마감 점검·입주", "14", "", "⑧ 잔금·입주 전: 보완 항목 재확인"),
]
NDAY = 70


def schedule(wb):
    ws = wb.active; ws.title = "공정표"
    title(ws, "반셀프 공정표", "노란 칸만 채웁니다. 착공일을 넣고 공정마다 시작일·끝나는 날·기다리는 날 수를 적으면 오른쪽 달력에 색이 칠해집니다. 첫 줄(철거)은 예시이니 덮어쓰세요.")
    from datetime import date
    lab = Font(name=FONT, bold=True, size=10)
    ws["B4"] = "착공일"; ws["B4"].font = lab
    ws["D4"] = date(2027, 3, 2)  # 예시 값
    ws["D4"].number_format = "yyyy-mm-dd"; ws["D4"].fill = PatternFill("solid", fgColor=YEL); ws["D4"].border = BORDER
    ws["D4"].font = Font(name=FONT, bold=True, size=11, color="0000FF"); ws["D4"].alignment = Alignment(horizontal="center")
    ws["E4"] = "← 예시 날짜입니다. 내 착공일로 바꾸세요."; ws["E4"].font = Font(name=FONT, size=9, color="4A4F59")
    ws["B5"] = "달력의 색"; ws["B5"].font = lab
    ws["D5"] = "작업"; ws["D5"].fill = PatternFill("solid", fgColor=INK); ws["D5"].font = Font(name=FONT, color="FFFFFF", size=9, bold=True); ws["D5"].alignment = Alignment(horizontal="center")
    ws["E5"] = "기다리는 날"; ws["E5"].fill = PatternFill("solid", fgColor="F2B544"); ws["E5"].font = Font(name=FONT, size=9, bold=True); ws["E5"].alignment = Alignment(horizontal="center")
    ws["F5"] = "굳고 마르는 시간. ‘기다리는 날 수’에 적은 만큼 칠해집니다."; ws["F5"].font = Font(name=FONT, size=9, color="4A4F59")
    HR = 7
    cols = ["순서", "공정", "책에서\n볼 곳", "업체", "연락처", "시작일", "끝나는 날", "기다리는\n날 수(일)", "기다리는 날 참고\n(책 부록 1. 내 값은 업체에 물어 적기)", "덮이기 전 멈춤\n(통과하고 사진을 남긴 뒤 다음 업체)", "상태", "메모"]
    head(ws, HR, cols, [5, 23, 9, 14, 15, 12, 12, 9, 38, 43, 9, 22])
    r0 = HR + 1
    for i, (nm, ch, wait, stop) in enumerate(STAGES):
        r = r0 + i
        ws.cell(row=r, column=1, value=i + 1); ws.cell(row=r, column=2, value=nm); ws.cell(row=r, column=3, value=ch)
        ws.cell(row=r, column=9, value=wait); ws.cell(row=r, column=10, value=stop)
    r1 = r0 + len(STAGES) + 2  # 빈 줄 3개(추가 공정)
    for r in range(r0 + len(STAGES), r1 + 1): ws.cell(row=r, column=1, value=r - r0 + 1)
    body(ws, r0, r1, len(cols), inputs=(4, 5, 6, 7, 8, 11, 12))
    for r in range(r0, r1 + 1):
        ws.row_dimensions[r].height = 34
        for c in (6, 7): ws.cell(row=r, column=c).number_format = "yyyy-mm-dd"
        for c in (1, 3, 6, 7, 8, 11): ws.cell(row=r, column=c).alignment = Alignment(horizontal="center", vertical="center", wrap_text=True)
        ws.cell(row=r, column=2).font = Font(name=FONT, size=10, bold=True)
        if ws.cell(row=r, column=10).value: ws.cell(row=r, column=10).font = Font(name=FONT, size=10, color=RED, bold=True)
    # 예시 줄: 철거 (r0+1)
    ex = r0 + 1
    ws.cell(row=ex, column=4, value="(예시) ○○철거"); ws.cell(row=ex, column=6, value="=$D$4"); ws.cell(row=ex, column=7, value=f"=F{ex}+1")
    ws.cell(row=ex, column=8, value=0); ws.cell(row=ex, column=11, value="예정"); ws.cell(row=ex, column=12, value="예시 줄입니다. 덮어쓰세요.")
    dv = DataValidation(type="list", formula1='"예정,진행 중,끝남,보완 중"', allow_blank=True); ws.add_data_validation(dv); dv.add(f"K{r0}:K{r1}")
    # 달력
    c0 = len(cols) + 1
    for d in range(NDAY):
        c = c0 + d; col = L(c)
        ws.column_dimensions[col].width = 3.2
        m = ws.cell(row=HR - 1, column=c, value=f"=IF(OR({d}=0,DAY($D$4+{d})=1),MONTH($D$4+{d})&\"월\",\"\")"); m.font = Font(name=FONT, size=8, bold=True)
        h = ws.cell(row=HR, column=c, value=f"=$D$4+{d}"); h.number_format = "d"; h.font = Font(name=FONT, size=8, bold=True, color="FFFFFF")
        h.fill = PatternFill("solid", fgColor=INK); h.alignment = Alignment(horizontal="center", vertical="center"); h.border = BORDER
        for r in range(r0, r1 + 1): ws.cell(row=r, column=c).border = BORDER
    rng = f"{L(c0)}{r0}:{L(c0 + NDAY - 1)}{r1}"; a = L(c0)
    ws.conditional_formatting.add(rng, FormulaRule(formula=[f'AND($F{r0}<>"",$G{r0}<>"",{a}${HR}>=$F{r0},{a}${HR}<=$G{r0})'], fill=PatternFill("solid", bgColor=INK, fgColor=INK), stopIfTrue=True))
    ws.conditional_formatting.add(rng, FormulaRule(formula=[f'AND($G{r0}<>"",N($H{r0})>0,{a}${HR}>$G{r0},{a}${HR}<=$G{r0}+N($H{r0}))'], fill=PatternFill("solid", bgColor="F2B544", fgColor="F2B544"), stopIfTrue=True))
    ws.conditional_formatting.add(rng, FormulaRule(formula=[f"WEEKDAY({a}${HR},2)>5"], fill=PatternFill("solid", bgColor="ECEEF1", fgColor="ECEEF1")))
    ws.freeze_panes = ws.cell(row=r0, column=3)
    n = r1 + 2
    notes = ["읽는 법",
             "· 순서는 현장에서 흔히 쓰는 순서(철거 → 설비·창호·전기 → 목공 → 필름 → 타일 → 욕실 → 탄성코트 → 마루 → 도배 → 가구 → 조명)입니다. 내 현장에서 순서가 달라지는 곳은 책 ‘공사 전체 지도’의 ‘순서가 갈리는 곳’ 표를 보고 줄을 옮기세요.",
             "· ‘기다리는 날 참고’는 책 부록 1에서 옮긴 값입니다. 제품 설명서와 업체의 답이 먼저입니다. 정한 날 수를 ‘기다리는 날 수’에 숫자로 적으면 달력에 주황색으로 표시됩니다.",
             "· 빨간 글자의 멈춤 ①~⑧은 지나면 뜯어야 고칠 수 있는 자리입니다. 통과 기준과 남길 사진은 책의 해당 장에 있습니다.",
             "· 달력은 착공일부터 70일입니다. 회색 칸은 토·일요일입니다. 관리사무소가 정한 공사 가능 요일과 소음 작업 가능일을 따로 확인하세요."]
    for i, t in enumerate(notes):
        c = ws.cell(row=n + i, column=2, value=t); c.font = Font(name=FONT, size=9.5, bold=(i == 0), color="16181D" if i == 0 else "4A4F59")
    ws.cell(row=n + len(notes) + 1, column=2, value="© SJ DESIGN STUDIO · 「반셀프 인테리어 현장 체크북」 구매자 개인 사용").font = Font(name=FONT, size=8.5, color="7B808A")
    ws.page_setup.orientation = "landscape"; ws.page_setup.fitToWidth = 1; ws.page_setup.fitToHeight = 0
    ws.sheet_properties.pageSetUpPr.fitToPage = True


def simple(wb, name, sub, cols, widths, rows=25, example=None, inputs=None, money=(), dates=(), total_cols=(), lists=None):
    ws = wb.create_sheet(name)
    title(ws, name, sub)
    HR = 4; head(ws, HR, cols, widths)
    r0, r1 = HR + 1, HR + rows
    body(ws, r0, r1, len(cols), inputs=inputs if inputs is not None else range(1, len(cols) + 1))
    for r in range(r0, r1 + 1):
        ws.row_dimensions[r].height = 30
        for c in money: ws.cell(row=r, column=c).number_format = '#,##0;[Red]-#,##0;"-"'
        for c in dates: ws.cell(row=r, column=c).number_format = "yyyy-mm-dd"; ws.cell(row=r, column=c).alignment = Alignment(horizontal="center", vertical="center")
    if example:
        for c, v in enumerate(example, 1):
            if v is not None: ws.cell(row=r0, column=c, value=v)
    if total_cols:
        t = r1 + 1
        ws.cell(row=t, column=1, value="합계").font = Font(name=FONT, bold=True, size=10)
        for c in range(1, len(cols) + 1):
            x = ws.cell(row=t, column=c); x.border = BORDER; x.fill = PatternFill("solid", fgColor=SOFT)
        for c in total_cols:
            x = ws.cell(row=t, column=c, value=f"=SUM({L(c)}{r0}:{L(c)}{r1})"); x.number_format = '#,##0;[Red]-#,##0;"-"'; x.font = Font(name=FONT, bold=True, size=10)
    for col, opts in (lists or {}).items():
        dv = DataValidation(type="list", formula1='"' + ",".join(opts) + '"', allow_blank=True); ws.add_data_validation(dv); dv.add(f"{L(col)}{r0}:{L(col)}{r1}")
    ws.freeze_panes = ws.cell(row=r0, column=2)
    ws.page_setup.orientation = "landscape"; ws.page_setup.fitToWidth = 1; ws.page_setup.fitToHeight = 0
    ws.sheet_properties.pageSetUpPr.fitToPage = True
    return ws, r0, r1


def workbook():
    from datetime import date
    wb = Workbook()
    schedule(wb)
    proc = [s[0] for s in STAGES]
    ws, r0, r1 = simple(wb, "업체·계약", "공정마다 계약한 내용을 한 줄에 적습니다. 금액 칸은 숫자만 넣으면 아래에 합계가 나옵니다. 첫 줄은 예시이니 덮어쓰세요.",
        ["공정", "업체", "담당자", "연락처", "계약일", "계약 금액", "계약금", "중도금", "잔금", "치른 금액\n합계", "남은 금액", "잔금 조건\n(무엇을 확인한 뒤 치르나)", "공사 범위\n(글로 받은 것)", "하자 보수 기간", "하자 접수 방법", "메모"],
        [18, 14, 10, 15, 12, 13, 12, 12, 12, 13, 13, 26, 28, 14, 18, 22], rows=20,
        example=["(예시) 타일", "○○타일", "김○○", "010-0000-0000", date(2027, 2, 10), 3200000, 320000, 0, 0, None, None, "담수 시험 통과, 줄눈 뒤 하루 지나 들뜸 확인 후", "욕실 2곳 벽·바닥, 현관 바닥. 자재 포함 여부 글로 확인", "업체에 물어 적기", "문자 + 사진", "예시 줄입니다. 덮어쓰세요."],
        inputs=[1, 2, 3, 4, 5, 6, 7, 8, 9, 12, 13, 14, 15, 16], money=(6, 7, 8, 9, 10, 11), dates=(5,), total_cols=(6, 7, 8, 9, 10, 11))
    for r in range(r0, r1 + 1):
        ws.cell(row=r, column=10, value=f'=IF(F{r}="","",SUM(G{r}:I{r}))'); ws.cell(row=r, column=11, value=f'=IF(F{r}="","",F{r}-SUM(G{r}:I{r}))')
    simple(wb, "변경 기록", "현장에서 나온 추가·변경은 금액과 일정을 확인한 뒤 글로 주고받고 여기에 한 줄씩 남깁니다. 첫 줄은 예시입니다.",
        ["날짜", "공정", "무엇이 바뀌었나", "누가 먼저 말했나", "금액 변동\n(늘면 +, 줄면 −)", "일정 변동\n(일)", "글로 남긴 곳\n(문자·메신저)", "양쪽 확인", "메모"],
        [12, 16, 40, 14, 15, 10, 22, 10, 26], rows=30,
        example=[date(2027, 3, 9), "(예시) 전기", "주방 콘센트 1곳 추가(바닥 마감면에서 1,100)", "나", 50000, 0, "3/9 문자", "예", "예시 줄입니다. 덮어쓰세요."],
        money=(5,), dates=(1,), total_cols=(5, 6), lists={8: ["예", "아직"]})
    simple(wb, "보완 요청", "점검에서 나온 보완은 사진과 함께 글로 요청하고, 약속한 날과 다시 확인한 날을 적습니다. 첫 줄은 예시입니다.",
        ["발견한 날", "공정", "위치", "증상", "사진 파일·폴더", "요청한 날", "업체의 답", "고치기로 한 날", "다시 확인한 날", "결과", "메모"],
        [12, 14, 16, 34, 20, 12, 26, 13, 13, 10, 22], rows=40,
        example=[date(2027, 4, 20), "(예시) 도배", "안방 창 옆 벽", "이음선이 2곳 벌어짐(마른 뒤 확인)", "10_도배/보완", date(2027, 4, 20), "4/23 방문해 보수", date(2027, 4, 23), None, "대기", "예시 줄입니다. 덮어쓰세요."],
        dates=(1, 6, 8, 9), lists={10: ["대기", "통과", "다시 보완"]})
    # 사진 목록 (책의 '남길 사진'에서)
    ws = wb.create_sheet("사진 목록")
    title(ws, "사진 목록", "책의 ‘다음 업체에 넘기기’에 적힌 남길 사진과 치수입니다. 숨는 것은 넓게 한 장, 가까이 한 장, 줄자를 대고 한 장. 찍은 뒤 ‘찍음’에 표시하고 폴더 이름을 적습니다.")
    head(ws, 4, ["공정", "남길 사진·치수", "찍음", "파일·폴더", "메모"], [22, 70, 8, 24, 24])
    r = 5
    for cid in B.CH:
        s = soup(cid)
        if s is None: continue
        for li in s.select("ul.photos li"):
            ws.cell(row=r, column=1, value=f"{cid} {B.CH[cid]}"); ws.cell(row=r, column=2, value=text_of(li)); r += 1
    body(ws, 5, max(r - 1, 5), 5, inputs=(3, 4, 5))
    dv = DataValidation(type="list", formula1='"찍음,해당 없음"', allow_blank=True); ws.add_data_validation(dv); dv.add(f"C5:C{max(r - 1, 5)}")
    ws.freeze_panes = "B5"; nphoto = r - 5
    # 기다리는 날 (부록 1)
    ws = wb.create_sheet("기다리는 날")
    title(ws, "기다리는 날", "책 부록 1을 옮긴 참고표입니다. 대괄호는 숫자의 출처입니다. 제품 설명서와 업체의 답이 먼저이고, 정한 값을 ‘내 현장 값’에 적습니다.")
    head(ws, 4, ["구분", "무엇", "기다리는 시간·기한", "조건", "출처", "실린 장", "내 현장 값"], [18, 24, 22, 60, 10, 10, 18])
    w = BeautifulSoup((ROOT / "src/back/wait.html").read_text(encoding="utf-8"), "html.parser")
    r = 5
    for h2, tb in zip(w.select("h2")[:2], w.select("table.t")[:2]):
        for tr in tb.select("tbody tr"):
            td = [cell_text(x) for x in tr.find_all("td")]
            for c, v in enumerate([h2.get_text(strip=True)[3:]] + td, 1): ws.cell(row=r, column=c, value=v)
            r += 1
    body(ws, 5, r - 1, 7, inputs=(7,))
    ws.freeze_panes = "C5"
    for s in wb.worksheets:
        for row in s.iter_rows():
            for c in row:
                if c.value is not None and not c.font.name == FONT: c.font = Font(name=FONT, size=c.font.size or 10, bold=c.font.bold, color=c.font.color)
    p = OUT / f"반셀프_공정표_기록_템플릿_{B.VERSION}.xlsx"
    wb.save(p)
    return nphoto, p


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    n, p = messages(); print(f"요청 글 {n}개 → {p.name}")
    k, q = workbook(); print(f"사진 목록 {k}줄 → {q.name}")
