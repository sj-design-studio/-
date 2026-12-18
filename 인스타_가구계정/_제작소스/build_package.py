#!/usr/bin/env python3
"""캡션 · 뮤즈 지시문 · 안내문 · 검수 페이지(index.html)를 한 번에 만든다.
실행: python3 build_package.py [검수 페이지 출력 폴더]
카드 이미지는 build_cards.js가 먼저 만들어 둔 것을 쓴다."""
import html
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "2026-12_1차"

POSTS = [
    {
        "key": "a", "dir": "01_가구깊이", "name": "깊이 편", "when": "12월 21일(월) 20:00", "cta": "저장",
        "caption": """가구 깊이는 넣는 물건이 정합니다.

신발장 400, 붙박이장 600, 냉장고장 700 이상.
숫자가 다른 이유는 단순합니다. 신발 한 켤레, 옷걸이에 건 옷, 가전 설치가이드. 안에 들어갈 것의 크기에 문과 여유를 더한 값입니다.

벽은 완전히 수직이 아니어서, 양쪽 끝에는 30mm 필러를 두고 붙입니다.

여기 적은 숫자는 제작 도면에 쓰는 기준이고, 실제 치수는 실측에서 확정합니다. 가전은 제품마다 달라 설치가이드를 먼저 확인합니다.

가구 계획할 때 다시 보시려면 저장해 두세요.

#주문제작가구 #붙박이장 #신발장 #맞춤가구 #SJ디자인스튜디오""",
        "alt": [
            "검은 배경에 신발장 400, 붙박이장 600, 냉장고장 700 이상 깊이를 나란히 그린 단면 도형. 제목: 가구 깊이는 넣는 물건이 정합니다.",
            "신발 다섯 켤레가 선반에 놓인 신발장 단면과 깊이 400 치수선. 제목: 신발장은 400.",
            "위에서 본 붙박이장. 봉에 옷이 걸려 있고 깊이 600 치수선이 있다. 제목: 붙박이장은 600.",
            "위에서 본 냉장고장. 냉장고와 뒤 여유, 깊이 700 이상 치수선이 있다. 제목: 냉장고장은 700 이상.",
            "문 여섯 짝 붙박이장 정면. 양쪽 끝 필러 30을 빨간색으로 표시했다. 제목: 벽 끝은 필러로 맞춥니다.",
            "검은 배경에 줄자 눈금과 가구 윤곽. 제목: 숫자는 기준일 뿐, 치수는 실측이 정합니다.",
        ],
    },
    {
        "key": "b", "dir": "02_붙박이장속구성", "name": "붙박이장 속 편", "when": "12월 23일(수) 20:00", "cta": "저장",
        "caption": """붙박이장 속은 옷 종류로 나눕니다.

짧은 옷(셔츠·재킷)은 한 칸에 위아래 2단으로 겁니다.
긴 옷(코트·원피스)은 한 줄로 걸고, 남는 아래 공간은 서랍으로 씁니다.
니트처럼 걸면 늘어나는 옷은 전체 선반 칸에 개어 둡니다.

그래서 상담 전에 옷을 세 가지로 세어 보시면 좋습니다. 짧은 옷, 긴 옷, 개는 옷. 이 비율이 칸 수를 정합니다. 카드 속 '짧은 칸 2 · 긴 칸 1'은 짧은 옷이 많은 집의 예시입니다.

옷장 계획할 때 다시 보시려면 저장해 두세요.

#붙박이장 #주문제작가구 #옷장정리 #맞춤가구 #SJ디자인스튜디오""",
        "alt": [
            "검은 배경에 세 칸으로 나뉜 붙박이장 내부. 2단 행거 칸, 긴 옷과 서랍 칸, 선반 칸. 제목: 붙박이장 속은 옷 종류로 나눕니다.",
            "위아래 두 줄로 옷이 걸린 칸. 제목: 짧은 옷은 2단으로 겁니다.",
            "긴 옷이 걸린 칸과 아래 서랍 두 칸. 제목: 긴 옷 아래는 서랍입니다.",
            "선반 다섯 칸에 개어 놓은 옷. 제목: 니트는 선반에 둡니다.",
            "짧은 옷 칸 두 개와 긴 옷 칸 한 개를 나란히 그린 붙박이장. 제목: 옷을 세면 칸 수가 나옵니다.",
            "검은 배경에 짧은 옷, 긴 옷, 개는 옷 도형과 벌 수를 적는 빈칸. 제목: 상담 전에 옷을 세 가지로 세어 보세요.",
        ],
    },
    {
        "key": "c", "dir": "03_진행6단계", "name": "진행 순서 편", "when": "12월 28일(월) 20:00", "cta": "DM",
        "caption": """주문제작 가구는 이렇게 진행합니다.

01 상담 — 넣을 물건과 함께 쓸 가전부터 확인합니다.
02 실측 — 벽·천장·바닥을 직접 재고, 콘센트와 배전함 위치도 담습니다.
03 도면 — 칸 구성과 치수를 도면으로 먼저 확인합니다.
04 사양 확정 — 최종 사양을 함께 확인합니다.
05 제작
06 설치

사양을 확정한 뒤에 제작에 들어가기 때문에, 바꾸고 싶은 부분은 도면 단계에서 말씀해 주시면 됩니다.

도면이나 치수가 있으면 DM으로 보내 주세요. 없으셔도 공간과 넣을 물건만 알려 주시면 됩니다.

#주문제작가구 #맞춤가구 #붙박이장 #가구제작 #SJ디자인스튜디오""",
        "alt": [
            "검은 배경에 상담, 실측, 도면, 사양 확정, 제작, 설치 여섯 단계 아이콘. 제목: 주문제작 가구, 상담부터 설치까지.",
            "그릇, 청소기, 가전, 이불 도형과 체크 칸. 제목: 넣을 물건부터 확인합니다.",
            "벽면 정면도에 가로와 높이 치수선, 배전함과 콘센트 위치. 제목: 벽·천장·바닥을 직접 잽니다.",
            "세 칸 붙박이장 도면과 전체 폭, 높이 치수선. 제목: 칸과 치수를 먼저 봅니다.",
            "사양 확정, 제작, 설치 아이콘이 화살표로 이어진다. 제목: 사양을 확정한 뒤 제작에 들어갑니다.",
            "검은 배경에 도면 한 장과 오른쪽을 향한 빨간 화살표. 제목: 도면이나 치수가 있으면 DM으로 보내 주세요.",
        ],
    },
]

