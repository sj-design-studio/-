// SJ DESIGN STUDIO · 가구 계정 인스타 광고 게시물 (인테리어 성향 테스트 안내) 생성 스크립트
// 실행: node build_style_ad.js   (Pretendard 설치 + playwright 필요)
// 출력: ../2026-12_성향테스트_광고/01.png ~ 05.png (1080x1350, 4:5) 와 스토리_9x16.png (1080x1920)
// 색·서체·틀은 1차 게시물(build_cards.js)과 같다.
// 문항, 성향, 유형 이름은 웹앱(sj-design-studio/inchinjadeul 의 lib/style/content.ts)에 있는 것을 그대로 옮겼다.
// 웹앱의 글을 바꾸면 아래 DATA 도 같이 고친다.
const path = require('path');
const fs = require('fs');
const { chromium } = require('playwright');

const W = 1080, H = 1350, M = 72;
const C = {
  ink: '#111111', sub: '#5C5C5C', mute: '#8A8A8A', line: '#D9D9D9',
  note: '#F3F3F1', red: '#C62828', white: '#FFFFFF', dSub: '#BDBDBD', dHair: '#3A3A3A',
};

const DATA = {
  // 1번 문항 (storage-1)
  question: { no: 'Q01', ask: '자주 쓰는 그릇과 컵을 둘 자리는?', a: ['문 닫힌 장 안.', '보이지 않아야 정리된 것 같다'], b: ['열린 선반 위.', '보여야 꺼내 쓰기 편하다'] },
  axes: [
    { name: '수납', a: ['H', '가리는 수납'], b: ['S', '보이는 수납'] },
    { name: '색', a: ['L', '밝은 톤'], b: ['D', '짙은 톤'] },
    { name: '기준', a: ['F', '쓰임 먼저'], b: ['M', '분위기 먼저'] },
    { name: '결정', a: ['P', '계획하고 결정'], b: ['I', '보고 결정'] },
  ],
  // 결과지 예시 (결과 주소 ?r=2001). lean 은 성향마다 세 문항 가운데 앞쪽:뒤쪽을 고른 수
  sample: { letters: 'HDMI', title: '간접조명 애호가', poles: '가리는 수납 · 짙은 톤 · 분위기 먼저 · 보고 결정', lean: [[2, 1], [0, 3], [0, 3], [1, 2]] },
  types: [
    ['HLFP', '줄자 든 정리 설계자'], ['HLFI', '살림 고수 실속파'], ['HLMP', '모델하우스 총감독'], ['HLMI', '하얀 집의 낭만가'],
    ['HDFP', '호텔 객실 설계자'], ['HDFI', '묵직한 실용주의자'], ['HDMP', '라운지 바 디렉터'], ['HDMI', '간접조명 애호가'],
    ['SLFP', '진열장 설계자'], ['SLFI', '손 닿는 곳 실전파'], ['SLMP', '쇼룸 큐레이터'], ['SLMI', '햇살 카페 주인'],
    ['SDFP', '공방 작업대 설계자'], ['SDFI', '손때 묻은 작업실 주인'], ['SDMP', '서재 짓는 수집가'], ['SDMI', '빈티지 숍 주인'],
  ],
};

// ---------- 기본 도형 ----------
const esc = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;');
const rect = (x, y, w, h, o = {}) =>
  `<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${o.fill || 'none'}" stroke="${o.stroke || 'none'}" stroke-width="${o.sw || 0}"/>`;
const line = (x1, y1, x2, y2, o = {}) =>
  `<line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" stroke="${o.stroke || C.ink}" stroke-width="${o.sw || 2}" stroke-linecap="butt"/>`;
const poly = (pts, o = {}) =>
  `<polygon points="${pts.map(p => p.join(',')).join(' ')}" fill="${o.fill || 'none'}"/>`;
const text = (x, y, s, o = {}) =>
  `<text x="${x}" y="${y}" font-size="${o.size || 28}" font-weight="${o.weight || 400}" fill="${o.fill || C.ink}" text-anchor="${o.anchor || 'start'}" letter-spacing="${o.ls || 0}">${esc(s)}</text>`;

