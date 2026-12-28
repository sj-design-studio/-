# frozen_string_literal: true

# SJ 가구설계 — SketchUp 확장 로더
# 치수와 칸 구성을 입력하면 붙박이장·하부장·상부장 등을 판재 단위로 그려 줍니다.

require 'sketchup.rb'
require 'extensions.rb'

module SJDesign
  module Furniture
    unless file_loaded?(__FILE__)
      loader = __FILE__.dup
      loader.force_encoding('UTF-8') if loader.respond_to?(:force_encoding)

      VERSION = '0.1.0'
      PLUGIN_ROOT = File.dirname(loader).freeze
      PLUGIN_DIR = File.join(PLUGIN_ROOT, 'sj_furniture').freeze

      EXTENSION = SketchupExtension.new('SJ 가구설계', 'sj_furniture/main')
      EXTENSION.version = VERSION
      EXTENSION.creator = 'SJ DESIGN STUDIO'
      EXTENSION.copyright = '2026 SJ DESIGN STUDIO'
      EXTENSION.description =
        '치수와 칸 구성을 입력하면 붙박이장·하부장·상부장·키큰장·세탁기장·신발장·라커를 ' \
        '판재 단위로 그리고, 재단 목록(CSV)을 뽑아 줍니다.'
      Sketchup.register_extension(EXTENSION, true)

      file_loaded(__FILE__)
    end
  end
end
