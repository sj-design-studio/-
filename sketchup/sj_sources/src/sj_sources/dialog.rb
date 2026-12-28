# encoding: UTF-8
# frozen_string_literal: true

# 매핑소스 고르는 창. 화면은 html 폴더에 있고, 여기서는 창과 스케치업 사이의 말만 주고받는다.
module SJDesign
  module Sources
    module Dialog
      module_function

      PREF = 'SJSources'

      def lib_dir
        saved = Sketchup.read_default(PREF, 'lib_dir', '').to_s
        Library.find(saved.empty? ? nil : saved)
      end

      def save_lib_dir(dir)
        Sketchup.write_default(PREF, 'lib_dir', dir.to_s)
      end

      def show
        if @dialog && @dialog.visible?
          @dialog.bring_to_front
          return @dialog
        end
        @index = {}
        @dialog = UI::HtmlDialog.new(
          dialog_title: 'SJ 매핑소스', preferences_key: 'SJSourcesBrowser', scrollable: false, resizable: true,
          width: 470, height: 820, min_width: 380, min_height: 480, style: UI::HtmlDialog::STYLE_DIALOG
        )
        bind(@dialog)
        @dialog.set_file(File.join(PLUGIN_DIR, 'html', 'dialog.html'))
        @dialog.show
        @dialog
      end

      def refresh
        @index = {}
        push('init', init_payload) if @dialog && @dialog.visible?
      end

      def bind(dialog)
        dialog.add_action_callback('sj_ready') { |_ctx| on { push('init', init_payload) } }
        dialog.add_action_callback('sj_source') { |_ctx, id| on { send_source(id.to_s) } }
        dialog.add_action_callback('sj_place') { |_ctx, json| on { use(json, 'c') } }
        dialog.add_action_callback('sj_paint') { |_ctx, json| on { use(json, 'm') } }
        dialog.add_action_callback('sj_choose') { |_ctx| on { choose_dir } }
        dialog.add_action_callback('sj_rebuild') { |_ctx| on { Sources.rebuild } }
      end

      # 창에서 온 일을 하다 잘못되면 창에 알리고 Ruby 콘솔에도 남긴다.
      def on
        yield
      rescue StandardError => e
        push('error', 'message' => e.message)
        puts "[SJ 매핑소스] #{e.class}: #{e.message}"
        puts((e.backtrace || []).first(6).join("\n"))
      end

      def push(name, payload)
        return unless @dialog
        @dialog.execute_script("window.SJ && SJ.receive(#{name.to_json}, #{JSON.generate(payload)})")
      end

      def init_payload
        dir = lib_dir
        list = dir && Library.read_list(dir)
        { 'version' => VERSION, 'lib_dir' => dir.to_s, 'ok' => !list.nil?,
          'sources' => (list ? list['sources'] : []), 'updated' => (list ? list['updated'].to_s : '') }
      end

      def source(id)
        dir = lib_dir
        raise ArgumentError, '매핑소스 라이브러리 폴더를 찾지 못했습니다.' unless dir
        @index ||= {}
        @index[id] ||= Library.read_source(dir, id)
        raise ArgumentError, '이 소스의 목록을 읽지 못했습니다. 라이브러리를 다시 만들어 주세요.' unless @index[id]
        [dir, @index[id]]
      end

      def send_source(id)
        _dir, idx = source(id)
        push('source', 'id' => id, 'title' => idx['title'], 'file' => idx['file'], 'built' => idx['built'],
                       'items' => idx['items'] || [], 'materials' => idx['materials'] || [])
      end

      def use(json, kind)
        req = JSON.parse(json.to_s)
        dir, idx = source(req['id'].to_s)
        entry = Library.find_item(idx, kind, req['n'])
        raise ArgumentError, '목록에 없는 항목입니다.' unless entry
        model = Sketchup.active_model
        raise ArgumentError, '열려 있는 모델이 없습니다.' unless model
        if kind == 'm'
          Importer.paint(model, dir, idx, entry)
          push('status', 'text' => "페인트통에 담았습니다 · #{entry['name']} · 칠할 면을 누르세요")
        else
          Importer.place(model, dir, idx, entry)
          push('status', 'text' => "놓을 자리를 누르세요 · #{Importer.origin_text(idx, entry)}")
        end
      end

      def choose_dir
        picked = UI.select_directory(title: '매핑소스 라이브러리 폴더 고르기', directory: lib_dir.to_s)
        return unless picked
        unless Library.usable?(picked)
          UI.messagebox("이 폴더에는 매핑소스 라이브러리가 없습니다.\n(library.json 이 있는 폴더를 골라 주세요)\n\n#{picked}")
          return
        end
        save_lib_dir(picked)
        refresh
      end
    end
  end
end