/** 유형 글자 네 칸. letters 가 없으면 물음표 */
function slots(x, y, size, gap, letters, o = {}) {
  let s = '';
  for (let i = 0; i < 4; i++) {
    const l = letters ? letters[i] : '?';
    const bx = x + i * (size + gap);
    s += rect(bx, y, size, size, { fill: o.fill || 'none', stroke: o.stroke, sw: o.stroke ? 3 : 0 });
    s += text(bx + size / 2, y + size / 2 + size * 0.18, l, { size: size * 0.52, weight: 700, fill: o.color, anchor: 'middle' });
  }
  return s;
}

// ---------- 카드 틀 (1차 게시물과 같다) ----------
function card({ dark, idx, total, label, series, basis, step, title, sub, body }) {
  const bg = dark ? C.ink : C.white;
  const fg = dark ? C.white : C.ink;
  const sb = dark ? C.dSub : C.sub;
  const mt = dark ? '#8F8F8F' : C.mute;
  const hair = dark ? C.dHair : C.line;
  let s = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" font-family="Pretendard, 'Noto Sans KR', sans-serif">`;
  s += rect(0, 0, W, H, { fill: bg });
  s += text(M, 100, 'SJ DESIGN STUDIO', { size: 22, weight: 700, fill: fg, ls: 3 });
  s += text(W - M, 100, `${String(idx).padStart(2, '0')} / ${String(total).padStart(2, '0')}  ${label}`, { size: 20, weight: 500, fill: mt, anchor: 'end', ls: 2 });
  s += body;
  let y = 968;
  if (step) s += text(M, 884, step, { size: 28, weight: 700, fill: C.red, ls: 1 });
  for (const t of title) { s += text(M, y, t, { size: 60, weight: 700, fill: fg, ls: -1 }); y += 76; }
  y += -76 + 66;
  for (const t of (sub || [])) { s += text(M, y, t, { size: 30, weight: 400, fill: sb }); y += 44; }
  s += line(M, 1250, W - M, 1250, { stroke: hair, sw: 1.5 });
  s += text(M, 1292, series, { size: 20, weight: 500, fill: mt });
  s += text(W - M, 1292, basis, { size: 20, weight: 400, fill: mt, anchor: 'end' });
  s += '</svg>';
  return s;
}

const POST = { series: '인테리어 성향 테스트', basis: '12문항 · 2분 · 16가지 유형', cards: [] };

// 01 표지: 빈 네 칸
POST.cards.push({
  dark: true, label: 'TEST',
  title: ['나의 인테리어 성향,', '네 글자로 나옵니다'],
  sub: ['12문항 · 2분 · 16가지 유형'],
  body: (() => {
    const size = 186, gap = 28, x = (W - (size * 4 + gap * 3)) / 2, y = 400;
    let s = slots(x, y, size, gap, null, { stroke: '#6A6A6A', color: '#6A6A6A' });
    DATA.axes.forEach((a, i) => { s += text(x + i * (size + gap) + size / 2, y + size + 52, a.name, { size: 28, weight: 500, fill: C.dSub, anchor: 'middle' }); });
    s += text(W / 2, y - 44, '수납 · 색 · 기준 · 결정 방식', { size: 24, weight: 500, fill: '#8F8F8F', anchor: 'middle', ls: 1 });
    return s;
  })(),
});

// 02 문항 한 개
POST.cards.push({
  dark: false, label: 'QUESTION',
  title: ['둘 중 가까운 쪽을', '고르면 됩니다'],
  sub: ['정답도 시간 제한도 없습니다.'],
  body: (() => {
    const q = DATA.question, bw = W - M * 2, bh = 196;
    let s = text(M, 232, q.no, { size: 24, weight: 700, fill: C.mute, ls: 3 });
    s += text(M, 306, q.ask, { size: 46, weight: 700, ls: -1 });
    // A: 고르지 않은 보기
    let y = 366;
    s += rect(M, y, bw, bh, { stroke: C.line, sw: 3, fill: C.white });
    s += text(M + 40, y + bh / 2 + 12, 'A', { size: 30, weight: 700, fill: C.mute });
    s += text(M + 104, y + 86, q.a[0], { size: 36, weight: 500 });
    s += text(M + 104, y + 136, q.a[1], { size: 30, fill: C.sub });
    // B: 고른 보기
    y += bh + 24;
    s += rect(M, y, bw, bh, { fill: C.ink });
    s += text(M + 40, y + bh / 2 + 12, 'B', { size: 30, weight: 700, fill: '#8F8F8F' });
    s += text(M + 104, y + 86, q.b[0], { size: 36, weight: 700, fill: C.white });
    s += text(M + 104, y + 136, q.b[1], { size: 30, fill: C.dSub });
    return s;
  })(),
});

