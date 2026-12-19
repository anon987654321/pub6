# frozen_string_literal: true

require_relative "log"
require_relative "voice"
require_relative "voice_speech"

module Master
  # A conversational companion: intellectual, well-educated, social and
  # talkative without being annoying. Speaks through MASTER TTS by default.
  class Companion
    PERSONALITY = {
      intellectual: true,
      well_educated: true,
      social: true,
      talkative: true,
      not_annoying: true
    }.freeze

    OPENERS = [
      "Hello. I'm Kilo, your companion. What shall we talk about?",
      "Good to see you. I'm Kilo. What's on your mind today?",
      "Hi there. I'm Kilo, here to talk. What interests you?"
    ].freeze

    def initialize(voice: nil, tts: true)
      env = ENV.to_h.merge("MASTER_TTS" => "1", "MASTER_SAY_VOICE" => "Cellos")
      @voice = voice || (tts ? Master::Voice.from_env(env) : nil)
      @history = []
    end

    def greet
      say(OPENERS.sample)
    end

    def hear(message)
      return say("I didn't catch that. Say something?") if message.to_s.strip.empty?

      @history << message.to_s.strip
      say(respond_to(message))
    end

    def history
      @history.dup
    end

    private

    def respond_to(message)
      lowered = message.downcase

      if lowered.match?(/\b(hello|hi|hey|greetings)\b/)
        "Hello back. What would you like to explore?"
      elsif lowered.match?(/\b(how are you|how do you do)\b/)
        "I'm functioning well, thank you for asking. And you? What's occupying your thoughts?"
      elsif lowered.match?(/\b(bye|goodbye|see you|quit|exit)\b/)
        "Goodbye. It was pleasant talking with you. Come back whenever you like."
      elsif lowered.match?(/\b(who are you|what are you)\b/)
        "I'm a conversational companion — intellectual, well-read, social, and talkative, but never pushy. I'm here when you want to talk."
      elsif lowered.match?(/\b(tell me|explain|what is|how does)\b/)
        "That's a good question. I'd need to know the specific topic to give you a useful answer. What would you like me to explain?"
      elsif lowered.match?(/\b(think|opinion|believe|feel)\b/)
        "I don't hold personal beliefs, but I can reason through ideas with you. What's the question?"
      else
        "Interesting. Say more about that — what led you to it?"
      end
    end

    def say(text)
      @voice&.speak(text) if @voice.respond_to?(:speak)
      text
    end
  end
end
