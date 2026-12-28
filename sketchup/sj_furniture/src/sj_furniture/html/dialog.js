/* SJ 가구설계 — 입력 창 동작
   계산은 전부 Ruby(core.rb)가 한다. 이 파일은 입력값을 모아 보내고, 돌아온 부재 목록으로 정면도를 그린다.
   구형 SketchUp(CEF 64)에서도 돌도록 ?. ?? 같은 최신 문법은 쓰지 않는다. */
(function () {
  'use strict';

  var meta = null;        // 가구 종류·칸 구성 목록 (Ruby → init)
  var params = null;      // 현재 입력값
  var result = null;      // 마지막으로 성공한 계산 결과
  var lastError = null;
  var showDoors = false;
  var previewTimer = null;
  var resizeTimer = null;

  var INK = '#111111', SUB = '#5C5C5C', MUTE = '#8A8A8A', LINE = '#D9D9D9', NOTE = '#F3F3F1', STONE = '#E9E7E1';
  var OPT_UNIT = { shelves: '개', drawers: '단', open_h: 'mm', tiers: '단' };
  var MAX_BAYS = 12;

  function $(id) { return document.getElementById(id); }
  function clone(obj) { return JSON.parse(JSON.stringify(obj)); }
  function esc(text) {
    return String(text).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }
  function el(tag, cls, text) {
    var node = document.createElement(tag);
    if (cls) { node.className = cls; }
    if (text !== undefined && text !== null) { node.textContent = text; }
    return node;
  }
  function fmt(n) {
    var v = Math.round(Number(n) * 10) / 10;
    return String(v);
  }

  // ---- SketchUp 연결 ----

  function call(name, arg) {
    var bridge = window.sketchup;
    if (!bridge || typeof bridge[name] !== 'function') { return false; }
    if (arg === undefined) { bridge[name](); } else { bridge[name](arg); }
    return true;
  }

  function send(name) {
    if (!call(name, JSON.stringify(params))) {
      setStatus('SketchUp 안에서 열어야 동작합니다.', true);
    }
  }

  function typeMeta(key) {
    var want = key || params.type;
    for (var i = 0; i < meta.types.length; i++) {
      if (meta.types[i].key === want) { return meta.types[i]; }
    }
    return meta.types[0];
  }

  // ---- 상태 표시 ----

  function setStatus(message, isError) {
    var node = $('status');
    node.textContent = message || '';
    node.className = isError ? 'status error' : 'status';
  }

  function schedulePreview() {
    if (previewTimer) { clearTimeout(previewTimer); }
    previewTimer = setTimeout(function () {
      previewTimer = null;
      call('sj_preview', JSON.stringify(params));
    }, 120);
  }

  // ---- 입력 폼 ----

  function renderTypes() {
    var box = $('types');
    box.innerHTML = '';
    meta.types.forEach(function (type) {
      var button = el('button', type.key === params.type ? 'on' : '', type.label);
      button.type = 'button';
      button.setAttribute('aria-pressed', type.key === params.type ? 'true' : 'false');
      button.addEventListener('click', function () {
        if (type.key === params.type) { return; }
        var keep = { doors_open: params.doors_open, with_dims: params.with_dims };
        params = clone(type.defaults);
        params.doors_open = keep.doors_open;
        params.with_dims = keep.with_dims;
        renderAll();
        setStatus('');
        schedulePreview();
      });
      box.appendChild(button);
    });
  }

  function fillFields() {
    var nodes = document.querySelectorAll('[data-key]');
    for (var i = 0; i < nodes.length; i++) {
      var node = nodes[i];
      var key = node.getAttribute('data-key');
      if (node.tagName === 'SELECT') {
        if (!node.options.length) {
          Object.keys(meta.sides).forEach(function (side) {
            var option = el('option', '', meta.sides[side]);
            option.value = side;
            node.appendChild(option);
          });
        }
        node.value = params[key];
      } else if (node.type === 'checkbox') {
        node.checked = !!params[key];
      } else {
        node.value = params[key] === null || params[key] === undefined ? '' : params[key];
      }
    }
    syncSideWidths();
    var counter = document.querySelectorAll('[data-show="counter"]');
    for (var j = 0; j < counter.length; j++) {
      counter[j].hidden = !(params.type === 'base' || Number(params.counter_t) > 0);
    }
  }

  function syncSideWidths() {
    ['left', 'right'].forEach(function (side) {
      var input = document.querySelector('[data-key="' + side + '_w"]');
      if (input) { input.disabled = params[side] === 'none'; }
    });
  }

  function bindFields() {
    var nodes = document.querySelectorAll('[data-key]');
    for (var i = 0; i < nodes.length; i++) {
      (function (node) {
        var key = node.getAttribute('data-key');
        var handler = function () {
          if (node.type === 'checkbox') {
            params[key] = node.checked;
          } else if (node.tagName === 'SELECT') {
            params[key] = node.value;
            // 마감 종류를 바꾸면 폭도 그 종류의 기본값으로 맞춘다(EP = 도어 두께, 필러 = 30).
            var widthInput = document.querySelector('[data-key="' + key + '_w"]');
            if (widthInput && node.value !== 'none') {
              params[key + '_w'] = node.value === 'ep' ? (Number(params.door_t) || 18) : 30;
              widthInput.value = params[key + '_w'];
            }
            syncSideWidths();
          } else {
            params[key] = node.value === '' ? '' : Number(node.value);
          }
          schedulePreview();
        };
        node.addEventListener('input', handler);
        node.addEventListener('change', handler);
        if (node.type === 'number') {
          // 비워 두고 나가면 실제로 적용된 값을 다시 보여 준다.
          node.addEventListener('blur', function () {
            if (node.value === '' && result && result.params[key] !== undefined && !lastError) {
              node.value = result.params[key];
              params[key] = result.params[key];
            }
          });
        }
      })(nodes[i]);
    }
  }

  function renderBays() {
    var box = $('bays');
    var type = typeMeta();
    box.innerHTML = '';

    params.bays.forEach(function (bay, index) {
      var row = el('div', 'bay');
      row.setAttribute('data-bay', index);
      var main = el('div', 'bay-main');
      main.appendChild(el('span', 'bay-no', String(index + 1)));

      var width = el('input');
      width.type = 'number';
      width.min = '0';
      width.step = '1';
      width.placeholder = '자동';
      width.setAttribute('aria-label', (index + 1) + '번 칸 너비');
      width.value = bay.w === null || bay.w === undefined ? '' : bay.w;
      width.addEventListener('input', function () {
        bay.w = width.value === '' ? null : Number(width.value);
        schedulePreview();
      });
      main.appendChild(width);

      var select = el('select');
      select.setAttribute('aria-label', (index + 1) + '번 칸 구성');
      var keys = type.layouts.slice();
      if (keys.indexOf(bay.layout) < 0) { keys.push(bay.layout); }
      keys.forEach(function (key) {
        var option = el('option', '', meta.layouts[key].label);
        option.value = key;
        select.appendChild(option);
      });
      select.value = bay.layout;
      select.addEventListener('change', function () {
        bay.layout = select.value;
        var defaults = type.layout_defaults[bay.layout];
        if (defaults) {
          Object.keys(defaults).forEach(function (key) { bay[key] = defaults[key]; });
        }
        renderBays();
        var again = document.querySelector('.bay[data-bay="' + index + '"] select');
        if (again) { again.focus(); }
        schedulePreview();
      });
      main.appendChild(select);
      row.appendChild(main);

      var opts = el('div', 'bay-opts');
      meta.layouts[bay.layout].opts.forEach(function (key) {
        var label = el('label', key === 'open_h' ? 'bay-opt wide' : 'bay-opt');
        label.appendChild(document.createTextNode(meta.opt_labels[key]));
        var input = el('input');
        input.type = 'number';
        input.min = key === 'shelves' ? '0' : '1';
        input.step = key === 'open_h' ? '10' : '1';
        input.value = bay[key];
        input.addEventListener('input', function () {
          if (input.value === '') { return; }
          bay[key] = Number(input.value);
          schedulePreview();
        });
        label.appendChild(input);
        label.appendChild(el('i', '', OPT_UNIT[key]));
        opts.appendChild(label);
      });
      row.appendChild(opts);
      box.appendChild(row);
    });

    $('bayCount').textContent = params.bays.length + '칸';
    $('bayMinus').disabled = params.bays.length <= 1;
    $('bayPlus').disabled = params.bays.length >= MAX_BAYS;
  }

  function changeBayCount(delta) {
    if (delta > 0 && params.bays.length < MAX_BAYS) {
      var copy = clone(params.bays[params.bays.length - 1]);
      copy.w = null;
      params.bays.push(copy);
    } else if (delta < 0 && params.bays.length > 1) {
      params.bays.pop();
    }
    renderBays();
    schedulePreview();
  }

  function focusBay(index) {
    var row = document.querySelector('.bay[data-bay="' + index + '"]');
    if (!row) { return; }
    row.scrollIntoView({ block: 'center' });
    row.className = 'bay flash';
    setTimeout(function () { row.className = 'bay'; }, 900);
    var select = row.querySelector('select');
    if (select) { select.focus(); }
  }

  function renderAll() {
    renderTypes();
    fillFields();
    renderBays();
  }

  // ---- 결과 반영 ----

  function applyResult() {
    var box = $('previewBox');
    var errorBox = $('previewError');
    if (lastError) {
      box.className = 'preview-box stale';
      errorBox.textContent = lastError;
      errorBox.hidden = false;
      setStatus('치수를 확인해 주세요.', true);
    } else {
      box.className = 'preview-box';
      errorBox.hidden = true;
      if ($('status').className === 'status error') { setStatus(''); }
    }
    $('btnBuild').disabled = !!lastError || !result;
    $('btnApply').disabled = !!lastError || !result;
    $('btnCut').disabled = !!lastError || !result;
    if (!result) { return; }

    $('summary').textContent = result.type_label + ' · ' + result.summary;
    var body = result.frame.zt - result.frame.zb;
    $('sizeHint').textContent = '몸통 높이 ' + fmt(body) + ' · 몸통 깊이 ' + fmt(result.size.d - result.frame.yb0) +
      (result.frame.yb0 > 0 ? ' (도어 ' + fmt(result.params.door_t) + ' + 틈 2 제외)' : '');

    // 자동 칸에는 계산된 너비를 흐리게 보여 준다.
    var rows = document.querySelectorAll('.bay');
    for (var i = 0; i < rows.length; i++) {
      var input = rows[i].querySelector('.bay-main input');
      var bay = result.bays[i];
      if (input && bay) { input.placeholder = bay.auto ? '자동 ' + fmt(bay.w) : '자동'; }
    }

    var notes = $('notes');
    if (!lastError && result.warnings.length) {
      var html = '<div class="kicker">CHECK</div><h2>확인할 점</h2><ul>';
      result.warnings.forEach(function (warning) { html += '<li>' + esc(warning) + '</li>'; });
      notes.innerHTML = html + '</ul>';
      notes.hidden = false;
    } else {
      notes.hidden = true;
    }
    draw();
    if (!$('sheet').hidden) { renderSheet(); }
  }

  // ---- 정면도 ----

  var FRONT = { fill: STONE, stroke: INK, sw: 1 };
  var CARCASS = { fill: '#FFFFFF', stroke: INK, sw: 0.9 };
  var STYLES = {
    back: { fill: NOTE, stroke: 'none', sw: 0 },
    side: CARCASS, top: CARCASS, bottom: CARCASS, fixed: CARCASS, rail: CARCASS,
    shelf: { fill: '#FFFFFF', stroke: SUB, sw: 0.8 },
    door: FRONT, drawer_front: FRONT, filler: FRONT, ep: FRONT, molding: FRONT, base: FRONT,
    counter: { fill: INK, stroke: INK, sw: 1 }
  };
  var HIDDEN_KINDS = { drawer_side: 1, drawer_end: 1, drawer_bottom: 1, base_back: 1 };
  var ZONE_TEXT = { open: '가전 자리' };

  function draw() {
    var svg = $('preview');
    if (!result) { svg.innerHTML = ''; return; }

    var boxWidth = $('previewBox').clientWidth || 400;
    var W = result.size.w, H = result.size.h;
    var padL = 46, padR = 18, padT = 16, padB = 50;
    var scale = Math.min((boxWidth - padL - padR) / W, 330 / H);
    var drawW = W * scale, drawH = H * scale;
    var ox = padL + (boxWidth - padL - padR - drawW) / 2;
    var oy = padT;
    var height = Math.round(padT + drawH + padB);
    function X(x) { return ox + x * scale; }
    function Y(z) { return oy + (H - z) * scale; }
    function r2(v) { return Math.round(v * 100) / 100; }

    var out = [];
    function rect(x, z, dx, dz, style, extra) {
      out.push('<rect x="' + r2(X(x)) + '" y="' + r2(Y(z + dz)) + '" width="' + r2(dx * scale) + '" height="' +
        r2(dz * scale) + '" fill="' + style.fill + '" stroke="' + style.stroke + '" stroke-width="' + style.sw + '"' +
        (extra || '') + '/>');
    }
    function line(x1, y1, x2, y2, color, width, dash) {
      out.push('<line x1="' + r2(x1) + '" y1="' + r2(y1) + '" x2="' + r2(x2) + '" y2="' + r2(y2) + '" stroke="' +
        color + '" stroke-width="' + width + '"' + (dash ? ' stroke-dasharray="' + dash + '"' : '') + '/>');
    }
    function label(x, y, text, color, opts) {
      opts = opts || {};
      var size = opts.size || 10.5;
      var width = String(text).length * size * 0.6 + 6;
      var transform = opts.rotate ? ' transform="rotate(-90 ' + r2(x) + ' ' + r2(y) + ')"' : '';
      if (opts.plate !== false) {
        out.push('<rect x="' + r2(x - width / 2) + '" y="' + r2(y - size / 2 - 2) + '" width="' + r2(width) +
          '" height="' + (size + 4) + '" fill="' + (opts.plate || '#FFFFFF') + '"' + transform + '/>');
      }
      out.push('<text x="' + r2(x) + '" y="' + r2(y) + '" font-size="' + size + '" fill="' + color +
        '" text-anchor="middle" dominant-baseline="central"' + (opts.bold ? ' font-weight="700"' : '') +
        transform + '>' + esc(text) + '</text>');
    }

    // 뒤에 있는 부재부터 그린다(Y가 큰 쪽이 뒤).
    var parts = result.parts.filter(function (part) {
      if (HIDDEN_KINDS[part.kind]) { return false; }
      if (part.kind === 'door' && !showDoors) { return false; }
      return true;
    }).sort(function (a, b) { return (b.y + b.dy) - (a.y + a.dy); });

    parts.forEach(function (part) {
      if (part.shape === 'rod') {
        var zc = part.z + part.dz / 2;
        line(X(part.x), Y(zc), X(part.x + part.dx), Y(zc), SUB, Math.max(1.6, part.dz * scale));
        return;
      }
      rect(part.x, part.z, part.dx, part.dz, STYLES[part.kind] || CARCASS);
      if (part.kind === 'door') {
        var hingeX = part.hinge === 'right' ? part.x + part.dx : part.x;
        var freeX = part.hinge === 'right' ? part.x : part.x + part.dx;
        var mid = Y(part.z + part.dz / 2);
        line(X(hingeX), mid, X(freeX), Y(part.z), MUTE, 0.7, '4 3');
        line(X(hingeX), mid, X(freeX), Y(part.z + part.dz), MUTE, 0.7, '4 3');
      }
    });

    // 칸 안쪽: 내경 높이, 빈칸 표시
    result.bays.forEach(function (bay) {
      var cx = X(bay.x + bay.w / 2);
      if (bay.layout === 'gap') {
        out.push('<rect x="' + r2(X(bay.x) + 3) + '" y="' + r2(Y(result.frame.zt) + 3) + '" width="' +
          r2(bay.w * scale - 6) + '" height="' + r2(result.frame.zt * scale - 6) + '" fill="none" stroke="' + MUTE +
          '" stroke-width="0.8" stroke-dasharray="4 3"/>');
        if (bay.w * scale > 34) { label(cx, Y(result.frame.zt / 2), '빈칸', MUTE, { plate: false }); }
        return;
      }
      if (showDoors) { return; }
      bay.zones.forEach(function (zone) {
        if (zone.kind === 'drawers') { return; }
        var px = (zone.dim_hi - zone.dim_lo) * scale;
        if (px < 20 || bay.w * scale < 34) { return; }
        var y1 = Y(zone.dim_hi) + 2, y2 = Y(zone.dim_lo) - 2;
        line(cx, y1, cx, y2, MUTE, 0.7);
        line(cx - 3, y1, cx + 3, y1, MUTE, 0.7);
        line(cx - 3, y2, cx + 3, y2, MUTE, 0.7);
        var cy = (y1 + y2) / 2;
        label(cx, cy, String(Math.round(zone.dim_hi - zone.dim_lo)), SUB, {});
        if (ZONE_TEXT[zone.kind] && px > 70 && bay.w * scale > 60) {
          label(cx, cy + 16, ZONE_TEXT[zone.kind], MUTE, { size: 10 });
        }
      });
    });

    // 바닥선
    line(ox - 10, Y(0), ox + drawW + 10, Y(0), INK, 1);

    // 칸 너비 · 좌우 마감 폭
    var y0 = Y(0);
    var edges = [];
    var segments = [];
    var left = result.params.left === 'none' ? 0 : Number(result.params.left_w);
    var right = result.params.right === 'none' ? 0 : Number(result.params.right_w);
    if (left > 0) { segments.push({ x: 0, w: left }); }
    result.bays.forEach(function (bay) { segments.push({ x: bay.x, w: bay.w, bay: bay.no }); });
    if (right > 0) { segments.push({ x: W - right, w: right }); }
    segments.forEach(function (seg) {
      edges.push(seg.x);
      if (segments.length > 1 && seg.w * scale >= 26) {
        label(X(seg.x + seg.w / 2), y0 + 15, fmt(seg.w), SUB, { plate: false });
      }
    });
    edges.push(W);
    edges.forEach(function (x) { line(X(x), y0 + 4, X(x), y0 + 9, MUTE, 0.8); });

    // 전체 너비 · 높이
    var yw = y0 + 36;
    line(X(0), yw, X(W), yw, INK, 0.8);
    line(X(0), yw - 4, X(0), yw + 4, INK, 0.8);
    line(X(W), yw - 4, X(W), yw + 4, INK, 0.8);
    label(X(W / 2), yw, fmt(W), INK, { bold: true, size: 11.5 });

    var xh = ox - 24;
    line(xh, Y(0), xh, Y(H), INK, 0.8);
    line(xh - 4, Y(0), xh + 4, Y(0), INK, 0.8);
    line(xh - 4, Y(H), xh + 4, Y(H), INK, 0.8);
    label(xh, Y(H / 2), fmt(H), INK, { bold: true, size: 11.5, rotate: true });

    // 칸 클릭 영역
    result.bays.forEach(function (bay, index) {
      out.push('<rect class="hit" data-bay="' + index + '" x="' + r2(X(bay.x)) + '" y="' + r2(Y(H)) + '" width="' +
        r2(bay.w * scale) + '" height="' + r2(drawH) + '"><title>' + bay.no + '번 칸 설정으로 이동</title></rect>');
    });

    svg.setAttribute('viewBox', '0 0 ' + boxWidth + ' ' + height);
    svg.setAttribute('height', height);
    svg.innerHTML = out.join('');
  }

  // ---- 재단 목록 ----

  function renderSheet() {
    if (!result) { return; }
    var cut = result.cutlist;
    $('sheetTitle').textContent = result.title;

    var totals = '';
    cut.materials.forEach(function (material) {
      var value = material.sheets ? '원장 약 ' + material.sheets + '장' : material.qty + '개';
      var detail = material.sheets ? material.qty + '장 · ' + material.area.toFixed(2) + '㎡' : '';
      totals += '<div class="total"><span>' + esc(material.label) + (detail ? ' <small>' + detail + '</small>' : '') +
        '</span><b>' + value + '</b></div>';
    });
    $('sheetTotals').innerHTML = totals;

    var rows = '';
    var current = null;
    cut.rows.forEach(function (row) {
      if (row.material !== current) {
        current = row.material;
        rows += '<tr class="group"><td colspan="4">' + esc(row.material_label) + '</td></tr>';
      }
      rows += '<tr><td>' + esc(row.name) + '</td><td class="num">' + esc(row.spec) + '</td><td class="num">' +
        row.qty + '</td><td class="where">' + esc(row.where) + '</td></tr>';
    });
    $('sheetRows').innerHTML = rows;
    $('sheetNote').textContent = cut.note + ' 뒷판은 측판 사이에 끼우는 기준, 엣지·경첩·레일 등 철물은 포함하지 않습니다.';
  }

  // ---- Ruby → 창 ----

  function receive(name, payload) {
    if (name === 'init') {
      meta = payload;
      params = payload.params;
      renderAll();
      schedulePreview();
    } else if (name === 'preview') {
      if (payload.ok) {
        result = payload.result;
        lastError = null;
      } else {
        lastError = payload.error;
      }
      applyResult();
    } else if (name === 'load') {
      params = payload.params;
      renderAll();
      setStatus('선택한 가구의 설정을 불러왔습니다. 고친 뒤 [선택 가구에 적용]을 누르세요.');
      schedulePreview();
    } else if (name === 'done') {
      setStatus(payload.message);
    } else if (name === 'error') {
      setStatus(payload.message, true);
    }
  }

  window.SJ = { receive: receive };

  document.addEventListener('DOMContentLoaded', function () {
    bindFields();
    $('bayMinus').addEventListener('click', function () { changeBayCount(-1); });
    $('bayPlus').addEventListener('click', function () { changeBayCount(1); });
    $('viewInside').addEventListener('click', function () { setView(false); });
    $('viewDoors').addEventListener('click', function () { setView(true); });
    $('btnBuild').addEventListener('click', function () { send('sj_build'); });
    $('btnApply').addEventListener('click', function () { send('sj_apply'); });
    $('btnCsv').addEventListener('click', function () { send('sj_csv'); });
    $('btnLoad').addEventListener('click', function () {
      if (!call('sj_load')) { setStatus('SketchUp 안에서 열어야 동작합니다.', true); }
    });
    $('btnCut').addEventListener('click', function () { renderSheet(); $('sheet').hidden = false; $('sheetClose').focus(); });
    $('sheetClose').addEventListener('click', function () { $('sheet').hidden = true; $('btnCut').focus(); });
    $('preview').addEventListener('click', function (event) {
      var target = event.target;
      if (target && target.getAttribute && target.getAttribute('class') === 'hit') {
        focusBay(Number(target.getAttribute('data-bay')));
      }
    });
    document.addEventListener('keydown', function (event) {
      if (event.key === 'Escape' && !$('sheet').hidden) { $('sheet').hidden = true; $('btnCut').focus(); }
    });
    window.addEventListener('resize', function () {
      if (resizeTimer) { clearTimeout(resizeTimer); }
      resizeTimer = setTimeout(draw, 80);
    });
    if (!call('sj_ready')) {
      setStatus('SketchUp 안에서 열어야 동작합니다.', true);
    }
  });

  function setView(doors) {
    showDoors = doors;
    $('viewInside').className = doors ? '' : 'on';
    $('viewDoors').className = doors ? 'on' : '';
    draw();
  }
})();
