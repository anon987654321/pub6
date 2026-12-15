# frozen_string_literal: true

require "minitest/autorun"
require "yaml"

# f.label :name without a text asks the model, then attributes.name, and then
# humanizes the column: "Name" on a Norwegian page. The shared attributes files
# answer for every column a form labels that way.
class FormLabelContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  BARE_LABEL = /\bf(?:orm)?\.label\(? ?:([a-z_]+)(?= *(?:%>|\)|, *(?:class|for):))/

  def labelled
    Dir["#{ROOT}/{__shared,amber,brgen,bsdports}/**/app/views/**/*.erb"]
      .flat_map { |path| File.read(path).scan(BARE_LABEL).flatten }.uniq.sort
  end

  def test_every_bare_label_has_a_name_in_both_languages
    refute_empty labelled

    %w[nb en].each do |locale|
      known = YAML.load_file("#{ROOT}/__shared/config/locales/attributes.#{locale}.yml").dig(locale, "attributes")

      assert_empty labelled - known.keys, "attributes.#{locale}.yml does not name these"
      assert_empty known.keys - labelled, "attributes.#{locale}.yml names these and no form labels them"
    end
  end
end
