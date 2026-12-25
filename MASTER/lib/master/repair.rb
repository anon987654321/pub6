# frozen_string_literal: true

require "json"
require_relative "log"

module Master
  # Turns a ruby_long_method finding into a mechanical extraction plan:
  # blank-line-separated top-level blocks of the body become candidate
  # helpers. The plan is advisory scaffolding for the model pass, which
  # still names helpers properly and proves behavior with suites.
  module RepairPlan
    module_function

    def blocks(source_lines, def_line)
      return [] unless source_lines[def_line - 1]&.match?(/\A\s*def\s/)

      indent = source_lines[def_line - 1][/(\A\s*)/, 1]
      finish = def_line
      finish += 1 while finish < source_lines.size && source_lines[finish].rstrip != "#{indent}end"
      split_blocks(source_lines[def_line...finish], def_line + 1)
    end

    def split_blocks(body, offset)
      blocks = []
      current = []
      body.each_with_index do |line, index|
        if line.strip.empty?
          flush(blocks, current, offset + index - current.size)
          current = []
        else
          current << line
        end
      end
      flush(blocks, current, offset + body.size - current.size)
      blocks
    end

    def flush(blocks, current, start_line)
      return if current.size < 3

      anchor = current.first.strip[/\A(\w+)/, 1] || "body"
      blocks << { name: anchor, first_line: start_line, body_lines: current.size }
    end
  end

  # Speculative repair: a small fast model drafts edits, a large model
  # verifies them. This cuts large-model turns roughly in half because the
  # verifier only needs to accept/reject, not generate from scratch.
  #
  # Usage:
  #   SpeculativeRepair.new(draft: small_provider, verify: large_provider).run(system:, task:, tools:) do |draft_text, draft_calls|
  #     # Apply draft calls, then ask verifier to review
  #   end
  class SpeculativeRepair
    def initialize(draft:, verify:, io: $stdout)
      @draft = draft
      @verify = verify
      @io = io
    end

    # Ask the draft model to generate tool calls for the task. Returns the
    # draft's reply so the caller can apply its calls, then the verifier
    # reviews the applied state.
    def draft(system:, task:, tools:)
      Log.out("speculative", "#{@draft.respond_to?(:label) ? @draft.label : 'draft'}: drafting #{task[0, 80].inspect}", io: @io)
      reply = @draft.chat(system: system, history: [{ role: :user, text: task }], tools: tools)
      Log.out("speculative", "#{@draft.respond_to?(:label) ? @draft.label : 'draft'}: draft text=#{reply[:text][0, 120].inspect} calls=#{reply[:calls].size}", io: @io)
      reply
    end

    # Ask the verify model to accept or reject a proposed patch. Returns
    # true if the verifier approves, false if it rejects.
    def verify(system:, task:, applied_state:, draft_calls:)
      review_task = "REVIEW PROPOSED EDITS\n" \
                    "Task: #{task}\n" \
                    "Proposed calls: #{JSON.generate(draft_calls)}\n" \
                    "Applied state summary: #{applied_state[0, 2000]}\n" \
                    "Reply with exactly: ACCEPT or REJECT followed by a one-line reason."
      Log.out("speculative", "#{@verify.respond_to?(:label) ? @verify.label : 'verify'}: verifying draft #{task[0, 80].inspect}", io: @io)
      reply = @verify.chat(system: system, history: [{ role: :user, text: review_task }], tools: [])
      text = reply[:text].to_s.strip.upcase
      accepted = text.start_with?("ACCEPT")
      Log.out("speculative", "#{@verify.respond_to?(:label) ? @verify.label : 'verify'}: #{accepted ? 'ACCEPTED' : 'REJECTED'} #{text[0, 120].inspect}", io: @io)
      accepted
    end

    # Run speculative repair: draft with small model, verify with large.
    # Yields the draft reply so the caller can apply calls, then asks the
    # verifier to review. Returns true if the verifier accepted.
    def run(system:, task:, tools:)
      draft_reply = draft(system: system, task: task, tools: tools)
      applied_state = yield draft_reply if block_given?
      verify(system: system, task: task,
             applied_state: applied_state.to_s,
             draft_calls: draft_reply[:calls])
    end
  end
end
