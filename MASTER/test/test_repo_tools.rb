# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/repo_tools"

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

  def test_a_shared_change_reaches_every_app_and_the_contracts
    found = Master::RepoTools.affected(@dir, ["RAILS/__shared/app/views/shared/_post_card.html.erb", "RAILS/city/x.png"])
    assert_equal ["bin/rails", "test", "test/views/post_card_test.rb"], found.fetch("RAILS/town")
    refute found.key?("RAILS/city")
    assert_includes found.fetch("RAILS"), "test/post_card_contract_test.rb"
  end

  def test_generic_names_select_nothing
    assert_empty Master::RepoTools.affected(@dir, ["RAILS/city/config/application.rb", "RAILS/city/app/views/x/show.html.erb"])
  end
end
