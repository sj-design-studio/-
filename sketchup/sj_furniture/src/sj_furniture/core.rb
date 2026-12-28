# frozen_string_literal: true

module SJDesign
  module Furniture
    # 치수 입력값 → 부재(판재) 목록 계산.
    # SketchUp API를 쓰지 않는 순수 Ruby라서 SketchUp 밖에서도 검증할 수 있다.
    #
    # 좌표계(mm): X = 너비(왼쪽 → 오른쪽), Y = 깊이(앞면 0 → 뒷면 D), Z = 높이(바닥 0 → 위)
    module Core
      class CalcError < StandardError; end

      SHEET_L = 2440.0          # 원장 길이
      SHEET_W = 1220.0          # 원장 폭
      SHEET_LOSS = 0.15         # 원장 환산 시 로스 가정
      BUMPER = 2.0              # 도어 뒤 완충 간격
      ROD_DIA = 25.0            # 행거봉 지름
      ROD_DROP = 60.0           # 선반 밑면 → 행거봉 중심
      SHELF_SETBACK = 20.0      # 이동 선반 앞쪽 들여넣기
      SHELF_SIDE_GAP = 1.0      # 이동 선반 좌우 여유(한쪽)
      SHELF_MIN_GAP = 120.0     # 선반 사이 최소 간격
      RAIL_GAP = 13.0           # 서랍 레일 자리(한쪽)
      DRAWER_T = 15.0           # 서랍 몸통 두께
      RAIL_LENGTHS = [250, 300, 350, 400, 450, 500, 550].freeze
      TOP_RAIL_W = 80.0         # 하부장 상부 보강대 폭
      DOOR_MAX_H = 2400.0       # 도어 한 장 높이 권장 한계
      STRIP_MAX = 2400.0        # 몰딩·걸레받이 한 토막 최대 길이
      MIN_BAY_W = 200.0
      FRONTLESS = %w[open gap].freeze       # 도어·서랍 전판이 없는 칸
      FLOOR_OPEN = %w[appliance gap].freeze # 바닥까지 뚫려 걸레받이가 없는 칸

      # 가구 종류별 기본값
      TYPES = {
        'wardrobe' => {
          label: '붙박이장', width: 2800, depth: 600, height: 2300,
          base_h: 60, top_h: 60, counter_t: 0, left: 'filler', right: 'filler',
          bay_count: 3, layout: 'long', layouts: %w[long short2 long_drawer shelf shelf_drawer appliance open],
          shelves: 5, drawers: 2, open_h: 1900, tiers: 2
        },
        'base' => {
          label: '하부장', width: 1800, depth: 600, height: 870,
          base_h: 150, top_h: 0, counter_t: 12, left: 'none', right: 'none',
          bay_count: 3, layout: 'shelf', layouts: %w[shelf drawers gap open],
          shelves: 1, drawers: 3, open_h: 820, tiers: 2, top_rails: true
        },
        'wall' => {
          label: '상부장', width: 1800, depth: 330, height: 720,
          base_h: 0, top_h: 0, counter_t: 0, left: 'none', right: 'none',
          bay_count: 3, layout: 'shelf', layouts: %w[shelf open],
          shelves: 1, drawers: 2, open_h: 400, tiers: 2
        },
        'tall' => {
          label: '키큰장', width: 600, depth: 600, height: 2300,
          base_h: 60, top_h: 60, counter_t: 0, left: 'none', right: 'none',
          bay_count: 1, layout: 'shelf', layouts: %w[shelf shelf_drawer appliance open long gap],
          shelves: 5, drawers: 2, open_h: 1800, tiers: 2
        },
        'laundry' => {
          label: '세탁기장', width: 1400, depth: 700, height: 2300,
          base_h: 60, top_h: 60, counter_t: 0, left: 'none', right: 'none',
          bay_count: 2, layout: 'appliance', layouts: %w[appliance shelf open gap],
          bay_layouts: %w[appliance shelf],
          shelves: 1, drawers: 2, open_h: 1900, tiers: 2
        },
        'shoe' => {
          label: '신발장', width: 1200, depth: 400, height: 2300,
          base_h: 60, top_h: 60, counter_t: 0, left: 'none', right: 'none',
          bay_count: 2, layout: 'shelf', layouts: %w[shelf shelf_drawer open long],
          shelves: 9, drawers: 1, open_h: 1000, tiers: 2
        },
        'locker' => {
          label: '라커', width: 900, depth: 450, height: 1800,
          base_h: 60, top_h: 0, counter_t: 0, left: 'none', right: 'none',
          bay_count: 3, layout: 'locker', layouts: %w[locker shelf open],
          shelves: 3, drawers: 2, open_h: 900, tiers: 2
        }
      }.freeze

      # 칸 구성. opts = 그 칸에서 따로 고를 수 있는 값
      LAYOUTS = {
        'long'         => { label: '긴 옷(행거)', opts: [] },
        'short2'       => { label: '짧은 옷 2단', opts: [] },
        'long_drawer'  => { label: '긴 옷 + 서랍', opts: ['drawers'] },
        'shelf'        => { label: '선반', opts: ['shelves'] },
        'shelf_drawer' => { label: '선반 + 서랍', opts: %w[shelves drawers] },
        'appliance'    => { label: '가전 자리 + 상부장', opts: %w[open_h shelves] },
        'open'         => { label: '오픈 선반(도어 없음)', opts: ['shelves'] },
        'locker'       => { label: '라커(단 분할)', opts: ['tiers'] },
        'drawers'      => { label: '전체 서랍', opts: ['drawers'] },
        'gap'          => { label: '빈칸(가전 자리)', opts: [] }
      }.freeze

      OPT_LABELS = { 'shelves' => '선반', 'drawers' => '서랍', 'open_h' => '개구 높이', 'tiers' => '단' }.freeze

      SIDES = { 'none' => '없음', 'filler' => '필러(서라)', 'ep' => 'EP 마감판' }.freeze

      MATERIALS = {
        'body'    => '몸통재',
        'door'    => '도어·마감재',
        'back'    => '뒷판',
        'drawer'  => '서랍재',
        'counter' => '상판',
        'rod'     => '행거봉'
      }.freeze

      NUM_DEFAULTS = {
        body_t: 18, back_t: 9, door_t: 18, door_gap: 3, base_setback: 40,
        counter_overhang: 20, upper_h: 350, drawer_h: 200, left_w: 30, right_w: 30,
        single_door_max: 600
      }.freeze

      module_function

      # ---- 입력 정리 -------------------------------------------------------

      def num(value, default)
        return default.to_f if value.nil?
        return value.to_f if value.is_a?(Numeric)

        text = value.to_s.strip
        return default.to_f if text.empty?

        Float(text)
      rescue ArgumentError, TypeError
        default.to_f
      end

      def bool(value, default)
        return default if value.nil?
        return value if [true, false].include?(value)

        %w[true 1 yes on].include?(value.to_s.strip.downcase)
      end

      def stringify(hash)
        out = {}
        (hash || {}).each { |k, v| out[k.to_s] = v }
        out
      end

      # 칸 구성별 기본 옵션값(가전 자리 위 상부장은 선반 1개가 기본)
      def bay_defaults(type, layout)
        preset = TYPES[type]
        out = { 'shelves' => preset[:shelves], 'drawers' => preset[:drawers],
                'open_h' => preset[:open_h], 'tiers' => preset[:tiers] }
        out['shelves'] = 1 if layout == 'appliance'
        out['drawers'] = 3 if layout == 'drawers'
        out
      end

      def default_bay(type, index = 0)
        preset = TYPES[type]
        layout = preset[:bay_layouts] ? (preset[:bay_layouts][index] || preset[:layout]) : preset[:layout]
        { 'w' => nil, 'layout' => layout }.merge(bay_defaults(type, layout))
      end

      # 종류별 기본 입력값(문자열 키 — JSON으로 그대로 오간다)
      def defaults(type)
        type = 'wardrobe' unless TYPES.key?(type)
        preset = TYPES[type]
        out = { 'type' => type }
        %i[width depth height base_h top_h counter_t].each { |k| out[k.to_s] = preset[k] }
        NUM_DEFAULTS.each { |k, v| out[k.to_s] = v }
        out['left'] = preset[:left]
        out['right'] = preset[:right]
        out['split_door'] = false
        out['doors_open'] = false
        out['with_dims'] = true
        out['bays'] = Array.new(preset[:bay_count]) { |i| default_bay(type, i) }
        out
      end

      def normalize(raw)
        raw = stringify(raw)
        type = TYPES.key?(raw['type'].to_s) ? raw['type'].to_s : 'wardrobe'
        base = defaults(type)
        p = { type: type, top_rails: TYPES[type][:top_rails] ? true : false }

        %w[width depth height base_h top_h counter_t body_t back_t door_t door_gap base_setback
           counter_overhang upper_h drawer_h left_w right_w single_door_max].each do |k|
          p[k.to_sym] = num(raw[k], base[k])
        end
        %w[left right].each do |k|
          p[k.to_sym] = SIDES.key?(raw[k].to_s) ? raw[k].to_s : base[k]
        end
        p[:split_door] = bool(raw['split_door'], false)
        p[:doors_open] = bool(raw['doors_open'], false)
        p[:with_dims] = bool(raw['with_dims'], true)

        bays = raw['bays'].is_a?(Array) && !raw['bays'].empty? ? raw['bays'] : base['bays']
        p[:bays] = bays.each_with_index.map { |b, i| normalize_bay(type, stringify(b), i) }
        p
      end

      def normalize_bay(type, raw, index)
        layout = LAYOUTS.key?(raw['layout'].to_s) ? raw['layout'].to_s : default_bay(type, index)['layout']
        base = bay_defaults(type, layout)
        width = raw['w']
        width = nil if width.is_a?(String) && width.strip.empty?
        width = num(width, 0) unless width.nil?
        width = nil if width && width <= 0
        {
          w: width, layout: layout,
          shelves: num(raw['shelves'], base['shelves']).round.clamp(0, 20),
          drawers: num(raw['drawers'], base['drawers']).round.clamp(1, 8),
          open_h: num(raw['open_h'], base['open_h']),
          tiers: num(raw['tiers'], base['tiers']).round.clamp(1, 6)
        }
      end

      # 입력값을 다시 문자열 키 해시로(모델에 저장·다이얼로그 복원용)
      def export_params(p)
        out = {}
        p.each do |k, v|
          next if %i[bays top_rails].include?(k)

          out[k.to_s] = v.is_a?(Float) ? trim(v) : v
        end
        out['bays'] = p[:bays].map do |b|
          {
            'w' => b[:auto] ? nil : trim(b[:w]), 'layout' => b[:layout], 'shelves' => b[:shelves],
            'drawers' => b[:drawers], 'open_h' => trim(b[:open_h]), 'tiers' => b[:tiers]
          }
        end
        out
      end

      def trim(value)
        return value unless value.is_a?(Numeric)

        rounded = value.round(1)
        rounded == rounded.to_i ? rounded.to_i : rounded
      end

      def fmt(value)
        trim(value).to_s
      end

      # ---- 계산 ------------------------------------------------------------

      def compute(raw)
        Calculator.new(normalize(raw)).run
      end

      # 한 번의 계산을 담당한다.
      class Calculator
        def initialize(params)
          @p = params
          @parts = []
          @dims = []
          @warnings = []
          @bay_no = nil
        end

        def run
          frame
          split_bays
          @p[:bays].each_with_index do |bay, i|
            @bay_no = i + 1
            build_bay(bay)
          end
          @bay_no = nil
          build_base
          build_sides
          build_top
          overall_dims
          check_sheet_limits
          result
        end

        private

        def fail!(message)
          raise CalcError, message
        end

        def f(value)
          Core.fmt(value)
        end

        # -- 전체 틀 --

        def frame
          p = @p
          @w = p[:width]
          @d = p[:depth]
          @h = p[:height]
          fail!('전체 너비·깊이·높이는 0보다 커야 합니다.') if @w <= 0 || @d <= 0 || @h <= 0
          fail!('판재 두께는 3mm 이상으로 입력해 주세요.') if p[:body_t] < 3 || p[:door_t] < 3 || p[:back_t] < 2
          %i[base_h top_h counter_t left_w right_w door_gap base_setback].each do |k|
            fail!('치수에는 음수를 넣을 수 없습니다.') if p[k].negative?
          end

          @has_fronts = p[:bays].any? { |b| !FRONTLESS.include?(b[:layout]) }
          @yb0 = @has_fronts ? p[:door_t] + BUMPER : 0.0
          @db = @d - @yb0                 # 몸통 깊이
          @di = @db - p[:back_t]          # 뒷판 앞까지(선반 깊이 기준)
          fail!("깊이 #{f(@d)}mm는 너무 얕습니다. 150mm 이상 필요합니다.") if @di < 130

          @zb = p[:base_h]                              # 몸통 아랫면
          @zt = @h - p[:top_h] - p[:counter_t]          # 몸통 윗면
          if @zt - @zb < 200
            fail!("몸통 높이가 #{f(@zt - @zb)}mm뿐입니다. 전체 높이나 걸레받이·몰딩 값을 확인해 주세요.")
          end
        end

        def side_w(side)
          @p[side] == 'none' ? 0.0 : @p[side == :left ? :left_w : :right_w]
        end

        def split_bays
          bays = @p[:bays]
          lw = side_w(:left)
          rw = side_w(:right)
          inner = @w - lw - rw
          fixed = bays.map { |b| b[:w] }.compact.sum
          autos = bays.count { |b| b[:w].nil? }

          if autos.zero?
            diff = inner - fixed
            if diff.abs > 0.5
              word = diff.positive? ? '모자랍니다' : '넘칩니다'
              fail!("칸 너비 합계 #{f(fixed)}mm가 몸통 너비 #{f(inner)}mm보다 #{f(diff.abs)}mm #{word}. " \
                    '한 칸은 비워 두면 자동으로 맞춥니다.')
            end
          else
            each = ((inner - fixed) / autos).floor.to_f
            if each < MIN_BAY_W
              fail!("자동 칸 너비가 #{f(each)}mm로 너무 좁습니다. 칸 수를 줄이거나 지정한 너비를 확인해 주세요.")
            end
            rest = inner - fixed - each * autos
            last_auto = bays.rindex { |b| b[:w].nil? }
            bays.each_with_index do |b, i|
              next unless b[:w].nil?

              b[:auto] = true
              b[:w] = i == last_auto ? (each + rest).round(1) : each
            end
          end

          x = lw
          bays.each_with_index do |b, i|
            fail!("#{i + 1}번 칸 너비 #{f(b[:w])}mm는 너무 좁습니다(최소 #{f(MIN_BAY_W)}mm).") if b[:w] < MIN_BAY_W
            if b[:w] > 1000 && !FLOOR_OPEN.include?(b[:layout])
              @warnings << "#{i + 1}번 칸 너비 #{f(b[:w])}mm: 1000mm를 넘으면 선반이 처질 수 있습니다."
            end
            b[:x] = x.round(2)
            x += b[:w]
          end
        end

        # -- 부재 추가 --

        def add(kind, name, material, x, y, z, dx, dy, dz, extra = {})
          if dx <= 0.05 || dy <= 0.05 || dz <= 0.05
            where = @bay_no ? "#{@bay_no}번 칸 " : ''
            fail!("#{where}#{name}을(를) 넣을 공간이 없습니다. 치수를 확인해 주세요.")
          end
          part = {
            kind: kind.to_s, name: name, material: material.to_s,
            x: x.round(2), y: y.round(2), z: z.round(2),
            dx: dx.round(2), dy: dy.round(2), dz: dz.round(2)
          }
          part[:bay] = @bay_no if @bay_no
          part[:label] = @bay_no ? "#{@bay_no}칸 #{extra[:label] || name}" : (extra[:label] || name)
          part[:shape] = extra[:shape].to_s if extra[:shape]
          part[:hinge] = extra[:hinge].to_s if extra[:hinge]
          @parts << part
          part
        end

        # 원장 길이를 넘는 긴 띠(몰딩·걸레받이)는 같은 길이로 나눠서 넣는다.
        def add_strip(kind, name, material, x, y, z, dx, dy, dz)
          pieces = (dx / STRIP_MAX).ceil
          pieces = 1 if pieces < 1
          each = dx / pieces
          pieces.times { |i| add(kind, name, material, x + i * each, y, z, each, dy, dz) }
        end

        def add_dim(kind, a, b, off)
          @dims << { kind: kind.to_s, a: a.map { |v| v.round(2) }, b: b.map { |v| v.round(2) },
                     off: off.map { |v| v.round(2) }, value: Core.trim(distance(a, b)) }
        end

        def distance(a, b)
          Math.sqrt(a.zip(b).map { |m, n| (m - n)**2 }.sum)
        end

        # -- 칸 한 개 --

        def build_bay(bay)
          return if bay[:layout] == 'gap' # 몸통 없이 비워 두는 자리

          p = @p
          t = p[:body_t]
          x0 = bay[:x]
          wb = bay[:w]
          ix = x0 + t
          iw = wb - 2 * t
          fail!("#{@bay_no}번 칸이 판재 두께에 비해 너무 좁습니다.") if iw < 80

          zones = zones_for(bay)
          floor_open = bay[:layout] == 'appliance'
          side_z0 = floor_open ? 0.0 : @zb

          add(:side, '측판', :body, x0, @yb0, side_z0, t, @db, @zt - side_z0, label: '측판(좌)')
          add(:side, '측판', :body, x0 + wb - t, @yb0, side_z0, t, @db, @zt - side_z0, label: '측판(우)')
          add(:bottom, '지판', :body, ix, @yb0, @zb, iw, @di, t) unless floor_open

          if p[:top_rails]
            add(:rail, '상부 보강대', :body, ix, @yb0, @zt - t, iw, TOP_RAIL_W, t, label: '상부 보강대(앞)')
            add(:rail, '상부 보강대', :body, ix, @d - p[:back_t] - TOP_RAIL_W, @zt - t, iw, TOP_RAIL_W, t,
                label: '상부 보강대(뒤)')
          else
            add(:top, '천판', :body, ix, @yb0, @zt - t, iw, @di, t)
          end

          back_z0 = floor_open ? zones.first[:hi] : @zb
          add(:back, '뒷판', :back, ix, @d - p[:back_t], back_z0, iw, p[:back_t], @zt - back_z0)

          zones.each_cons(2) do |lower, _upper|
            add(:fixed, '고정 선반', :body, ix, @yb0, lower[:b_hi] - t / 2.0, iw, @di, t)
          end

          zones.each { |zone| fill_zone(bay, zone, ix, iw) }
          bay[:zones] = zones.map do |z|
            { kind: z[:kind].to_s, lo: Core.trim(z[:lo]), hi: Core.trim(z[:hi]),
              dim_lo: Core.trim(z[:dim_lo]), dim_hi: Core.trim(z[:dim_hi]), shelves: z[:shelves] || 0 }
          end
          build_doors(bay, zones)
        end

        # 칸을 아래 → 위 구역으로 나눈다.
        # b_lo/b_hi = 구역 경계(고정 선반 중심 또는 몸통 끝), lo/hi = 실제 내경 높이 범위
        def zones_for(bay)
          p = @p
          t = p[:body_t]
          layout = bay[:layout]
          zones = []

          case layout
          when 'drawers'
            count = bay[:drawers]
            zones << { kind: :drawers, b_lo: @zb, b_hi: @zt, count: count, front_h: (@zt - @zb) / count }
          when 'locker'
            tiers = bay[:tiers]
            clear = (@zt - @zb - 2 * t - (tiers - 1) * t) / tiers
            tiers.times do |i|
              lo = @zb + t + i * (clear + t)
              zones << { kind: :locker,
                         b_lo: i.zero? ? @zb : lo - t / 2.0,
                         b_hi: i == tiers - 1 ? @zt : lo + clear + t / 2.0 }
            end
          else
            lower = nil
            if %w[long_drawer shelf_drawer].include?(layout)
              count = bay[:drawers]
              lower = { kind: :drawers, b_lo: @zb, b_hi: @zb + count * p[:drawer_h], count: count,
                        front_h: p[:drawer_h] }
            elsif layout == 'appliance'
              lower = { kind: :open, b_lo: 0.0, b_hi: bay[:open_h] + t / 2.0, floor: true }
            end

            upper = nil
            if %w[long short2 long_drawer].include?(layout) && p[:upper_h].positive?
              upper = { kind: :upper, b_lo: @zt - t - p[:upper_h] - t / 2.0, b_hi: @zt }
            end

            main_lo = lower ? lower[:b_hi] : @zb
            main_hi = upper ? upper[:b_lo] : @zt
            zones << lower if lower
            case layout
            when 'short2'
              clear_lo = lower ? main_lo + t / 2.0 : @zb + t
              clear_hi = upper ? main_hi - t / 2.0 : @zt - t
              mid = clear_lo + (clear_hi - clear_lo - t) / 2.0 + t / 2.0
              zones << { kind: :hang, b_lo: main_lo, b_hi: mid }
              zones << { kind: :hang, b_lo: mid, b_hi: main_hi }
            when 'long', 'long_drawer'
              zones << { kind: :hang, b_lo: main_lo, b_hi: main_hi }
            else
              zones << { kind: :shelves, b_lo: main_lo, b_hi: main_hi, doorless: layout == 'open' }
            end
            zones << upper if upper
          end

          last = zones.length - 1
          zones.each_with_index do |zone, i|
            zone[:lo] = if zone[:floor] then 0.0
                        elsif i.zero? then @zb + t
                        else zone[:b_lo] + t / 2.0
                        end
            zone[:hi] = i == last ? @zt - t : zone[:b_hi] - t / 2.0
            check_zone(zone)
          end
          zones
        end

        ZONE_MIN = { hang: 400, shelves: 100, upper: 100, locker: 200, open: 200, drawers: 100 }.freeze
        ZONE_NAME = { hang: '행거 공간', shelves: '선반 공간', upper: '상부칸', locker: '라커 한 단',
                      open: '가전 개구부', drawers: '서랍' }.freeze

        def check_zone(zone)
          clear = zone[:kind] == :drawers ? zone[:front_h] : zone[:hi] - zone[:lo]
          return if clear >= ZONE_MIN[zone[:kind]]

          fail!("#{@bay_no}번 칸 #{ZONE_NAME[zone[:kind]]} 높이가 #{f(clear)}mm로 부족합니다" \
                "(최소 #{ZONE_MIN[zone[:kind]]}mm). 전체 높이나 서랍·상부칸·개구 높이를 조정해 주세요.")
        end

        def fill_zone(bay, zone, ix, iw)
          zone[:dim_lo] = zone[:lo]
          zone[:dim_hi] = zone[:hi]
          case zone[:kind]
          when :hang
            add(:rod, '행거봉', :rod, ix, @yb0 + @di / 2.0 - ROD_DIA / 2.0, zone[:hi] - ROD_DROP - ROD_DIA / 2.0,
                iw, ROD_DIA, ROD_DIA, shape: :rod)
          when :shelves
            add_shelves(bay[:shelves], zone, ix, iw)
          when :drawers
            add_drawers(bay, zone, ix, iw)
          end
          return if zone[:kind] == :drawers || !@p[:with_dims]

          add_dim(:inner, [ix, @yb0, zone[:dim_lo]], [ix, @yb0, zone[:dim_hi]], [iw / 2.0, 0, 0])
        end

        # 이동 선반을 같은 간격으로 넣는다. 치수는 가운데 한 칸의 간격에만 단다.
        def add_shelves(count, zone, ix, iw)
          return if count <= 0

          t = @p[:body_t]
          clear = zone[:hi] - zone[:lo]
          fit = [((clear - SHELF_MIN_GAP) / (SHELF_MIN_GAP + t)).floor, 0].max
          if count > fit
            @warnings << "#{@bay_no}번 칸: 선반 #{count}개는 들어가지 않아 #{fit}개로 그렸습니다" \
                         "(선반 사이 최소 #{f(SHELF_MIN_GAP)}mm 기준)."
            count = fit
          end
          return if count <= 0

          gap = (clear - count * t) / (count + 1)
          count.times do |i|
            z = zone[:lo] + (i + 1) * gap + i * t
            add(:shelf, '이동 선반', :body, ix + SHELF_SIDE_GAP, @yb0 + SHELF_SETBACK, z,
                iw - 2 * SHELF_SIDE_GAP, @di - SHELF_SETBACK, t)
          end
          middle = count / 2
          zone[:shelves] = count
          zone[:dim_lo] = zone[:lo] + middle * (gap + t)
          zone[:dim_hi] = zone[:dim_lo] + gap
        end

        def add_drawers(bay, zone, ix, iw)
          p = @p
          g = p[:door_gap]
          x0 = bay[:x]
          wb = bay[:w]
          front_h = zone[:front_h]
          box_w = iw - 2 * RAIL_GAP
          avail = @di - 8
          box_d = RAIL_LENGTHS.select { |len| len <= avail }.max || avail
          box_h = [front_h - 60, 60].max
          box_y = p[:door_t]
          td = DRAWER_T
          fail!("#{@bay_no}번 칸은 서랍을 넣기에 너무 좁습니다.") if box_w - 2 * td < 60

          zone[:count].times do |i|
            fz = zone[:b_lo] + i * front_h + g / 2.0
            n = i + 1
            add(:drawer_front, '서랍 전판', :door, x0 + g / 2.0, 0, fz, wb - g, p[:door_t], front_h - g,
                label: "서랍#{n} 전판")
            bx = ix + RAIL_GAP
            bz = fz + 30
            add(:drawer_side, '서랍 측판', :drawer, bx, box_y, bz, td, box_d, box_h, label: "서랍#{n} 측판(좌)")
            add(:drawer_side, '서랍 측판', :drawer, bx + box_w - td, box_y, bz, td, box_d, box_h,
                label: "서랍#{n} 측판(우)")
            add(:drawer_end, '서랍 앞뒤판', :drawer, bx + td, box_y, bz, box_w - 2 * td, td, box_h,
                label: "서랍#{n} 앞판")
            add(:drawer_end, '서랍 앞뒤판', :drawer, bx + td, box_y + box_d - td, bz, box_w - 2 * td, td, box_h,
                label: "서랍#{n} 뒤판")
            add(:drawer_bottom, '서랍 밑판', :back, bx + td, box_y + td, bz, box_w - 2 * td, box_d - 2 * td,
                p[:back_t], label: "서랍#{n} 밑판")
          end
        end

        def build_doors(bay, zones)
          p = @p
          return if bay[:layout] == 'open'

          door_zones = zones.reject { |z| %i[drawers open].include?(z[:kind]) }
          return if door_zones.empty?

          upper = door_zones.find { |z| z[:kind] == :upper }
          spans = if bay[:layout] == 'locker'
                    door_zones.map { |z| [z[:b_lo], z[:b_hi]] }
                  elsif p[:split_door] && upper && door_zones.length > 1
                    [[door_zones.first[:b_lo], upper[:b_lo]], [upper[:b_lo], upper[:b_hi]]]
                  else
                    [[door_zones.first[:b_lo], door_zones.last[:b_hi]]]
                  end

          g = p[:door_gap]
          x0 = bay[:x]
          wb = bay[:w]
          count = wb <= p[:single_door_max] ? 1 : 2
          dw = (wb - count * g) / count
          @warnings << "#{@bay_no}번 칸 도어 폭이 #{f(dw)}mm입니다. 600mm를 넘으면 처짐·경첩 부담이 커집니다." if dw > 600

          spans.each_with_index do |(lo, hi), si|
            dh = hi - lo - g
            if dh > DOOR_MAX_H
              @warnings << "#{@bay_no}번 칸 도어 높이 #{f(dh)}mm: 원장(2440) 한계에 가깝습니다. " \
                           "'상부 도어 분리'를 권장합니다."
            end
            count.times do |i|
              hinge = if count == 2 then i.zero? ? :left : :right
                      else x0 + wb / 2.0 <= @w / 2.0 ? :left : :right
                      end
              label = spans.length > 1 ? "도어 #{si + 1}단" : '도어'
              label += i.zero? ? '(좌)' : '(우)' if count == 2
              add(:door, '도어', :door, x0 + g / 2.0 + i * (dw + g), 0, lo + g / 2.0, dw, p[:door_t], dh,
                  label: label, hinge: hinge)
            end
          end
        end

        # -- 걸레받이(좌대) · 마감 · 상부 --

        def build_base
          p = @p
          return if p[:base_h] <= 0

          t = p[:body_t]
          fail!('걸레받이 들여넣기가 깊이에 비해 너무 큽니다.') if p[:base_setback] + 2 * t + 20 > @db

          runs = []
          @p[:bays].each do |b|
            if FLOOR_OPEN.include?(b[:layout])
              runs << nil
            elsif runs.last
              runs.last[1] = b[:x] + b[:w]
            else
              runs << [b[:x], b[:x] + b[:w]]
            end
          end
          runs.compact.each do |x0, x1|
            add_strip(:base, '걸레받이', :door, x0, @yb0 + p[:base_setback], 0, x1 - x0, t, p[:base_h])
            add_strip(:base_back, '좌대 뒷판', :body, x0, @d - t, 0, x1 - x0, t, p[:base_h])
          end
        end

        def build_sides
          p = @p
          { left: 0.0, right: @w - side_w(:right) }.each do |side, x|
            w = side_w(side)
            next if w <= 0

            word = side == :left ? '좌' : '우'
            if p[side] == 'ep'
              t = [p[:door_t], w].min
              add(:ep, 'EP 마감판', :door, side == :left ? x : x + w - t, 0, 0, t, @d, @zt,
                  label: "EP 마감판(#{word})")
              next if w - t <= 0.05

              add(:filler, 'EP 전면판', :door, side == :left ? x + t : x, 0, 0, w - t, p[:door_t], @zt,
                  label: "EP 전면판(#{word})")
            else
              add(:filler, '필러', :door, x, 0, 0, w, p[:door_t], @zt, label: "필러(#{word})")
            end
          end
        end

        def build_top
          p = @p
          add_strip(:molding, '상부 몰딩', :door, 0, 0, @zt, @w, p[:door_t], p[:top_h]) if p[:top_h].positive?
          return unless p[:counter_t].positive?

          over = p[:counter_overhang]
          add(:counter, '상판', :counter, 0, -over, @h - p[:counter_t], @w, @d + over, p[:counter_t])
        end

        def overall_dims
          return unless @p[:with_dims]

          bays = @p[:bays]
          add_dim(:overall, [0, 0, 0], [@w, 0, 0], [0, -260, 0])
          if bays.length > 1 || side_w(:left).positive? || side_w(:right).positive?
            bays.each { |b| add_dim(:bay, [b[:x], 0, 0], [b[:x] + b[:w], 0, 0], [0, -130, 0]) }
          end
          add_dim(:overall, [0, 0, 0], [0, 0, @h], [-220, 0, 0])
          add_dim(:overall, [@w, 0, 0], [@w, @d, 0], [220, 0, 0])
        end

        def check_sheet_limits
          long = @parts.select { |part| part[:shape].nil? && part[:kind] != 'counter' }
                       .map { |part| [part[:name], [part[:dx], part[:dy], part[:dz]].max] }
                       .select { |_, len| len > SHEET_L }
          long.group_by(&:first).each do |name, items|
            len = items.map(&:last).max
            @warnings << "#{name} 길이 #{f(len)}mm가 원장 길이(#{f(SHEET_L)}mm)를 넘습니다. 이어 붙이거나 분할이 필요합니다."
          end
        end

        # -- 결과 --

        def result
          p = @p
          type_label = TYPES[p[:type]][:label]
          doors = @parts.count { |part| part[:kind] == 'door' }
          drawers = @parts.count { |part| part[:kind] == 'drawer_front' }
          size = "#{f(@w)} × #{f(@d)} × #{f(@h)}"
          summary = [size, "#{p[:bays].length}칸"]
          summary << "도어 #{doors}짝" if doors.positive?
          summary << "서랍 #{drawers}개" if drawers.positive?

          {
            title: "#{type_label} #{f(@w)}×#{f(@d)}×#{f(@h)}",
            type_label: type_label,
            summary: summary.join(' · '),
            size: { w: Core.trim(@w), d: Core.trim(@d), h: Core.trim(@h) },
            frame: { zb: Core.trim(@zb), zt: Core.trim(@zt), yb0: Core.trim(@yb0) },
            bays: p[:bays].each_with_index.map do |b, i|
              { no: i + 1, x: Core.trim(b[:x]), w: Core.trim(b[:w]), auto: b[:auto] ? true : false,
                layout: b[:layout], zones: b[:zones] || [] }
            end,
            parts: @parts,
            dims: @dims,
            warnings: @warnings.uniq,
            cutlist: Core.cutlist(@parts),
            params: Core.export_params(p)
          }
        end
      end

      # ---- 재단 목록 -------------------------------------------------------

      # 같은 규격의 부재를 묶어 수량을 센다.
      def cutlist(parts)
        groups = {}
        parts.each do |part|
          if part[:shape] == 'rod'
            length = part[:dx].round(1)
            key = [part[:material], part[:name], length, ROD_DIA, ROD_DIA]
            spec = "Ø#{fmt(ROD_DIA)} × #{fmt(length)}"
            area = 0.0
          else
            l, w, t = [part[:dx], part[:dy], part[:dz]].map { |v| v.round(1) }.sort.reverse
            key = [part[:material], part[:name], l, w, t]
            spec = "#{fmt(l)} × #{fmt(w)} × #{fmt(t)}T"
            area = l * w / 1_000_000.0
          end
          row = (groups[key] ||= { material: part[:material], material_label: MATERIALS[part[:material]],
                                   name: part[:name], length: trim(key[2]), width: trim(key[3]),
                                   thickness: trim(key[4]), spec: spec, qty: 0, area: 0.0, bays: [] })
          row[:qty] += 1
          row[:area] += area
          row[:bays] << part[:bay] if part[:bay] && !row[:bays].include?(part[:bay])
        end

        order = MATERIALS.keys
        rows = groups.values.sort_by do |row|
          [order.index(row[:material]) || 99, row[:name], -row[:length].to_f, -row[:width].to_f]
        end
        rows.each do |row|
          row[:area] = row[:area].round(3)
          row[:where] = row[:bays].empty? ? '공통' : "#{row[:bays].sort.join('·')}칸"
          row.delete(:bays)
        end

        materials = order.map do |key|
          mine = rows.select { |row| row[:material] == key }
          next if mine.empty?

          area = mine.map { |row| row[:area] }.sum.round(2)
          sheet_based = %w[body door back drawer].include?(key)
          sheets = sheet_based ? (area / (SHEET_L * SHEET_W / 1_000_000.0) * (1 + SHEET_LOSS)).ceil : nil
          { key: key, label: MATERIALS[key], qty: mine.map { |row| row[:qty] }.sum, area: area, sheets: sheets }
        end.compact

        { rows: rows, materials: materials,
          note: "원장 환산 = 면적 ÷ (#{fmt(SHEET_W)}×#{fmt(SHEET_L)}) × #{(1 + SHEET_LOSS).round(2)}" \
                '(로스 15% 가정)을 올림한 추정치입니다. 실제 판 나누기에 따라 달라집니다.' }
      end

      CSV_HEADER = %w[자재 부재 길이(mm) 폭(mm) 두께(mm) 수량 위치 면적(㎡)].freeze

      # 엑셀에서 한글이 깨지지 않도록 BOM을 붙인 CSV 문자열
      def cutlist_csv(result)
        lines = []
        lines << ["# #{result[:title]} (#{result[:summary]})"]
        lines << CSV_HEADER
        result[:cutlist][:rows].each do |row|
          lines << [row[:material_label], row[:name], row[:length], row[:width], row[:thickness],
                    row[:qty], row[:where], row[:area]]
        end
        lines << []
        lines << %w[자재 부재수 면적(㎡) 원장환산(장)]
        result[:cutlist][:materials].each do |m|
          lines << [m[:label], m[:qty], m[:area], m[:sheets] || '-']
        end
        lines << ["# #{result[:cutlist][:note]}"]
        "\uFEFF" + lines.map { |cells| cells.map { |cell| csv_cell(cell) }.join(',') }.join("\r\n") + "\r\n"
      end

      def csv_cell(value)
        text = value.to_s
        text =~ /[",\r\n]/ ? "\"#{text.gsub('"', '""')}\"" : text
      end
    end
  end
end
