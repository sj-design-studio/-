# frozen_string_literal: true

# 확장 전체를 가짜 SketchUp(공식 API 정의 기반) 위에서 실제로 돌려 본다:
# 로드 → 메뉴/툴바 → 창 열기 → 미리보기 → 만들기 → 불러오기 → 수정 → 재단 목록 저장.
require 'minitest/autorun'

# SJ_SRC를 주면 그 폴더(예: .rbz를 푼 곳)를 대상으로 검사한다.
SRC = File.expand_path(ENV['SJ_SRC'] || '../src', __dir__)
$LOAD_PATH.unshift(File.expand_path('loadpath', __dir__))
require_relative 'fake_sketchup'
FakeSU.src = SRC
load File.join(SRC, 'sj_furniture.rb')

class TestSketchup < Minitest::Test
  F = SJDesign::Furniture
  C = F::Core

  def setup
    state = FakeSU.state
    state[:model] = Sketchup::Model.new
    state[:dialogs].clear
    state[:defaults].clear
    state[:messages].clear
    state[:save_path] = nil
    F::Dialog.instance_variable_set(:@dialog, nil)
  end

  def open_dialog
    command = FakeSU.state[:menus]['Plugins'].fake_items.first.first
    command.fake_block.call
    dialog = FakeSU.state[:dialogs].last
    dialog.fake_call('sj_ready')
    dialog
  end

  def last(dialog, name)
    found = dialog.fake_received.reverse.find { |n, _| n == name }
    assert found, "창이 '#{name}' 메시지를 받지 못함: #{dialog.fake_received.map(&:first)}"
    found.last
  end

  def test_extension_registers_menu_toolbar_and_context_menu
    ext = FakeSU.state[:extensions].first
    assert_equal '0.1.0', ext.version
    assert_equal 1, FakeSU.state[:menus]['Plugins'].fake_items.length
    toolbar = FakeSU.state[:toolbars].first
    assert toolbar.fake_shown
    command = toolbar.fake_items.first
    assert_equal 'SJ 가구설계', command.fake_name
    %i[small_icon large_icon].each do |key|
      assert File.file?(command.fake_props[key]), "아이콘 파일 없음: #{command.fake_props[key]}"
    end
    assert_equal 1, FakeSU.state[:context_handlers].length
  end

  def test_dialog_opens_and_sends_init
    dialog = open_dialog
    assert dialog.visible?
    assert_equal File.join(SRC, 'sj_furniture', 'html', 'dialog.html'), dialog.fake_file
    assert_equal %w[sj_apply sj_build sj_csv sj_load sj_preview sj_ready], dialog.fake_callbacks.keys.sort
    init = last(dialog, 'init')
    assert_equal C::TYPES.keys, init['types'].map { |t| t['key'] }
    assert_equal 'wardrobe', init['params']['type']

    # 창이 떠 있는 동안 다시 부르면 새 창을 만들지 않는다.
    FakeSU.state[:menus]['Plugins'].fake_items.first.first.fake_block.call
    assert_equal 1, FakeSU.state[:dialogs].length
  end

  def test_dialog_js_only_calls_registered_callbacks
    dialog = open_dialog
    js = File.read(File.join(SRC, 'sj_furniture', 'html', 'dialog.js'), encoding: 'UTF-8')
    used = js.scan(/['"](sj_[a-z_]+)['"]/).flatten.uniq.sort
    assert_equal dialog.fake_callbacks.keys.sort, used
  end

  def test_preview_and_error_messages
    dialog = open_dialog
    dialog.fake_call('sj_preview', JSON.generate(C.defaults('base')))
    preview = last(dialog, 'preview')
    assert preview['ok']
    assert_equal '하부장 1800×600×870', preview['result']['title']

    dialog.fake_call('sj_preview', JSON.generate(C.defaults('wardrobe').merge('height' => 100)))
    refute last(dialog, 'preview')['ok']

    # 예상 못 한 오류도 SketchUp을 멈추지 않고 창에 메시지로 돌아온다(자세한 내용은 Ruby 콘솔로).
    console, = capture_io { dialog.fake_call('sj_build', '{이건 JSON이 아님') }
    assert_match(/오류가 났습니다/, last(dialog, 'error')['message'])
    assert_match(/JSON::ParserError/, console)
    assert_empty Sketchup.active_model.fake_ops
  end

  def build(dialog, params)
    dialog.fake_call('sj_build', JSON.generate(params))
    model = Sketchup.active_model
    [model, model.fake_placed.last]
  end

  def test_build_draws_every_part_at_the_right_place
    C::TYPES.each_key do |type|
      setup
      dialog = open_dialog
      params = C.defaults(type)
      expected = C.compute(params)
      model, definition = build(dialog, params)

      assert definition, "#{type}: 배치할 컴포넌트가 없음"
      assert_equal [[:commit, 'SJ 가구 만들기']], model.fake_ops
      assert_equal expected[:title], definition.name
      groups = definition.entities.grep(Sketchup::Group)
      dims = definition.entities.grep(Sketchup::DimensionLinear)
      assert_equal expected[:parts].length, groups.length, "#{type}: 그룹 수"
      assert_equal expected[:dims].length, dims.length, "#{type}: 치수 수"

      expected[:parts].zip(groups).each do |part, group|
        assert_equal part[:label], group.name
        box = group.fake_box_mm
        want = [[part[:x], part[:x] + part[:dx]], [part[:y], part[:y] + part[:dy]], [part[:z], part[:z] + part[:dz]]]
        want.zip(box).each do |(lo, hi), (blo, bhi)|
          assert_in_delta lo, blo, 0.01, "#{type} #{part[:label]}: 위치가 다름 #{box.inspect} ≠ #{want.inspect}"
          assert_in_delta hi, bhi, 0.01, "#{type} #{part[:label]}: 크기가 다름 #{box.inspect} ≠ #{want.inspect}"
        end
        assert_equal F::Builder::MATERIALS[part[:material]].first, group.material.name
        assert_equal part[:kind], group.get_attribute('SJFurniture', 'kind')
        if part[:kind] == 'door'
          assert_equal 'SJ 도어', group.layer.name
        else
          assert_nil group.layer, "#{part[:label]}: 도어가 아닌데 태그가 붙음"
        end
      end
      assert(dims.all? { |dim| dim.layer.name == 'SJ 치수' })
      assert_match(/클릭해 놓을 자리/, last(dialog, 'done')['message'])
    end
  end

  def test_build_remembers_last_params
    dialog = open_dialog
    params = C.defaults('shoe').merge('width' => 1500)
    build(dialog, params)
    F::Dialog.instance_variable_set(:@dialog, nil)
    again = open_dialog
    init = last(again, 'init')
    assert_equal 'shoe', init['params']['type']
    assert_equal 1500, init['params']['width']
  end

  def test_open_doors_swing_out_in_front_of_their_own_bay
    dialog = open_dialog
    params = C.defaults('wardrobe').merge('doors_open' => true)
    expected = C.compute(params)
    _model, definition = build(dialog, params)
    groups = definition.entities.grep(Sketchup::Group)
    doors = expected[:parts].zip(groups).select { |part, _| part[:kind] == 'door' }
    assert_equal 6, doors.length
    doors.each do |part, group|
      (x0, x1), (y0, y1), = group.fake_box_mm
      bay = expected[:bays][part[:bay] - 1]
      assert_operator y1, :<=, 0.01, "#{part[:label]}: 열린 문이 몸통과 겹침"
      assert_in_delta(-part[:dx], y0, 0.01, "#{part[:label]}: 90° 열림")
      assert_operator x0, :>=, bay[:x] - 0.01
      assert_operator x1, :<=, bay[:x] + bay[:w] + 0.01
    end
  end

  def place(model, definition)
    instance = model.active_entities.add_instance(definition, Geom::Transformation.new)
    model.selection.clear
    model.selection.add(instance)
    instance
  end

  def test_load_and_apply_to_selected_furniture
    dialog = open_dialog
    params = C.defaults('wardrobe')
    model, definition = build(dialog, params)

    dialog.fake_call('sj_load')
    assert_match(/선택한 뒤/, last(dialog, 'error')['message'])
    dialog.fake_call('sj_apply', JSON.generate(params))
    assert_match(/먼저 선택/, last(dialog, 'error')['message'])

    first = place(model, definition)
    second = model.active_entities.add_instance(definition, Geom::Transformation.new)
    model.selection.clear
    model.selection.add(first)

    dialog.fake_call('sj_load')
    loaded = last(dialog, 'load')['params']
    assert_equal C.compute(params)[:params], loaded

    changed = loaded.merge('width' => 3600)
    changed['bays'] << { 'w' => nil, 'layout' => 'shelf', 'shelves' => 4 }
    dialog.fake_call('sj_apply', JSON.generate(changed))
    expected = C.compute(changed)
    assert_match(/다시 그렸습니다/, last(dialog, 'done')['message'])
    assert_equal [:commit, 'SJ 가구 수정'], model.fake_ops.last

    # 선택한 가구만 바뀌고, 같은 컴포넌트를 쓰던 다른 가구는 그대로다.
    refute_same definition, first.definition
    assert_same definition, second.definition
    assert_equal expected[:title], first.definition.name
    assert_equal expected[:parts].length, first.definition.entities.grep(Sketchup::Group).length
    assert_equal C.compute(params)[:parts].length, definition.entities.grep(Sketchup::Group).length
    assert_equal expected[:params], F::Builder.read_params(first)
  end

  def test_context_menu_and_csv_export
    dialog = open_dialog
    model, definition = build(dialog, C.defaults('wardrobe'))
    menu = Sketchup::Menu.new
    FakeSU.state[:context_handlers].first.call(menu)
    assert_empty menu.fake_items

    place(model, definition)
    FakeSU.state[:context_handlers].first.call(menu)
    assert_equal ['SJ 가구 수정…', 'SJ 재단 목록 저장(CSV)…'], menu.fake_items.map(&:first).grep(String)

    Dir.mktmpdir do |dir|
      FakeSU.state[:save_path] = File.join(dir, '재단목록')
      menu.fake_items.last.last.call
      path = File.join(dir, '재단목록.csv')
      assert File.file?(path), '확장자를 붙여 저장해야 함'
      text = File.binread(path).force_encoding('UTF-8')
      assert text.start_with?("\uFEFF# 붙박이장 2800×600×2300")
      assert_includes text, '몸통재,측판,2180,580,18,6'

      FakeSU.state[:save_path] = File.join(dir, 'from_dialog.csv')
      dialog.fake_call('sj_csv', JSON.generate(C.defaults('base')))
      assert File.file?(FakeSU.state[:save_path])
      assert_match(/저장했습니다/, last(dialog, 'done')['message'])

      FakeSU.state[:save_path] = nil # 저장 창에서 취소
      dialog.fake_call('sj_csv', JSON.generate(C.defaults('base')))
    end
    assert_empty FakeSU.state[:messages]
  end

  def test_context_menu_edit_loads_selection_into_dialog
    dialog = open_dialog
    model, definition = build(dialog, C.defaults('locker'))
    place(model, definition)
    F::Dialog.instance_variable_set(:@dialog, nil)
    menu = Sketchup::Menu.new
    FakeSU.state[:context_handlers].first.call(menu)
    menu.fake_items.find { |label, _| label == 'SJ 가구 수정…' }.last.call
    fresh = FakeSU.state[:dialogs].last
    fresh.fake_call('sj_ready')
    assert_equal 'locker', last(fresh, 'load')['params']['type']
  end
end
