# frozen_string_literal: true

module SJDesign
  module Furniture
    # 입력 창(HtmlDialog)과 SketchUp 사이의 연결
    module Dialog
      PREF = 'SJFurniture'

      module_function

      def show(load_selection = false)
        if @dialog && @dialog.visible?
          @dialog.bring_to_front
          send_selection(true) if load_selection
          return
        end

        @load_on_ready = load_selection
        @dialog = UI::HtmlDialog.new(
          dialog_title: 'SJ 가구설계', preferences_key: 'SJFurnitureDialog',
          scrollable: true, resizable: true, width: 440, height: 820, left: 120, top: 100,
          min_width: 380, min_height: 520, style: UI::HtmlDialog::STYLE_DIALOG
        )
        @dialog.set_file(File.join(PLUGIN_DIR, 'html', 'dialog.html'))
        bind(@dialog)
        @dialog.show
      end

      def bind(dialog)
        on(dialog, 'sj_ready') do
          push('init', Service.init_payload(saved_params))
          send_selection(false) if @load_on_ready
          @load_on_ready = false
        end
        on(dialog, 'sj_preview') { |json| push('preview', Service.preview(JSON.parse(json))) }
        on(dialog, 'sj_build') { |json| build(JSON.parse(json)) }
        on(dialog, 'sj_apply') { |json| apply(JSON.parse(json)) }
        on(dialog, 'sj_load') { send_selection(true) }
        on(dialog, 'sj_csv') { |json| export_csv(Core.compute(JSON.parse(json))) }
      end

      # 창에서 부른 동작 하나를 등록한다. 오류가 나도 SketchUp이 멈추지 않게 창에 메시지로 돌려준다.
      def on(dialog, name)
        dialog.add_action_callback(name) do |_context, *args|
          begin
            yield(*args)
          rescue Core::CalcError => e
            push('error', message: e.message)
          rescue StandardError => e
            puts "[SJ 가구설계] #{e.class}: #{e.message}"
            puts e.backtrace.first(10).join("\n")
            push('error', message: "오류가 났습니다: #{e.message} (창 > Ruby 콘솔에서 자세한 내용을 볼 수 있습니다)")
          end
        end
      end

      def push(name, payload)
        return unless @dialog

        json = JSON.generate(payload).gsub("\u2028", '\u2028').gsub("\u2029", '\u2029')
        @dialog.execute_script("window.SJ && SJ.receive(#{JSON.generate(name)}, #{json});")
      end

      # -- 동작 --

      def build(raw)
        result = Core.compute(raw)
        model = Sketchup.active_model
        model.start_operation('SJ 가구 만들기', true)
        begin
          definition = Builder.create(model, result)
          model.commit_operation
        rescue StandardError
          model.abort_operation
          raise
        end
        save_params(result[:params])
        push('done', message: "#{result[:title]} — 화면을 클릭해 놓을 자리를 정하세요.")
        model.place_component(definition)
      end

      def apply(raw)
        model = Sketchup.active_model
        instance = Builder.find_instance(model)
        unless instance
          push('error', message: '수정할 가구를 먼저 선택해 주세요. (SJ 가구설계로 만든 가구만 수정할 수 있습니다)')
          return
        end
        result = Core.compute(raw)
        model.start_operation('SJ 가구 수정', true)
        begin
          Builder.update(model, instance, result)
          model.commit_operation
        rescue StandardError
          model.abort_operation
          raise
        end
        save_params(result[:params])
        push('done', message: "선택한 가구를 #{result[:title]}(으)로 다시 그렸습니다.")
      end

      def send_selection(explicit)
        instance = Builder.find_instance(Sketchup.active_model)
        if instance
          push('load', params: Builder.read_params(instance))
        elsif explicit
          push('error', message: 'SJ 가구설계로 만든 가구를 하나 선택한 뒤 다시 눌러 주세요.')
        end
      end

      def export_csv(result)
        path = UI.savepanel('재단 목록 저장', default_dir, Service.csv_filename(result))
        return unless path

        path += '.csv' if File.extname(path).empty?
        File.open(path, 'wb') { |file| file.write(Core.cutlist_csv(result)) }
        push('done', message: "재단 목록을 저장했습니다: #{File.basename(path)}")
      end

      # 우클릭 메뉴용: 선택한 가구의 재단 목록을 바로 저장한다.
      def export_selection_csv
        instance = Builder.find_instance(Sketchup.active_model)
        return UI.messagebox('SJ 가구설계로 만든 가구를 먼저 선택해 주세요.') unless instance

        export_csv(Core.compute(Builder.read_params(instance)))
      rescue StandardError => e
        UI.messagebox("재단 목록을 만들지 못했습니다: #{e.message}")
      end

      def default_dir
        path = Sketchup.active_model.path.to_s
        path.empty? ? '' : File.dirname(path)
      end

      # -- 마지막 입력값 기억 --

      def save_params(params)
        Sketchup.write_default(PREF, 'params', [JSON.generate(params)].pack('m0'))
      end

      def saved_params
        encoded = Sketchup.read_default(PREF, 'params', nil)
        return nil unless encoded.is_a?(String) && !encoded.empty?

        JSON.parse(encoded.unpack('m').first.force_encoding('UTF-8'))
      rescue StandardError
        nil
      end
    end
  end
end
