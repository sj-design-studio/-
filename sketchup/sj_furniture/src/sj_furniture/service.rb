# frozen_string_literal: true

module SJDesign
  module Furniture
    # 입력 창(HTML)과 주고받는 데이터를 만든다. SketchUp API를 쓰지 않는다.
    module Service
      module_function

      def version
        Furniture.const_defined?(:VERSION) ? Furniture::VERSION : 'dev'
      end

      # 창이 처음 열릴 때 보내는 값: 가구 종류, 칸 구성 목록, 마지막 입력값
      def init_payload(saved_params = nil)
        types = Core::TYPES.map do |key, preset|
          layout_defaults = {}
          preset[:layouts].each { |layout| layout_defaults[layout] = Core.bay_defaults(key, layout) }
          { key: key, label: preset[:label], layouts: preset[:layouts], defaults: Core.defaults(key),
            layout_defaults: layout_defaults }
        end
        layouts = {}
        Core::LAYOUTS.each { |key, meta| layouts[key] = { label: meta[:label], opts: meta[:opts] } }
        {
          version: version, types: types, layouts: layouts, opt_labels: Core::OPT_LABELS,
          sides: Core::SIDES, params: usable(saved_params) || Core.defaults('wardrobe')
        }
      end

      # 저장돼 있던 입력값이 지금도 계산 가능한지 확인한다.
      def usable(params)
        return nil unless params.is_a?(Hash)

        Core.compute(params)[:params]
      rescue StandardError
        nil
      end

      def preview(raw)
        { ok: true, result: Core.compute(raw) }
      rescue Core::CalcError => e
        { ok: false, error: e.message }
      end

      def csv_filename(result)
        "#{result[:title].tr('×', 'x')} 재단목록.csv"
      end
    end
  end
end
