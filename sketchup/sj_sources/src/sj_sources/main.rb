# encoding: UTF-8
# frozen_string_literal: true

require 'json'
require 'fileutils'

Sketchup.require('sj_sources/plan')
Sketchup.require('sj_sources/library')
Sketchup.require('sj_sources/extract')
Sketchup.require('sj_sources/importer')
Sketchup.require('sj_sources/dialog')

module SJDesign
  module Sources
    # 원본 매핑소스 폴더. 라이브러리에 적어 둔 자리가 없으면 묻는다.
    def self.ask_source_dir(lib)
      list = lib && Library.read_list(lib)
      saved = list ? list['src_dir'].to_s : ''
      return saved if File.directory?(saved) && !Library.source_files(saved).empty?
      UI.messagebox('원본 매핑소스 폴더(스케치업 파일들이 있는 곳)를 골라 주세요.')
      UI.select_directory(title: '설계 매핑소스 폴더 고르기')
    end

    def self.scratch_ready?(model)
      unless model.path.to_s.empty?
        UI.messagebox("라이브러리는 저장하지 않은 새 문서에서 만듭니다.\n\n" \
                      "File > New 로 새 문서를 연 뒤 그 창에서 이 메뉴를 다시 눌러 주세요.\n" \
                      '(지금 열린 모델은 건드리지 않습니다)')
        return false
      end
      drawn = model.entities.length # rubocop:disable SketchupSuggestions/ModelEntities
      note = drawn > 1 ? "\n\n이 문서에 그려 둔 것 #{drawn}개는 지워집니다." : ''
      ask = "이 새 문서를 작업용으로 씁니다. 문서 안의 내용은 비워집니다.#{note}\n\n" \
            "원본 파일은 읽기만 합니다. 바뀐 소스만 다시 뽑으며, 전부 처음 뽑을 때는 30분 넘게 걸릴 수 있습니다.\n" \
            '뽑는 동안 이 창은 그대로 두세요. 계속할까요?'
      UI.messagebox(ask, MB_YESNO) == IDYES
    end

    # 원본 매핑소스에서 라이브러리를 다시 만든다. 바뀐 소스 파일만 다시 뽑는다.
    def self.rebuild
      model = Sketchup.active_model
      return UI.messagebox('열려 있는 모델이 없습니다.') unless model
      return UI.messagebox('이미 라이브러리를 만드는 중입니다.') if @extractor && !@extractor.done?
      lib = Dialog.lib_dir
      src = ask_source_dir(lib)
      return unless src
      lib ||= File.join(File.dirname(src), Library::DIR_NAME)
      return unless scratch_ready?(model)
      lines = []
      @extractor = Extractor.new(model, src, lib, scratch: true, log: proc { |line| lines << line })
      @extractor.start
      pump(lib, lines)
    rescue StandardError => e
      @extractor = nil
      UI.messagebox("라이브러리를 만들지 못했습니다.\n\n#{e.message}")
    end

    def self.pump(lib, lines)
      UI.start_timer(0.02, false) do
        begin
          more = @extractor.tick
          Sketchup.status_text = @extractor.progress
          if more
            pump(lib, lines)
          else
            finish_rebuild(lib, lines)
          end
        rescue StandardError => e
          @extractor = nil
          UI.messagebox("라이브러리를 만들다 멈췄습니다.\n\n#{e.message}")
        end
      end
    end

    def self.finish_rebuild(lib, lines)
      rows = @extractor.report
      @extractor = nil
      Dialog.save_lib_dir(lib)
      Dialog.refresh
      made = rows.reject { |r| r['kept'] || r['error'] }
      bad = rows.select { |r| r['error'] }
      text = "매핑소스 라이브러리를 만들었습니다.\n\n새로 뽑은 소스 #{made.length}개 · 그대로 둔 소스 " \
             "#{rows.count { |r| r['kept'] }}개 · 실패 #{bad.length}개\n#{lib}"
      text += "\n\n실패:\n#{bad.map { |r| "#{r['file']} — #{r['error']}" }.join("\n")}" unless bad.empty?
      puts lines.join("\n")
      UI.messagebox("#{text}\n\n이 작업용 문서는 저장하지 말고 닫아 주세요.")
    end

    unless file_loaded?(__FILE__)
      command = UI::Command.new('SJ 매핑소스') { Dialog.show }
      command.tooltip = 'SJ 매핑소스'
      command.status_bar_text = '설계 매핑소스의 가구, 문, 가전, 소품, 재질을 골라 모델에 넣습니다.'
      command.small_icon = File.join(PLUGIN_DIR, 'icons', 'icon_24.png')
      command.large_icon = File.join(PLUGIN_DIR, 'icons', 'icon_32.png')

      menu = UI.menu('Plugins').add_submenu('SJ 매핑소스')
      menu.add_item(command)
      menu.add_item('라이브러리 폴더 바꾸기…') { Dialog.choose_dir }
      menu.add_item('라이브러리 다시 만들기 (원본이 바뀌었을 때)…') { rebuild }

      toolbar = UI::Toolbar.new('SJ 매핑소스')
      toolbar.add_item(command)
      state = toolbar.get_last_state
      if state == TB_NEVER_SHOWN
        toolbar.show
      elsif state == TB_VISIBLE
        toolbar.restore
      end

      file_loaded(__FILE__)
    end
  end
end
