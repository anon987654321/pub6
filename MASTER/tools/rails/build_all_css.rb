#!/usr/bin/env ruby
# frozen_string_literal: true

require "rbconfig"
require "socket"
require_relative "../design_tokens"
require_relative "../../lib/master/process_runner"

module RailsCss
  ROOT = File.join(DesignTokens::ROOT, "RAILS")
  ENTRY = "app/assets/stylesheets/application.scss"
  OUTPUT = "app/assets/builds/application.css"
  TOKENS = "__shared/public/styles/tokens.css"
  FONTS = %w[JetBrainsMonoNerdFont-Regular.woff2 JetBrainsMonoNerdFont-Bold.woff2].freeze

  module_function

  def selection(args, root)
    names = Dir.glob("*/#{ENTRY}", base: root).map { |path| path.split("/").first }.sort
    options = args.dup
    options.delete_at(0) if options.first == "--check"
    return names if options.empty?
    raise ArgumentError, "usage: build_all_css.rb [--check] [--app NAME]" unless options.size == 2 && options.first == "--app"
    raise ArgumentError, "unknown stylesheet owner: #{options.last}" unless names.include?(options.last)

    [options.last]
  end

  def shared_errors(root)
    errors = []
    path = File.join(root, TOKENS)
    errors << "shared tokens.css missing or differs from canonical projection" unless
      File.file?(path) && File.read(path, encoding: "UTF-8") == DesignTokens.static_tokens_css
    FONTS.each do |name|
      file = File.join(root, "__shared/public/fonts", name)
      errors << "missing or empty font: #{name}" unless File.file?(file) && File.size(file).positive?
    end
    errors
  end

  def output_errors(root, app)
    path = File.join(root, app, OUTPUT)
    return ["#{app}: missing or empty #{OUTPUT}"] unless File.file?(path) && File.size(path).positive?

    css = File.read(path, encoding: "UTF-8")
    markers = if app == "mrdamascy"
                source = File.join(root, app, "app/assets/stylesheets/_tokens.scss")
                File.read(source).scan(/^\s*(--[\w-]+):\s*([^;\n]+);/)
              else
                social = DesignTokens.load.fetch("social")
                [["--text", social.fetch("text")], ["--accent", social.fetch("accent")]]
              end
    return ["#{app}: no token markers declared"] if markers.empty?

    markers.filter_map do |name, value|
      present = css.scan(/#{Regexp.escape(name)}\s*:\s*([^;}]+)[;}]/).flatten.any? do |actual|
        actual.gsub(/\s+/, "") == value.gsub(/\s+/, "")
      end
      "#{app}: compiled CSS missing #{name}: #{value}" unless present
    end
  end

  def build_errors(root, app, runner)
    output, status = runner.capture([RbConfig.ruby, "-S", "bundle", "exec", "rails", "dartsass:build"],
                                    cwd: File.join(root, app), timeout: 900)
    puts output unless output.empty?
    status.zero? ? [] : ["#{app}: dartsass build failed (exit #{status})"]
  end

  def run(args, root: ROOT, runner: Master::ProcessRunner)
    selected = selection(args, root)
    raise ArgumentError, "no app stylesheets found" if selected.empty?

    check = args.first == "--check"
    unless check
      raise ArgumentError, "CSS builds prohibited on vm23" if ENV["MASTER_PRODUCTION"] == "1" ||
        Socket.gethostname.split(".").first.downcase == "vm23"

      File.write(File.join(root, TOKENS), DesignTokens.static_tokens_css)
    end
    failures = shared_errors(root)
    selected.each do |app|
      failures.concat(build_errors(root, app, runner)) unless check
      failures.concat(output_errors(root, app))
    end
    failures.each { |failure| Master::Log.out("css", failure) }
    Master::Log.out("css", "#{failures.empty? ? 'PASS' : 'FAIL'} #{selected.size} app(s); #{check ? 'artifact checks only' : 'build and artifact checks'}")
    failures.empty? ? 0 : 1
  rescue ArgumentError, SystemCallError, KeyError => e
    Master::Log.out("css", e.message)
    1
  end
end

exit RailsCss.run(ARGV) if $PROGRAM_NAME == __FILE__
