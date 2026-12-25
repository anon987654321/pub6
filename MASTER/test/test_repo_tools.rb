# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/inspection_commands"

class TestRepoTools < Minitest::Test
  def setup
    @dir = File.realpath(Dir.mktmpdir)
    write("RAILS/city/bin/rails", "")
    write("RAILS/town/bin/rails", "")
    write("RAILS/city/test/models/category_test.rb", "Category.new # category\n")
    write("RAILS/town/test/models/category_test.rb", "Category.new # category\n")
    write("RAILS/town/test/views/post_card_test.rb", "render 'shared/post_card'\n")
    write("RAILS/test/post_card_contract_test.rb", "post_card\n")
    write("notes.txt", "needle one\nhay\nneedle two\n")
    system("git", "-C", @dir, "init", "-q") && system("git", "-C", @dir, "add", ".")
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def write(path, text)
    FileUtils.mkdir_p(File.dirname(File.join(@dir, path)))
    File.write(File.join(@dir, path), text)
  end

  def test_grep_bounds_its_view_and_counts_what_it_left_out
    hits, more = Master::RepoTools.grep(@dir, "needle", limit: 1)
    assert_equal ["notes.txt:1: needle one"], hits
    assert_equal 1, more
  end

  def test_repository_inspection_commands_refuse_on_production
    cli = Master::CLI.new(root: @dir, env: { "MASTER_PRODUCTION" => "1" }, provider: nil, voice: nil)
    Master::RepoTools.stub(:grep, ->(*) { flunk "production grep ran" }) do
      assert_equal "REFUSED", cli.repo_grep(["needle"]).status
    end
    Master::RepoTools.stub(:affected, ->(*) { flunk "production test selection ran" }) do
      assert_equal "REFUSED", cli.affected([]).status
    end
    Master::RepoTools.stub(:read_file, ->(*) { flunk "production read ran" }) do
      assert_equal "REFUSED", cli.repo_read(["notes.txt"]).status
    end
  end

  def test_local_read_dispatch_preserves_exact_text_without_a_provider
    name = "literal [file].txt"
    text = "Bergen\r\nblåbær"
    write(name, text)
    assert system("git", "-C", @dir, "add", "--", name)
    output = StringIO.new
    cli = Master::CLI.new(root: @dir, io: output, provider: nil, voice: nil)
    _stdout, stderr = capture_io { assert_equal 0, cli.send(:run_command, "/read #{name}") }
    assert_equal text, output.string
    assert_includes stderr, "PASS #{text.bytesize} bytes read locally; no model"
    refute_includes Master::CLI::BROWSER_RUNTIME_COMMANDS, "read"
  end

  def test_local_read_refuses_untracked_oversized_or_control_text
    write("untracked.txt", "no")
    write("oversized.txt", "x" * (Master::Scan::MAX_BYTES + 1))
    write("control.txt", "\e[2J")
    assert system("git", "-C", @dir, "add", "oversized.txt", "control.txt")
    output = StringIO.new
    cli = Master::CLI.new(root: @dir, io: output, provider: nil, voice: nil)
    %w[untracked.txt oversized.txt control.txt].each do |name|
      assert_equal "REFUSED", cli.repo_read([name]).status
    end
    assert_empty output.string
  end

  def test_grep_preserves_the_entire_matching_line
    line = "  needle #{'x' * 300}  "
    write("long.txt", "#{line}\n")
    assert system("git", "-C", @dir, "add", "long.txt")
    hits, more = Master::RepoTools.grep(@dir, "needle", ["long.txt"])
    assert_equal ["long.txt:1: #{line}"], hits
    assert_equal 0, more
  end

  def test_changed_preserves_spaces_and_newlines_in_git_paths
    assert system("git", "-C", @dir, "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", "commit", "-qm", "fixture")
    name = " leading\nname "
    write(name, "new")
    write("notes.txt", "changed")
    assert_equal [name, "notes.txt"].sort, Master::RepoTools.changed(@dir).sort
  end

  def test_root_relative_symlink_outside_repository_is_refused
    Dir.mktmpdir do |outside|
      File.symlink(outside, File.join(@dir, "outside"))
      assert_raises(ArgumentError) do
        Master::RepoTools.pathspecs(@dir, ["outside"], cwd: File.join(@dir, "RAILS/city"))
      end
    end
  end

  def test_paths_resolve_where_the_operator_stands_then_at_the_root
    city = File.join(@dir, "RAILS/city")
    assert_equal ["RAILS/city/test"], Master::RepoTools.pathspecs(@dir, ["test"], cwd: city)
    assert_equal ["RAILS/town"], Master::RepoTools.pathspecs(@dir, ["RAILS/town"], cwd: city)
    assert_equal ["*.txt"], Master::RepoTools.pathspecs(@dir, ["*.txt"], cwd: city)
  end

  def test_a_missing_or_outside_path_refuses_rather_than_matching_nothing
    assert_raises(ArgumentError) { Master::RepoTools.pathspecs(@dir, ["nowhere"], cwd: @dir) }
    assert_raises(ArgumentError) { Master::RepoTools.pathspecs(@dir, [".."], cwd: @dir) }
  end

  def test_a_change_selects_tests_only_in_apps_that_can_see_it
    found = Master::RepoTools.affected(@dir, ["RAILS/city/app/models/category.rb"])
    assert_equal ["bin/rails", "test", "test/models/category_test.rb"], found.fetch("RAILS/city")
    refute found.key?("RAILS/town"), "town has its own Category"
  end

  def test_test_selection_skips_removed_index_entries
    File.unlink(File.join(@dir, "RAILS/city/test/models/category_test.rb"))
    File.unlink(File.join(@dir, "RAILS/test/post_card_contract_test.rb"))
    found = Master::RepoTools.affected(@dir, ["RAILS/city/app/models/category.rb",
                                             "RAILS/__shared/app/views/shared/_post_card.html.erb"])
    refute found.key?("RAILS/city")
    refute found.key?("RAILS")
    assert_includes found.fetch("RAILS/town"), "test/views/post_card_test.rb"
  end

  def test_a_shared_change_reaches_every_app_and_the_contracts
    found = Master::RepoTools.affected(@dir, ["RAILS/__shared/app/views/shared/_post_card.html.erb", "RAILS/city/x.png"])
    assert_equal ["bin/rails", "test", "test/views/post_card_test.rb"], found.fetch("RAILS/town")
    refute found.key?("RAILS/city")
    assert_includes found.fetch("RAILS"), "test/post_card_contract_test.rb"
  end

  def test_committed_changes_can_be_selected_from_a_verified_base
    assert system("git", "-C", @dir, "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", "commit", "-qm", "fixture")
    write("notes.txt", "committed change")
    assert system("git", "-C", @dir, "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", "commit", "-qam", "second")

    assert_equal ["notes.txt"], Master::RepoTools.changed(@dir, base: "HEAD~1")
    write("RAILS/city/test/models/category_test.rb", "working change")
    assert_equal ["RAILS/city/test/models/category_test.rb", "notes.txt"].sort,
                 Master::RepoTools.changed(@dir, base: "HEAD~1").sort
    assert_raises(ArgumentError) { Master::RepoTools.changed(@dir, base: "not-a-ref") }
  end

  def test_shared_test_helpers_select_the_tests_that_load_them
    write("RAILS/__shared/test/capybara_chrome_reset.rb", "# browser reset\n")
    write("RAILS/__shared/test/coverage.rb", "# coverage\n")
    write("RAILS/city/test/test_helper.rb", "require_relative '../../__shared/test/coverage'\n")
    write("RAILS/city/test/application_system_test_case.rb",
          "require 'test_helper'\nrequire_relative '../../__shared/test/capybara_chrome_reset'\n")
    write("RAILS/city/test/models/coverage_consumer_test.rb", "require 'test_helper'\n")
    write("RAILS/city/test/system/map_canvas_test.rb", "require 'application_system_test_case'\n")
    assert system("git", "-C", @dir, "add", ".")

    browser = Master::RepoTools.affected(@dir, ["RAILS/__shared/test/capybara_chrome_reset.rb"])
    assert_equal ["bin/rails", "test", "test/system/map_canvas_test.rb"], browser.fetch("RAILS/city")
    refute browser.key?("RAILS/town")

    coverage = Master::RepoTools.affected(@dir, ["RAILS/__shared/test/coverage.rb"])
    assert_equal ["bin/rails", "test", "test/models/coverage_consumer_test.rb", "test/system/map_canvas_test.rb"],
                 coverage.fetch("RAILS/city")
  end

  def test_affected_json_has_a_stable_non_proof_shape_and_normalized_flags
    assert system("git", "-C", @dir, "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", "commit", "-qm", "fixture")
    write("RAILS/city/app/models/category.rb", "class Category; end\n")

    plans = [["--json", "--base", "HEAD"], ["--base", "HEAD", "--json"]].map do |args|
      out = StringIO.new
      cli = Master::CLI.new(root: @dir, env: {}, io: out, provider: nil, voice: nil)
      assert_equal "PASS", cli.affected(args).status
      JSON.parse(out.string)
    end

    assert_equal plans.first, plans.last
    plan = plans.first
    assert_equal 1, plan.fetch("schema")
    assert_equal "HEAD", plan.fetch("base")
    assert_equal ["RAILS/city/app/models/category.rb"], plan.fetch("changes")
    assert_equal [{ "root" => "RAILS/city", "command" => ["bin/rails", "test", "test/models/category_test.rb"] }],
                 plan.fetch("suites")
    assert_equal false, plan.fetch("proof")
  end

  def test_affected_text_commands_are_copyable_from_the_repository_root
    assert system("git", "-C", @dir, "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", "commit", "-qm", "fixture")
    write("RAILS/city council/bin/rails", "")
    write("RAILS/city council/test/models/category test_test.rb", "Category.new # category\n")
    write("RAILS/city council/app/models/category.rb", "class Category; end\n")
    assert system("git", "-C", @dir, "add", ".")
    out = StringIO.new
    cli = Master::CLI.new(root: @dir, env: {}, io: out, provider: nil, voice: nil)

    assert_equal "PASS", cli.affected([]).status
    command = out.string.lines.first.chomp.delete_prefix("affected0: ")
    assert_equal ["cd", "RAILS/city council", "&&", "bin/rails", "test", "test/models/category test_test.rb"],
                 Shellwords.split(command)
  end

  def test_affected_rejects_unknown_arguments
    cli = Master::CLI.new(root: @dir, env: {}, provider: nil, voice: nil)
    assert_equal "REFUSED", cli.affected(["--base"]).status
  end

  def test_generic_names_select_nothing
    assert_empty Master::RepoTools.affected(@dir, ["RAILS/city/config/application.rb", "RAILS/city/app/views/x/show.html.erb"])
  end
end
