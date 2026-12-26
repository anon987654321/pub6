# frozen_string_literal: true

require "minitest/autorun"
begin
  require_relative "../demo_wardrobe"
rescue LoadError => error
  # demo_wardrobe binds libvips at load; a machine without it still runs the rest.
  warn "skipping demo wardrobe tests: #{error.message.lines.first.chomp}"
  return
end

class DemoWardrobeTest < Minitest::Test
  def wardrobe = @wardrobe ||= Studio::DemoWardrobe.new

  def test_every_garment_is_filed_once_with_a_transparent_ground
    wardrobe.garments.each_key do |name|
      image = Vips::Image.new_from_file(File.join(Studio::DemoWardrobe::ROOT, "RAILS/amber/app/assets/images/wardrobe/#{name}.webp"))
      assert_equal 4, image.bands, name
      assert_equal 0, image.extract_band(3).min, "#{name} has no cut-out"
    end
  end

  def test_a_prompt_names_the_garment_and_refuses_brands_and_people
    prompt = wardrobe.prompt("white-trainers")
    assert_includes prompt, "plain white leather trainers"
    assert_includes prompt, "no logo"
    assert_includes prompt, "No person"
  end

  def test_the_whole_set_fits_its_own_budget
    spec = YAML.safe_load_file(File.expand_path("../config/demo_wardrobe.yml", __dir__))
    assert_operator spec["garments"].size * spec["usd_per_image"], :<, spec["budget_usd"]
  end
end
