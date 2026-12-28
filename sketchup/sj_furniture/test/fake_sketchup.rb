# frozen_string_literal: true

# SketchUp 없이 확장을 실행해 보기 위한 가짜 SketchUp.
#
# 공식 API 정의(sketchup-api-stubs 젬)를 먼저 불러온 뒤, 확장이 실제로 쓰는 메서드에만 동작을 입힌다.
# - 공식 API에 없는 메서드를 부르면 NoMethodError로 바로 드러난다.
# - 동작을 입힐 때도 그 메서드가 공식 API에 있는지 확인한다(FakeSU.patch).
# 좌표는 SketchUp처럼 인치로 저장하고, 검증할 때 mm로 되돌린다.

require 'sketchup-api-stubs/sketchup'
require 'json'
require 'tmpdir'

module FakeSU
  INCH = 25.4

  class << self
    attr_accessor :src

    def patch(klass, name, &body)
      known = klass.method_defined?(name) || klass.private_method_defined?(name)
      raise NameError, "공식 API에 없는 메서드입니다: #{klass}##{name}" unless known

      klass.send(:define_method, name, &body)
    end

    def patch_self(mod, name, &body)
      raise NameError, "공식 API에 없는 메서드입니다: #{mod}.#{name}" unless mod.respond_to?(name)

      mod.define_singleton_method(name, &body)
    end

    def state
      @state ||= reset!
    end

    def reset!
      @state = { defaults: {}, menus: Hash.new { |h, k| h[k] = Sketchup::Menu.new }, toolbars: [],
                 context_handlers: [], extensions: [], dialogs: [], messages: [], save_path: nil,
                 model: Sketchup::Model.new }
    end

    def mm(inches)
      (inches * INCH).round(4)
    end
  end
end

# ---- 숫자 · 기하 ----

FakeSU.patch(Numeric, :mm) { to_f / FakeSU::INCH }
FakeSU.patch(Numeric, :degrees) { to_f * Math::PI / 180.0 }

[Geom::Point3d, Geom::Vector3d].each do |klass|
  klass.send(:define_method, :initialize) { |*args| @xyz = args.flatten.map(&:to_f) }
  FakeSU.patch(klass, :x) { @xyz[0] }
  FakeSU.patch(klass, :y) { @xyz[1] }
  FakeSU.patch(klass, :z) { @xyz[2] }
  FakeSU.patch(klass, :to_a) { @xyz.dup }
end

class Geom::Transformation
  attr_reader :fake_rotation

  def initialize(*_args)
    @fake_rotation = nil
  end

  # 점 하나를 변환한다(Z축 회전만 흉내 낸다).
  def fake_apply(xyz)
    return xyz unless @fake_rotation

    pivot, angle = @fake_rotation
    dx = xyz[0] - pivot[0]
    dy = xyz[1] - pivot[1]
    [pivot[0] + dx * Math.cos(angle) - dy * Math.sin(angle),
     pivot[1] + dx * Math.sin(angle) + dy * Math.cos(angle), xyz[2]]
  end
end

FakeSU.patch_self(Geom::Transformation, :rotation) do |point, vector, angle|
  raise ArgumentError, '테스트는 Z축 회전만 다룬다' unless vector.to_a == [0.0, 0.0, 1.0]

  tr = Geom::Transformation.new
  tr.instance_variable_set(:@fake_rotation, [point.to_a, angle])
  tr
end

# ---- 속성 사전 ----

FakeSU.patch(Sketchup::Entity, :set_attribute) { |dict, key, value| ((@attrs ||= {})[dict] ||= {})[key] = value }
FakeSU.patch(Sketchup::Entity, :get_attribute) do |dict, key, default = nil|
  ((@attrs ||= {})[dict] || {}).fetch(key, default)
end

# ---- 면 · 모서리 ----

