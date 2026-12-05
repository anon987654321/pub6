# frozen_string_literal: true

module Master
  # The loop: ask the model, perform each proposed tool call, record a
  # receipt for it, repeat until the model answers without a call.
  class Agent
    DEFAULT_MAX_STEPS = 40
    FIX_MAX_STEPS = 80

    attr_reader :ledger

    def initialize(provider:, tools:, ledger:, constitution: Constitution.load, log: Log,
                   full_prompt: false, max_steps: DEFAULT_MAX_STEPS)
      @provider = provider
      @tools = tools
      @ledger = ledger
      @constitution = constitution
      @log = log
      @full_prompt = full_prompt
      @max_steps = max_steps
      @history = []
    end

    def run(task, scope:)
      @history << { role: :user, text: task }
      @max_steps.times do
        reply = @provider.chat(
          system: @constitution.system_prompt(full: @full_prompt),
          history: @history,
          tools: Tools::SPECS
        )
        @history << { role: :assistant, text: reply[:text], calls: reply[:calls] }
        return Verdict.judge(reply[:text], @ledger, scope: scope) if reply[:calls].empty?

        reply[:calls].each { |call| perform(call) }
      end
      Result.new(
        status: "INCONCLUSIVE",
        reason: "stopped at the #{@max_steps}-step limit without a final status",
        reply: ""
      )
    end

    private

    def perform(call)
      result = @tools.call(call[:name], call[:args] || {})
      receipt = @ledger.receipts.last
      status = result.start_with?("error:") ? result : "ok"
      @log.out("tool", "#{call[:name]} #{receipt&.target} #{status}")
      @history << { role: :tool, id: call[:id], name: call[:name], result: result }
    end
  end
end
