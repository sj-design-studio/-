# encoding: UTF-8
# frozen_string_literal: true

# SJ 매핑소스 — 설계 매핑소스(스케치업 파일)의 가구·문·가전·소품·재질을 골라 모델에 넣는 창.
# SketchUp > 확장 프로그램(Extensions) > SJ 매핑소스

require 'sketchup.rb'
require 'extensions.rb'

module SJDesign
  module Sources
    VERSION = '0.1.0'

    # 한글 경로에서도 깨지지 않게 UTF-8로 맞춘다.
    file = __FILE__.dup
    file.force_encoding('UTF-8') if file.respond_to?(:force_encoding)

    PLUGIN_ROOT = File.dirname(file).freeze
    PLUGIN_DIR = File.join(PLUGIN_ROOT, 'sj_sources').freeze

    unless defined?(EXTENSION)
      EXTENSION = SketchupExtension.new('SJ 매핑소스', 'sj_sources/main')
      EXTENSION.version = VERSION
      EXTENSION.creator = 'SJ DESIGN STUDIO'
      EXTENSION.copyright = '2026 SJ DESIGN STUDIO'
      EXTENSION.description =
        '설계 매핑소스의 가구, 문, 가전, 소품, 재질을 미리보기에서 골라 모델에 넣습니다.'
      Sketchup.register_extension(EXTENSION, true)
    end
  end
end
