// SJ DESIGN STUDIO · 가구 계정 인스타 카드 (도형 위주) 생성 스크립트
// 실행: node build_cards.js   (Pretendard 설치 + playwright 필요)
// 출력: ../2026-12_1차/<게시물 폴더>/01.png ~ 06.png  (1080x1350, 4:5)
const path = require('path');
const fs = require('fs');
const { chromium } = require('playwright');

const W = 1080, H = 1350, M = 72;
const C = {
  ink: '#111111', sub: '#5C5C5C', mute: '#8A8A8A', line: '#D9D9D9',
  note: '#F3F3F1', stone: '#E9E7E1', red: '#C62828', white: '#FFFFFF',
  dFill: '#2B2B2B', dSub: '#BDBDBD',
};

// ---------- 기본 도형 ----------
const esc = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;');
const rect = (x, y, w, h, o = {}) =>
  `<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${o.fill || 'none'}" stroke="${o.stroke || 'none'}" stroke-width="${o.sw || 0}"/>`;
const line = (x1, y1, x2, y2, o = {}) =>
  `<line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" stroke="${o.stroke || C.ink}" stroke-width="${o.sw || 2}" stroke-linecap="butt"/>`;
const circle = (cx, cy, r, o = {}) =>
  `<circle cx="${cx}" cy="${cy}" r="${r}" fill="${o.fill || 'none'}" stroke="${o.stroke || 'none'}" stroke-width="${o.sw || 0}"/>`;
const poly = (pts, o = {}) =>
  `<polygon points="${pts.map(p => p.join(',')).join(' ')}" fill="${o.fill || 'none'}" stroke="${o.stroke || 'none'}" stroke-width="${o.sw || 0}" stroke-linejoin="miter"/>`;
const pline = (pts, o = {}) =>
  `<polyline points="${pts.map(p => p.join(',')).join(' ')}" fill="none" stroke="${o.stroke || C.ink}" stroke-width="${o.sw || 2}" stroke-linejoin="miter" stroke-linecap="butt"/>`;
const text = (x, y, s, o = {}) =>
  `<text x="${x}" y="${y}" font-size="${o.size || 28}" font-weight="${o.weight || 400}" fill="${o.fill || C.ink}" text-anchor="${o.anchor || 'start'}" letter-spacing="${o.ls || 0}">${esc(s)}</text>`;

// 치수선 (가로 / 세로)
function dimH(x1, x2, y, label, o = {}) {
  const col = o.color || C.red, t = 12;
  let s = line(x1, y, x2, y, { stroke: col, sw: 2 }) +
    line(x1, y - t, x1, y + t, { stroke: col, sw: 2 }) +
    line(x2, y - t, x2, y + t, { stroke: col, sw: 2 });
  if (label) s += text((x1 + x2) / 2, y + (o.below === false ? -18 : 46), label,
    { size: o.size || 34, weight: 700, fill: col, anchor: 'middle' });
  return s;
}
function dimV(x, y1, y2, label, o = {}) {
  const col = o.color || C.red, t = 12;
  let s = line(x, y1, x, y2, { stroke: col, sw: 2 }) +
    line(x - t, y1, x + t, y1, { stroke: col, sw: 2 }) +
    line(x - t, y2, x + t, y2, { stroke: col, sw: 2 });
  if (label) {
    if (o.left) s += text(x - 22, (y1 + y2) / 2 + 12, label, { size: o.size || 34, weight: 700, fill: col, anchor: 'end' });
    else s += text(x + 22, (y1 + y2) / 2 + 12, label, { size: o.size || 34, weight: 700, fill: col });
  }
  return s;
}
function arrowH(x1, x2, y, col, sw = 4) {
  const a = 16;
  return line(x1, y, x2 - a, y, { stroke: col, sw }) + poly([[x2, y], [x2 - a - 4, y - a + 4], [x2 - a - 4, y + a - 4]], { fill: col });
}

