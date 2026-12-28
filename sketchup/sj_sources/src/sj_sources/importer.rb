# encoding: UTF-8
# frozen_string_literal: true

# 라이브러리의 항목과 재질을 지금 모델에 넣는다. 크기는 바꾸지 않는다(배율 1).
# 넣은 것마다 어느 소스 파일의 무엇인지 기록해 둔다(요소 정보 > 고급 속성, 정의 설명).
module SJDesign
  module Sources
    module Importer
      module_function

      DICT = 'SJ_SOURCE'

      def key(src, kind, entry)
        "#{src['id']}/#{kind}/#{entry['n']}"
      end

      def size_text(item)
        Plan.size_text([item['w'], item['d'], item['h']])
      end

      # 요소 정보에 보일 이름.
      def item_name(src, item)
        return item['name'] unless item['name'].to_s.empty?
        format('%<title>s %<n>04d', title: src['title'], n: item['n'])
      end

      def origin_text(src, item)
        parts = ["원본 #{src['title']}"]
        parts << item['def'].to_s unless item['def'].to_s.empty?
        parts << "묶음 #{item['from']}" unless item['from'].to_s.empty?
        parts << "원치수 #{size_text(item)}"
        parts.join(' · ')
      end

      def loaded_definition(model, id)
        model.definitions.find { |d| d.valid? && d.get_attribute(DICT, 'key') == id }
      end

      def loaded_material(model, id)
        model.materials.find { |m| m.valid? && m.get_attribute(DICT, 'key') == id }
      end

      # 항목의 정의. 모델에 없으면 라이브러리 파일에서 불러온다.
      def definition(model, lib_dir, src, item)
        id = key(src, 'c', item)
        found = loaded_definition(model, id)
        return found if found
        path = Library.item_path(lib_dir, src['id'], item)
        raise ArgumentError, "라이브러리에 파일이 없습니다: #{src['title']} #{item['file']}" unless File.exist?(path)
        model.start_operation('SJ 매핑소스 가져오기', true)
        begin
          d = model.definitions.load(path)
          raise ArgumentError, "불러오지 못했습니다: #{item['file']}" unless d
          d.name = model.definitions.unique_name(item_name(src, item))
          d.description = origin_text(src, item)
          { 'key' => id, 'source' => src['file'], 'source_def' => item['def'], 'source_guid' => item['guid'],
            'from' => item['from'].to_s, 'size' => size_text(item) }.each { |k, v| d.set_attribute(DICT, k, v.to_s) }
          model.commit_operation
          d
        rescue StandardError
          model.abort_operation
          raise
        end
      end

      # 항목을 불러와 마우스에 붙인다. 누른 자리에 놓인다.
      def place(model, lib_dir, src, item)
        d = definition(model, lib_dir, src, item)
        model.place_component(d)
        d
      end

      # 재질을 불러와 페인트통에 담는다.
      def paint(model, lib_dir, src, mat)
        id = key(src, 'm', mat)
        m = loaded_material(model, id)
        unless m
          path = Library.item_path(lib_dir, src['id'], mat)
          raise ArgumentError, "라이브러리에 파일이 없습니다: #{src['title']} #{mat['file']}" unless File.exist?(path)
          model.start_operation('SJ 매핑소스 재질 가져오기', true)
          begin
            m = model.materials.load(path)
            raise ArgumentError, "불러오지 못했습니다: #{mat['file']}" unless m
            { 'key' => id, 'source' => src['file'], 'source_name' => mat['name'] }.each do |k, v|
              m.set_attribute(DICT, k, v.to_s)
            end
            model.commit_operation
          rescue StandardError
            model.abort_operation
            raise
          end
        end
        model.materials.current = m
        Sketchup.send_action('selectPaintTool:')
        m
      end
    end
  end
end
