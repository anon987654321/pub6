# frozen_string_literal: true

require "minitest/autorun"
require "yaml"

# STUDIO/constitution.yml is the one law; the domain constitutions extend it.
class StudioConstitutionTest < Minitest::Test
  STUDIO = File.expand_path("../..", __dir__)

  def load_yaml(path) = YAML.safe_load_file(File.join(STUDIO, path), permitted_classes: [], aliases: false)

  def test_every_domain_constitution_extends_the_supreme_one_and_exists
    supreme = load_yaml("constitution.yml")
    supreme.dig("authority", "domains").each do |name, path|
      domain = load_yaml(path)
      assert_equal "../constitution.yml", domain["extends"], "#{name} does not extend the supreme constitution"
      assert File.file?(File.join(STUDIO, File.dirname(path), domain["extends"])), "#{name} extends a missing file"
    end
  end

  def test_a_principle_lives_in_one_place
    supreme = load_yaml("constitution.yml").fetch("principles")
    assert_equal supreme.uniq, supreme
    load_yaml("constitution.yml").dig("authority", "domains").each_value do |path|
      repeated = load_yaml(path).fetch("principles") & supreme
      assert_empty repeated, "#{path} repeats supreme principles: #{repeated.join(', ')}"
    end
  end

  def test_the_supreme_constitution_names_its_normative_owner
    owner = load_yaml("constitution.yml").dig("authority", "normative_owner")
    assert File.file?(File.expand_path(File.join("..", owner), STUDIO)), "#{owner} is named and absent"
  end
end
