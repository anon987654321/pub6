# frozen_string_literal: true

require "json"

module Master
  # The loop: ask the model, perform each proposed tool call, record a
  # receipt for it, repeat until the model answers without a call.
  class Agent
    DEFAULT_MAX_STEPS = 40
    FIX_MAX_STEPS = 80
    COUNCIL = Tools.spec("council", "Generate 12 distinct proposals in isolated specialist conversations and conduct two reciprocal critique rounds. Read-only; the calling agent selects the final repair.", [:task], task: "Complete scoped problem, constraints, source evidence and alternatives to consider").freeze
    SPECIALISTS = ["software architect", "design and accessibility critic", "reliability and domain critic"].freeze

    attr_reader :ledger

    def initialize(provider:, tools:, ledger:, constitution: Constitution.load, log: Log,
                   full_prompt: false, max_steps: DEFAULT_MAX_STEPS, read_only: false, council: nil)
      @provider = provider
      @council = setup_council(council)
      @tools = tools
      @ledger = ledger
      @constitution = constitution
      @log = log
      @full_prompt = full_prompt
      @read_only = read_only
      @max_steps = max_steps
      @history = []
    end

    def run(task, scope:)
      first_receipt = @ledger.receipts.size
      @history << { role: :user, text: task }
      result = execute_steps(first_receipt, scope)
      return result if result

      handle_max_steps_exceeded
    rescue Provider::Error => e
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    rescue StandardError => e
      handle_standard_error(e)
    end

    private

    def setup_council(council)
      council ||= SPECIALISTS.to_h { |role| [role, @provider] }
      raise ArgumentError, "council roles must match specialist roles" unless council.keys.sort == SPECIALISTS.sort
      council
    end

    def execute_steps(first_receipt, scope)
      @max_steps.times do
        reply = @provider.chat(
          system: @constitution.system_prompt(full: @full_prompt),
          history: @history,
          tools: available_tools
        )
        @history << { role: :assistant, text: reply[:text], calls: reply[:calls] }
        return Verdict.judge(reply[:text], @ledger.since(first_receipt), scope: scope) if reply[:calls].empty?

        reply[:calls].each { |call| perform(call) }
      end
      nil
    end

    def handle_max_steps_exceeded
      Result.new(
        status: "INCONCLUSIVE",
        reason: "stopped at the #{@max_steps}-step limit without a final status",
        reply: ""
      )
    end

    def handle_standard_error(error)
      Result.new(status: "INCONCLUSIVE", reason: "internal_error: #{error.class}: #{error.message}", reply: "")
    end

    def available_tools
      return [] if @read_only

      @full_prompt ? Tools::SPECS + [COUNCIL] : Tools::SPECS
    end

    # Each role has its own history and configured model. Labels identify
    # configured endpoints, not proof of independent weights or rendered evidence.
    def deliberate(args)
      task = args.fetch("task")
      proposals = council_proposals(task)
      rounds = council_critiques(task, proposals)
      generate_council_result(proposals, rounds)
    rescue KeyError, JSON::ParserError, Provider::Error => e
      handle_council_error(e)
    end

    def handle_council_error(error)
      @ledger.record(tool: "council", target: @provider.label, ok: false)
      "error: council incomplete: #{error.message}"
    end

    def generate_council_result(proposals, rounds)
      models = @council.transform_values(&:label)
      result = JSON.generate(model: @provider.label, specialists: models, distinct_models: models.values.uniq.size,
                             proposals: proposals, critiques: rounds)
      @ledger.record(tool: "council", target: @provider.label, ok: true, output: result)
      result
    end

    def council_proposals(task)
      proposals = generate_specialist_proposals(task)
      validate_proposals(proposals)
      proposals
    end

    def generate_specialist_proposals(task)
      SPECIALISTS.to_h do |role|
        text = council_reply(role, "#{task}\nReturn exactly four distinct repair proposals as a JSON array of strings.")
        ideas = JSON.parse(text)
        [role, ideas]
      end
    end

    def validate_proposals(proposals)
      ideas = proposals.values.flatten
      unique_ideas = ideas.map { |idea| idea.downcase.gsub(/\s+/, " ").strip }.uniq
      raise Provider::Error, "council did not return 12 distinct proposals" unless unique_ideas.size == 12
    end

    def council_critiques(task, proposals)
      rounds = []
      2.times do |round|
        evidence = build_critique_evidence(proposals, rounds)
        rounds << generate_round_critiques(task, evidence, round + 1)
      end
      rounds
    end

    def build_critique_evidence(proposals, prior_critiques)
      JSON.generate(proposals: proposals, prior_critiques: prior_critiques)
    end

    def generate_round_critiques(task, evidence, round_number)
      SPECIALISTS.to_h do |role|
        [role, council_reply(role, build_critique_prompt(task, evidence, round_number))]
      end
    end

    def build_critique_prompt(task, evidence, round_number)
      "#{task}\nRound #{round_number}. Challenge other specialists; identify regressions, tradeoffs, complementary ideas and evidence gaps.\n#{evidence}"
    end

    def council_reply(role, text)
      reply = @council.fetch(role).chat(
        system: "#{@constitution.system_prompt}\nYou are the #{role}. Work independently, read-only. Never claim to have run tests or viewed renderings.",
        history: [{ role: :user, text: text }],
        tools: []
      )
      raise Provider::Error, "empty or invalid council reply from #{role}" if reply[:text].to_s.strip.empty? || reply[:calls].any?

      reply[:text]
    end

    def perform(call)
      result = handle_tool_call(call)
      record_tool_result(call, result)
      log_tool_execution(call, result)
      @history << { role: :tool, id: call[:id], name: call[:name], result: result }
    end

    def handle_tool_call(call)
      if @read_only
        handle_read_only_call(call)
      elsif @full_prompt && call[:name] == "council"
        deliberate(call[:args] || {})
      else
        @tools.call(call[:name], call[:args] || {})
      end
    end

    def handle_read_only_call(call)
      @ledger.record(tool: call[:name], target: "read-only session", ok: false)
      "error: tools disabled in read-only session"
    end

    def record_tool_result(call, result)
      receipt = @ledger.receipts.last
      status = result.start_with?("error:") ? result : "ok"
      @ledger.record(tool: call[:name], target: @provider.label, ok: status == "ok", output: result)
    end

    def log_tool_execution(call, result)
      status = result.start_with?("error:") ? result : "ok"
      @log.out("tool", "#{call[:name]} #{@provider.label} #{status}")
    end
  end
end