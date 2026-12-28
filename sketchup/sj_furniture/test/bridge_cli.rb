# frozen_string_literal: true

# SketchUp 없이 입력 창을 띄워 볼 때 쓰는 연결 도구.
# 사용: ruby bridge_cli.rb <ready|preview|csv>  (입력값 JSON은 표준입력)
require 'json'
require_relative '../src/sj_furniture/core'
require_relative '../src/sj_furniture/service'

S = SJDesign::Furniture::Service
C = SJDesign::Furniture::Core
action = ARGV[0]
input = $stdin.read.to_s
payload = case action
          when 'ready' then S.init_payload(input.strip.empty? ? nil : JSON.parse(input))
          when 'preview' then S.preview(JSON.parse(input))
          when 'csv' then { csv: C.cutlist_csv(C.compute(JSON.parse(input))) }
          else abort("unknown action: #{action}")
          end
puts JSON.generate(payload)
