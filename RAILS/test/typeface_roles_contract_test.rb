# frozen_string_literal: true
#
# Law: TYPEFACE_PER_ROLE and ONE_OWNER — one family per role, one owner per stack.

require "minitest/autorun"

# One typeface per role, and one owner for each stack.
#
# A family stack is a decision about voice, and this tree makes it in a token
# file per dialect: the shared default in _dialect_tokens.scss, brgen's Swiss
# sans, bsdports' Arial, amber's display-equals-body. A rule that names a
# family inline is a second owner of that decision, and the mailer cannot use
# custom properties at all, so it repeats the stack by hand — which is the one
# place it can drift.
#
# Source-text so this runs without boot. Scope is the SCSS under every app and
# the shared engine, plus the mailer stylesheet.
class TypefaceRolesContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  APPS = %w[brgen amber bsdports master __shared].freeze
  TOKENS = "__shared/app/assets/stylesheets/_dialect_tokens.scss"
  FACES = "__shared/app/assets/stylesheets/_fonts.scss"
  MAILER = "__shared/app/views/layouts/_mailer_styles.html.erb"
  INHERITED = %w[inherit unset revert initial].freeze

  def read(relative) = File.read(File.join(ROOT, relative))

  def stylesheets
    APPS.flat_map { |app| Dir.glob(File.join(ROOT, app, "app/assets/stylesheets/**/*.scss")) }
  end

  def test_no_rule_names_a_family_outside_the_face_and_token_files
    owners = [ TOKENS, FACES ].map { |path| File.join(ROOT, path) }
    offenders = (stylesheets - owners).flat_map do |path|
      File.readlines(path, chomp: true).each_with_index.filter_map do |line, index|
        next unless line.include?("font-family:")

        value = line.split("font-family:", 2).last.strip.chomp(";").strip
        next if value.start_with?("var(--font") || INHERITED.include?(value)

        "#{path.delete_prefix("#{ROOT}/")}:#{index + 1} names #{value}"
      end
    end

    assert_empty offenders, "these rules name a family instead of the token that owns it"
  end

  def test_the_mailer_repeats_the_body_stack_and_only_that_stack
    stack = read(TOKENS)[/^\s*--font:\s*(.+?);\s*$/, 1]
    refute_nil stack, "the token file declares no --font stack"
    stacks = read(MAILER).scan(/font-family:\s*([^;]+);/).flatten.map(&:strip).uniq
    refute_empty stacks, "the mailer names no family; this rule would pass vacuously"

    assert_equal [ stack ], stacks, "the mailer carries a stack the token file does not"
  end

  def test_one_file_does_not_own_two_values_for_one_font_token
    offenders = stylesheets.filter_map do |path|
      declared = File.readlines(path, chomp: true).filter_map do |line|
        match = line.match(/\A\s*(--font[a-z-]*):\s*(.+?);\s*\z/)
        [ match[1], match[2] ] if match
      end
      clashes = declared.group_by(&:first).select { |_, pairs| pairs.map(&:last).uniq.size > 1 }
      "#{path.delete_prefix("#{ROOT}/")} declares #{clashes.keys.join(', ')} two ways" if clashes.any?
    end

    assert_empty offenders, "these files give one font token two values"
  end
end
