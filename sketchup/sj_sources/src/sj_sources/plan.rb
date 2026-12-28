# encoding: UTF-8
# frozen_string_literal: true

# 소스 파일의 최상위 항목을 "가져올 항목"으로 나누는 규칙. 숫자와 글자만 다룬다(스케치업 없이 돈다).
#
# 소스 파일은 판(보드) 위에 가구·문·가전 등을 늘어놓은 구조다.
#   - 최상위 그룹/구성요소 하나가 항목 하나다.
#   - 바닥판, 제목 글자(3D 텍스트), 사람 그림(늘 화면을 보는 납작한 그림), 숨긴 것, 빈 것은 뺀다.
#   - 안에 직접 그린 면이 없고 서로 떨어진 덩어리가 3개 이상이며 폭이 3m를 넘는 묶음
#     (예: 냉장고 16대를 한 줄로 묶은 것)은 덩어리별로 나눈다.
module SJDesign
  module Sources
    module Plan
      module_function

      BOARD_MIN = 5000.0        # 이보다 길고 납작하며 면이 몇 장뿐이면 바닥판으로 본다 (mm)
      BOARD_MAX_FACES = 4
      SPLIT_MIN_SPAN = 3000.0   # 묶음을 나누는 가장 작은 폭 (mm)
      SPLIT_MIN_CLUSTERS = 3
      TOUCH = 10.0              # 이 거리 안이면 붙은 것으로 본다 (mm)
      FLAT = 1.0

      AUTO_WORDS = %w[
        group component 그룹 구성요소 컴포넌트 组 组件 群组 組件 gruppo componente groupe composant
        grupo agrupar gruppe komponente группа компонент グループ コンポーネント
      ].freeze
      AUTO_NAME = /\A(?:#{AUTO_WORDS.join('|')})\s*(?:\(\d+\))?\s*(?:#\s*\d+)?\z/i.freeze
      TEXT_NAME = /3d\s*(?:text|텍스트|文字)/i.freeze

      # 스케치업이 자동으로 붙인 이름(Group#12, 그룹#3 …)인가.
      def auto_name?(name)
        s = name.to_s.gsub(/\s+/, ' ').strip.sub(/\A구성 요소/, '구성요소')
        s.empty? || !(s =~ AUTO_NAME).nil?
      end

      def text_name?(name)
        !(name.to_s =~ TEXT_NAME).nil?
      end

      # 화면에 보일 이름. 자동 이름이면 빈 글자.
      def label(child)
        inst = child[:inst_name].to_s.strip
        return inst unless inst.empty? || auto_name?(inst)
        auto_name?(child[:name]) ? '' : child[:name].to_s.strip
      end

      def size(box)
        [box[3] - box[0], box[4] - box[1], box[5] - box[2]]
      end

      def flat?(box)
        size(box).min < FLAT
      end

      def union(boxes)
        [0, 1, 2].map { |i| boxes.map { |b| b[i] }.min } + [3, 4, 5].map { |i| boxes.map { |b| b[i] }.max }
      end

      def touch?(a, b, gap = TOUCH)
        (0..2).all? { |i| a[i] <= b[i + 3] + gap && b[i] <= a[i + 3] + gap }
      end

      # 항목에서 빼는 까닭. 뺄 것이 아니면 nil.
      def skip_reason(child)
        return :hidden if child[:hidden]
        return :text if text_name?(child[:name])
        return :empty if child[:faces].to_i.zero?
        box = child[:box]
        return :figure if child[:face_cam] && flat?(box)
        w, d, = size(box)
        return :board if flat?(box) && [w, d].max >= BOARD_MIN && child[:faces].to_i <= BOARD_MAX_FACES
        nil
      end

      # 서로 닿는 상자끼리 묶는다. 묶음마다 번호 배열(작은 번호 순).
      def clusters(boxes)
        parent = (0...boxes.length).to_a
        find = lambda do |i|
          i = parent[i] = parent[parent[i]] while parent[i] != i
          i
        end
        boxes.each_index do |i|
          (i + 1...boxes.length).each do |j|
            next unless touch?(boxes[i], boxes[j])
            a = find.call(i)
            b = find.call(j)
            parent[[a, b].max] = [a, b].min unless a == b
          end
        end
        boxes.each_index.group_by { |i| find.call(i) }.values
      end

      # 묶음을 나눌 수 있으면 [[하위 번호, …], …], 아니면 nil.
      def split(child)
        subs = child[:subs]
        return nil unless subs && child[:direct].to_i.zero?
        w, d, = size(child[:box])
        return nil if [w, d].max < SPLIT_MIN_SPAN
        keep = subs.each_index.reject { |i| skip_reason(subs[i]) }
        return nil if keep.length < SPLIT_MIN_CLUSTERS
        groups = clusters(keep.map { |i| subs[i][:box] }).map { |g| g.map { |k| keep[k] } }
        groups.length >= SPLIT_MIN_CLUSTERS ? groups : nil
      end

      # children: 최상위 항목 설명의 배열. 하나는
      #   { name:, inst_name:, box: [x0,y0,z0,x1,y1,z1](mm), faces: 안쪽까지 센 면 수, direct: 직접 그린 면 수,
      #     face_cam:, hidden:, tag:, subs: [같은 꼴 …] }
      # 돌려주는 값: { items: [{ members: [[최상위 번호, 하위 번호 또는 nil], …], name:, from:, box:, tag: }],
      #               skipped: { 까닭 => 개수 } }
      def items(children)
        out = []
        skipped = Hash.new(0)
        children.each_with_index do |child, i|
          why = skip_reason(child)
          if why
            skipped[why] += 1
            next
          end
          groups = split(child)
          if groups
            parent = label(child)
            parent = child[:name].to_s if parent.empty?
            groups.each_with_index do |g, k|
              subs = g.map { |j| child[:subs][j] }
              name = subs.length == 1 ? label(subs[0]) : ''
              out << { members: g.map { |j| [i, j] }, name: name, from: "#{parent} #{k + 1}/#{groups.length}",
                       box: union(subs.map { |s| s[:box] }), tag: child[:tag].to_s }
            end
            skipped[:split] += 1
          else
            out << { members: [[i, nil]], name: label(child), from: '', box: child[:box], tag: child[:tag].to_s }
          end
        end
        { items: out, skipped: skipped }
      end

      def fmt(v)
        f = v.to_f
        (f - f.round).abs < 0.05 ? f.round.to_s : format('%.1f', f)
      end

      def size_text(dims)
        dims.map { |v| fmt(v) }.join(' × ')
      end
    end
  end
end
