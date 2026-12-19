# frozen_string_literal: true

require_relative "helper"

# The admission half of redeploy, which decides before any host is contacted.
# A refusal that does not say which argument it rejected sends the operator back
# to the source, so each rejection names its own token.
class TestRedeployAdmission < Minitest::Test
  def setup
    @cli = Master::CLI.new(io: StringIO.new, provider: nil, voice: nil)
  end

  def refusal(args)
    scope = args.first || "all"
    scope = "all" if scope == "--migrate"
    flags = args.first&.start_with?("--") ? args : args.drop(1)
    @cli.send(:redeploy_refusal, scope, flags)
  end

  def test_a_path_is_rejected_as_a_scope_and_the_list_is_printed
    reason = refusal(["../RAILS"])

    assert_includes reason, '"../RAILS"'
    Master::CLI::FLEET_TARGETS.each { |target| assert_includes reason, target }
  end

  def test_a_capitalised_target_is_rejected_as_a_scope_not_as_a_flag
    reason = refusal(["OPENBSD"])

    assert_includes reason, '"OPENBSD"'
    refute_includes reason, "flag"
  end

  def test_an_unknown_flag_is_named
    assert_includes refusal(["rails", "--migrat"]), '"--migrat"'
    assert_includes refusal(["rails", "--migrat"]), "--migrate"
  end

  def test_a_repeated_migrate_is_refused
    assert_equal "redeploy takes at most one --migrate", refusal(["rails", "--migrate", "--migrate"])
  end

  def test_a_single_host_check_takes_no_flags
    assert_equal "redeploy readiness takes no flags", refusal(["readiness", "--migrate"])
  end

  def test_the_admitted_forms_are_admitted
    assert_nil refusal([])
    assert_nil refusal(["rails"])
    assert_nil refusal(["openbsd"])
    assert_nil refusal(["rails", "--migrate"])
    assert_nil refusal(["--migrate"])
    assert_nil refusal(["readiness"])
  end
end