class Sketchup::Face
  attr_reader :fake_points, :fake_extrude

  def fake_setup(points, normal)
    @fake_points = points
    @fake_normal = normal
    @fake_extrude = 0.0
    self
  end

  # 면이 차지하는 공간의 최소·최대 좌표(인치)
  def fake_bounds
    shifted = @fake_points.map { |pt| pt.each_with_index.map { |v, i| v + @fake_normal[i] * @fake_extrude } }
    all = @fake_points + shifted
    [0, 1, 2].map { |i| [all.map { |pt| pt[i] }.min, all.map { |pt| pt[i] }.max] }
  end
end

FakeSU.patch(Sketchup::Face, :normal) { Geom::Vector3d.new(*@fake_normal) }
FakeSU.patch(Sketchup::Face, :reverse!) { @fake_normal = @fake_normal.map(&:-@); self }
FakeSU.patch(Sketchup::Face, :pushpull) { |distance, _copy = false| @fake_extrude += distance; nil }

class Sketchup::Edge
  attr_accessor :fake_circle
end

# ---- 엔티티 모음 ----

class Sketchup::Entities
  def fake_items
    @fake_items ||= []
  end
end

FakeSU.patch(Sketchup::Entities, :each) { |&block| fake_items.each(&block) }
FakeSU.patch(Sketchup::Entities, :length) { fake_items.length }
FakeSU.patch(Sketchup::Entities, :clear!) { fake_items.clear; true }

FakeSU.patch(Sketchup::Entities, :add_group) do |*_args|
  group = Sketchup::Group.new
  fake_items << group
  group
end

FakeSU.patch(Sketchup::Entities, :add_face) do |*args|
  items = args.flatten
  face = Sketchup::Face.new
  if items.first.is_a?(Sketchup::Edge)
    center, normal, radius = items.first.fake_circle
    axis = normal.index { |v| v.abs > 0.5 }
    others = [0, 1, 2] - [axis]
    points = [[-1, -1], [1, -1], [1, 1], [-1, 1]].map do |a, b|
      pt = center.dup
      pt[others[0]] += a * radius
      pt[others[1]] += b * radius
      pt
    end
    # 원으로 만든 면은 방향을 믿을 수 없으니 일부러 반대로 돌려준다(코드가 바로잡는지 확인용).
    face.fake_setup(points, normal.map(&:-@))
  else
    points = items.map(&:to_a)
    raise ArgumentError, '면을 만들 점이 3개 미만' if points.length < 3

    a, b, c = points
    u = b.zip(a).map { |m, n| m - n }
    v = c.zip(a).map { |m, n| m - n }
    cross = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]]
    len = Math.sqrt(cross.sum { |n| n * n })
    normal = cross.map { |n| n / len }
    # SketchUp의 버릇: 바닥(z = 0)에 그린 면은 아래를 본다.
    normal = normal.map(&:-@) if points.all? { |pt| pt[2].abs < 1e-9 } && normal[2].positive?
    face.fake_setup(points, normal)
  end
  fake_items << face
  face
end

FakeSU.patch(Sketchup::Entities, :add_circle) do |center, normal, radius, numsegs = 24|
  Array.new(numsegs) do
    edge = Sketchup::Edge.new
    edge.fake_circle = [center.to_a, normal.to_a, radius]
    edge
  end
end

FakeSU.patch(Sketchup::Entities, :add_dimension_linear) do |*args|
  raise ArgumentError, '치수는 시작점·끝점·오프셋 3개가 필요' unless args.length == 3
  raise ArgumentError, '치수 오프셋 길이가 0' if args[2].to_a.all?(&:zero?)

  dim = Sketchup::DimensionLinear.new
  dim.instance_variable_set(:@fake, args.map(&:to_a))
  fake_items << dim
  dim
end

FakeSU.patch(Sketchup::Entities, :add_instance) do |definition, transform|
  instance = Sketchup::ComponentInstance.new
  instance.instance_variable_set(:@definition, definition)
  instance.instance_variable_set(:@transform, transform)
  definition.fake_instances << instance
  fake_items << instance
  instance
end

# ---- 그룹 · 컴포넌트 ----

