# encoding: UTF-8
# 뽑아 둔 라이브러리를 실제 스케치업에서 써 본다.
#   1) 항목 불러오기: 크기, 원점(최소 모서리), 출처 기록, 딸려 온 태그, 두 번 불러오지 않는지
#   2) 재질 불러오기: 무늬, 무늬 크기, 페인트통에 담기는지
#   3) 고르는 창: 실제 창에 목록과 미리보기 그림이 뜨는지, 눌렀을 때 모델에 들어오는지
# job.json: { "lib_dir", "per_source": 3 (0이면 전부) }
def sjs_purge(m)
  m.entities.clear!
  m.definitions.purge_unused
  m.materials.purge_unused
  m.layers.purge_unused
end

def sjs_check_item(m, lib, idx, it)
  s = SJDesign::Sources
  d = s::Importer.definition(m, lib, idx, it)
  again = s::Importer.definition(m, lib, idx, it)
  inst = m.entities.add_instance(d, Geom::Transformation.new)
  bb = inst.bounds
  got = [bb.width, bb.height, bb.depth].map { |v| (v.to_f * 25.4).round(1) }
  min = bb.min.to_a.map { |v| (v.to_f * 25.4).round(2) }
  want = [it['w'], it['d'], it['h']]
  bad = []
  bad << "크기 #{got.inspect} != #{want.inspect}" unless got.zip(want).all? { |a, b| (a - b).abs <= 0.2 }
  bad << "원점 #{min.inspect}" unless min.all? { |v| v.abs <= 0.05 }
  bad << '같은 항목을 두 번 불러옴' unless again == d
  key = "#{idx['id']}/c/#{it['n']}"
  bad << '출처 기록 없음' unless d.get_attribute('SJ_SOURCE', 'source') == idx['file'] && d.get_attribute('SJ_SOURCE', 'key') == key
  bad << '설명 없음' unless d.description.to_s.include?(idx['title'])
  bad << "태그가 딸려 옴 #{m.layers.map(&:name).inspect}" unless m.layers.length == 1
  bad << '배율이 1이 아님' unless [inst.transformation.xscale, inst.transformation.yscale, inst.transformation.zscale].all? { |x| (x - 1.0).abs < 1e-6 }
  m.entities.erase_entities(inst)
  bad
end

def sjs_check_material(m, lib, idx, mt)
  s = SJDesign::Sources
  mat = s::Importer.paint(m, lib, idx, mt)
  bad = []
  bad << '무늬 없음' unless mat.texture
  bad << '페인트통에 담기지 않음' unless m.materials.current == mat
  bad << '출처 기록 없음' unless mat.get_attribute('SJ_SOURCE', 'source') == idx['file']
  if mat.texture
    tw = (mat.texture.width.to_f * 25.4).round(1)
    bad << "무늬 크기 #{tw} != #{mt['tw']}" unless (tw - mt['tw']).abs <= 0.2
  end
  bad << '같은 재질을 두 번 불러옴' unless s::Importer.paint(m, lib, idx, mt) == mat
  bad
end

SJS_PROBE = <<'JS'.freeze
(function () {
  var imgs = Array.prototype.slice.call(document.images, 0, 6);
  sketchup.sj_probe(JSON.stringify({
    step: STEP,
    cards: document.querySelectorAll('.card').length,
    firstImagesLoaded: imgs.filter(function (i) { return i.complete && i.naturalWidth > 0; }).length,
    firstImage: imgs.length ? imgs[0].src : '',
    sources: document.getElementById('source').options.length,
    kind: document.querySelector('.tab.on') ? document.querySelector('.tab.on').id : '',
    setupHidden: document.getElementById('setup').hidden,
    status: document.getElementById('status').textContent,
    statusClass: document.getElementById('status').className,
    meta: document.getElementById('meta').textContent
  }));
}());
JS

def sjs_task(m, out)
  s = SJDesign::Sources
  job = JSON.parse(File.read(File.join(SJS_DIR, 'job.json'), encoding: 'UTF-8'))
  lib = job['lib_dir']
  list = s::Library.read_list(lib)
  raise "라이브러리를 읽지 못했습니다: #{lib}" unless list
  per = job['per_source'].to_i
  sjs_purge(m)
  rows = []
  list['sources'].each do |h|
    idx = s::Library.read_source(lib, h['id'])
    items = idx['items']
    pick = per.zero? ? items : [items.first, items[items.length / 2], items.last].compact.uniq.first(per)
    pick.each do |it|
      bad = begin
        sjs_check_item(m, lib, idx, it)
      rescue StandardError => e
        ["오류 #{e.class}: #{e.message}"]
      end
      rows << { 'source' => idx['title'], 'kind' => 'c', 'n' => it['n'], 'bad' => bad }
      sjs_log("FAIL #{idx['title']} 항목 #{it['n']}: #{bad.join(' / ')}") unless bad.empty?
    end
    mats = idx['materials']
    mpick = per.zero? ? mats : [mats.first, mats.last].compact.uniq
    mpick.each do |mt|
      bad = begin
        sjs_check_material(m, lib, idx, mt)
      rescue StandardError => e
        ["오류 #{e.class}: #{e.message}"]
      end
      rows << { 'source' => idx['title'], 'kind' => 'm', 'n' => mt['n'], 'bad' => bad }
      sjs_log("FAIL #{idx['title']} 재질 #{mt['n']}: #{bad.join(' / ')}") unless bad.empty?
    end
    sjs_log("checked #{idx['title']} · 항목 #{pick.length} · 재질 #{mpick.length}")
    sjs_purge(m)
  end
  failed = rows.count { |r| !r['bad'].empty? }
  File.write(File.join(out, 'import.json'), JSON.pretty_generate(rows), encoding: 'UTF-8')
  sjs_log("IMPORT checked #{rows.length} · failed #{failed}")

  # 창: 이 보조 창 안에서만 라이브러리 자리를 시험용으로 바꾸고, 창이 보낸 답을 받는 길을 하나 더한다.
  probes = []
  s::Dialog.define_singleton_method(:lib_dir) { lib }
  real_bind = s::Dialog.method(:bind)
  s::Dialog.define_singleton_method(:bind) do |dialog|
    real_bind.call(dialog)
    dialog.add_action_callback('sj_probe') do |_ctx, text|
      probes << JSON.parse(text)
      sjs_log("DIALOG #{text}")
    end
  end
  dlg = s::Dialog.show
  ask = proc { |step| dlg.execute_script(SJS_PROBE.sub('STEP', step.to_s)) }
  UI.start_timer(4.0, false) do
    ask.call(1)
    dlg.execute_script("document.querySelector('.card').click()")
  end
  UI.start_timer(7.0, false) do
    ask.call(2)
    placed = m.definitions.count { |d| d.get_attribute('SJ_SOURCE', 'key').to_s.include?('/c/') }
    sjs_log("after click: definitions from library #{placed} · tool #{m.tools.active_tool_name}")
    dlg.execute_script("document.getElementById('tab-m').click(); var c = document.querySelector('.card'); if (c) { c.click(); }")
  end
  UI.start_timer(10.0, false) do
    ask.call(3)
    cur = m.materials.current
    sjs_log("after material click: current #{cur ? cur.display_name : 'none'} · key #{cur ? cur.get_attribute('SJ_SOURCE', 'key') : ''}")
  end
  UI.start_timer(12.0, false) do
    File.write(File.join(out, 'dialog.json'), JSON.pretty_generate(probes), encoding: 'UTF-8')
    dlg.close
    sjs_finish(failed.zero? && probes.length == 3 ? 'done' : 'failed')
  end
  :later
end
