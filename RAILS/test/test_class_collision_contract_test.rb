# frozen_string_literal: true

require "minitest/autorun"

# One test process loads many test files; two files answering to the same
# class name with different superclasses is a load-time TypeError that takes
# the whole suite down before a single test runs (brgen's
# MarketplaceCheckoutTest: a model-side ActiveSupport::TestCase and a
# system-side ApplicationSystemTestCase shared a basename since 5850f962, and
# any `bin/rails test` that did not carry the lane's system-exclusion scope
# crashed on require). This scan pins the load-time truth, not style:
# reopening a class with the SAME superclass is legal and stays allowed
# (brgen's Shared, bsdports' Ports); only the same name under different
# superclasses within what one process actually loads is the defect.
#
# The groups are the lanes' real load sets: brgen's widened DEFAULT_TEST
# (brgen/config/test_scope.rb) joins its app tree, its engines and
# __shared/test into one process; __shared/test also runs as its own group;
# the other apps load their own tree. System tests ride in the same group as
# their app because test:system loads them into one process too.
class TestClassCollisionContractTest < Minitest::Test
  RAILS_ROOT = File.expand_path("..", __dir__)
  CLASS_LINE = /\A\s*class\s+([A-Z][A-Za-z0-9_]*)\s*(?:<\s*([A-Z][A-Za-z0-9_:]*))?\s*(?:#.*)?\z/
  EXCLUDED = %w[dummy fixtures].freeze

  def groups
    shared = Dir.glob(File.join(RAILS_ROOT, "__shared", "test", "**", "*_test.rb"))
    {
      "brgen" => Dir.glob(File.join(RAILS_ROOT, "brgen", "{test,engines}", "**", "*_test.rb")) + shared,
      "__shared" => shared,
      "amber" => Dir.glob(File.join(RAILS_ROOT, "amber", "test", "**", "*_test.rb")),
      "bsdports" => Dir.glob(File.join(RAILS_ROOT, "bsdports", "test", "**", "*_test.rb")),
      "master" => Dir.glob(File.join(RAILS_ROOT, "master", "test", "**", "*_test.rb")),
    }
  end

  def class_definitions(path)
    File.readlines(path).each_with_index.filter_map do |line, i|
      match = line.match(CLASS_LINE)
      next unless match && !$1.start_with?("<<")

      [match[1], match[2], "#{path.delete_prefix("#{RAILS_ROOT}/")}:#{i + 1}"]
    end
  end

  def collisions
    groups.flat_map do |group, files|
      supers = Hash.new { |h, k| h[k] = {} }
      files.reject { |f| EXCLUDED.any? { |part| f.include?("/#{part}/") } }.each do |file|
        class_definitions(file).each do |name, superclass, site|
          supers[name][superclass] ||= []
          supers[name][superclass] << site
        end
      end
      supers.filter_map do |name, by_super|
        next unless by_super.size > 1

        detail = by_super.map { |sup, sites| "  < #{sup || "(none)"}: #{sites.join(", ")}" }.join("\n")
        "#{group}: #{name} is defined under different superclasses — one process cannot load both\n#{detail}"
      end
    end.sort
  end

  def test_no_class_name_carries_two_superclasses_in_one_load_set
    assert_empty collisions, "same class name, different superclasses — the second require raises TypeError:\n#{collisions.join("\n")}"
  end

  def test_scan_reaches_the_known_lanes
    assert_operator groups.values.map(&:size).sum, :>, 300
    nested = File.join(RAILS_ROOT, "brgen", "engines", "playlist", "test", "models", "playlist", "playlist_test.rb")
    assert_includes groups.fetch("brgen"), nested
    assert groups.fetch("__shared").any?
  end
end
