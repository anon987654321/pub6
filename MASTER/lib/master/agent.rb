# frozen_string_literal: true

require "json"

module Master
  # The loop: ask the model, perform each proposed tool call, record a
  # receipt for it, repeat until the model answers without a call.
  class Agent
    DEFAULT_MAX_STEPS = 40
    FIX_MAX_STEPS = 24
    FINAL = "The tool budget is exhausted. Do not call tools. Answer with a closing " \
            "paragraph and the status line now, based on the receipts you already have."
    SPECIALISTS = ["software architect", "design and accessibility critic", "reliability and domain critic"].freeze
    PROPOSALS_PER_ROLE = 4
    PROPOSALS = SPECIALISTS.size * PROPOSALS_PER_ROLE
    COUNCIL = Tools.spec("council", "Generate #{PROPOSALS} distinct proposals in isolated specialist conversations and conduct two reciprocal critique rounds. Read-only; the calling agent selects the final repair.", [:task], task: "Complete scoped problem, constraints, source evidence and alternatives to consider").freeze

    attr_reader :ledger

    def initialize(provider:, tools:, ledger:, constitution: Constitution.load, log: Log,
                   full_prompt: false, max_steps: DEFAULT_MAX_STEPS, read_only: false, council: nil)
      @provider = provider
      @council = council || SPECIALISTS.to_h { |role| [role, provider] }
      raise ArgumentError, "council roles must match specialist roles" unless @council.keys.sort == SPECIALISTS.sort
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
      @max_steps.times do
        reply = @provider.chat(system: system_prompt, history: @history, tools: available_tools)
        @history << { role: :assistant, text: reply[:text], calls: reply[:calls] }
        return Verdict.judge(reply[:text], @ledger.since(first_receipt), scope: scope) if reply[:calls].empty?

        reply[:calls].each { |call| perform(call) }
      end
      conclude(scope, first_receipt)
    rescue Provider::Error => e
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    end

    private

    def system_prompt = @constitution.system_prompt(full: @full_prompt)

    def available_tools
      return [] if @read_only

      @full_prompt ? Tools::SPECS + [COUNCIL] : Tools::SPECS
    end

    # A tool budget must end in a decision, not a silent step-limit result.
    def conclude(scope, first_receipt)
      reply = @provider.chat(system: system_prompt, history: @history + [{ role: :user, text: FINAL }], tools: [])
      @history << { role: :assistant, text: reply[:text], calls: [] }
      Verdict.judge(reply[:text], @ledger.since(first_receipt), scope: scope)
    end

    # Each role has its own history and configured model. Labels identify
    # configured endpoints, not proof of independent weights or rendered evidence.
    def deliberate(args)
      task = args.fetch("task")
      proposals = council_proposals(task)
      rounds = council_critiques(task, proposals)
      models = @council.transform_values(&:label)
      result = JSON.generate(model: @provider.label, specialists: models, distinct_models: models.values.uniq.size,
                             proposals: proposals, critiques: rounds)
      @ledger.record(tool: "council", target: @provider.label, ok: true, output: result)
      result
    rescue KeyError, JSON::ParserError, Provider::Error => e
      @ledger.record(tool: "council", target: @provider.label, ok: false)
      "error: council incomplete: #{e.message}"
    end

    def council_proposals(task)
      proposals = SPECIALISTS.to_h { |role| [role, proposal_set(role, task)] }
      distinct = proposals.values.flatten.map { |idea| idea.downcase.gsub(/\s+/, " ").strip }.uniq
      raise Provider::Error, "council did not return #{PROPOSALS} distinct proposals" unless distinct.size == PROPOSALS

      proposals
    end

    def proposal_set(role, task)
      request = "#{task}\nReturn only a JSON array of #{PROPOSALS_PER_ROLE} distinct repair proposal " \
                "strings. No prose and no status line."
      ideas = JSON.parse(council_reply(role, request))
      return ideas if ideas.is_a?(Array) && ideas.size == PROPOSALS_PER_ROLE &&
                      ideas.all? { |idea| idea.is_a?(String) && !idea.strip.empty? }

      raise Provider::Error, "#{role} did not return #{PROPOSALS_PER_ROLE} proposals"
    end

    def council_critiques(task, proposals)
      rounds = []
      2.times do |round|
        evidence = JSON.generate(proposals: proposals, prior_critiques: rounds)
        rounds << SPECIALISTS.to_h do |role|
          [role, council_reply(role, "#{task}\nRound #{round + 1}. Challenge other specialists; identify regressions, tradeoffs, complementary ideas and evidence gaps.\n#{evidence}")]
        end
      end
      rounds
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
      result = if @read_only
                 @ledger.record(tool: call[:name], target: "read-only session", ok: false)
                 "error: tools disabled in read-only session"
               elsif @full_prompt && call[:name] == "council"
                 deliberate(call[:args] || {})
               else
                 @tools.call(call[:name], call[:args] || {})
               end
      receipt = @ledger.receipts.last
      # A failed tool keeps its cause on the line; a successful one states PASS.
      @log.out("tool", "#{call[:name]} #{receipt&.target} #{result.start_with?('error:') ? result : 'PASS'}")
      @history << { role: :tool, id: call[:id], name: call[:name], result: result }
    end
  end
end