// 03 네 가지 성향
POST.cards.push({
  dark: false, label: 'FOUR AXES',
  title: ['네 가지 성향마다', '한 글자씩 정해집니다'],
  sub: ['성향마다 3문항, 많이 고른 쪽이 내 쪽입니다.'],
  body: (() => {
    const rh = 152, y0 = 196, box = 64;
    let s = '';
    DATA.axes.forEach((a, i) => {
      const y = y0 + i * rh;
      if (i) s += line(M, y, W - M, y, { stroke: C.line, sw: 1.5 });
      s += text(M, y + 42, a.name, { size: 24, weight: 500, fill: C.mute, ls: 1 });
      const by = y + 62;
      // 앞쪽
      s += rect(M, by, box, box, { fill: C.ink });
      s += text(M + box / 2, by + 45, a.a[0], { size: 36, weight: 700, fill: C.white, anchor: 'middle' });
      s += text(M + box + 20, by + 44, a.a[1], { size: 34, weight: 700 });
      // 가운데
      s += text(W / 2, by + 42, '또는', { size: 22, fill: C.mute, anchor: 'middle' });
      // 뒤쪽
      s += rect(W - M - box, by, box, box, { stroke: C.ink, sw: 3, fill: C.white });
      s += text(W - M - box / 2, by + 45, a.b[0], { size: 36, weight: 700, anchor: 'middle' });
      s += text(W - M - box - 20, by + 44, a.b[1], { size: 34, weight: 700, anchor: 'end' });
    });
    return s;
  })(),
});

// 04 결과지 예시
POST.cards.push({
  dark: false, label: 'RESULT',
  title: ['유형과 함께', '꾸미는 방법이 나옵니다'],
  sub: ['조심할 것과 상담할 때 쓸 한 문장도 적혀 있습니다.'],
  body: (() => {
    const r = DATA.sample;
    let s = text(M, 212, '결과지 예시', { size: 24, weight: 700, fill: C.red, ls: 1 });
    s += slots(M, 240, 104, 14, r.letters, { fill: C.ink, color: C.white });
    s += text(M, 432, r.title, { size: 58, weight: 700, ls: -1 });
    s += text(M, 482, r.poles, { size: 26, fill: C.sub });
    // 성향별 막대: 가운데에서 고른 쪽으로 뻗는다
    const x1 = 300, x2 = W - M - 60, mid = (x1 + x2) / 2, half = (x2 - x1) / 2;
    DATA.axes.forEach((a, i) => {
      const y = 562 + i * 74, [na, nb] = r.lean[i], onA = na > nb, reach = (Math.abs(na - nb) / 3) * half;
      s += text(M, y + 10, a.name, { size: 26, weight: 500, fill: C.sub });
      s += text(x1 - 30, y + 11, a.a[0], { size: 28, weight: 700, fill: onA ? C.ink : C.mute, anchor: 'middle' });
      s += text(x2 + 30, y + 11, a.b[0], { size: 28, weight: 700, fill: onA ? C.mute : C.ink, anchor: 'middle' });
      s += rect(x1, y - 8, x2 - x1, 16, { fill: '#E4E4E2' });
      s += rect(onA ? mid - reach : mid, y - 8, reach, 16, { fill: C.ink });
      s += line(mid, y - 16, mid, y + 16, { stroke: C.ink, sw: 2 });
    });
    return s;
  })(),
});

