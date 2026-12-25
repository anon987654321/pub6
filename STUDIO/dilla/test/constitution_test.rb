# frozen_string_literal: true

require_relative "../../repligen/test/minitest_helper"
require "yaml"

# STUDIO/dilla/constitution.yml names its owners and tiers; this keeps those names true.
class TestDillaConstitution < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  LAW = YAML.safe_load_file(File.join(ROOT, "constitution.yml"), permitted_classes: [], aliases: false)
  PAGE = File.read(File.join(ROOT, "dilla.html"))

  def test_the_five_layers_each_say_where_they_are_decided_and_how_to_repair
    assert_equal %w[form harmony space timbre time], LAW.fetch("layers").keys.sort
    LAW.fetch("layers").each do |name, layer|
      %w[decided_at mix_can_fix rule verification repair].each { |key| assert layer.key?(key), "#{name} lacks #{key}" }
    end
  end

  def test_every_named_owner_is_a_real_file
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

  def test_every_genre_and_effect_names_something_the_page_has
    ids = LAW.fetch("genres").values.flat_map { |genre| Array(genre["pieces"]) + Array(genre["styles"]) + Array(genre["voices"]) }
    ids += LAW.dig("effects", "controls")
    ids.each { |id| assert_includes PAGE, id, "#{id} is named and absent from dilla.html" }
  end
end
