# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../MASTER/tools/visual_contract_lint"
require_relative "../../MASTER/tools/master_design"

class VisualContractLintTest < Minitest::Test
  LINT = Operator::VisualContractLint
  LINT_SOURCE = File.expand_path("../../MASTER/tools/visual_contract_lint.rb", __dir__)
  SHARED_STYLESHEETS = File.expand_path("../../RAILS/__shared/app/assets/stylesheets", __dir__)

  def test_text_contrast_min_reads_large_text_contrast
    law = Operator::MasterDesign.dig("typography", "accessibility", "large_text_contrast")
    refute_nil law, "typography.accessibility.large_text_contrast is gone from laws.yml"
    assert_in_delta law.to_f, LINT.text_contrast_min, 0.01
  end

  # minitest/mock is unavailable to these bare-ruby tests, so the floor is
  # proved to follow the key by swapping the key's reader and restoring it.
  def test_the_floor_tracks_the_yaml_key
    real = LINT.instance_method(:accessibility_rules)
    LINT.define_singleton_method(:accessibility_rules) { { "large_text_contrast" => 8.25 } }

    assert_in_delta 8.25, LINT.text_contrast_min, 0.01
  ensure
    LINT.define_singleton_method(:accessibility_rules, real)
  end

  def test_the_source_names_the_yaml_key
    source = File.read(LINT_SOURCE, encoding: "UTF-8")
    assert_includes source, "large_text_contrast"
    assert_includes source, "MasterDesign"
  end

  # accent_on_prose is a claim about brgen's grayscale identity, so the resolver
  # reads brgen's whole bundle rather than its stylesheet directory: _stack_brgen
  # forwards eleven shared partials and application.scss @uses more by bare name,
  # so a shared file painting accent on prose lands in brgen from outside every
  # directory glob. It must still reach everything that glob reached.
  def test_the_accent_check_reads_brgens_whole_bundle
    sources = LINT.brgen_bundle_sources
    old_glob = Dir.glob(File.join(LINT::RAILS_ROOT, "brgen/{app,engines/*/app}/assets/stylesheets/**/*.scss"))
    components = File.join(SHARED_STYLESHEETS, "_components.scss")
    shell = File.join(SHARED_STYLESHEETS, "_shell.scss")

    assert_empty old_glob.map { |p| File.expand_path(p) } - sources,
                 "the resolver lost a file the directory glob had"
    assert_includes sources, components, "a partial _stack_brgen forwards must be in the bundle"
    assert_includes sources, shell, "a shared partial application.scss @uses by bare name must be in the bundle"
  end

  # _minimal.scss proves the resolver follows the bundle rather than collecting
  # every shared partial: _stack_brgen does not forward it, so its
  # `.price { color: var(--accent) }` reaches amber and bsdports and never
  # brgen, whose identity is the grayscale this check judges.
  def test_a_shared_partial_brgen_does_not_forward_is_not_in_its_bundle
    minimal = File.join(SHARED_STYLESHEETS, "_minimal.scss")

    assert_path_exists minimal
    refute_includes LINT.brgen_bundle_sources, minimal
  end

  # `.widget-empty a,\n.widget-cta {` is one selector, and the `a` in its first
  # member is what makes an accent on it correct; reading only the line carrying
  # the brace leaves the check blind to every multi-line group.
  def test_the_selector_is_the_whole_group
    src = ".widget-empty a,\n.widget-cta {\n  color: var(--accent);\n}\n"
    selector = LINT.nearest_selector(src, 3)

    assert_includes selector, ".widget-empty a"
    assert_match LINT::INTERACTIVE_SELECTOR, selector
  end
end