// 05 맺음: 16가지 유형과 시작하는 곳
POST.cards.push({
  dark: true, label: 'START',
  step: '16가지 유형 가운데 하나',
  title: ["아래 '더 알아보기'에서", '바로 시작합니다'],
  sub: ['로그인 없이 2분이면 끝납니다.'],
  body: (() => {
    const rh = 76, y0 = 176, colW = (W - M * 2) / 2;
    let s = '';
    DATA.types.forEach(([code, title], i) => {
      const col = Math.floor(i / 8), row = i % 8, x = M + col * colW, y = y0 + row * rh;
      if (row) s += line(x, y, x + colW - 36, y, { stroke: C.dHair, sw: 1.5 });
      s += text(x, y + 48, code, { size: 20, weight: 700, fill: '#8F8F8F', ls: 2 });
      s += text(x + 96, y + 49, title, { size: 28, weight: 500, fill: C.white });
    });
    return s;
  })(),
});

// 스토리·릴스 지면용 한 장 (9:16). 위 270px, 아래 670px 은 화면의 단추에 가려질 수 있어 비워 둔다
function story() {
  const SH = 1920, size = 186, gap = 28, x = (W - (size * 4 + gap * 3)) / 2, y = 470;
  let s = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${SH}" viewBox="0 0 ${W} ${SH}" font-family="Pretendard, 'Noto Sans KR', sans-serif">`;
  s += rect(0, 0, W, SH, { fill: C.ink });
  s += text(W / 2, 330, 'SJ DESIGN STUDIO', { size: 24, weight: 700, fill: C.white, anchor: 'middle', ls: 4 });
  s += text(W / 2, y - 44, '수납 · 색 · 기준 · 결정 방식', { size: 26, weight: 500, fill: '#8F8F8F', anchor: 'middle', ls: 1 });
  s += slots(x, y, size, gap, null, { stroke: '#6A6A6A', color: '#6A6A6A' });
  DATA.axes.forEach((a, i) => { s += text(x + i * (size + gap) + size / 2, y + size + 54, a.name, { size: 30, weight: 500, fill: C.dSub, anchor: 'middle' }); });
  s += text(W / 2, 900, '나의 인테리어 성향,', { size: 78, weight: 700, fill: C.white, anchor: 'middle', ls: -1 });
  s += text(W / 2, 1000, '네 글자로 나옵니다', { size: 78, weight: 700, fill: C.white, anchor: 'middle', ls: -1 });
  s += text(W / 2, 1082, '12문항 · 2분 · 16가지 유형', { size: 36, fill: C.dSub, anchor: 'middle' });
  s += line(W / 2 - 60, 1150, W / 2 + 60, 1150, { stroke: C.red, sw: 4 });
  s += text(W / 2, 1212, "'더 알아보기'에서 바로 시작합니다", { size: 32, weight: 500, fill: C.white, anchor: 'middle' });
  s += '</svg>';
  return { svg: s, h: SH };
}

(async () => {
  const out = path.join(__dirname, '..', '2026-12_성향테스트_광고');
  fs.mkdirSync(out, { recursive: true });
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: W, height: 1920 }, deviceScaleFactor: 1 });
  const shoot = async (svg, h, file) => {
    await page.setContent(`<html><body style="margin:0;background:#fff">${svg}</body></html>`);
    await page.evaluate(() => document.fonts.ready);
    // 글이 틀 밖으로 나가면 알린다
    const over = await page.evaluate((w) => [...document.querySelectorAll('text')].filter((t) => { const b = t.getBBox(); return b.x < 40 || b.x + b.width > w - 40; }).map((t) => t.textContent), W);
    if (over.length) console.log('  ! 넘침:', file, over.join(' | '));
    await page.screenshot({ path: path.join(out, file), clip: { x: 0, y: 0, width: W, height: h } });
  };
  for (let i = 0; i < POST.cards.length; i++) {
    const svg = card({ ...POST.cards[i], idx: i + 1, total: POST.cards.length, series: POST.series, basis: POST.basis });
    await shoot(svg, H, `${String(i + 1).padStart(2, '0')}.png`);
  }
  const st = story();
  await shoot(st.svg, st.h, '스토리_9x16.png');
  await browser.close();
  console.log('done');
})();
