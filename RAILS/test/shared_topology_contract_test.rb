# frozen_string_literal: true

require "minitest/autorun"

class SharedTopologyContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  REPO = File.expand_path("..", ROOT)
  EXTENSIONS = %w[.rb .rake .sh .zsh .yml .yaml .json .js .mjs .scss .css].freeze
  INTENTIONAL_RETIRED_PATHS = [
    "MASTER/lib/fix/restructure_sweep/context.rb",
    # Builds a fixture tree that deliberately contains the retired path.
    "MASTER/test/test_reference_graph.rb",
  ].freeze

  def active_files
    Dir.glob(File.join(REPO, "{MASTER,RAILS,OPENBSD,STUDIO}", "**", "*"))
       .select { |path| File.file?(path) && EXTENSIONS.include?(File.extname(path).downcase) }
       .reject { |path| path.split("/").any? { |part| %w[.git vendor node_modules coverage tmp log storage].include?(part) } }
       .reject { |path| INTENTIONAL_RETIRED_PATHS.include?(path.delete_prefix("#{REPO}/")) }
  end

  def retired_path_hits(source)
    source.lines.each_with_index.filter_map do |line, index|
      next unless line.match?(/RAILS\/shared(?:\/|")/) ||
                  line.match?(/(?:File\.|\b)join\(\s*[^\n,)"']+,\s*["']shared["']\s*[,)]/) ||
                  line.match?(/File\.expand_path\([^\n)]*(?:\.\.\/)+shared\//) ||
                  line.match?(/(?:\.\.\/)+shared\/(?:app|config|lib|frontend|public|pwa|design_tokens)/)

      index + 1
    end
  end

  def test_no_active_code_points_at_the_retired_shared_tree
    hits = active_files.flat_map do |path|
      retired_path_hits(File.read(path, encoding: "UTF-8")).map do |line|
        "#{path.delete_prefix("#{REPO}/")}:#{line}"
      end
    end

    assert_empty hits.sort,
                 <<~MESSAGE
                   retired RAILS/shared topology still referenced:
                     #{hits.join("
  ")}
                   Move filesystem references to RAILS/__shared; keep retired-path detectors in their explicit allowlist.
                 MESSAGE
  end

  def test_the_canonical_shared_tree_exists
    assert File.directory?(File.join(ROOT, "__shared"))
    spec = Gem::Specification.load(File.join(ROOT, "__shared", "rails-shared.gemspec"))
    assert_equal "rails-shared", spec.name
    assert File.file?(File.join(ROOT, "__shared", "lib", "rails-shared.rb"))
    refute File.exist?(File.join(ROOT, "__shared", "pub4-shared.gemspec"))
    assert File.file?(File.join(ROOT, "__shared", "config", "ci.rb"))
  end

  def test_rails_lockfiles_use_the_canonical_shared_engine_path
    %w[amber brgen bsdports].each do |app|
      gemfile = File.read(File.join(ROOT, app, "Gemfile"))
      lockfile = File.read(File.join(ROOT, app, "Gemfile.lock"))

      assert_includes gemfile, 'gem "rails-shared", path: "../__shared"'
      refute_includes gemfile, "pub4-shared"
      refute_includes lockfile, "remote: ../shared"
      assert_includes lockfile, "remote: ../__shared"
      assert_includes lockfile, "rails-shared!"
      refute_includes lockfile, "pub4-shared"
    end
  end

  def test_active_shared_engine_and_package_use_current_names
    apps = File.read(File.join(ROOT, "apps.yml"), encoding: "UTF-8")
    setup = File.read(File.join(ROOT, "__shared", "app", "controllers", "concerns", "shared", "application_setup.rb"), encoding: "UTF-8")
    search = File.read(File.join(ROOT, "__shared", "app", "views", "shared", "_live_search_form.html.erb"), encoding: "UTF-8")
    locale = File.read(File.join(ROOT, "__shared", "config", "locales", "social.en.yml"), encoding: "UTF-8")
    package = File.read(File.join(ROOT, "package.json"), encoding: "UTF-8")
    package_lock = File.read(File.join(ROOT, "package-lock.json"), encoding: "UTF-8")

    [apps, setup, search, locale].each do |source|
      assert_includes source, "rails-shared"
      refute_includes source, "pub4-shared"
    end
    [package, package_lock].each do |source|
      assert_includes source, "rails-pwa"
      refute_includes source, "pub4-rails-pwa"
    end
  end
end