// ---------- 카드 틀 ----------
function card({ dark, idx, total, label, series, basis, step, title, sub, body }) {
  const bg = dark ? C.ink : C.white;
  const fg = dark ? C.white : C.ink;
  const sb = dark ? C.dSub : C.sub;
  const mt = dark ? '#8F8F8F' : C.mute;
  const hair = dark ? '#3A3A3A' : C.line;
  let s = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" font-family="Pretendard, 'Noto Sans KR', sans-serif">`;
  s += rect(0, 0, W, H, { fill: bg });
  // 머리
  s += text(M, 100, 'SJ DESIGN STUDIO', { size: 22, weight: 700, fill: fg, ls: 3 });
  s += text(W - M, 100, `${String(idx).padStart(2, '0')} / ${String(total).padStart(2, '0')}  ${label}`, { size: 20, weight: 500, fill: mt, anchor: 'end', ls: 2 });
  // 도형
  s += body;
  // 글
  let y = 968;
  if (step) { s += text(M, 884, step, { size: 28, weight: 700, fill: C.red, ls: 1 }); }
  for (const t of title) { s += text(M, y, t, { size: 60, weight: 700, fill: fg, ls: -1 }); y += 76; }
  y += -76 + 66;
  for (const t of (sub || [])) { s += text(M, y, t, { size: 30, weight: 400, fill: sb }); y += 44; }
  // 바닥
  s += line(M, 1250, W - M, 1250, { stroke: hair, sw: 1.5 });
  s += text(M, 1292, series, { size: 20, weight: 500, fill: mt });
  s += text(W - M, 1292, basis, { size: 20, weight: 400, fill: mt, anchor: 'end' });
  s += '</svg>';
  return s;
}

// ---------- 붙박이장 칸 ----------
// type: short(2단 행거) | long(긴 옷 + 서랍) | shelf(선반)
function moduleBox(x, y, w, h, type, o = {}) {
  const st = o.stroke || C.ink, gf = o.gfill || C.stone, acc = o.accent ? C.red : st;
  const gw = o.gw || 22, gap = o.gap || 16, pad = 26;
  let s = rect(x, y, w, h, { stroke: st, sw: 3, fill: o.fill || 'none' });
  const garments = (ry, len) => {
    let g = '';
    const n = Math.floor((w - pad * 2 + gap) / (gw + gap));
    const start = x + (w - (n * gw + (n - 1) * gap)) / 2;
    for (let i = 0; i < n; i++) g += rect(start + i * (gw + gap), ry + 10, gw, len, { fill: gf, stroke: st, sw: 1.5 });
    return g;
  };
  const rod = (ry, col, sw) => line(x + 12, ry, x + w - 12, ry, { stroke: col, sw });
  if (type === 'short') {
    const r1 = y + h * 0.08, r2 = y + h * 0.54;
    s += line(x, y + h * 0.5, x + w, y + h * 0.5, { stroke: st, sw: 2 });
    s += garments(r1, h * 0.33) + garments(r2, h * 0.33);
    s += rod(r1, acc, o.accent ? 6 : 4) + rod(r2, acc, o.accent ? 6 : 4);
  } else if (type === 'long') {
    const r1 = y + h * 0.08, dh = h * 0.14, dy = y + h - dh * 2;
    s += garments(r1, h * 0.52);
    s += rod(r1, st, 4);
    for (let i = 0; i < 2; i++) {
      s += rect(x, dy + i * dh, w, dh, { stroke: acc, sw: o.accent ? 5 : 2, fill: o.fill || 'none' });
      s += line(x + w / 2 - 34, dy + i * dh + dh / 2, x + w / 2 + 34, dy + i * dh + dh / 2, { stroke: acc, sw: 3 });
    }
  } else if (type === 'shelf') {
    const n = 5, ch = h / n;
    for (let i = 1; i < n; i++) s += line(x, y + ch * i, x + w, y + ch * i, { stroke: acc, sw: o.accent ? 5 : 2 });
    for (let i = 0; i < n; i++) {
      const base = y + ch * (i + 1) - (i === n - 1 ? 3 : 2), k = [3, 2, 3, 2, 3][i];
      const fw = Math.min(w * 0.36, 130), fh = Math.min(ch * 0.2, 24);
      for (let j = 0; j < k; j++) s += rect(x + w * 0.1, base - (j + 1) * fh - 2, fw, fh, { fill: gf, stroke: st, sw: 1.5 });
      if (i % 2 === 0) for (let j = 0; j < 2; j++) s += rect(x + w * 0.54, base - (j + 1) * fh - 2, fw, fh, { fill: gf, stroke: st, sw: 1.5 });
    }
  }
  return s;
}

