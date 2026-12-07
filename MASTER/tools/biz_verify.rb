# frozen_string_literal: true

require "digest"
require_relative "../lib/master/production_host"
require_relative "../lib/master/process_runner"
require_relative "../lib/master/log"

module Master
  # Structural checks only; print and editorial acceptance require separate evidence.
  class BizVerify
    def initialize(root: File.expand_path("../../BIZ", __dir__), io: $stdout, runner: ProcessRunner)
      @root, @io, @runner = root, io, runner
    end

    def run
      if ProductionHost.detected?
        report("REFUSED: production host")
        return false
      end

      if File.symlink?(@root)
        report("FAIL: symbolic link document root")
        return false
      end
      @root = File.realpath(@root)
      paths = Dir.glob("**/*", base: @root).sort
      links = paths.select { |path| File.symlink?(File.join(@root, path)) }
      links.each { |path| report("FAIL: symbolic link #{path}") }
      documents = paths.grep(/\.(?:html|pdf)\z/i)
      pairs = documents.group_by { |path| path.sub(/\.(?:html|pdf)\z/i, "") }
      results = pairs.map { |name, members| verify_pair(name, members) }
      ok = links.empty? && !pairs.empty? && results.all?
      report("#{ok ? 'PASS' : 'FAIL'}: #{pairs.size} document pairs; visual, content and financial acceptance unverified")
      ok
    rescue SystemCallError => error
      report("FAIL: #{error.class}")
      false
    end

    private

    def verify_pair(name, members)
      html, pdf = ["#{name}.html", "#{name}.pdf"]
      unless members.sort == [html, pdf] && members.all? { |path| owned_file?(path) }
        report("FAIL: #{name}: missing, duplicate or unsafe document pair")
        return false
      end

      source = File.read(File.join(@root, html), encoding: "UTF-8")
      unless source.valid_encoding? && source.match?(/<html(?:\s|>)/i) && source.match?(%r{</html\s*>}i)
        report("FAIL: #{name}: incomplete HTML document")
        return false
      end

      verify_pdf(name, html, pdf, Digest::SHA256.hexdigest(source))
    end

    def verify_pdf(name, html, pdf, source_hash)
      hashes = [source_hash, digest(pdf)]
      output, status = @runner.capture([{ "LC_ALL" => "C" }, "pdfinfo", File.join(@root, pdf)], cwd: @root, timeout: 30)
      pages = output[/^Pages:\s+(\d+)\s*$/, 1].to_i
      if !status.zero? || pages.zero? || output.match?(/^Encrypted:\s+yes\b/i)
        report("FAIL: #{name}: unreadable, empty or encrypted PDF")
        return false
      end
      if hashes != [html, pdf].map { |path| digest(path) }
        report("FAIL: #{name}: document changed during verification")
        return false
      end

      report("#{name}: #{pages} pages; HTML sha256 #{hashes[0]}; PDF sha256 #{hashes[1]}")
      true
    rescue SystemCallError => error
      report("FAIL: #{name}: PDF verification unavailable (#{error.class})")
      false
    end

    def owned_file?(path)
      full = File.join(@root, path)
      File.file?(full) && File.realpath(full) == full
    end

    def digest(path) = Digest::SHA256.file(File.join(@root, path)).hexdigest
    def report(message) = Log.out("biz", message, io: @io)
  end
end

exit(Master::BizVerify.new.run ? 0 : 1) if $PROGRAM_NAME == __FILE__
