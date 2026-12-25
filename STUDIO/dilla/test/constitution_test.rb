# frozen_string_literal: true

require_relative "../../repligen/test/minitest_helper"
require "yaml"

# STUDIO/dilla/constitution.yml names its owners and tiers; this keeps those names true.
class TestDillaConstitution < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  LAW = YAML.safe_load_file(File.join(ROOT, "constitution.yml"), permitted_classes: [], aliases: false)

  def test_the_five_layers_each_say_where_they_are_decided_and_how_to_repair
    assert_equal %w[form harmony space timbre time], LAW.fetch("layers").keys.sort
    LAW.fetch("layers").each do |name, layer|
      %w[decided_at mix_can_fix rule verification repair].each { |key| assert layer.key?(key), "#{name} lacks #{key}" }
    end
  end

  def test_every_named_owner_is_a_real_data_file
    owners = LAW.fetch("layers").values.filter_map { _1["owner"] }
    refute_empty owners
    owners.each { |path| assert File.file?(File.join(ROOT, path)), "#{path} is named and absent" }
  end

  def test_the_harmony_tiers_follow_the_menu_order_the_readme_states
    assert_equal %w[artist_verified chart_reference engine_study engine recovered],
                 LAW.dig("layers", "harmony", "tiers")
  end

  def test_the_principles_carry_no_duplicates
    principles = LAW.fetch("principles")
    assert_equal principles.uniq, principles
  end

  def test_every_genre_choice_names_an_engine_entry
    source = Dir[File.join(ROOT, "{dilla.rb,lib/*.rb,data/*.{json,yml}}")].map { |path| File.read(path) }.join
    LAW.fetch("genres").each_value do |genre|
      %w[groove drums kit rig].each do |key|
        next unless genre[key]

        assert_includes source, genre[key], "#{key} #{genre[key]} is not an engine entry"
      end
    end
    LAW.dig("effects", "sonitex").each { |name| assert(source.include?(name), "sonitex #{name} is not an engine entry") }
  end
end