// ---------- 게시물 A : 가구 깊이 ----------
const A = { dir: '01_가구깊이', series: '주문제작 가구 · 깊이 편', basis: 'SJ 제작 도면 기준 · 단위 mm · 실측 후 확정', cards: [] };
A.cards.push({
  dark: true, label: 'DEPTH',
  title: ['가구 깊이는', '넣는 물건이 정합니다'],
  sub: ['신발장 400 · 붙박이장 600 · 냉장고장 700 이상'],
  body: (() => {
    const top = 300, fl = 760, wh = C.white;
    let s = line(M, fl, W - M, fl, { stroke: wh, sw: 3 });
    const items = [[100, 160, '신발장', '400'], [360, 240, '붙박이장', '600'], [700, 280, '냉장고장', '700+']];
    items.forEach(([x, w, name, d], i) => {
      s += rect(x, top, w, fl - top, { stroke: wh, sw: 3, fill: C.ink });
      if (i === 0) for (let k = 1; k < 5; k++) s += line(x, top + (fl - top) / 5 * k, x + w, top + (fl - top) / 5 * k, { stroke: wh, sw: 2 });
      if (i === 1) { s += circle(x + w / 2, top + 50, 9, { stroke: wh, sw: 3 }); s += rect(x + 30, top + 72, w - 60, 300, { fill: C.dFill, stroke: wh, sw: 2 }); }
      if (i === 2) s += rect(x + 34, top + 22, w - 46, fl - top - 22, { fill: C.dFill, stroke: wh, sw: 2 });
      s += text(x + w / 2, top - 26, name, { size: 26, weight: 500, fill: C.dSub, anchor: 'middle' });
      s += dimH(x, x + w, fl + 40, d, { size: 36 });
    });
    return s;
  })(),
});
A.cards.push({
  label: 'SHOE CABINET',
  title: ['신발장은 400'],
  sub: ['신발 한 켤레 길이에', '문과 여유를 더한 깊이입니다.'],
  body: (() => {
    const wx = 300, fl = 790, top = 190, sc = 1.1, cw = 400 * sc;
    let s = rect(wx - 26, 170, 26, fl - 170, { fill: C.stone });
    s += line(wx, 170, wx, fl, { sw: 3 });
    s += line(wx - 26, fl, W - M, fl, { sw: 3 });
    s += rect(wx, top, cw, fl - top - 22, { stroke: C.ink, sw: 3, fill: C.white });
    s += rect(wx + cw - 20, top, 20, fl - top - 22, { fill: C.stone, stroke: C.ink, sw: 2 });
    s += rect(wx + 30, fl - 22, cw - 50, 22, { fill: C.stone, stroke: C.ink, sw: 2 });
    const n = 5, ch = (fl - top - 22) / n;
    for (let i = 1; i < n; i++) s += line(wx, top + ch * i, wx + cw - 20, top + ch * i, { sw: 2 });
    for (let i = 0; i < n; i++) {
      const by = top + ch * (i + 1) - 3, x0 = wx + 46, L = 297;
      s += poly([[x0, by], [x0, by - 62], [x0 + 86, by - 70], [x0 + 196, by - 34], [x0 + L, by - 24], [x0 + L, by]], { fill: C.stone, stroke: C.ink, sw: 2 });
    }
    s += dimH(wx, wx + cw, fl + 40, '400');
    s += text(wx + cw + 44, 470, '신발', { size: 28, weight: 600 });
    s += text(wx + cw + 44, 510, '+ 문', { size: 28, weight: 600 });
    s += text(wx + cw + 44, 550, '+ 여유', { size: 28, weight: 600 });
    return s;
  })(),
});
A.cards.push({
  label: 'WARDROBE',
  title: ['붙박이장은 600'],
  sub: ['옷걸이에 건 옷이', '문에 눌리지 않는 깊이입니다.'],
  body: (() => {
    const x = 110, w = 740, y = 214, d = 540;
    let s = rect(M, 190, W - M * 2, 24, { fill: C.stone });
    s += line(M, y, W - M, y, { sw: 3 });
    s += rect(x, y, w, d, { stroke: C.ink, sw: 3, fill: C.white });
    s += rect(x, y, 16, d, { fill: C.stone, stroke: C.ink, sw: 2 }) + rect(x + w - 16, y, 16, d, { fill: C.stone, stroke: C.ink, sw: 2 });
    for (let i = 0; i < 4; i++) s += rect(x + i * (w / 4), y + d - 16, w / 4, 16, { fill: C.stone, stroke: C.ink, sw: 2 });
    const ry = y + (d - 16) / 2;
    for (let i = 0; i < 12; i++) s += rect(x + 44 + i * 56.5, ry - 244, 26, 488, { fill: C.stone, stroke: C.ink, sw: 1.5 });
    s += line(x + 16, ry, x + w - 16, ry, { sw: 5 });
    s += dimV(x + w + 44, y, y + d, '600');
    s += text(x, y + d + 46, '위에서 본 모습', { size: 22, fill: C.mute });
    return s;
  })(),
});
A.cards.push({
  label: 'FRIDGE CABINET',
  title: ['냉장고장은 700 이상'],
  sub: ['가전 자리는 제품 설치가이드의', '치수를 그대로 따릅니다.'],
  body: (() => {
    const y = 214, d = 560, xl = 200, xr = 720;
    let s = rect(M, 190, W - M * 2, 24, { fill: C.stone });
    s += line(M, y, W - M, y, { sw: 3 });
    s += rect(xl, y, 20, d, { fill: C.stone, stroke: C.ink, sw: 2 }) + rect(xr, y, 20, d, { fill: C.stone, stroke: C.ink, sw: 2 });
    s += rect(xl + 40, y + 50, xr - xl - 60, d - 96, { fill: C.stone, stroke: C.ink, sw: 3 });
    s += rect(xl + 34, y + d - 46, (xr - xl - 48) / 2, 46, { fill: C.white, stroke: C.ink, sw: 3 });
    s += rect(xl + 34 + (xr - xl - 48) / 2, y + d - 46, (xr - xl - 48) / 2, 46, { fill: C.white, stroke: C.ink, sw: 3 });
    s += text((xl + xr + 20) / 2, y + 36, '뒤 여유', { size: 22, fill: C.mute, anchor: 'middle' });
    s += text((xl + xr + 20) / 2, y + d / 2 + 4, '냉장고', { size: 30, weight: 600, fill: C.sub, anchor: 'middle' });
    s += dimV(xr + 80, y, y + d, '700 이상');
    s += text(xl, y + d + 46, '위에서 본 모습 · 제품마다 다릅니다', { size: 22, fill: C.mute });
    return s;
  })(),
});
A.cards.push({
  label: 'FILLER',
  title: ['벽 끝은 필러로 맞춥니다'],
  sub: ['벽은 완전히 수직이 아니어서,', '양쪽에 30mm 마감판을 두고 붙입니다.'],
  body: (() => {
    const xl = 110, xr = 970, top = 214, fl = 800, fw = 22;
    let s = rect(xl, top, xr - xl, fl - top, { stroke: C.ink, sw: 3, fill: C.white });
    s += rect(xl, top, xr - xl, 22, { fill: C.stone, stroke: C.ink, sw: 2 });
    s += rect(xl, fl - 22, xr - xl, 22, { fill: C.stone, stroke: C.ink, sw: 2 });
    s += rect(xl, top + 22, fw, fl - top - 44, { fill: C.red });
    s += rect(xr - fw, top + 22, fw, fl - top - 44, { fill: C.red });
    const bw = (xr - xl - fw * 2) / 6;
    for (let i = 0; i <= 6; i++) s += line(xl + fw + bw * i, top + 22, xl + fw + bw * i, fl - 22, { sw: 2 });
    for (let i = 0; i < 6; i++) { const hx = xl + fw + bw * i + (i % 2 === 0 ? bw - 18 : 18); s += line(hx, 470, hx, 540, { sw: 3 }); }
    s += line(xl + fw / 2, 178, xl + fw / 2, top - 4, { stroke: C.red, sw: 2 }) + line(xr - fw / 2, 178, xr - fw / 2, top - 4, { stroke: C.red, sw: 2 });
    s += text(xl, 166, '필러 30', { size: 28, weight: 700, fill: C.red });
    s += text(xr, 166, '필러 30', { size: 28, weight: 700, fill: C.red, anchor: 'end' });
    return s;
  })(),
});
A.cards.push({
  dark: true, label: 'SAVE',
  title: ['숫자는 기준일 뿐,', '치수는 실측이 정합니다'],
  sub: ['저장해 두고 가구 계획할 때 꺼내 보세요.'],
  body: (() => {
    const y = 640, wh = C.white;
    let s = line(M, y, W - M, y, { stroke: wh, sw: 3 });
    for (let i = 0; i <= 24; i++) { const x = M + i * 39; s += line(x, y, x, y + (i % 5 === 0 ? 60 : 30), { stroke: wh, sw: 2 }); }
    s += rect(M + 39 * 4, 290, 39 * 11, y - 290, { stroke: wh, sw: 3, fill: C.ink });
    for (let k = 1; k < 3; k++) s += line(M + 39 * 4 + 143 * k, 290, M + 39 * 4 + 143 * k, y, { stroke: wh, sw: 2 });
    const mx = M + 39 * 15;
    s += line(mx, 230, mx, y + 90, { stroke: C.red, sw: 3 });
    s += poly([[mx, 262], [mx - 22, 222], [mx + 22, 222]], { fill: C.red });
    return s;
  })(),
});

