/* SJ 매핑소스 — 고르는 창
   스케치업에 보내는 말: sketchup.sj_ready() / sj_source(id) / sj_place(json) / sj_paint(json) / sj_choose() / sj_rebuild()
   스케치업에서 오는 말: SJ.receive('init' | 'source' | 'status' | 'error', 값) */
(function () {
  'use strict';

  var HEAVY_FACES = 50000;
  var state = { libDir: '', sources: [], current: '', kind: 'c', data: {}, query: '', sort: 'n', picked: '' };

  function $(id) { return document.getElementById(id); }

  function call(name, arg) {
    if (!window.sketchup || typeof window.sketchup[name] !== 'function') { return; }
    if (arg === undefined) { window.sketchup[name](); } else { window.sketchup[name](arg); }
  }

  function remember(key, value) {
    try {
      if (value === undefined) { return window.localStorage.getItem(key); }
      window.localStorage.setItem(key, value);
    } catch (e) { /* 저장을 못 해도 쓰는 데는 지장이 없다 */ }
    return null;
  }

  function num(v) {
    var f = Number(v) || 0;
    return Math.abs(f - Math.round(f)) < 0.05 ? String(Math.round(f)) : f.toFixed(1);
  }

  function sizeText(list) { return list.map(num).join(' × '); }

  // 라이브러리 폴더 안의 파일을 가리키는 주소. 한글과 빈칸이 있는 경로도 열리게 조각마다 바꾼다.
  function fileUrl(rel) {
    var path = (state.libDir + '/' + rel).replace(/\\/g, '/');
    var parts = path.split('/').map(encodeURIComponent).join('/').replace(/^([A-Za-z])%3A/, '$1:');
    return (path.charAt(0) === '/' ? 'file://' : 'file:///') + parts;
  }

  function header(id) {
    for (var i = 0; i < state.sources.length; i += 1) {
      if (state.sources[i].id === id) { return state.sources[i]; }
    }
    return null;
  }

  function defaultKind(src) {
    if (!src.components) { return 'm'; }
    if (!src.materials) { return 'c'; }
    return /맵핑|매핑/.test(src.title) ? 'm' : 'c';
  }

  function setStatus(text, isError) {
    var el = $('status');
    el.textContent = text || '';
    el.className = isError ? 'status error' : 'status';
  }

  function haystack(kind, x) {
    if (kind === 'm') { return [x.name, num(x.tw), num(x.th)].join(' ').toLowerCase(); }
    return [x.name, x.def, x.from, x.tag, num(x.w), num(x.d), num(x.h),
      [num(x.w), num(x.d), num(x.h)].join('x')].join(' ').toLowerCase();
  }

  function visible(kind, list) {
    var words = state.query.toLowerCase().replace(/[×*]/g, 'x').split(/\s+/).filter(Boolean);
    var out = list.filter(function (x) {
      var hay = haystack(kind, x);
      return words.every(function (w) { return hay.indexOf(w) >= 0; });
    });
    var key = state.sort;
    if (key === 'name') {
      out.sort(function (a, b) {
        var an = a.name || a.def || '';
        var bn = b.name || b.def || '';
        return an.localeCompare(bn, 'ko') || a.n - b.n;
      });
    } else if (key === 'w' || key === 'h') {
      var field = kind === 'm' ? (key === 'w' ? 'tw' : 'th') : key;
      out.sort(function (a, b) { return (a[field] - b[field]) || a.n - b.n; });
    }
    return out;
  }

  function thumb(x) {
    var box = document.createElement('span');
    box.className = 'thumb';
    if (x.thumb) {
      var img = document.createElement('img');
      img.loading = 'lazy';
      img.alt = '';
      img.src = fileUrl(state.current + '/' + x.thumb);
      box.appendChild(img);
    } else {
      box.className = 'thumb blank';
      box.textContent = '미리보기 없음';
    }
    return box;
  }

  function line(cls, text) {
    var el = document.createElement('span');
    el.className = cls;
    el.textContent = text;
    return el;
  }

  function card(kind, x) {
    var el = document.createElement('button');
    var key = kind + x.n;
    el.type = 'button';
    el.className = state.picked === state.current + key ? 'card on' : 'card';
    el.appendChild(thumb(x));
    if (kind === 'm') {
      el.appendChild(line('cap', x.name || '이름 없음'));
      el.appendChild(line('sub', '무늬 ' + sizeText([x.tw, x.th])));
      el.title = (x.name || '') + '\n무늬 한 장 ' + sizeText([x.tw, x.th]) + ' mm';
    } else {
      var label = x.name || (x.from ? '묶음 ' + x.from : x.def) || '';
      el.appendChild(line('cap', sizeText([x.w, x.d, x.h])));
      el.appendChild(line('sub', label));
      el.title = [label, '가로 × 앞뒤 × 높이  ' + sizeText([x.w, x.d, x.h]) + ' mm',
        x.def ? '원본 이름 ' + x.def : '', x.tag ? '원본 태그 ' + x.tag : '',
        '면 ' + Number(x.faces || 0).toLocaleString('ko-KR') + '장'].filter(Boolean).join('\n');
      if (Number(x.faces) >= HEAVY_FACES) { el.appendChild(line('badge', '무거움')); }
    }
    el.addEventListener('click', function () {
      state.picked = state.current + key;
      var on = document.querySelector('.card.on');
      if (on) { on.className = 'card'; }
      el.className = 'card on';
      setStatus('가져오는 중…');
      call(kind === 'm' ? 'sj_paint' : 'sj_place', JSON.stringify({ id: state.current, n: x.n }));
    });
    return el;
  }

  function render() {
    var grid = $('grid');
    var empty = $('empty');
    var data = state.data[state.current];
    var src = header(state.current);
    grid.textContent = '';
    grid.className = state.kind === 'm' ? 'grid mats' : 'grid';
    $('tab-c').className = state.kind === 'c' ? 'tab on' : 'tab';
    $('tab-m').className = state.kind === 'm' ? 'tab on' : 'tab';
    if (src) {
      $('count-c').textContent = src.components;
      $('count-m').textContent = src.materials;
      $('tab-c').disabled = !src.components;
      $('tab-m').disabled = !src.materials;
    }
    if (!data) {
      empty.hidden = false;
      empty.textContent = '목록을 읽는 중…';
      return;
    }
    var all = state.kind === 'm' ? data.materials : data.items;
    var list = visible(state.kind, all);
    var piece = document.createDocumentFragment();
    list.forEach(function (x) { piece.appendChild(card(state.kind, x)); });
    grid.appendChild(piece);
    empty.hidden = list.length > 0;
    if (!list.length) {
      empty.textContent = all.length ? '찾는 것이 없습니다. 다른 낱말이나 치수로 찾아보세요.'
        : (state.kind === 'm' ? '이 소스에는 무늬가 있는 재질이 없습니다.' : '이 소스에는 구성요소가 없습니다.');
    }
    $('meta').textContent = data.title + ' · ' + (state.kind === 'm' ? '재질 ' : '구성요소 ') +
      list.length + (list.length === all.length ? '' : ' / ' + all.length) + '개 · 뽑은 때 ' + (data.built || '');
    $('main').scrollTop = 0;
  }

  function choose(id, keepKind) {
    var src = header(id);
    if (!src) { return; }
    state.current = id;
    if (!keepKind) { state.kind = defaultKind(src); }
    $('source').value = id;
    remember('sj_sources_last', id);
    render();
    if (!state.data[id]) { call('sj_source', id); }
  }

  function init(payload) {
    state.libDir = payload.lib_dir || '';
    state.sources = payload.sources || [];
    state.data = {};
    var ok = payload.ok && state.sources.length > 0;
    $('bar').hidden = !ok;
    $('setup').hidden = ok;
    $('grid').textContent = '';
    $('empty').hidden = true;
    if (!ok) {
      $('meta').textContent = state.libDir || '';
      setStatus('');
      return;
    }
    var select = $('source');
    select.textContent = '';
    state.sources.forEach(function (s) {
      var opt = document.createElement('option');
      opt.value = s.id;
      opt.textContent = s.title + '  (' + (s.components + s.materials) + ')';
      select.appendChild(opt);
    });
    var last = remember('sj_sources_last');
    setStatus('넣을 것을 누르세요. 구성요소는 누른 뒤 모델에서 놓을 자리를, 재질은 칠할 면을 누릅니다.');
    choose(header(last) ? last : state.sources[0].id);
  }

  window.SJ = {
    receive: function (name, payload) {
      if (name === 'init') {
        init(payload);
      } else if (name === 'source') {
        state.data[payload.id] = payload;
        if (payload.id === state.current) { render(); }
      } else if (name === 'status') {
        setStatus(payload.text);
      } else if (name === 'error') {
        setStatus(payload.message, true);
      }
    }
  };

  document.addEventListener('DOMContentLoaded', function () {
    $('source').addEventListener('change', function () { choose($('source').value); });
    $('tab-c').addEventListener('click', function () { state.kind = 'c'; render(); });
    $('tab-m').addEventListener('click', function () { state.kind = 'm'; render(); });
    $('search').addEventListener('input', function () { state.query = $('search').value; render(); });
    $('sort').addEventListener('change', function () { state.sort = $('sort').value; render(); });
    $('choose').addEventListener('click', function () { call('sj_choose'); });
    $('setup-choose').addEventListener('click', function () { call('sj_choose'); });
    $('setup-build').addEventListener('click', function () { call('sj_rebuild'); });
    call('sj_ready');
  });
}());
