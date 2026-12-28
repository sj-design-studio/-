# encoding: UTF-8
# 매핑소스 원본에서 라이브러리를 뽑는다. job.json: { "src_dir", "lib_dir", "only": [파일 이름…] 또는 없음, "force": true/false }
# 원본은 작업용 문서에 구성요소로 불러오기만 한다(열지도 저장하지도 않는다).
def sjs_task(m, out)
  s = SJDesign::Sources
  job = JSON.parse(File.read(File.join(SJS_DIR, 'job.json'), encoding: 'UTF-8'))
  ex = s::Extractor.new(m, job['src_dir'], job['lib_dir'], scratch: true, force: job['force'], only: job['only'],
                        log: proc { |line| sjs_log(line) })
  ex.start
  last = ''
  while ex.tick(10.0)
    now = ex.progress
    sjs_log(now) unless now == last
    last = now
  end
  File.write(File.join(out, 'report.json'), JSON.pretty_generate(ex.report), encoding: 'UTF-8')
  sjs_log("EXTRACT done · #{ex.report.length} sources · errors #{ex.report.count { |r| r['error'] }}")
end