// ---------- 게시물 B : 붙박이장 속 구성 ----------
const B = { dir: '02_붙박이장속구성', series: '주문제작 가구 · 붙박이장 속 편', basis: 'SJ 제작 도면 기준 · 구성은 예시 · 실측 후 확정', cards: [] };
const dk = { stroke: C.white, gfill: '#3A3A3A', fill: C.ink };
B.cards.push({
  dark: true, label: 'INSIDE',
  title: ['붙박이장 속은', '옷 종류로 나눕니다'],
  sub: ['짧은 옷 · 긴 옷 · 개는 옷'],
  body: moduleBox(150, 230, 260, 560, 'short', dk) + moduleBox(410, 230, 260, 560, 'long', dk) + moduleBox(670, 230, 260, 560, 'shelf', dk),
});
B.cards.push({
  label: 'SHORT',
  title: ['짧은 옷은 2단으로 겁니다'],
  sub: ['셔츠와 재킷은 길이가 짧아', '한 칸에 위아래 두 줄이 들어갑니다.'],
  body: moduleBox(330, 190, 420, 640, 'short', { accent: true, gw: 26, gap: 20 }),
});
B.cards.push({
  label: 'LONG',
  title: ['긴 옷 아래는 서랍입니다'],
  sub: ['코트와 원피스를 걸고 남는', '아래 공간에 서랍을 둡니다.'],
  body: moduleBox(330, 190, 420, 640, 'long', { accent: true, gw: 26, gap: 20 }),
});
B.cards.push({
  label: 'SHELF',
  title: ['니트는 선반에 둡니다'],
  sub: ['걸어 두면 늘어나는 옷은', '전체 선반 칸으로 계획합니다.'],
  body: moduleBox(330, 190, 420, 640, 'shelf', { accent: true }),
});
B.cards.push({
  label: 'RATIO',
  title: ['옷을 세면 칸 수가 나옵니다'],
  sub: ['짧은 옷이 많은 집의 예시입니다.', '짧은 칸 2 · 긴 칸 1'],
  body: (() => {
    let s = moduleBox(135, 190, 270, 540, 'short') + moduleBox(405, 190, 270, 540, 'short') + moduleBox(675, 190, 270, 540, 'long');
    [['짧은 옷', 270], ['짧은 옷', 540], ['긴 옷', 810]].forEach(([t, x]) => { s += text(x, 786, t, { size: 28, weight: 600, anchor: 'middle' }); });
    return s;
  })(),
});
B.cards.push({
  dark: true, label: 'SAVE',
  title: ['상담 전에 옷을', '세 가지로 세어 보세요'],
  sub: ['저장해 두면 옷장 계획이 쉬워집니다.'],
  body: (() => {
    const wh = C.white; let s = '';
    const cells = [[110, '짧은 옷'], [410, '긴 옷'], [710, '개는 옷']];
    cells.forEach(([x, t], i) => {
      const cx = x + 130;
      if (i < 2) {
        s += line(x + 20, 300, x + 240, 300, { stroke: wh, sw: 4 });
        for (let k = 0; k < 5; k++) s += rect(x + 42 + k * 38, 310, 24, i === 0 ? 150 : 290, { fill: '#3A3A3A', stroke: wh, sw: 1.5 });
      } else {
        for (let k = 0; k < 5; k++) s += rect(x + 40, 560 - k * 44, 180, 40, { fill: '#3A3A3A', stroke: wh, sw: 1.5 });
        s += line(x + 10, 602, x + 250, 602, { stroke: wh, sw: 4 });
      }
      s += text(cx, 680, t, { size: 28, weight: 600, fill: wh, anchor: 'middle' });
      s += rect(cx - 55, 710, 110, 80, { stroke: wh, sw: 2 });
      s += text(cx + 70, 764, '벌', { size: 26, fill: C.dSub });
    });
    return s;
  })(),
});

