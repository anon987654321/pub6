# frozen_string_literal: true

require_relative "../../../repligen/test/minitest_helper"
require_relative "../lora"
require "yaml"

# SC-14 acceptance: the craft inventory's retained rows name owners that
# exist and configs that load, without any MASTER agent, provider or spend.
class CraftInventoryTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  INVENTORY = File.join(ROOT, "docs", "CRAFT_INVENTORY.md")

  REPO_ROOT = File.expand_path("../../..", ROOT)

  def test_inventory_exists_and_names_its_sources
    text = File.read(INVENTORY, encoding: "UTF-8")
    assert_includes text, "pub4@5c1529710", "the recovered provenance names its source revision"
    assert_includes text, "## Retained"
    assert_includes text, "## Missing"
    assert_includes text, "## Fixture plans"
  end

  def test_every_retained_row_names_an_existing_owner
    text = File.read(INVENTORY, encoding: "UTF-8")
    retained = text.split("## Retained").last.split("## Missing").first
    owners = retained.lines.select { |line| line.start_with?("|") && line.include?(" | `") }
                     .filter_map { |row| row.split("|")[2].to_s.strip[/\`([^\`]+)\`/, 1] }
                     .uniq
    refute_empty owners, "the inventory names at least one owner path"
    owners.each do |path|
      assert File.exist?(File.join(REPO_ROOT, path)),
             "retained owner does not exist at #{path}"
    end
  end

  def test_guides_load_with_the_declared_keys
    guides = Studio::Lora::Guides.load
    %w[layers editorial historical_sittings assemblies calibration flux_prompting
       cinematic_craft scenario_composer].each do |key|
      assert guides.key?(key), "constitution.yml lost the #{key} section"
    end
    assert_equal %w[presence gesture intimacy counterpoint],
                 guides.fetch("editorial").fetch("directions"),
                 "the four editorial directions survive"
    assert_equal %w[expression geometry light optical_signature],
                 guides.fetch("layers").keys.sort,
                 "the four failure layers survive as runtime data"
  end

  def test_training_standards_and_thresholds_parse_offline
    standards = YAML.safe_load_file(File.join(ROOT, "config", "training_standards.yml"),
                                    permitted_classes: [], permitted_symbols: [], aliases: false)
    assert_equal 1, standards.fetch("schema")
    %w[dataset quality review].each { |key| assert standards.key?(key), "standards lost #{key}" }

    thresholds = YAML.safe_load_file(File.join(ROOT, "config", "thresholds.yml"),
                                     permitted_classes: [], permitted_symbols: [], aliases: false)
    assert thresholds.is_a?(Hash), "thresholds document is a mapping"
  end

  def test_uncanny_reads_without_vips_until_asked
    source = File.read(File.join(ROOT, "..", "postpro", "uncanny.rb"), encoding: "UTF-8")
    header = source.split("module Postpro").first
    refute_includes header, 'require "vips"',
                    "uncanny binds libvips lazily, so the inventory loads without it"
    assert_includes source, "def self.require_vips!"
  end
end
