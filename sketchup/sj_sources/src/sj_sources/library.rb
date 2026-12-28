# encoding: UTF-8
# frozen_string_literal: true

# 뽑아 둔 라이브러리 폴더를 읽고 쓴다. 스케치업 없이 돈다.
#
# 라이브러리 폴더의 모양:
#   library.json                 소스 파일 목록(이름, 항목 수, 만든 때)
#   s3fa2b1c9/index.json         소스 파일 하나의 항목과 재질 목록
#   s3fa2b1c9/c/0001.skp, .png   항목 하나(구성요소)와 미리보기
#   s3fa2b1c9/m/0001.skm, .png   재질 하나와 미리보기
require 'json'
require 'digest/md5'
require 'fileutils'

module SJDesign
  module Sources
    module Library
      module_function

      FORMAT = 1
      LIST = 'library.json'
      INDEX = 'index.json'
      DIR_NAME = '매핑소스_라이브러리'
      SOURCE_DIR_NAME = '설계 매핑소스'
      GENERATED = /\A\d{4}\.(?:skp|skm|png)\z/.freeze

      def nfc(text)
        s = text.to_s.dup
        s.force_encoding('UTF-8')
        s.unicode_normalize(:nfc)
      rescue StandardError
        text.to_s
      end

      def title(file)
        nfc(File.basename(file.to_s, '.*'))
      end

      # 소스 파일 이름에서 정해지는 폴더 이름. 파일이 늘거나 줄어도 바뀌지 않는다.
      def source_id(file)
        "s#{Digest::MD5.hexdigest(nfc(File.basename(file.to_s)))[0, 8]}"
      end

      # 가져올 소스 파일들. 숨김 파일, 백업(.skb), 이름 끝에 ~가 붙은 사본은 뺀다.
      def source_files(src_dir)
        return [] unless src_dir && File.directory?(src_dir)
        names = Dir.children(src_dir).select do |f|
          n = nfc(f)
          n =~ /\.skp\z/i && n !~ /\A[.~]/ && n !~ /~+\.skp\z/i
        end
        names.sort_by { |f| nfc(f) }.map { |f| File.join(src_dir, f) }
      end

      def read_json(path)
        JSON.parse(File.read(path, encoding: 'UTF-8'))
      rescue StandardError
        nil
      end

      # 쓰다가 끊겨도 반쪽 파일이 남지 않게 옆에 쓰고 바꿔 넣는다.
      def write_json(path, data)
        tmp = "#{path}.tmp"
        File.open(tmp, 'w:UTF-8') { |f| f.write(JSON.pretty_generate(data)) }
        File.rename(tmp, path)
        path
      end

      def index_path(lib_dir, id)
        File.join(lib_dir, id, INDEX)
      end

      def read_source(lib_dir, id)
        return nil unless id.to_s =~ /\As[0-9a-f]{8}\z/
        read_json(index_path(lib_dir, id))
      end

      # 이 소스를 다시 뽑지 않아도 되는가(끝까지 뽑았고, 원본의 크기와 고친 때가 그대로).
      def fresh?(lib_dir, path)
        idx = read_source(lib_dir, source_id(path))
        return false unless idx && idx['complete'] && idx['format'] == FORMAT
        idx['bytes'] == File.size(path) && idx['mtime'] == File.mtime(path).to_i
      end

      # 예전에 뽑은 파일만 치운다(번호.skp, 번호.skm, 번호.png, index.json). 다른 파일은 건드리지 않는다.
      def clear_source(lib_dir, id)
        dir = File.join(lib_dir, id)
        FileUtils.mkdir_p(%w[c m].map { |sub| File.join(dir, sub) })
        File.delete(File.join(dir, INDEX)) if File.exist?(File.join(dir, INDEX))
        %w[c m].each do |sub|
          Dir.children(File.join(dir, sub)).each do |f|
            File.delete(File.join(dir, sub, f)) if f =~ GENERATED
          end
        end
        dir
      end

      def header(idx)
        { 'id' => idx['id'], 'file' => idx['file'], 'title' => idx['title'], 'bytes' => idx['bytes'],
          'built' => idx['built'], 'components' => (idx['items'] || []).length,
          'materials' => (idx['materials'] || []).length, 'lib_bytes' => idx['lib_bytes'].to_i }
      end

      # 폴더에 있는 소스별 목록을 모아 library.json을 다시 쓴다.
      def write_list(lib_dir, src_dir = nil)
        rows = Dir.children(lib_dir).sort.map { |d| read_source(lib_dir, d) }.compact.select { |i| i['complete'] }
        rows = rows.sort_by { |i| i['title'].to_s }
        data = { 'format' => FORMAT, 'src_dir' => src_dir.to_s, 'updated' => Time.now.strftime('%Y-%m-%d %H:%M'),
                 'sources' => rows.map { |i| header(i) } }
        write_json(File.join(lib_dir, LIST), data)
        data
      end

      def read_list(lib_dir)
        return nil unless lib_dir && File.directory?(lib_dir)
        data = read_json(File.join(lib_dir, LIST))
        data && data['sources'].is_a?(Array) ? data : nil
      end

      def usable?(lib_dir)
        !read_list(lib_dir).nil?
      end

      # 라이브러리가 있을 만한 자리(설계팀 폴더 아래).
      def guesses
        home = File.expand_path('~')
        base = [File.join(home, 'Desktop', '클로드 팀', 'SJ 설계팀'), File.join(home, 'Desktop', 'SJ 설계팀'),
                File.join(home, 'Documents', 'SJ 설계팀')]
        base.map { |b| File.join(b, DIR_NAME) }
      end

      def find(saved = nil)
        ([saved] + guesses).compact.find { |d| !d.to_s.empty? && usable?(d) }
      end

      def find_item(idx, kind, number)
        list = kind == 'm' ? idx['materials'] : idx['items']
        (list || []).find { |x| x['n'] == number.to_i }
      end

      def item_path(lib_dir, id, entry, key = 'file')
        File.join(lib_dir, id, entry[key].to_s)
      end
    end
  end
end
