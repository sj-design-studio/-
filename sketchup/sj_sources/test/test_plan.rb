# encoding: UTF-8
# frozen_string_literal: true

# 스케치업 없이 도는 검사: 항목 나누는 규칙과 라이브러리 폴더 읽고 쓰기.
require 'minitest/autorun'
require 'tmpdir'

SRC = ENV['SJ_SRC'] || File.expand_path('../src', __dir__)
require File.join(SRC, 'sj_sources', 'plan')
require File.join(SRC, 'sj_sources', 'library')

class PlanTest < Minitest::Test
  P = SJDesign::Sources::Plan
  L = SJDesign::Sources::Library

  def child(name, box, extra = {})
    { name: name, inst_name: '', box: box, faces: 100, direct: 10, face_cam: false, hidden: false, tag: 'Layer0' }.merge(extra)
  end

  def test_auto_names
    %w[Group#12 그룹#3 Component#95 组#2 组件#2 Gruppo#5 Componente#49 Agrupar#76 Группа#11 Groupe#1 Group 컴포넌트#1].each do |n|
      assert P.auto_name?(n), n
    end
    assert P.auto_name?('구성 요소(2)#11')
    assert P.auto_name?('Component(4)#3')
    assert P.auto_name?('')
    ['오브제 냉장고', 'LG_워시타워', 'Sliding Door', 'YA-780B 스토니', '27062#1', '인덕션', 'Group A'].each do |n|
      refute P.auto_name?(n), n
    end
  end

  def test_label_prefers_instance_name
    assert_equal '냉장고 A', P.label(child('Group#1', [0, 0, 0, 1, 1, 1], inst_name: '냉장고 A'))
    assert_equal '인덕션', P.label(child('인덕션', [0, 0, 0, 1, 1, 1]))
    assert_equal '', P.label(child('Group#7', [0, 0, 0, 1, 1, 1]))
    assert_equal '인덕션', P.label(child('인덕션', [0, 0, 0, 1, 1, 1], inst_name: 'Group#2'))
  end

  def test_skips
    assert_equal :hidden, P.skip_reason(child('a', [0, 0, 0, 600, 600, 900], hidden: true))
    assert_equal :text, P.skip_reason(child('Editable 3D Text#2', [0, 0, 0, 600, 50, 90]))
    assert_equal :text, P.skip_reason(child('3D 텍스트', [0, 0, 0, 600, 50, 90]))
    assert_equal :empty, P.skip_reason(child('a', [0, 0, 0, 600, 600, 900], faces: 0))
    assert_equal :figure, P.skip_reason(child('Niraj', [0, 0, 0, 600, 0, 1790], face_cam: true))
    assert_equal :board, P.skip_reason(child('Group#1', [0, 0, 0, 15_193, 22_137, 0], faces: 1))
    assert_nil P.skip_reason(child('Group#64', [0, 0, 0, 0, 4495, 2290], faces: 300)), '세워 둔 타일 벽은 항목이다'
    assert_nil P.skip_reason(child('rug', [0, 0, 0, 2000, 3000, 0], faces: 1)), '작은 납작한 것은 항목이다'
    assert_nil P.skip_reason(child('person 3d', [0, 0, 0, 600, 300, 1790], face_cam: true)), '두께가 있으면 사람 그림이 아니다'
  end

  def test_clusters
    boxes = [[0, 0, 0, 100, 100, 100], [105, 0, 0, 200, 100, 100], [500, 0, 0, 600, 100, 100], [0, 0, 300, 100, 100, 400]]
    assert_equal [[0, 1], [2], [3]], P.clusters(boxes)
    assert_equal [[0]], P.clusters([[0, 0, 0, 1, 1, 1]])
    chain = [[0, 0, 0, 10, 10, 10], [40, 0, 0, 50, 10, 10], [15, 0, 0, 35, 10, 10]]
    assert_equal [[0, 1, 2]], P.clusters(chain), '가운데 것이 양쪽을 잇는다'
  end

  def fridge_row(count, pitch = 800, extra = {})
    subs = (0...count).map { |i| child("Group##{i}", [i * pitch, 0, 0, i * pitch + 700, 700, 1860]) }
    child('오브제 냉장고', [0, 0, 0, (count - 1) * pitch + 700, 700, 1860], { direct: 0, subs: subs }.merge(extra))
  end

  def test_split_row_of_products
    plan = P.items([fridge_row(16)])
    assert_equal 16, plan[:items].length
    assert_equal [[0, 0]], plan[:items][0][:members]
    assert_equal '오브제 냉장고 1/16', plan[:items][0][:from]
    assert_equal '오브제 냉장고 16/16', plan[:items][15][:from]
    assert_equal [12_000, 0, 0, 12_700, 700, 1860], plan[:items][15][:box]
    assert_equal 1, plan[:skipped][:split]
  end

  def test_split_keeps_touching_parts_together_and_drops_labels
    row = fridge_row(4)
    row[:subs] << child('Group#door', [690, 0, 0, 720, 700, 1860])            # 첫 냉장고에 붙은 문짝
    row[:subs] << child('Editable 3D Text#1', [0, -400, 0, 700, -300, 100])    # 제목 글자
    plan = P.items([row])
    assert_equal 4, plan[:items].length
    assert_equal [[0, 0], [0, 4]], plan[:items][0][:members]
    assert_equal '', plan[:items][0][:name]
  end

  def test_no_split_cases
    assert_equal 1, P.items([fridge_row(3, 800)])[:items].length, '폭 3m가 안 되면 나누지 않는다'
    assert_equal 1, P.items([fridge_row(16, 800, direct: 4)])[:items].length, '직접 그린 면이 있으면 한 덩어리다'
    kitchen = fridge_row(6, 700)   # 서로 붙은 장 6개 = 주방 한 줄
    assert_equal 1, P.items([kitchen])[:items].length
    two = fridge_row(2, 4000)
    assert_equal 1, P.items([two])[:items].length, '덩어리가 둘뿐이면 나누지 않는다'
  end

  def test_items_keep_order_and_count_skips
    kids = [child('Group#1', [0, 0, 0, 15_000, 22_000, 0], faces: 1), child('싱크볼', [0, 0, 0, 830, 450, 232], tag: '기존가구'),
            child('Editable 3D Text', [0, 0, 0, 500, 50, 80]), child('Group#9', [0, 0, 0, 600, 600, 900], hidden: true),
            child('Group#5', [100, 0, 0, 700, 600, 900])]
    plan = P.items(kids)
    assert_equal [[[1, nil]], [[4, nil]]], plan[:items].map { |i| i[:members] }
    assert_equal %w[싱크볼] + [''], plan[:items].map { |i| i[:name] }
    assert_equal '기존가구', plan[:items][0][:tag]
    assert_equal({ board: 1, text: 1, hidden: 1 }, plan[:skipped])
  end

  def test_size_text
    assert_equal '830 × 450 × 232', P.size_text([830.0, 450.02, 231.98])
    assert_equal '590.5 × 520 × 20', P.size_text([590.5, 520, 20])
  end

  def test_source_files_and_ids
    Dir.mktmpdir do |dir|
      ['(3) 부엌 수납 소스.skp', 'LG.skp', '(2) 건자재 소스 (문,중문,손잡이)~.skp', '.DS_Store', 'LG.skb', '메모.txt', '~temp.skp'].each do |f|
        File.write(File.join(dir, f), 'x')
      end
      files = L.source_files(dir).map { |p| L.nfc(File.basename(p)) }
      assert_equal ['(3) 부엌 수납 소스.skp', 'LG.skp'], files
      id = L.source_id(File.join(dir, 'LG.skp'))
      assert_match(/\As[0-9a-f]{8}\z/, id)
      assert_equal id, L.source_id('LG.skp')
      nfd = '(3) 부엌 수납 소스.skp'.unicode_normalize(:nfd)
      assert_equal L.source_id('(3) 부엌 수납 소스.skp'), L.source_id(nfd), '맥의 풀어쓴 한글 이름도 같은 폴더'
      assert_equal '(3) 부엌 수납 소스', L.title(nfd)
    end
    assert_equal [], L.source_files('/없는/폴더')
  end

  def test_library_round_trip
    Dir.mktmpdir do |root|
      src = File.join(root, '설계 매핑소스')
      lib = File.join(root, '매핑소스_라이브러리')
      Dir.mkdir(src)
      Dir.mkdir(lib)
      path = File.join(src, 'LG.skp')
      File.write(path, 'abc')
      id = L.source_id(path)
      refute L.fresh?(lib, path)
      refute L.usable?(lib)
      dir = L.clear_source(lib, id)
      File.write(File.join(dir, 'c', '0001.skp'), 'old')
      File.write(File.join(dir, 'c', '메모.txt'), 'keep')
      L.clear_source(lib, id)
      refute File.exist?(File.join(dir, 'c', '0001.skp'))
      assert File.exist?(File.join(dir, 'c', '메모.txt')), '내가 만든 파일이 아니면 지우지 않는다'
      idx = { 'format' => 1, 'complete' => true, 'id' => id, 'file' => 'LG.skp', 'title' => 'LG', 'bytes' => 3,
              'mtime' => File.mtime(path).to_i, 'built' => '2026-12-28 23:00', 'lib_bytes' => 10,
              'items' => [{ 'n' => 1, 'file' => 'c/0001.skp' }, { 'n' => 2, 'file' => 'c/0002.skp' }],
              'materials' => [{ 'n' => 1, 'file' => 'm/0001.skm' }] }
      L.write_json(L.index_path(lib, id), idx)
      assert L.fresh?(lib, path)
      File.write(path, 'abcd')
      refute L.fresh?(lib, path), '원본이 바뀌면 다시 뽑는다'
      list = L.write_list(lib, src)
      assert_equal [{ 'id' => id, 'file' => 'LG.skp', 'title' => 'LG', 'bytes' => 3, 'built' => '2026-12-28 23:00',
                      'components' => 2, 'materials' => 1, 'lib_bytes' => 10 }], list['sources']
      assert L.usable?(lib)
      assert_equal lib, L.find(lib)
      assert_equal src, L.read_list(lib)['src_dir']
      got = L.read_source(lib, id)
      assert_equal 'c/0002.skp', L.find_item(got, 'c', 2)['file']
      assert_equal 'm/0001.skm', L.find_item(got, 'm', '1')['file']
      assert_nil L.find_item(got, 'c', 9)
      assert_nil L.read_source(lib, '../etc'), '폴더 밖은 읽지 않는다'
      assert_equal File.join(lib, id, 'c/0002.skp'), L.item_path(lib, id, got['items'][1])
      refute File.exist?(File.join(lib, 'library.json.tmp'))
    end
  end
end
