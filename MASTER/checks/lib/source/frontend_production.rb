# frozen_string_literal: true

require "rbconfig"
require "yaml"
require_relative "../../support/check_result"
require_relative "../../../lib/master/process_runner"
require_relative "../../../lib/master/production_host"

module Deploy
  class FrontendProductionCheck
    ROOT = File.expand_path("../../../..", __dir__)
    RAILS_ROOT = File.join(ROOT, "RAILS")
    APPS_YML = File.join(RAILS_ROOT, "apps.yml")

    def self.run
      new.run
    end

    def run
      result = CheckResult.new
      check_css_build!(result)
      apps = YAML.safe_load(File.read(APPS_YML)).fetch("apps")

      apps.each_key do |name|
        app_dir = File.join(RAILS_ROOT, name)
        next if name == "master" # Its standalone document is checked below.

        layouts = layout_files(app_dir)
        if layouts.empty?
          result.fail("#{name}: application layout missing")
          next
        end
        layouts.each do |path|
          result.checked!
          check_layout(path).each { |issue| result.fail("#{name} #{File.basename(path)}: #{issue}") }
        end
        check_views(app_dir).each { |issue| result.fail("#{name}: #{issue.delete_prefix(app_dir + '/')}") }
      end

      check_master_web!(result)
      result
    end

    private

    def check_css_build!(result)
      script = File.join(ROOT, "MASTER/tools/rails/build_all_css.rb")
      output, status = Master::ProcessRunner.capture([RbConfig.ruby, script, "--check"], cwd: ROOT, timeout: 120)
      result.checked!
      result.fail("CSS artifact check failed (exit #{status}):\n#{output}") unless status.zero?
    end

    def layout_files(app_dir)
      [File.join(app_dir, "app/views/layouts/application.html.erb")].select { |path| File.file?(path) }
    end

    def check_layout(path)
      body = File.read(path)
      issues = []
      issues << "missing lang on <html>" if body.match?(/<html\b/i) && !body.match?(/<html[^>]*\blang=/i)
      viewport = body.match?(/name=["']viewport["']/i) || body.match?(/name:\s*["']viewport["']/i)
      issues << "missing viewport meta" unless viewport
      viewport_fit = body.match?(/viewport-fit=cover/i)
      issues << "missing viewport-fit=cover" if viewport && !viewport_fit
      charset = body.match?(/<meta\s+charset=/i) || body.match?(/tag\.meta\s+charset/i)

      issues << "missing charset meta" if body.match?(/<head\b/i) && !charset
      csp = body.match?(/csp_meta_tag|content-security-policy/i)
      issues << "missing CSP meta" if body.match?(/<head\b/i) && !csp
      skip = body.match?(/skip|#main-content/i)
      issues << "missing skip link or #main-content" unless skip

      unsafe = body.scan(/<%=\s*(.*?)\s*%>/m).flatten.any? do |expression|
        expression.match?(/\.html_safe\b/) && !expression.match?(/\b(?:sanitize|strip_tags)\b/)
      end
      issues << "unsafe raw <%= without context-appropriate escaping" if unsafe
      issues
    end

    def check_views(app_dir)
      issues = []
      Dir.glob(File.join(app_dir, "app/views/layouts/**/*.html.erb")).each do |path|
        body = File.read(path)
        issues << "#{path}: <a href='#'> action link" if body.match?(/<a\s+href=["']#["']/i)
      end
      issues
    end

    def check_master_web!(result)
      # The Rails face owns its standalone document, asset and CSP contracts.
      # Do not resurrect the removed pub5 primer or generated face runtime.
      script = File.join(RAILS_ROOT, "test/master_web_face_contract_test.rb")
      output, status = Master::ProcessRunner.capture([RbConfig.ruby, script], cwd: ROOT, timeout: 120)
      result.checked!
      result.fail("MASTER face contract failed (exit #{status}):\n#{output}") unless status.zero?
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "frontend: REFUSED production host" if Master::ProductionHost.detected?
  result = Deploy::FrontendProductionCheck.run
  exit({ passed: 0, inconclusive: 3, failed: 1, errored: 1 }.fetch(result.render("frontend: source and asset checks passed")))
end
