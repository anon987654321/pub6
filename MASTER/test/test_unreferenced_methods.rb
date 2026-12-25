# frozen_string_literal: true

require_relative "helper"

# /fix measures methods that nothing names, so a repair can delete them with
# proof instead of a person hunting by hand.
class TestUnreferencedMethods < Minitest::Test
  def observe(files)
    structure = files.to_h { |path, text| [path, Master::Scan.ruby_structure(path, text)] }
    words = files.to_h { |path, text| [path, Master::Scan.word_counts(text)] }
    Master::Scan.unreferenced_methods(structure, words)
  end

  def test_a_method_named_nowhere_else_is_a_lead
    found = observe("lib/a.rb" => "def used\n  1\nend\n\ndef lonely\n  2\nend\n", "lib/b.rb" => "used\n")
    assert_equal [["lib/a.rb", 5, "lonely"]], found
  end

  def test_a_mention_in_another_file_or_a_string_keeps_a_method
    found = observe("lib/a.rb" => "def by_name\n  1\nend\n\ndef by_string\n  2\nend\n",
                    "lib/b.rb" => "send(:by_name)\nputs 'by_string'\n")
    assert_empty found
  end

  def test_tests_hooks_operators_and_setters_are_not_candidates
    text = "def test_thing\nend\n\ndef initialize\nend\n\ndef ==(other)\nend\n\ndef name=(value)\nend\n"
    assert_empty observe("lib/a.rb" => text)
    assert_empty observe("RAILS/amber/app/controllers/x_controller.rb" => "def show\nend\n")
    assert_empty observe("lib/a_test.rb" => "def helper_only\nend\n")
  end

  def test_two_definitions_of_one_name_without_a_mention_are_both_leads
    found = observe("lib/a.rb" => "def twin\n  1\nend\n", "lib/b.rb" => "def twin\n  2\nend\n")
    assert_equal [["lib/a.rb", 1, "twin"], ["lib/b.rb", 1, "twin"]], found
  end

  def test_the_scan_reports_the_lead_and_counts_it_as_architecture
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "a.rb"), "def lonely\n  1\nend\n")
      measured = Master::Scan.new(["a.rb"], root: dir).run.measure.fetch(:architecture)
      assert_equal [["a.rb", 1, "lonely"]], measured.fetch(:unreferenced_methods)
      assert_equal 1, Master::Scan.architecture_counts(measured).fetch(:unreferenced_methods)
    end
  end
end
