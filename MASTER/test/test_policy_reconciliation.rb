# frozen_string_literal: true

require_relative "helper"

# Duplicated or contradictory policy across hand-maintained surfaces is how a
# governing authority silently stops governing. The generated entry files
# (CLAUDE.md, GLM.md, QWEN.md and the constitution excerpt in AGENTS.md trees)
# are held to the constitution by `agent-contracts --check`; the sources below
# are the hand-written ones, so this floor reads them directly.
class TestPolicyReconciliation < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)

  POLICY_SOURCES = %w[
    AGENTS.md
    MASTER/AGENTS.md
    MASTER/OPERATOR.md
    .githooks/pre-push
    .githooks/pre-commit
  ].freeze

  # MAIN_PUBLICATION_AUTHORITY grants eight model families direct main
  # publication on free or paid tiers and forbids pull-request branches.
  # Demanding a PR route anywhere in policy contradicts that authority.
  DEMAND_PATTERNS = [
    /must use a PR branch/i,
    /dedicated PR branch/i,
    /require[sd]? PR review/i,
    /PR only/,
    /publish(?:es|ed)? on a (?:dedicated )?(?:PR|branch)/i
  ].freeze

  AUTHORIZED_FAMILIES = %w[GPT Claude Grok GLM Nemotron DeepSeek Kimi Qwen].freeze

  def test_hand_maintained_policy_never_demands_a_pr_route
    POLICY_SOURCES.each do |relative|
      body = File.read(File.join(ROOT, relative))
      DEMAND_PATTERNS.each do |pattern|
        refute pattern.match?(body),
               "#{relative} demands a pull-request route (#{pattern}); " \
               "the constitution forbids pull-request branches"
      end
    end
  end

  def test_the_push_gate_runs_one_path_for_every_route
    body = File.read(File.join(ROOT, ".githooks/pre-push"))
    refute body.match?(/MASTER_FIX_FREE_ONLY|MASTER_FREE_MODEL|MASTER_MODEL/),
           "the pre-push gate must not treat free routes differently; " \
           "every route rides the same publication gates"
  end

  def test_the_operator_manual_names_the_authorized_families_the_constitution_grants
    constitution = YAML.safe_load_file(File.join(ROOT, "MASTER/constitution.yml"))
    statement = constitution.dig("absolute", "MAIN_PUBLICATION_AUTHORITY", "statement").to_s
    absent = AUTHORIZED_FAMILIES.reject { |family| statement.include?(family) }
    assert_empty absent, "the constitution must keep naming the eight authorized families"

    operator = File.read(File.join(ROOT, "MASTER/OPERATOR.md"))
    absent = AUTHORIZED_FAMILIES.reject { |family| operator.include?(family) }
    assert_empty absent, "OPERATOR.md must name the same authorized families the constitution grants"
  end

  def test_forbidding_language_stays_in_place
    body = File.read(File.join(ROOT, "AGENTS.md"))
    assert_match(/Do not open a pull request to carry a change/, body,
                 "the forbidding instruction must stay, not only the demands disappear")
  end
end
