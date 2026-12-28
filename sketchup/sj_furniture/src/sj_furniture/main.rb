# frozen_string_literal: true

require 'json'
require 'sketchup.rb'

Sketchup.require('sj_furniture/core')
Sketchup.require('sj_furniture/service')
Sketchup.require('sj_furniture/builder')
Sketchup.require('sj_furniture/dialog')

module SJDesign
  module Furniture
    unless file_loaded?(__FILE__)
      command = UI::Command.new('SJ 가구설계') { Dialog.show }
      command.tooltip = 'SJ 가구설계'
      command.status_bar_text = '치수와 칸 구성을 입력해 가구를 자동으로 그립니다.'
      command.small_icon = File.join(PLUGIN_DIR, 'icons', 'icon_24.png')
      command.large_icon = File.join(PLUGIN_DIR, 'icons', 'icon_32.png')

      UI.menu('Plugins').add_item(command)

      toolbar = UI::Toolbar.new('SJ 가구설계')
      toolbar.add_item(command)
      case toolbar.get_last_state
      when TB_NEVER_SHOWN then toolbar.show
      when TB_VISIBLE then toolbar.restore
      end

      UI.add_context_menu_handler do |menu|
        if Builder.find_instance(Sketchup.active_model)
          menu.add_separator
          menu.add_item('SJ 가구 수정…') { Dialog.show(true) }
          menu.add_item('SJ 재단 목록 저장(CSV)…') { Dialog.export_selection_csv }
        end
      end

      file_loaded(__FILE__)
    end
  end
end