CHECKS = [
    "장수와 순서: 6장이고, 순번 01~06이 모두 있으며, 01번이 검은 배경 표지다.",
    "규격: 세로형 4:5(1080×1350)이고, 글자가 잘리거나 겹친 곳이 없다.",
    "오탈자: 이미지 글자와 캡션에 오탈자, 띄어쓰기 오류가 없다.",
    "숫자: 이미지와 캡션의 숫자가 서로 같다. 깊이 편은 400, 600, 700 이상, 필러 30. 붙박이장 속 편은 짧은 칸 2, 긴 칸 1. 그 밖의 치수 숫자는 없어야 한다.",
    "금지 내용: 금액, 가격, 할인, 무료, 이벤트, 보증, A/S 기간, 공사·제작 기간 언급이 없다.",
    "사례와 개인정보: 고객 후기, 특정 현장, 고객 이름·주소·단지명이 없다.",
    "링크: 캡션에 URL이 없다.",
    "행동 요청: 게시물당 1개다. 깊이 편과 붙박이장 속 편은 '저장', 진행 순서 편은 'DM'.",
    "해시태그: 5개이고 캡션 맨 끝에 있다.",
    "표현: 최고, 최저, 유일, 100% 같은 과장 표현이 없다.",
]

CONFIRM = [
    "올릴 계정: 가구 전용 계정 아이디를 찾지 못해 SJ DESIGN STUDIO 표기만 넣었습니다. 계정이 따로 있으면 뮤즈에 그 계정을 지정해 주세요.",
    "치수 400 · 600 · 700 이상 · 필러 30: 저장소의 '가구제작_도면_가구업체송부용_v2' 한 현장 도면에서 가져온 값입니다. SJ 공통 기준으로 공개해도 되는지 확인이 필요합니다.",
    "진행 순서 문구: '콘센트와 배전함 위치까지 치수에 담습니다', '사양을 확정한 뒤 제작', '바꾸고 싶은 부분은 도면 단계에서'가 실제 진행 방식과 맞는지 확인이 필요합니다.",
    "기존 인스타 규칙과의 차이: 2026-09-29 규칙은 일러스트를 금지하고 실사진을 쓰도록 했습니다. 이번 카드는 도형 그래픽이라 규칙을 고칠지 정해야 합니다.",
    "게시 일정: 12월 25일(금)은 성탄절이라 세 번째 게시물을 28일(월)로 잡았습니다. 제안이며 바꾸셔도 됩니다.",
]


