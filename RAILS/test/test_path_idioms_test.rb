# frozen_string_literal: true

require "minitest/autorun"

# Two path habits passed in the repo and failed in the box's copy-tree, where
# the app is /home/brgen/app (not RAILS/brgen) and the vertical engines ride
# inside the app tree at engines/:
#
#   1. a path guessed with File.expand_path("../..", __dir__) that names a
#      `brgen` directory, which is "app" on the box;
#   2. a read of `engines/<vertical>/` relative to the working directory,
#      which resolves differently in the checkout and on the box
#      (Rails.root/engines/<name> works in both).
#
# This scan reads source only, so it needs no Rails boot.
class TestPathIdiomsTest < Minitest::Test
  RAILS_ROOT = File.expand_path("..", __dir__)
  FILES = Dir.glob(File.join(RAILS_ROOT, "*", "**", "test", "**", "*.rb")).reject { |f| f == __FILE__ }.freeze

  def offences(pattern)
    FILES.flat_map do |file|
      File.readlines(file).each_with_index.filter_map do |line, i|
        next if line.lstrip.start_with?("#")

        "#{file.delete_prefix("#{RAILS_ROOT}/")}:#{i + 1}: #{line.strip}" if line.match?(pattern)
      end
    end
  end

  def test_scan_sees_the_test_files
    assert_operator FILES.size, :>, 50
  end

  def test_scan_includes_nested_engine_test_files
    nested = File.join(RAILS_ROOT, "brgen", "engines", "messenger", "test", "models", "message_file_attachment_test.rb")
    assert_includes FILES, nested
  end

  def test_no_path_is_guessed_through_a_brgen_directory_name
    found = offences(%r{expand_path\([^)]*\.\./[^)]*\bbrgen/})
    assert_empty found, "build app paths from Rails.root, not from a `brgen` directory name:\n#{found.join("\n")}"
  end

  def test_no_test_reads_engines_under_the_app_root
    found = offences(%r{["']engines/(?:tv|takeaway|dating|playlist|marketplace|maps|playlist)\b})
    assert_empty found, "an engines/<name> path is relative to the working directory; use Rails.root.join(\"engines\", ...):\n#{found.join("\n")}"
  end
end
