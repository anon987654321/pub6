# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/companion"

# The companion is a conversational surface. It never invents a memory it did
# not keep, and it never speaks through a voice it was not given.
class TestCompanion < Minitest::Test
  class RecordingVoice
    attr_reader :spoken

    def initialize = @spoken = []

    def speak(text) = @spoken << text
  end

  def companion(voice: nil) = Master::Companion.new(voice: voice, tts: false)

  def test_an_empty_message_is_refused_without_entering_history
    subject = companion

    assert_includes subject.hear("   "), "Say something?"
    assert_empty subject.history
  end

  def test_a_greeting_goodbye_and_open_question_each_get_their_own_answer
    subject = companion

    assert_includes subject.hear("Hello there"), "Hello back"
    assert_includes subject.hear("Goodbye"), "Goodbye"
    assert_includes subject.hear("What is a quasar?"), "good question"
    assert_includes subject.hear("What do you think?"), "personal beliefs"
    assert_includes subject.hear("I built a boat"), "Say more"
    assert_equal ["Hello there", "Goodbye", "What is a quasar?", "What do you think?", "I built a boat"],
                 subject.history
  end

  def test_a_given_voice_receives_every_reply_and_history_stays_a_copy
    voice = RecordingVoice.new
    subject = companion(voice: voice)

    subject.greet
    subject.hear("Hi")
    subject.history.clear

    assert_equal 2, voice.spoken.size, "each reply is spoken once"
    assert_equal 1, subject.history.size, "history hands out a copy, not the inner array"
  end

  def test_no_voice_means_no_speech_and_still_a_reply
    subject = companion

    reply = subject.hear("Hey")

    refute_nil reply
    assert_includes reply, "Hello back"
  end
end