class Sketchup::Group
  attr_reader :fake_transforms

  # 그룹 안 모든 면을 감싸는 상자(mm): [[xmin, xmax], [ymin, ymax], [zmin, zmax]]
  def fake_box_mm
    faces = entities.grep(Sketchup::Face)
    bounds = faces.map(&:fake_bounds)
    corners = [0, 1].product([0, 1], [0, 1]).map do |i, j, k|
      [bounds.map { |b| b[0][i == 0 ? 0 : 1] }.send(i == 0 ? :min : :max),
       bounds.map { |b| b[1][j == 0 ? 0 : 1] }.send(j == 0 ? :min : :max),
       bounds.map { |b| b[2][k == 0 ? 0 : 1] }.send(k == 0 ? :min : :max)]
    end
    (@fake_transforms || []).each { |tr| corners = corners.map { |pt| tr.fake_apply(pt) } }
    [0, 1, 2].map { |i| [FakeSU.mm(corners.map { |pt| pt[i] }.min), FakeSU.mm(corners.map { |pt| pt[i] }.max)] }
  end
end

FakeSU.patch(Sketchup::Group, :entities) { @entities ||= Sketchup::Entities.new }
FakeSU.patch(Sketchup::Group, :name=) { |value| @name = value }
FakeSU.patch(Sketchup::Group, :name) { @name }
FakeSU.patch(Sketchup::Group, :transform!) { |tr| (@fake_transforms ||= []) << tr; self }
FakeSU.patch(Sketchup::Drawingelement, :material=) { |value| @material = value }
FakeSU.patch(Sketchup::Drawingelement, :material) { @material }
FakeSU.patch(Sketchup::Drawingelement, :layer=) { |value| @layer = value }
FakeSU.patch(Sketchup::Drawingelement, :layer) { @layer }

class Sketchup::ComponentDefinition
  def fake_instances
    @fake_instances ||= []
  end
end

FakeSU.patch(Sketchup::ComponentDefinition, :entities) { @entities ||= Sketchup::Entities.new }
FakeSU.patch(Sketchup::ComponentDefinition, :name) { @name }
FakeSU.patch(Sketchup::ComponentDefinition, :name=) { |value| @name = value }
FakeSU.patch(Sketchup::ComponentDefinition, :description=) { |value| @description = value }
FakeSU.patch(Sketchup::ComponentDefinition, :description) { @description }
FakeSU.patch(Sketchup::ComponentDefinition, :instances) { fake_instances.dup }

FakeSU.patch(Sketchup::ComponentInstance, :definition) { @definition }
FakeSU.patch(Sketchup::ComponentInstance, :make_unique) do
  copy = Sketchup::ComponentDefinition.new
  copy.name = "#{@definition.name}#1"
  (@definition.instance_variable_get(:@attrs) || {}).each do |dict, pairs|
    pairs.each { |key, value| copy.set_attribute(dict, key, value) }
  end
  @definition.entities.each { |item| copy.entities.fake_items << item }
  @definition.fake_instances.delete(self)
  copy.fake_instances << self
  @definition = copy
  self
end

# ---- 모델 ----

class Sketchup::DefinitionList
  def fake_list
    @fake_list ||= []
  end
end

FakeSU.patch(Sketchup::DefinitionList, :add) do |name|
  definition = Sketchup::ComponentDefinition.new
  definition.name = name
  fake_list << definition
  definition
end

class Sketchup::Materials
  def fake_map
    @fake_map ||= {}
  end
end

FakeSU.patch(Sketchup::Materials, :[]) { |name| fake_map[name] }
FakeSU.patch(Sketchup::Materials, :add) do |name|
  material = Sketchup::Material.new
  material.instance_variable_set(:@name, name)
  fake_map[name] = material
end
FakeSU.patch(Sketchup::Material, :color=) { |color| @color = color }
FakeSU.patch(Sketchup::Material, :color) { @color }
FakeSU.patch(Sketchup::Material, :name) { @name }

class Sketchup::Color
  attr_reader :fake_rgb

  def initialize(*args)
    @fake_rgb = args.flatten
  end
end

class Sketchup::Layers
  def fake_map
    @fake_map ||= {}
  end
end