def muse_prompt() -> str:
    lines = [
        "SJ DESIGN STUDIO 인스타그램 가구 계정 게시물 3개를 검수하고, 내가 승인하면 올려 줘.",
        "",
        "■ 재료",
        "첨부한 이미지 18장(게시물 3개 × 6장)과 아래 캡션이야. 각 이미지 오른쪽 위에 '01 / 06' 같은 순번, 왼쪽 아래에 편 이름(깊이 편 / 붙박이장 속 편 / 진행 순서 편)이 있어. 이걸로 게시물과 순서를 구분해.",
        "",
        "■ 1단계: 검수 (먼저 이것만 하고 멈춰)",
        "게시물마다 아래 10개 기준을 PASS / FAIL 표로 보고해. FAIL이면 어느 이미지의 어느 문구인지와 수정안을 적어. 이미지와 캡션을 네가 직접 고치지는 마.",
    ]
    lines += [f"{i}. {c}" for i, c in enumerate(CHECKS, 1)]
    lines += [
        "",
        "■ 2단계: 업로드 (내가 '승인'이라고 답한 게시물만)",
        "- 형식: 여러 장을 넘겨 보는 캐러셀 피드 게시물. 순서는 순번 01 → 06.",
        "- 캡션: 아래 글을 한 글자도 바꾸지 말고 그대로 써. 해시태그도 그대로.",
        "- 대체 텍스트: 아래 목록을 이미지마다 입력해.",
        "- 게시 일시(한국 시간): " + " / ".join(f"{p['name']} {p['when']}" for p in POSTS) + ".",
        "- 예약 게시를 못 하면 그 시각 10분 전에 나에게 알리고, 내 승인을 받은 뒤 올려.",
        "- 위치 태그, 사람 태그, 음악, 협업 게시, 광고 전환은 하지 마.",
        "",
        "■ 3단계: 보고",
        "올린 뒤 게시물 링크, 실제 게시 시각, 올라간 장수를 알려 줘.",
        "피드 게시나 예약이 네 기능으로 안 되면 올린 것처럼 말하지 말고 '불가'라고 답해. 그때는 내가 직접 올릴 수 있게 게시물별 캡션만 순서대로 다시 정리해 줘.",
        "",
        "■ 하지 말 것",
        "캡션·이미지 수정, 해시태그 추가, 링크 추가, 댓글·DM 발송, 광고 집행, 다른 게시물 수정·삭제.",
        "",
        "■ 캡션과 대체 텍스트",
    ]
    for n, p in enumerate(POSTS, 1):
        lines += ["", f"[게시물 {n} · {p['name']} · {p['when']}]", "<캡션 시작>", p["caption"], "<캡션 끝>", "대체 텍스트:"]
        lines += [f"{i:02d}. {a}" for i, a in enumerate(p["alt"], 1)]
    return "\n".join(lines) + "\n"


def readme() -> str:
    s = ["# 가구 계정 1차 게시물 (2026-12)", "",
         "도형 위주 카드뉴스 3개(각 6장, 1080×1350)와 캡션, 뮤즈용 검수·업로드 지시문입니다.", "",
         "## 뮤즈에게 넘기는 순서", "",
         "1. 아래 '올리기 전에 확인할 것' 5가지를 먼저 봅니다.",
         "2. 뮤즈 앱에서 새 대화를 열고 이미지 18장을 첨부합니다.",
         "3. `뮤즈_지시문.txt` 전체를 붙여 넣습니다. 뮤즈가 검수표를 주면 읽고 '승인'이라고 답합니다.", "",
         "뮤즈가 피드 게시를 직접 하지 못하면 각 폴더의 `캡션.txt`로 직접 올리면 됩니다.", "",
         "## 게시물", "", "| 순서 | 편 | 폴더 | 게시 예정 | 행동 요청 |", "|---|---|---|---|---|"]
    for n, p in enumerate(POSTS, 1):
        s.append(f"| {n} | {p['name']} | `{p['dir']}` | {p['when']} | {p['cta']} |")
    s += ["", "## 올리기 전에 확인할 것", ""] + [f"{i}. {c}" for i, c in enumerate(CONFIRM, 1)]
    s += ["", "## 다시 만들기", "", "`_제작소스/build_cards.js`(카드)와 `_제작소스/build_package.py`(캡션·지시문)를 고쳐서 실행합니다. Pretendard 서체와 playwright가 필요합니다.", ""]
    return "\n".join(s)


