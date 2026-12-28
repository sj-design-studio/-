# frozen_string_literal: true

module SJDesign
  module Furniture
    # 계산된 부재 목록을 SketchUp 모델에 그린다.
    module Builder
      DICT = 'SJFurniture'
      TAG_DOOR = 'SJ 도어'
      TAG_DIM = 'SJ 치수'
      DOOR_OPEN_ANGLE = 90

      MATERIALS = {
        'body'    => ['SJ 몸통재', [244, 242, 236]],
        'door'    => ['SJ 도어재', [233, 231, 225]],
        'back'    => ['SJ 뒷판', [222, 220, 214]],
        'drawer'  => ['SJ 서랍재', [250, 248, 243]],
        'counter' => ['SJ 상판', [72, 72, 74]],
        'rod'     => ['SJ 행거봉', [150, 152, 156]]
      }.freeze

      module_function

      # 선택된 것 중 이 확장으로 만든 가구(컴포넌트)를 찾는다.
      def find_instance(model)
        model.selection.grep(Sketchup::ComponentInstance).find do |instance|
          instance.definition.get_attribute(DICT, 'params')
        end
      end

      def read_params(instance)
        json = instance.definition.get_attribute(DICT, 'params')
        json ? JSON.parse(json) : nil
      end

      # 새 가구 컴포넌트를 만든다(배치는 호출한 쪽에서).
      def create(model, result)
        definition = model.definitions.add(result[:title])
        fill(model, definition, result)
        definition
      end

      # 이미 놓인 가구를 새 입력값으로 다시 그린다. 같은 컴포넌트를 쓰는 다른 가구는 건드리지 않는다.
      def update(model, instance, result)
        instance.make_unique if instance.definition.instances.length > 1
        definition = instance.definition
        definition.entities.clear!
        definition.name = result[:title] unless definition.name == result[:title]
        fill(model, definition, result)
        definition
      end

      def fill(model, definition, result)
        entities = definition.entities
        materials = ensure_materials(model)
        door_tag = model.layers.add(TAG_DOOR)
        dim_tag = model.layers.add(TAG_DIM)
        doors_open = result[:params]['doors_open']

        result[:parts].each do |part|
          group = entities.add_group
          if part[:shape] == 'rod'
            draw_rod(group.entities, part)
          else
            draw_box(group.entities, part)
          end
          group.name = part[:label]
          group.material = materials[part[:material]]
          group.layer = door_tag if part[:kind] == 'door'
          group.set_attribute(DICT, 'kind', part[:kind])
          group.set_attribute(DICT, 'part', part[:name])
          swing_open(group, part) if doors_open && part[:kind] == 'door'
        end

        result[:dims].each do |dim|
          entity = entities.add_dimension_linear(point(*dim[:a]), point(*dim[:b]), vector(*dim[:off]))
          entity.layer = dim_tag
        end

        definition.description = result[:summary]
        definition.set_attribute(DICT, 'params', JSON.generate(result[:params]))
        definition.set_attribute(DICT, 'version', Service.version)
        definition
      end

      def ensure_materials(model)
        out = {}
        MATERIALS.each do |key, (name, rgb)|
          material = model.materials[name]
          unless material
            material = model.materials.add(name)
            material.color = Sketchup::Color.new(*rgb)
          end
          out[key] = material
        end
        out
      end

      def point(x, y, z)
        Geom::Point3d.new(x.mm, y.mm, z.mm)
      end

      def vector(x, y, z)
        Geom::Vector3d.new(x.mm, y.mm, z.mm)
      end

      # 바닥면을 그리고 위로 밀어 올려 직육면체를 만든다.
      def draw_box(entities, part)
        x = part[:x]
        y = part[:y]
        z = part[:z]
        x2 = x + part[:dx]
        y2 = y + part[:dy]
        face = entities.add_face([point(x, y, z), point(x2, y, z), point(x2, y2, z), point(x, y2, z)])
        face.reverse! if face.normal.z < 0
        face.pushpull(part[:dz].mm)
      end

      # X 방향으로 누운 원기둥(행거봉)
      def draw_rod(entities, part)
        radius = part[:dy] / 2.0
        center = point(part[:x], part[:y] + radius, part[:z] + radius)
        edges = entities.add_circle(center, Geom::Vector3d.new(1, 0, 0), radius.mm, 16)
        face = entities.add_face(edges)
        face.reverse! if face.normal.x < 0
        face.pushpull(part[:dx].mm)
      end

      # 도어를 경첩 쪽 앞 모서리를 축으로 돌려 열린 모습으로 만든다.
      def swing_open(group, part)
        left = part[:hinge] != 'right'
        pivot = point(left ? part[:x] : part[:x] + part[:dx], part[:y], part[:z])
        angle = DOOR_OPEN_ANGLE.degrees * (left ? -1 : 1)
        group.transform!(Geom::Transformation.rotation(pivot, Geom::Vector3d.new(0, 0, 1), angle))
      end
    end
  end
end
