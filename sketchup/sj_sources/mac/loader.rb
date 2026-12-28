# encoding: UTF-8
# SJ 매핑소스 작업용 실행기. 보조 스케치업을 `-RubyStartup 이 파일`로 띄우면 scratch.skp 가 이 창에 열릴 때까지
# 기다렸다가 작업 스크립트(task)를 한 번 돌리고, 문서를 저장하지 않은 채 닫고 이 창만 끈다.
require 'json'
require 'fileutils'

SJS_DIR = File.dirname(__FILE__)
SJS_RUN = JSON.parse(File.read(File.join(SJS_DIR, 'run.json'), encoding: 'UTF-8'))
SJS_OUT = File.join(SJS_DIR, 'out', SJS_RUN['out'])
FileUtils.mkdir_p(SJS_OUT)
SJS_LOG = File.join(SJS_OUT, 'log.txt')

def sjs_log(msg)
  File.open(SJS_LOG, 'a:UTF-8') { |f| f.puts("#{Time.now.strftime('%H:%M:%S')} #{msg}") }
end

# 원본(src)을 불러온다. 플러그인 폴더에 설치본이 이미 올라와 있으면 그것을 쓰고 어디 것인지 적는다.
def sjs_load_src
  if defined?(SJDesign::Sources::Extractor)
    sjs_log("using loaded plugin #{SJDesign::Sources::VERSION} at #{SJDesign::Sources::PLUGIN_DIR}")
    return
  end
  src = File.expand_path(SJS_RUN['src'] || '../src', SJS_DIR)
  $LOAD_PATH.unshift(src) unless $LOAD_PATH.include?(src)
  load File.join(src, 'sj_sources.rb')
  unless defined?(SJDesign::Sources::Extractor)
    %w[plan library extract importer dialog].each { |f| load File.join(src, 'sj_sources', "#{f}.rb") }
  end
  sjs_log("loaded src #{SJDesign::Sources::VERSION} at #{SJDesign::Sources::PLUGIN_DIR}")
end

def sjs_finish(result)
  File.write(File.join(SJS_OUT, 'done.txt'), result)
  UI.start_timer(1.5, false) do
    begin
      Sketchup.active_model.close(true)
    rescue Exception => e
      sjs_log("close failed #{e.message}")
    end
    Sketchup.quit
  end
end

sjs_log("alive #{Sketchup.version} ruby #{RUBY_VERSION} task=#{SJS_RUN['task']}")
$sjs_tries = 0
$sjs_started = false
$sjs_timer = UI.start_timer(1.0, true) do
  unless $sjs_started
    $sjs_tries += 1
    m = Sketchup.active_model
    path = m ? m.path.to_s : ''
    if m && File.basename(path) == SJS_RUN['target']
      $sjs_started = true
      UI.stop_timer($sjs_timer)
      begin
        sjs_load_src
        load File.join(SJS_DIR, SJS_RUN['task'])
        answer = sjs_task(m, SJS_OUT)
        sjs_finish('done') unless answer == :later
      rescue Exception => e
        sjs_log("ERROR #{e.class}: #{e.message} | #{(e.backtrace || []).first(8).join(' | ')}")
        sjs_finish('error')
      end
    else
      sjs_log("waiting #{$sjs_tries} active=#{path.inspect}") if ($sjs_tries % 5).zero?
      if $sjs_tries > 180
        $sjs_started = true
        UI.stop_timer($sjs_timer)
        File.write(File.join(SJS_OUT, 'done.txt'), 'timeout')
        Sketchup.quit
      end
    end
  end
end