// ---------- 게시물 C : 진행 6단계 ----------
const Cc = { dir: '03_진행6단계', series: '주문제작 가구 · 진행 순서 편', basis: 'SJ DESIGN STUDIO 진행 기준', cards: [] };
function icon(n, cx, cy, r, col, accent) {
  // r: 반 크기
  let s = '';
  if (n === 1) { s += circle(cx - r * 0.3, cy - r * 0.1, r * 0.62, { stroke: col, sw: 3 }); s += circle(cx + r * 0.38, cy + r * 0.22, r * 0.5, { stroke: col, sw: 3 }); }
  if (n === 2) { s += line(cx - r, cy, cx + r, cy, { stroke: col, sw: 3 }); for (let i = 0; i <= 8; i++) { const x = cx - r + (2 * r / 8) * i; s += line(x, cy, x, cy - (i % 4 === 0 ? r * 0.55 : r * 0.28), { stroke: col, sw: 3 }); } }
  if (n === 3) { s += rect(cx - r, cy - r * 0.75, r * 2, r * 1.5, { stroke: col, sw: 3 }); s += line(cx - r / 3, cy - r * 0.75, cx - r / 3, cy + r * 0.75, { stroke: col, sw: 2 }) + line(cx + r / 3, cy - r * 0.75, cx + r / 3, cy + r * 0.75, { stroke: col, sw: 2 }) + line(cx + r / 3, cy, cx + r, cy, { stroke: col, sw: 2 }); }
  if (n === 4) { s += rect(cx - r * 0.8, cy - r * 0.8, r * 1.6, r * 1.6, { stroke: col, sw: 3 }); s += pline([[cx - r * 0.45, cy], [cx - r * 0.1, cy + r * 0.38], [cx + r * 0.5, cy - r * 0.4]], { stroke: accent, sw: 6 }); }
  if (n === 5) { for (let i = 0; i < 3; i++) s += rect(cx - r + i * r * 0.22, cy - r * 0.75 + i * r * 0.42, r * 1.55, r * 0.36, { stroke: col, sw: 3 }); }
  if (n === 6) { s += line(cx - r, cy - r, cx - r, cy + r * 0.8, { stroke: col, sw: 3 }) + line(cx - r, cy + r * 0.8, cx + r, cy + r * 0.8, { stroke: col, sw: 3 }); s += rect(cx - r, cy - r * 0.7, r * 1.25, r * 1.5, { stroke: col, sw: 3 }); s += line(cx - r * 0.375, cy - r * 0.7, cx - r * 0.375, cy + r * 0.8, { stroke: col, sw: 2 }); }
  return s;
}
const steps = ['상담', '실측', '도면', '사양 확정', '제작', '설치'];
Cc.cards.push({
  dark: true, label: 'PROCESS',
  title: ['주문제작 가구,', '상담부터 설치까지'],
  sub: ['6단계로 보는 진행 순서'],
  body: (() => {
    let s = '';
    for (let i = 0; i < 6; i++) {
      const cx = 240 + (i % 3) * 300, cy = 310 + Math.floor(i / 3) * 290;
      s += icon(i + 1, cx, cy, 78, C.white, C.red);
      s += text(cx, cy + 142, `${String(i + 1).padStart(2, '0')}  ${steps[i]}`, { size: 26, weight: 600, fill: C.white, anchor: 'middle' });
    }
    return s;
  })(),
});
Cc.cards.push({
  label: 'CONSULT', step: '01 상담',
  title: ['넣을 물건부터 확인합니다'],
  sub: ['수납할 물건과 함께 쓸 가전을 먼저 정리합니다.'],
  body: (() => {
    let s = '';
    const rows = [['그릇', 0], ['청소기', 1], ['가전', 2], ['이불', 3]];
    rows.forEach(([t, k], i) => {
      const y = 190 + i * 162, cy = y + 60;
      if (k === 0) for (let j = 0; j < 3; j++) s += rect(150, cy + 30 - j * 30, 130, 24, { fill: C.stone, stroke: C.ink, sw: 2 });
      if (k === 1) { s += rect(200, y, 30, 120, { fill: C.stone, stroke: C.ink, sw: 2 }); s += rect(170, y + 96, 90, 24, { fill: C.white, stroke: C.ink, sw: 2 }); }
      if (k === 2) { s += rect(140, y + 10, 150, 100, { fill: C.stone, stroke: C.ink, sw: 2 }); s += rect(154, y + 24, 86, 72, { fill: C.white, stroke: C.ink, sw: 2 }); s += circle(266, y + 44, 8, { stroke: C.ink, sw: 2 }); }
      if (k === 3) { s += rect(140, y + 6, 150, 52, { fill: C.stone, stroke: C.ink, sw: 2 }); s += rect(140, y + 58, 150, 52, { fill: C.stone, stroke: C.ink, sw: 2 }); }
      s += text(350, cy + 12, t, { size: 34, weight: 600 });
      s += line(350, y + 132, 930, y + 132, { stroke: C.line, sw: 1.5 });
      s += rect(870, cy - 30, 60, 60, { stroke: C.ink, sw: 2.5 });
      if (i < 2) s += pline([[884, cy], [898, cy + 15], [918, cy - 14]], { stroke: C.red, sw: 5 });
    });
    return s;
  })(),
});
Cc.cards.push({
  label: 'MEASURE', step: '02 실측',
  title: ['벽·천장·바닥을 직접 잽니다'],
  sub: ['콘센트와 배전함 위치까지 치수에 담습니다.'],
  body: (() => {
    const x = 210, y = 250, w = 720, h = 510;
    let s = rect(x, y, w, h, { stroke: C.ink, sw: 3, fill: C.note });
    s += dimH(x, x + w, 196, '', {}) + text(x + w / 2, 180, '가로', { size: 30, weight: 700, fill: C.red, anchor: 'middle' });
    s += dimV(160, y, y + h, '높이', { left: true, size: 30 });
    s += rect(x + 70, y + 70, 120, 160, { fill: C.white, stroke: C.ink, sw: 2 }) + text(x + 130, y + 264, '배전함', { size: 22, fill: C.sub, anchor: 'middle' });
    s += rect(x + w - 150, y + h - 140, 44, 44, { fill: C.white, stroke: C.ink, sw: 2 }) + circle(x + w - 136, y + h - 118, 4, { fill: C.ink }) + circle(x + w - 120, y + h - 118, 4, { fill: C.ink });
    s += text(x + w - 164, y + h - 150, '콘센트', { size: 22, fill: C.sub, anchor: 'end' });
    s += line(x, y + h - 118, x + w - 150, y + h - 118, { stroke: C.red, sw: 1.5 }) + line(x + w - 128, y + h - 96, x + w - 128, y + h, { stroke: C.red, sw: 1.5 });
    return s;
  })(),
});
Cc.cards.push({
  label: 'DRAWING', step: '03 도면',
  title: ['칸과 치수를 먼저 봅니다'],
  sub: ['제작 전에 구성과 치수를 도면으로 확인합니다.'],
  body: (() => {
    const x = 110, y = 290, mw = 250, h = 500, g = { stroke: C.ink, gfill: C.note };
    let s = moduleBox(x, y, mw, h, 'short', g) + moduleBox(x + mw, y, mw, h, 'long', g) + moduleBox(x + mw * 2, y, mw, h, 'shelf', g);
    for (let i = 0; i < 3; i++) s += dimH(x + mw * i, x + mw * (i + 1), 250, '', { color: C.ink });
    s += dimH(x, x + mw * 3, 196, '', {}) + text(x + mw * 1.5, 180, '전체 폭', { size: 30, weight: 700, fill: C.red, anchor: 'middle' });
    s += dimV(x + mw * 3 + 44, y, y + h, '높이', { size: 30 });
    return s;
  })(),
});
Cc.cards.push({
  label: 'BUILD',
  title: ['사양을 확정한 뒤', '제작에 들어갑니다'],
  sub: ['최종 사양을 함께 확인하고 나서 제작합니다.'],
  body: (() => {
    let s = '';
    [4, 5, 6].forEach((n, i) => {
      const cx = 220 + i * 320, cy = 500;
      s += icon(n, cx, cy, 110, C.ink, C.red);
      s += text(cx, cy + 200, `${String(n).padStart(2, '0')}  ${steps[n - 1]}`, { size: 30, weight: 700, anchor: 'middle' });
      if (i < 2) s += arrowH(cx + 136, cx + 190, cy, C.ink, 3);
    });
    return s;
  })(),
});
Cc.cards.push({
  dark: true, label: 'DM',
  title: ['도면이나 치수가 있으면', 'DM으로 보내 주세요'],
  sub: ['없으셔도 괜찮습니다.', '공간과 넣을 물건만 알려 주세요.'],
  body: (() => {
    const wh = C.white;
    let s = rect(200, 240, 400, 500, { stroke: wh, sw: 3, fill: C.ink });
    s += rect(260, 360, 280, 260, { stroke: wh, sw: 2 }) + line(353, 360, 353, 620, { stroke: wh, sw: 2 }) + line(447, 360, 447, 620, { stroke: wh, sw: 2 });
    s += dimH(260, 540, 320, '', { color: wh }) + dimV(240, 360, 620, '', { color: wh });
    s += line(260, 670, 420, 670, { stroke: '#6A6A6A', sw: 2 }) + line(260, 696, 360, 696, { stroke: '#6A6A6A', sw: 2 });
    s += arrowH(650, 900, 490, C.red, 6);
    return s;
  })(),
});

// ---------- 렌더 ----------
(async () => {
  const out = path.resolve(__dirname, '..', '2026-12_1차');
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: 1 });
  for (const post of [A, B, Cc]) {
    const dir = path.join(out, post.dir);
    fs.mkdirSync(dir, { recursive: true });
    for (let i = 0; i < post.cards.length; i++) {
      const c = post.cards[i];
      const svg = card({ ...c, idx: i + 1, total: post.cards.length, series: post.series, basis: post.basis });
      await page.setContent(`<html><body style="margin:0;background:#fff">${svg}</body></html>`);
      await page.evaluate(() => document.fonts.ready);
      const file = path.join(dir, `${String(i + 1).padStart(2, '0')}.png`);
      await page.screenshot({ path: file, clip: { x: 0, y: 0, width: W, height: H } });
    }
  }
  await browser.close();
  console.log('done');
})();