def page() -> str:
    e = html.escape
    prompt = muse_prompt()
    posts_html = []
    for n, p in enumerate(POSTS, 1):
        slides = "".join(
            f'<figure class="slide"><img src="{p["key"]}/{i:02d}.png" width="1080" height="1350" alt="{e(a)}" loading="{"eager" if n == 1 and i < 3 else "lazy"}"></figure>'
            for i, a in enumerate(p["alt"], 1))
        alts = "".join(f"<li>{e(a)}</li>" for a in p["alt"])
        posts_html.append(f"""
<section class="post" aria-labelledby="t-{p['key']}">
  <header class="post-head">
    <p class="kicker">게시물 {n:02d}</p>
    <h2 id="t-{p['key']}">{e(p['name'])}</h2>
    <p class="meta"><span>게시 예정 {e(p['when'])}</span><span>카드 6장</span><span>행동 요청: {e(p['cta'])}</span></p>
  </header>
  <div class="reel-wrap">
    <div class="reel" id="reel-{p['key']}" tabindex="0" aria-label="{e(p['name'])} 카드 6장">{slides}</div>
    <div class="reel-nav">
      <button type="button" data-reel="reel-{p['key']}" data-dir="-1">이전 카드</button>
      <button type="button" data-reel="reel-{p['key']}" data-dir="1">다음 카드</button>
    </div>
  </div>
  <div class="cols">
    <div class="block">
      <div class="block-head"><h3>캡션</h3><button type="button" class="copy" data-copy="cap-{p['key']}">캡션 복사</button></div>
      <pre class="text" id="cap-{p['key']}">{e(p['caption'])}</pre>
    </div>
    <div class="block">
      <div class="block-head"><h3>대체 텍스트</h3></div>
      <ol class="alts">{alts}</ol>
    </div>
  </div>
</section>""")
    confirm = "".join(f"<li>{e(c)}</li>" for c in CONFIRM)
    checks = "".join(f"<li>{e(c)}</li>" for c in CHECKS)
    return f"""<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>가구 계정 1차 게시물</title>
<meta name="claude:search" content="SJ DESIGN STUDIO 가구 계정 인스타그램 게시물 3개의 카드 이미지 18장, 캡션, 대체 텍스트, 검수·업로드 지시문을 모은 페이지. 카드를 옆으로 넘겨 보고 캡션과 지시문을 복사한다. 흰 배경에 검정 글자와 빨간 포인트를 쓴 도형 위주 카드뉴스 묶음이다.">
<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/pretendard@1.3.9/dist/web/static/pretendard.css">
<style>
:root {{
  /* 배치: 한 단 문서. 위에서 아래로 넘기는 순서 → 지시문 → 게시물 3개 → 확인할 것 */
  --ink: #111111; --sub: #5C5C5C; --mute: #8A8A8A; --line: #D9D9D9; --note: #F3F3F1; --paper: #FFFFFF; --red: #C62828;
  --font: Pretendard, "Noto Sans KR", "Apple SD Gothic Neo", "Malgun Gothic", sans-serif;
  color-scheme: light;
}}
* {{ box-sizing: border-box; }}
html {{ background: var(--paper); }}
body {{ margin: 0; background: var(--paper); color: var(--ink); font-family: var(--font); font-size: 16px; line-height: 1.6; }}
main {{ max-width: 880px; margin: 0 auto; padding: 32px 20px 72px; display: flex; flex-direction: column; gap: 56px; }}
h1, h2, h3, p, ol, pre, figure {{ margin: 0; }}
h1 {{ font-size: 34px; line-height: 1.2; letter-spacing: -0.02em; text-wrap: balance; }}
h2 {{ font-size: 26px; line-height: 1.25; letter-spacing: -0.01em; }}
h3 {{ font-size: 15px; font-weight: 700; }}
.brand {{ font-size: 13px; font-weight: 700; letter-spacing: 0.18em; }}
.kicker {{ font-size: 13px; font-weight: 700; color: var(--red); letter-spacing: 0.06em; }}
.lede {{ color: var(--sub); max-width: 38em; }}
.top {{ display: flex; flex-direction: column; gap: 14px; border-bottom: 1px solid var(--line); padding-bottom: 28px; }}
.facts {{ display: flex; flex-wrap: wrap; gap: 8px 20px; font-size: 14px; color: var(--sub); font-variant-numeric: tabular-nums; }}
.facts b {{ color: var(--ink); }}
section {{ display: flex; flex-direction: column; gap: 18px; min-width: 0; }}
.steps {{ padding-left: 1.3em; display: flex; flex-direction: column; gap: 6px; max-width: 40em; }}
.steps li::marker {{ font-weight: 700; }}
.block {{ display: flex; flex-direction: column; gap: 10px; min-width: 0; }}
.block-head {{ display: flex; align-items: center; justify-content: space-between; gap: 12px; }}
.text {{ font-family: var(--font); font-size: 15px; line-height: 1.65; white-space: pre-wrap; overflow-wrap: anywhere; background: var(--note); padding: 16px; border: 1px solid var(--line); }}
.text.tall {{ max-height: 340px; overflow: auto; }}
button {{ font: inherit; font-size: 14px; font-weight: 600; color: var(--ink); background: var(--paper); border: 1px solid var(--ink); padding: 8px 14px; cursor: pointer; }}
button:hover {{ background: var(--note); }}
button:focus-visible, .reel:focus-visible {{ outline: 2px solid var(--red); outline-offset: 2px; }}
button.copy {{ background: var(--ink); color: var(--paper); }}
button.copy:hover {{ background: #333333; }}
button.copy.done {{ background: var(--paper); color: var(--ink); }}
.post-head {{ display: flex; flex-direction: column; gap: 6px; border-top: 2px solid var(--ink); padding-top: 18px; }}
.meta {{ display: flex; flex-wrap: wrap; gap: 4px 18px; font-size: 14px; color: var(--sub); }}
.reel-wrap {{ display: flex; flex-direction: column; gap: 10px; min-width: 0; }}
.reel {{ display: flex; gap: 12px; overflow-x: auto; scroll-snap-type: x mandatory; padding-bottom: 6px; min-width: 0; }}
.slide {{ flex: 0 0 min(72vw, 300px); scroll-snap-align: start; min-width: 0; }}
.slide img {{ display: block; width: 100%; height: auto; max-width: 100%; border: 1px solid var(--line); }}
.reel-nav {{ display: flex; gap: 8px; }}
.cols {{ display: grid; grid-template-columns: minmax(0, 3fr) minmax(0, 2fr); gap: 24px; }}
.alts {{ padding-left: 1.6em; font-size: 14px; color: var(--sub); display: flex; flex-direction: column; gap: 6px; }}
.list {{ padding-left: 1.3em; display: flex; flex-direction: column; gap: 8px; max-width: 44em; }}
.check {{ font-size: 14px; color: var(--sub); }}
.hint {{ font-size: 13px; color: var(--mute); }}
@media (max-width: 640px) {{
  h1 {{ font-size: 28px; }}
  .cols {{ grid-template-columns: minmax(0, 1fr); }}
}}
@media (prefers-reduced-motion: reduce) {{ .reel {{ scroll-behavior: auto; }} }}
</style>
</head>
<body>
<main>
  <div class="top">
    <p class="brand">SJ DESIGN STUDIO</p>
    <h1>가구 계정 1차 게시물</h1>
    <p class="lede">도형 위주 카드뉴스 3개와 캡션, 뮤즈에 붙여 넣을 검수·업로드 지시문입니다. 아직 어디에도 게시하지 않았습니다.</p>
    <p class="facts"><span><b>3</b>개 게시물</span><span><b>18</b>장 · 1080×1350</span><span>게시 예정 <b>12월 21일 · 23일 · 28일</b> 20:00</span></p>
  </div>

  <section aria-labelledby="t-how">
    <h2 id="t-how">뮤즈에게 넘기는 순서</h2>
    <ol class="steps">
      <li>맨 아래 '올리기 전에 확인할 것' 5가지를 먼저 봅니다.</li>
      <li>카드 이미지 18장을 저장한 뒤, 뮤즈 새 대화에 첨부합니다. 이미지를 길게 누르면 저장할 수 있습니다.</li>
      <li>아래 지시문을 복사해 붙여 넣습니다. 뮤즈가 검수표를 주면 읽고 '승인'이라고 답합니다.</li>
    </ol>
    <div class="block">
      <div class="block-head"><h3>뮤즈 지시문</h3><button type="button" class="copy" data-copy="prompt">지시문 복사</button></div>
      <pre class="text tall" id="prompt" tabindex="0">{e(prompt)}</pre>
      <p class="hint">복사가 되지 않으면 글을 길게 눌러 전체 선택한 뒤 복사하세요.</p>
    </div>
  </section>
{''.join(posts_html)}

  <section aria-labelledby="t-check">
    <h2 id="t-check">뮤즈가 보는 검수 기준 10가지</h2>
    <ol class="list check">{checks}</ol>
  </section>

  <section aria-labelledby="t-confirm">
    <h2 id="t-confirm">올리기 전에 확인할 것</h2>
    <ol class="list">{confirm}</ol>
  </section>
</main>
<script>
document.querySelectorAll('button[data-copy]').forEach(function (btn) {{
  var label = btn.textContent;
  btn.addEventListener('click', function () {{
    var el = document.getElementById(btn.dataset.copy);
    var done = function (ok) {{
      btn.textContent = ok ? '복사했습니다' : '길게 눌러 복사하세요';
      btn.classList.toggle('done', ok);
      setTimeout(function () {{ btn.textContent = label; btn.classList.remove('done'); }}, 2200);
    }};
    var pick = function () {{
      var r = document.createRange(); r.selectNodeContents(el);
      var s = getSelection(); s.removeAllRanges(); s.addRange(r); done(false);
    }};
    try {{ navigator.clipboard.writeText(el.textContent).then(function () {{ done(true); }}, pick); }} catch (err) {{ pick(); }}
  }});
}});
function move(reel, dir) {{
  var slide = reel.querySelector('.slide');
  if (!slide) return;
  reel.scrollTo({{ left: reel.scrollLeft + dir * (slide.getBoundingClientRect().width + 12), behavior: 'smooth' }});
}}
document.querySelectorAll('button[data-reel]').forEach(function (btn) {{
  btn.addEventListener('click', function () {{ move(document.getElementById(btn.dataset.reel), Number(btn.dataset.dir)); }});
}});
document.querySelectorAll('.reel').forEach(function (reel) {{
  reel.addEventListener('keydown', function (ev) {{
    if (ev.key === 'ArrowRight') {{ ev.preventDefault(); move(reel, 1); }}
    if (ev.key === 'ArrowLeft') {{ ev.preventDefault(); move(reel, -1); }}
  }});
}});
</script>
</body>
</html>
"""


def main() -> None:
    for p in POSTS:
        d = OUT / p["dir"]
        assert len(list(d.glob("0?.png"))) == 6, f"{d}: 카드 6장이 없습니다. build_cards.js를 먼저 실행하세요."
        alt = "\n".join(f"{i:02d}. {a}" for i, a in enumerate(p["alt"], 1))
        (d / "캡션.txt").write_text(
            f"[{p['name']}] 게시 예정 {p['when']} · 행동 요청: {p['cta']}\n\n■ 캡션\n{p['caption']}\n\n■ 대체 텍스트\n{alt}\n", encoding="utf-8")
    (OUT / "뮤즈_지시문.txt").write_text(muse_prompt(), encoding="utf-8")
    (OUT / "README.md").write_text(readme(), encoding="utf-8")
    if len(sys.argv) > 1:
        site = Path(sys.argv[1])
        site.mkdir(parents=True, exist_ok=True)
        for p in POSTS:
            (site / p["key"]).mkdir(exist_ok=True)
            for f in sorted((OUT / p["dir"]).glob("0?.png")):
                shutil.copy(f, site / p["key"] / f.name)
        (site / "index.html").write_text(page(), encoding="utf-8")
    print("ok")


if __name__ == "__main__":
    main()