FakeSU.patch(Sketchup::Layers, :add) do |name|
  fake_map[name] ||= begin
    layer = Sketchup::Layer.new
    layer.instance_variable_set(:@name, name)
    layer
  end
end
FakeSU.patch(Sketchup::Layer, :name) { @name }

class Sketchup::Selection
  def fake_items
    @fake_items ||= []
  end
end

FakeSU.patch(Sketchup::Selection, :each) { |&block| fake_items.each(&block) }
FakeSU.patch(Sketchup::Selection, :add) { |*items| fake_items.concat(items.flatten); self }
FakeSU.patch(Sketchup::Selection, :clear) { fake_items.clear; nil }

class Sketchup::Model
  attr_reader :fake_ops, :fake_placed

  def initialize
    @fake_ops = []
    @fake_placed = []
  end
end

FakeSU.patch(Sketchup::Model, :definitions) { @definitions ||= Sketchup::DefinitionList.new }
FakeSU.patch(Sketchup::Model, :materials) { @materials ||= Sketchup::Materials.new }
FakeSU.patch(Sketchup::Model, :layers) { @layers ||= Sketchup::Layers.new }
FakeSU.patch(Sketchup::Model, :selection) { @selection ||= Sketchup::Selection.new }
FakeSU.patch(Sketchup::Model, :active_entities) { @active_entities ||= Sketchup::Entities.new }
FakeSU.patch(Sketchup::Model, :path) { '' }
FakeSU.patch(Sketchup::Model, :start_operation) do |name, _disable_ui = false, _next = false, _transparent = false|
  raise '이미 열린 작업이 있음' if @fake_open

  @fake_open = name
  true
end
FakeSU.patch(Sketchup::Model, :commit_operation) do
  raise '열린 작업이 없음' unless @fake_open

  @fake_ops << [:commit, @fake_open]
  @fake_open = nil
  true
end
FakeSU.patch(Sketchup::Model, :abort_operation) do
  @fake_ops << [:abort, @fake_open]
  @fake_open = nil
  true
end
FakeSU.patch(Sketchup::Model, :place_component) do |definition, _repeat = false|
  raise '작업이 열린 채로 배치를 시작함' if @fake_open

  @fake_placed << definition
  self
end

FakeSU.patch_self(Sketchup, :active_model) { FakeSU.state[:model] }
FakeSU.patch_self(Sketchup, :require) { |path| Kernel.require(File.join(FakeSU.src, path)) }
FakeSU.patch_self(Sketchup, :read_default) do |section, variable, default = nil|
  FakeSU.state[:defaults].fetch([section, variable], default)
end
FakeSU.patch_self(Sketchup, :write_default) do |section, key, value|
  FakeSU.state[:defaults][[section, key]] = value
  true
end
FakeSU.patch_self(Sketchup, :register_extension) do |extension, load_on_start = false|
  FakeSU.state[:extensions] << extension
  Kernel.require(File.join(FakeSU.src, extension.instance_variable_get(:@path))) if load_on_start
  true
end

class SketchupExtension
  def initialize(title, path)
    @title = title
    @path = path
  end
end
%i[version= creator= copyright= description=].each do |name|
  FakeSU.patch(SketchupExtension, name) { |value| instance_variable_set("@#{name.to_s.chomp('=')}", value) }
end
FakeSU.patch(SketchupExtension, :version) { @version }

# 진짜 SketchUp의 Tools/sketchup.rb가 제공하는 함수
FakeSU.patch(Object, :file_loaded?) { |name| ($fake_loaded ||= []).include?(name) }
FakeSU.patch(Object, :file_loaded) { |name| ($fake_loaded ||= []) << name }
TB_VISIBLE = 1 unless defined?(TB_VISIBLE)
TB_HIDDEN = 0 unless defined?(TB_HIDDEN)
TB_NEVER_SHOWN = -1 unless defined?(TB_NEVER_SHOWN)

# ---- UI ----

class Sketchup::Menu
  def fake_items
    @fake_items ||= []
  end
end

FakeSU.patch(Sketchup::Menu, :add_item) do |*args, &block|
  fake_items << [args.first, block]
  fake_items.length
