# frozen_string_literal: true

require 'minitest/autorun'
require 'json'
require_relative '../src/sj_furniture/core'

# 계산 엔진 검증: 부재가 서로 겹치지 않는지, 전체 치수 안에 들어오는지, 치수 합이 맞는지.
class TestCore < Minitest::Test
  C = SJDesign::Furniture::Core
  EPS = 0.05

  def overlap?(a, b)
    %i[x y z].all? do |axis|
      d = { x: :dx, y: :dy, z: :dz }[axis]
      [a[axis] + a[d], b[axis] + b[d]].min - [a[axis], b[axis]].max > EPS
    end
  end

  def assert_sound(params, label)
    r = C.compute(params)
    parts = r[:parts]
    w = r[:size][:w]
    d = r[:size][:d]
    h = r[:size][:h]
    over = r[:params]['counter_overhang'].to_f

    parts.each do |pt|
      assert_operator pt[:x], :>=, -EPS, "#{label}: #{pt[:label]} x<0"
      assert_operator pt[:x] + pt[:dx], :<=, w + EPS, "#{label}: #{pt[:label]} 너비 밖"
      assert_operator pt[:y], :>=, -over - EPS, "#{label}: #{pt[:label]} 앞으로 튀어나옴"
      assert_operator pt[:y] + pt[:dy], :<=, d + EPS, "#{label}: #{pt[:label]} 깊이 밖"
      assert_operator pt[:z], :>=, -EPS, "#{label}: #{pt[:label]} 바닥 아래"
      assert_operator pt[:z] + pt[:dz], :<=, h + EPS, "#{label}: #{pt[:label]} 높이 밖"
    end

    parts.combination(2) do |a, b|
      refute overlap?(a, b), "#{label}: 겹침 #{a[:label]} ↔ #{b[:label]}"
    end

    # 칸 너비 합 = 전체 너비 − 좌우 마감
    lw = r[:params]['left'] == 'none' ? 0 : r[:params]['left_w'].to_f
    rw = r[:params]['right'] == 'none' ? 0 : r[:params]['right_w'].to_f
    assert_in_delta w - lw - rw, r[:bays].sum { |b| b[:w] }, 0.11, "#{label}: 칸 너비 합"

    # 재단 목록 수량 합 = 부재 수
    assert_equal parts.size, r[:cutlist][:rows].sum { |row| row[:qty] }, "#{label}: 재단 수량"
    r
  end

  def test_defaults_for_every_type
    C::TYPES.each_key { |type| assert_sound(C.defaults(type), type) }
  end

  def test_every_layout_in_every_type
    C::TYPES.each do |type, preset|
      preset[:layouts].each do |layout|
        params = C.defaults(type)
        params['bays'].each { |b| b['layout'] = layout }
        [false, true].each do |split|
          params['split_door'] = split
          assert_sound(params, "#{type}/#{layout}/split=#{split}")
        end
      end
    end
  end

  def test_side_finishes_and_options
    %w[none filler ep].product(%w[none filler ep]).each do |left, right|
      params = C.defaults('wardrobe').merge('left' => left, 'right' => right, 'left_w' => 162, 'right_w' => 30)
      params['bays'] = [
        { 'w' => 600, 'layout' => 'appliance', 'open_h' => 1850 },
        { 'w' => 855, 'layout' => 'short2' },
        { 'w' => nil, 'layout' => 'long_drawer', 'drawers' => 3 },
        { 'w' => 427, 'layout' => 'shelf', 'shelves' => 6 }
      ]
      assert_sound(params, "finish #{left}/#{right}")
    end
  end

  def test_size_sweep
    [[1200, 350, 900], [1800, 600, 2300], [3784, 600, 2400], [900, 450, 1800], [2400, 700, 2600]].each do |w, d, h|
      C::TYPES.each_key do |type|
        params = C.defaults(type).merge('width' => w, 'depth' => d, 'height' => h)
        begin
          assert_sound(params, "#{type} #{w}x#{d}x#{h}")
        rescue C::CalcError => e
          assert_match(/부족|좁|없습니다|확인|들어가지/, e.message, "#{type} #{w}x#{d}x#{h}: #{e.message}")
        end
      end
    end
  end

  def test_clear_heights_add_up
    r = C.compute(C.defaults('wardrobe'))
    t = 18
    inner = r[:dims].select { |dim| dim[:kind] == 'inner' && dim[:a][0] == r[:bays][0][:x] + t }
    clear = inner.sum { |dim| dim[:value] }
    assert_equal [1776, 350], r[:bays][0][:zones].map { |z| z[:hi] - z[:lo] }
    # 내경 합 + 고정 선반 1장 + 천판·지판 = 몸통 높이(2300 − 60 − 60)
    assert_in_delta 2180, clear + t * 3, 0.01
    assert_includes inner.map { |dim| dim[:value] }, 350
  end

  def test_sj_site_example_f04
    # 내역서 F-04: EP 162 + 600 + 855×3 + 427 + 서라 30 = 3784
    params = C.defaults('wardrobe').merge('width' => 3784, 'left' => 'ep', 'left_w' => 162, 'right' => 'filler',
                                         'right_w' => 30)
    params['bays'] = [
      { 'w' => 600, 'layout' => 'appliance' }, { 'w' => 855, 'layout' => 'short2' },
      { 'w' => 855, 'layout' => 'short2' }, { 'w' => 855, 'layout' => 'long_drawer', 'drawers' => 2 },
      { 'w' => 427, 'layout' => 'shelf' }
    ]
    r = assert_sound(params, 'F-04')
    assert_equal [600, 855, 855, 855, 427], r[:bays].map { |b| b[:w] }
    # 가전칸 1짝 + 855칸 2짝×3 + 427칸 1짝
    assert_equal 8, r[:parts].count { |pt| pt[:kind] == 'door' }
    assert_equal 2, r[:parts].count { |pt| pt[:kind] == 'drawer_front' }
  end

  def test_too_many_shelves_are_reduced_with_a_note
    params = C.defaults('wall')
    params['bays'][0]['shelves'] = 12
    r = assert_sound(params, 'shelves clamp')
    assert(r[:warnings].any? { |w| w.include?('들어가지 않아') })
    assert_operator r[:parts].count { |pt| pt[:kind] == 'shelf' && pt[:bay] == 1 }, :<, 12
  end

  def test_shelf_dimension_marks_one_gap
    r = C.compute(C.defaults('shoe'))
    zone = r[:bays][0][:zones][0]
    assert_equal 9, zone[:shelves]
    # 내경 2144 = 선반 9장(18) + 같은 간격 10칸
    assert_in_delta (2144 - 9 * 18) / 10.0, zone[:dim_hi] - zone[:dim_lo], 0.11
  end

  def test_wide_ep_is_a_side_panel_plus_front_panel
    params = C.defaults('wardrobe').merge('left' => 'ep', 'left_w' => 162)
    r = assert_sound(params, 'wide ep')
    ep = r[:parts].find { |pt| pt[:name] == 'EP 마감판' }
    front = r[:parts].find { |pt| pt[:name] == 'EP 전면판' }
    assert_equal [18, 600], [ep[:dx], ep[:dy]]
    assert_equal [144, 18], [front[:dx], front[:dy]]
  end

  def test_width_mismatch_is_reported
    params = C.defaults('wardrobe')
    params['bays'] = [{ 'w' => 900 }, { 'w' => 900 }, { 'w' => 900 }]
    err = assert_raises(C::CalcError) { C.compute(params) }
    assert_match(/40mm 모자랍니다/, err.message)
  end

  def test_auto_bay_absorbs_remainder
    params = C.defaults('wardrobe')
    params['bays'] = [{ 'w' => 900 }, { 'w' => nil }, { 'w' => 900 }]
    r = C.compute(params)
    assert_equal [900, 940, 900], r[:bays].map { |b| b[:w] }
    assert_equal [false, true, false], r[:bays].map { |b| b[:auto] }
  end

  def test_string_inputs_from_dialog
    params = JSON.parse(JSON.generate(C.defaults('base')))
    params['width'] = '2400'
    params['bays'][0]['w'] = ''
    params['bays'][1]['layout'] = 'drawers'
    r = assert_sound(params, 'strings')
    assert_equal 2400, r[:size][:w]
    assert_equal 3, r[:parts].count { |pt| pt[:kind] == 'drawer_front' }
  end

  def test_params_round_trip
    params = C.defaults('wardrobe')
    params['bays'][1]['w'] = 800
    first = C.compute(params)
    again = C.compute(JSON.parse(JSON.generate(first[:params])))
    assert_equal first[:parts], again[:parts]
    assert_equal first[:params], again[:params]
  end

  def test_split_door_and_height_warning
    params = C.defaults('wardrobe').merge('height' => 2600)
    r = C.compute(params)
    assert(r[:warnings].any? { |w| w.include?('상부 도어 분리') })
    r2 = C.compute(params.merge('split_door' => true))
    refute(r2[:warnings].any? { |w| w.include?('상부 도어 분리') })
    assert_equal 12, r2[:parts].count { |pt| pt[:kind] == 'door' }
  end

  def test_csv
    csv = C.cutlist_csv(C.compute(C.defaults('wardrobe')))
    assert csv.start_with?("\uFEFF")
    assert_includes csv, '자재,부재,길이(mm)'
    assert_includes csv, '몸통재,측판,2180,580,18,6'
  end
end
