# encoding: UTF-8
# frozen_string_literal: true

# 매핑소스 원본(스케치업 파일)에서 항목과 재질을 하나씩 뽑아 라이브러리 폴더에 둔다.
#
# 원본은 열지도 저장하지도 않는다. 작업용 빈 문서에 "구성요소로 불러오기"만 하고,
# 뽑은 뒤에는 작업용 문서에서 다시 걷어 낸다. 항목의 크기와 모양은 바꾸지 않는다.
#   - 항목: 놓인 방향 그대로, 바운딩 박스의 최소 모서리를 원점에 맞춘 구성요소 파일(.skp) + 미리보기(.png)
#   - 재질: 무늬(텍스처)가 있는 재질만 .skm + 미리보기(.png)
#   - 원본의 태그는 가져오지 않는다(모두 태그 없음으로). 꺼져 있던 태그의 것은 숨긴 채로 둔다.
module SJDesign
  module Sources
    class Extractor
      THUMB = 320
      MAT_THUMB = 256
      BUDGET = 0.4
      FOV = 28.0
      VIEW_DIR = [-0.62, -1.0, 0.55].freeze

      attr_reader :report

      # opts: force(이미 뽑은 것도 다시), only(파일 이름 배열), log(글 한 줄을 받는 블록), scratch(작업용 문서임을 확인함)
      def initialize(model, src_dir, lib_dir, opts = {})
        @model = model
        @src_dir = src_dir
        @lib_dir = lib_dir
        @force = opts[:force]
        @only = opts[:only] && opts[:only].map { |f| Library.nfc(f) }
        @log = opts[:log] || proc { |_line| }
        @scratch = opts[:scratch]
        @jobs = []
        @report = []
        @done = false
        @cur = nil
        @count = 0
        @total = 0
      end

      def done?
        @done
      end

      def start
        raise ArgumentError, '작업용 빈 문서에서만 뽑을 수 있습니다.' unless @scratch
        raise ArgumentError, "매핑소스 폴더가 없습니다: #{@src_dir}" unless File.directory?(@src_dir.to_s)
        FileUtils.mkdir_p(@lib_dir)
        files = Library.source_files(@src_dir)
        files = files.select { |p| @only.include?(Library.nfc(File.basename(p))) } if @only
        raise ArgumentError, "스케치업 파일이 없습니다: #{@src_dir}" if files.empty?
        prepare_view
        files.each { |path| @jobs << [:source, path] }
        @jobs << [:finish]
        @files = files.length
        self
      end

      # 일 하나를 한다. 남은 일이 있으면 true.
      def step
        return false if @done
        job = @jobs.shift
        begin
          send("do_#{job[0]}", *job[1..-1])
        rescue StandardError => e
          raise if @cur.nil?
          fail_source(e)
        end
        !@done
      end

      # 정한 시간만큼 일하고 돌아온다(창이 멈춘 것처럼 보이지 않게). 남은 일이 있으면 true.
      def tick(budget = BUDGET)
        t = Time.now
        loop do
          break unless step
          break if Time.now - t > budget
        end
        !@done
      end

      def run
        nil while step
        @report
      end

      def progress
        return '매핑소스 라이브러리를 만들었습니다.' if @done
        return '매핑소스를 준비하는 중…' unless @cur
        "매핑소스 뽑는 중 · #{@cur[:title]} · #{@count}/#{@total}"
      end

      private

      def container?(entity)
        entity.is_a?(Sketchup::Group) || entity.is_a?(Sketchup::ComponentInstance)
      end

      def mm(length)
        length.to_f * 25.4
      end

      # 작업용 문서의 가장 바깥. 미리보기는 늘 여기에 잠깐 놓고 찍는다.
      def root
        @model.entities # rubocop:disable SketchupSuggestions/ModelEntities
      end

      def set_option(options, key, value)
        options[key] = value
      rescue StandardError
        nil
      end

      # 미리보기가 한결같게 나오도록 작업용 문서의 화면을 맞춘다.
      def prepare_view
        ro = @model.rendering_options
        { 'DrawHorizon' => false, 'DrawGround' => false, 'DisplaySketchAxes' => false, 'DrawSilhouettes' => false,
          'ExtendLines' => false, 'DrawDepthQue' => false, 'JitterEdges' => false, 'RenderMode' => 2,
          'Texture' => true, 'DisplayColorByLayer' => false, 'DrawHidden' => false,
          'BackgroundColor' => Sketchup::Color.new(255, 255, 255) }.each { |k, v| set_option(ro, k, v) }
        set_option(@model.shadow_info, 'DisplayShadows', false)
        @model.active_layer = @model.layers[0]
      end

      def reset_scratch
        @children = []
        @subs = {}
        @faces = {}
        @untagged = {}
        root.clear!
        3.times do
          before = @model.definitions.length
          @model.definitions.purge_unused
          break if @model.definitions.length == before
        end
        @model.materials.purge_unused
        @model.layers.purge_unused
      end

      # [직접 그린 면 수, 안쪽까지 센 면 수]
      def faces(definition)
        @faces[definition] ||= begin
          direct = 0
          total = 0
          definition.entities.each do |e|
            if e.is_a?(Sketchup::Face)
              direct += 1
            elsif container?(e)
              total += faces(e.definition)[1]
            end
          end
          [direct, direct + total]
        end
      end

      def hidden?(entity)
        entity.hidden? || !entity.layer.visible?
      end

      # 판(보드) 좌표의 상자 [x0, y0, z0, x1, y1, z1] (mm). parent가 있으면 그 안의 하위 항목이다.
      def box(entity, parent)
        bb = entity.bounds
        return [0.0] * 6 if bb.empty?
        if parent
          tr = parent.transformation
          moved = Geom::BoundingBox.new
          8.times { |i| moved.add(bb.corner(i).transform(tr)) }
          bb = moved
        end
        (bb.min.to_a + bb.max.to_a).map { |v| mm(v).round(2) }
      end

      def describe(entity, parent, deep)
        d = entity.definition
        direct, total = faces(d)
        h = { name: d.name.to_s, inst_name: entity.name.to_s, box: box(entity, parent), faces: total, direct: direct,
              face_cam: d.behavior.always_face_camera?, hidden: hidden?(entity), tag: entity.layer.name.to_s }
        if deep && direct.zero?
          @subs[entity] = d.entities.select { |e| container?(e) }
          h[:subs] = @subs[entity].map { |s| describe(s, entity, false) }
        end
        h
      end

      def do_source(path)
        file = Library.nfc(File.basename(path))
        id = Library.source_id(path)
        if !@force && Library.fresh?(@lib_dir, path)
          idx = Library.read_source(@lib_dir, id)
          @report << Library.header(idx).merge('kept' => true)
          @log.call("그대로 둠 #{file} (원본이 바뀌지 않음)")
          return
        end
        @cur = { path: path, file: file, id: id, title: Library.title(path), bytes: File.size(path),
                 mtime: File.mtime(path).to_i, items: [], mats: [], failed: [], t0: Time.now }
        @cur[:dir] = Library.clear_source(@lib_dir, id)
        reset_scratch
        before = @model.materials.to_a
        t = Time.now
        top = @model.definitions.load(path)
        raise "불러오지 못했습니다: #{file}" unless top
        @cur[:load_s] = (Time.now - t).round(1)
        @cur[:new_mats] = @model.materials.to_a - before
        @children = top.entities.select { |e| container?(e) }
        plan = Plan.items(@children.map { |e| describe(e, nil, true) })
        @cur[:skipped] = plan[:skipped]
        @cur[:top_items] = @children.length
        jobs = plan[:items].each_with_index.map { |spec, i| [:item, spec, i + 1] }
        mats = @cur[:new_mats].select(&:texture).sort_by { |m| m.display_name.to_s }
        jobs += mats.each_with_index.map { |m, i| [:material, m, i + 1] }
        jobs << [:close]
        @count = 0
        @total = jobs.length - 1
        @jobs.unshift(*jobs)
        @log.call("불러옴 #{file} #{@cur[:load_s]}초 · 최상위 #{@children.length}개 → 항목 #{plan[:items].length}개, " \
                  "무늬 재질 #{mats.length}개 · 뺀 것 #{plan[:skipped].inspect}")
      end

      def copy_look(inst, from, parent)
        inst.name = from.name.to_s unless from.name.to_s.empty?
        mat = from.material || (parent && parent.material)
        inst.material = mat if mat
        inst
      end

      # 원본의 태그를 걷어 낸다. 꺼져 있던 태그의 것은 숨긴 채로 둔다(보이던 모습을 지킨다).
      def untag(definition)
        return if @untagged[definition]
        @untagged[definition] = true
        l0 = @model.layers[0]
        definition.entities.each do |e|
          lay = e.layer
          if lay && lay != l0
            e.visible = false unless lay.visible?
            e.layer = l0
          end
          untag(e.definition) if container?(e)
        end
      end

      def do_item(spec, number)
        @count += 1
        w = @model.definitions.add("SJ소스 #{number}")
        names = []
        guid = nil
        face_count = 0
        insts = spec[:members].map do |ti, si|
          top = @children[ti]
          from = si ? @subs[top][si] : top
          tr = si ? top.transformation * from.transformation : top.transformation
          names << from.definition.name.to_s
          guid ||= from.definition.guid
          face_count += faces(from.definition)[1]
          copy_look(w.entities.add_instance(from.definition, tr), from, si ? top : nil)
        end
        bb = Geom::BoundingBox.new
        insts.each { |i| bb.add(i.bounds) }
        move = Geom::Transformation.translation(Geom::Vector3d.new(-bb.min.x, -bb.min.y, -bb.min.z))
        w.entities.transform_entities(move, insts)
        insts.each { |i| untag(i.definition) }
        rel = format('c/%04d.skp', number)
        path = File.join(@cur[:dir], rel)
        raise "저장하지 못했습니다: #{rel}" unless w.save_as(path) && File.exist?(path)
        thumb = format('c/%04d.png', number)
        shot(w, File.join(@cur[:dir], thumb))
        row = { 'n' => number, 'name' => spec[:name].to_s, 'def' => names.uniq.first(3).join(' + '),
                'w' => mm(bb.width).round(1), 'd' => mm(bb.height).round(1), 'h' => mm(bb.depth).round(1),
                'faces' => face_count, 'file' => rel, 'thumb' => thumb, 'bytes' => File.size(path), 'guid' => guid.to_s }
        row['from'] = spec[:from] unless spec[:from].to_s.empty?
        row['tag'] = spec[:tag] unless ['', 'Layer0', 'Untagged', '태그 없음'].include?(spec[:tag].to_s)
        @cur[:items] << row
      rescue StandardError => e
        @cur[:failed] << "항목 #{number}: #{e.message}"
        @log.call("실패 항목 #{number} #{e.class}: #{e.message}")
      end

      # 미리보기: 앞 왼쪽 위에서 본 그림. 정사각 화면에 바운딩 구가 다 들어오는 거리에서 찍는다.
      def shot(definition, png)
        inst = root.add_instance(definition, Geom::Transformation.new)
        bb = inst.bounds
        radius = [bb.diagonal.to_f / 2.0, 0.5].max
        dist = radius / Math.sin(FOV.degrees / 2.0) * 1.02
        dir = Geom::Vector3d.new(*VIEW_DIR)
        dir.normalize!
        cam = Sketchup::Camera.new(bb.center.offset(dir, dist), bb.center, Z_AXIS, true, FOV)
        cam.aspect_ratio = 1.0
        view = @model.active_view
        view.camera = cam
        view.write_image(filename: png, width: THUMB, height: THUMB, antialias: true, transparent: true)
      ensure
        root.erase_entities(inst) if inst && inst.valid?
      end

      def do_material(material, number)
        @count += 1
        return unless material.valid? && material.texture
        rel = format('m/%04d.skm', number)
        path = File.join(@cur[:dir], rel)
        raise '이 스케치업은 재질 저장을 지원하지 않습니다(2021 이상 필요).' unless material.respond_to?(:save_as)
        raise "저장하지 못했습니다: #{rel}" unless material.save_as(path) && File.exist?(path)
        thumb = format('m/%04d.png', number)
        t = material.texture
        shown = material_shot(material, t, File.join(@cur[:dir], thumb))
        @cur[:mats] << { 'n' => number, 'name' => material.display_name.to_s, 'file' => rel,
                         'thumb' => (shown ? thumb : ''), 'tw' => mm(t.width).round(1), 'th' => mm(t.height).round(1),
                         'px' => [t.image_width, t.image_height], 'rgb' => material.color.to_a[0, 3],
                         'alpha' => material.alpha.to_f.round(2), 'bytes' => File.size(path) }
      rescue StandardError => e
        @cur[:failed] << "재질 #{number}: #{e.message}"
        @log.call("실패 재질 #{number} #{e.class}: #{e.message}")
      end

      # 재질 미리보기. 무늬 그림이 요청한 크기보다 작으면 실패하므로 그림 크기에 맞춘다. 그래도 안 되면 무늬 그림을 그대로 쓴다.
      def material_shot(material, texture, png)
        side = [[texture.image_width, texture.image_height].min, MAT_THUMB].min
        return true if side >= 8 && material.write_thumbnail(png, side) && File.exist?(png)
        texture.write(png) && File.exist?(png)
      rescue StandardError
        false
      end

      def do_close
        cur = @cur
        untouched = File.size(cur[:path]) == cur[:bytes] && File.mtime(cur[:path]).to_i == cur[:mtime]
        lib_bytes = (cur[:items] + cur[:mats]).inject(0) { |sum, r| sum + r['bytes'].to_i }
        idx = { 'format' => Library::FORMAT, 'complete' => true, 'id' => cur[:id], 'file' => cur[:file],
                'title' => cur[:title], 'bytes' => cur[:bytes], 'mtime' => cur[:mtime],
                'built' => Time.now.strftime('%Y-%m-%d %H:%M'), 'sketchup' => Sketchup.version.to_s,
                'load_s' => cur[:load_s], 'took_s' => (Time.now - cur[:t0]).round(1), 'top_items' => cur[:top_items],
                'skipped' => Hash[cur[:skipped].map { |k, v| [k.to_s, v] }], 'failed' => cur[:failed],
                'source_untouched' => untouched, 'lib_bytes' => lib_bytes, 'items' => cur[:items],
                'materials' => cur[:mats] }
        Library.write_json(Library.index_path(@lib_dir, cur[:id]), idx)
        @report << Library.header(idx).merge('took_s' => idx['took_s'], 'failed' => cur[:failed].length,
                                             'source_untouched' => untouched)
        @log.call("뽑음 #{cur[:file]} · 항목 #{cur[:items].length} · 재질 #{cur[:mats].length} · 실패 #{cur[:failed].length} · " \
                  "#{idx['took_s']}초 · #{(lib_bytes / 1_048_576.0).round(1)}MB · 원본 그대로 #{untouched}")
        @cur = nil
        reset_scratch
      end

      def fail_source(error)
        file = @cur[:file]
        @report << { 'file' => file, 'title' => @cur[:title], 'error' => "#{error.class}: #{error.message}" }
        @log.call("실패 #{file} #{error.class}: #{error.message} | #{(error.backtrace || []).first(4).join(' | ')}")
        @jobs.shift until @jobs.empty? || %i[source finish].include?(@jobs.first[0])
        @cur = nil
        begin
          reset_scratch
        rescue StandardError => e
          @log.call("작업용 문서를 비우지 못했습니다: #{e.message}")
        end
      end

      def do_finish
        Library.write_list(@lib_dir, @src_dir)
        @done = true
        @log.call("끝 · 소스 #{@files}개")
      end
    end
  end
end