end
FakeSU.patch(Sketchup::Menu, :add_separator) { fake_items << [:separator, nil]; nil }

class UI::Command
  attr_reader :fake_name, :fake_block, :fake_props

  def initialize(name, &block)
    @fake_name = name
    @fake_block = block
    @fake_props = {}
  end
end
%i[tooltip= status_bar_text= small_icon= large_icon=].each do |name|
  FakeSU.patch(UI::Command, name) { |value| @fake_props[name.to_s.chomp('=').to_sym] = value }
end

class UI::Toolbar
  attr_reader :fake_name, :fake_items, :fake_shown

  def initialize(name)
    @fake_name = name
    @fake_items = []
    @fake_shown = false
    FakeSU.state[:toolbars] << self
  end
end
# 공식 정의가 UI::Toolbar.new를 직접 정의해 두었으므로 그 자리에 동작을 입힌다.
FakeSU.patch_self(UI::Toolbar, :new) do |name|
  toolbar = allocate
  toolbar.send(:initialize, name)
  toolbar
end
FakeSU.patch(UI::Toolbar, :add_item) { |command| @fake_items << command; self }
FakeSU.patch(UI::Toolbar, :get_last_state) { TB_NEVER_SHOWN }
FakeSU.patch(UI::Toolbar, :show) { @fake_shown = true; nil }
FakeSU.patch(UI::Toolbar, :restore) { nil }

class UI::HtmlDialog
  remove_const(:STYLE_DIALOG) # 공식 정의에서는 값이 비어 있다
  STYLE_DIALOG = 0

  attr_reader :fake_props, :fake_file, :fake_callbacks, :fake_scripts

  def initialize(properties)
    known = %i[dialog_title preferences_key scrollable resizable width height left top min_width min_height
               max_width max_height style use_content_size]
    unknown = properties.keys - known
    raise ArgumentError, "HtmlDialog에 없는 옵션: #{unknown.inspect}" unless unknown.empty?

    @fake_props = properties
    @fake_callbacks = {}
    @fake_scripts = []
    @fake_visible = false
    FakeSU.state[:dialogs] << self
  end

  # 창의 자바스크립트가 sketchup.<name>(...)을 부른 것처럼 동작시킨다.
  def fake_call(name, *args)
    raise "등록되지 않은 콜백: #{name}" unless @fake_callbacks[name]

    @fake_callbacks[name].call(:action_context, *args)
  end

  # Ruby가 창으로 보낸 SJ.receive(name, payload) 호출들을 풀어서 돌려준다.
  def fake_received
    @fake_scripts.map do |script|
      match = script.match(/\Awindow\.SJ && SJ\.receive\((".*?"), (.*)\);\z/m)
      raise "예상과 다른 스크립트: #{script[0, 80]}" unless match

      [JSON.parse("[#{match[1]}]").first, JSON.parse(match[2])]
    end
  end
end

FakeSU.patch(UI::HtmlDialog, :set_file) do |filename|
  raise Errno::ENOENT, filename unless File.file?(filename)

  @fake_file = filename
  nil
end
FakeSU.patch(UI::HtmlDialog, :add_action_callback) { |name, &block| @fake_callbacks[name] = block; true }
FakeSU.patch(UI::HtmlDialog, :show) { @fake_visible = true }
FakeSU.patch(UI::HtmlDialog, :visible?) { @fake_visible }
FakeSU.patch(UI::HtmlDialog, :bring_to_front) { nil }
FakeSU.patch(UI::HtmlDialog, :execute_script) { |script| @fake_scripts << script; nil }

FakeSU.patch_self(UI, :menu) { |name = 'Extensions'| FakeSU.state[:menus][name] }
FakeSU.patch_self(UI, :add_context_menu_handler) { |&block| FakeSU.state[:context_handlers] << block; 1 }
FakeSU.patch_self(UI, :savepanel) { |_title, _directory, _filename| FakeSU.state[:save_path] }
FakeSU.patch_self(UI, :messagebox) { |message, _type = 0| FakeSU.state[:messages] << message; 1 }
