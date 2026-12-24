# frozen_string_literal: true

require_relative "helper"

# A pool that passes over a model must say which one and why; the run that
# falls back is a substitution, not a free choice.
class TestModelPool < Minitest::Test
  def pool(specs, io: StringIO.new)
    Master::ModelPool.new(specs, io: io)
  end

  def test_a_cooled_model_names_the_reason_for_the_next_choice
    subject = pool(["ollama:first", "ollama:second"])
    subject.cooldown("ollama:first", 30)

    chosen = subject.next

    assert_equal "second", chosen.model
    assert_equal [["ollama:first", "cooled"]], subject.skipped
  end

  def test_an_unbuildable_provider_is_named_and_passed_over
    transcript = StringIO.new
    subject = pool(["nonesuch:model", "ollama:second"], io: transcript)

    chosen = subject.next

    assert_equal "second", chosen.model
    assert_equal [["nonesuch:model", "unavailable"]], subject.skipped
    assert_includes transcript.string, "unknown provider nonesuch"
  end

  def test_a_free_choice_skips_nothing
    subject = pool(["ollama:first"])

    subject.next

    assert_empty subject.skipped
  end

  def test_a_cooldown_is_visible_until_its_deadline_and_expires_after_it
    subject = pool(["ollama:first"])

    refute subject.send(:cooled?, "ollama:first"), "an unclaimed model is not cooled"
    subject.cooldown("ollama:first", 30)
    assert subject.send(:cooled?, "ollama:first"), "a claim cools the model"
    assert_match(/\A\d+s\z/, subject.send(:cooldown_for, "ollama:first"), "an active cooldown reports whole seconds")

    subject.cooldown("ollama:first", -1)
    refute subject.send(:cooled?, "ollama:first"), "a passed deadline releases the model"
    assert_equal "expired", subject.send(:cooldown_for, "ollama:first"), "a passed cooldown reports expiry"
  end
end
