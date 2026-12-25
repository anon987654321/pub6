# frozen_string_literal: true

require_relative "production_host"
require_relative "council_report"

module Master
  # One kernel owns admission, execution and judgment for a repair mission.
  #
  # Admission: production refusal, route preparation, high-risk scope check,
  # council candidate consensus, model admission.
  # Execution: mission-scoped repair passes through Fix's pipeline.
  # Judgment: council consensus, perception, cross-tree integration.
  #
  # Fix remains the CLI-facing entry point (master fix, fix --dry-run,
  # scope helpers) and keeps every method tests stub or inspect. Kernel is
  # the single owner of the admit→execute→judge pipeline; Fix.execute
  # delegates to Kernel.run. The terminal, browser and voice contracts are
  # preserved through Fix.
  class Kernel
    ScopeError = Class.new(StandardError)
    Paused = Class.new(StandardError)

    # One model route serves the whole invocation. A relay owns its request
    # numbering, so a later tree reuses the admitted transport, never a fresh one.
    class Route
      def initialize(env, provider, explicit)
        @env, @provider, @explicit = env, provider, explicit
      end

      def to_h = { env: @env, provider: @provider, explicit_lead: @explicit }

      def endpoint_label
        label = @provider.respond_to?(:label) ? @provider.label.to_s : ""
        return label unless label.empty?

        spec = @env["MASTER_MODEL"].to_s.strip
        spec.empty? ? nil : spec
      end

      def free_only?(paths)
        paths.include?("--free") || Provider.free_policy?(@env) ||
          (@provider.is_a?(Provider) && Provider.free_gateway_spec?(@provider.label)) ||
          (!@explicit && !@provider && @env["MASTER_AUTO_INSTALL_MODELS"] != "1" &&
           @env["MASTER_LOCAL_MODELS"].to_s.strip.empty?)
      end

      def prepare(journal, io)
        admit_free(io) if journal.state["free_only"] && !@free
        return if !@explicit || @provider

        journal.checkpoint("model preflight")
        @provider = configured_provider(io)
      end

      private

      # A lead that cannot even be built, for want of a key or a known name,
      # leaves the run to the next authorized model.
      def configured_provider(io)
        Provider.from_env(@env)
      rescue Provider::Error => error
        require_relative "model_rotation"
        fallback = ModelRotation.authorized(@env, io: io).first
        raise unless fallback

        Log.out("model", "#{error.message}; continuing with #{fallback.label}", io: io)
        fallback.fallback = [@env["MASTER_MODEL"].to_s, error.message]
        fallback
      end

      def admit_free(io)
        @env = Fix.free_repair_environment(@env, io)
        @provider = nil unless @provider.is_a?(Provider) && @provider.attended_repair?(@env)
        @explicit = !@env["MASTER_MODEL"].to_s.strip.empty?
        @free = true
      end
    end

    class << self
      # Admission → execution → judgment pipeline for one mission.
      # Returns a Verdict result. All mission logic is dispatched to Fix's
      # public methods so existing stubs and inspections keep working.
      def run(paths, root:, state_dir:, env: ENV, provider: nil,
              explicit_lead: !env["MASTER_MODEL"].to_s.strip.empty?,
              io: $stdout, confirm: ->(_) { true }, resume_only: false)
        return Verdict.result("REFUSED", "/fix is prohibited on vm23") if ProductionHost.detected?(env: env)

        if env["MASTER_REPAIR_BATCH"] == "1"
          return Verdict.result("REFUSED", "batch repair cannot safely persist provider configuration; unset MASTER_REPAIR_BATCH to use the normal resumable sequence")
        end

        env = env.to_h
        env["MASTER_YES"] ||= "1"
        env["MASTER_TTS"] ||= "0"

        route = Route.new(env, provider, explicit_lead)
        free_only = route.free_only?(paths)
        paths = paths.reject { |path | path == "--free" }
        return Verdict.result("REFUSED", "resume takes no paths") if resume_only && !paths.empty?

        root = File.realpath(root)
        groups = resume_only ? [[]] : Fix.mission_scopes(root, paths)
        journal = RepairJournal.new(root: root, base: state_dir, command: $PROGRAM_NAME, env: env)

        Fix.execute_sequence(journal, groups, route, root:, env:, io:, confirm:, resume_only:, free_only:)
      rescue RepairPublication::Error => error
        Verdict.result("INCONCLUSIVE", "publication stopped: #{error.message}")
      rescue ScopeError => error
        Verdict.result("REFUSED", error.message)
      rescue Interrupt
        Verdict.result("INCONCLUSIVE", "repair interrupted; checkpoint and preimages retained")
      rescue Provider::Error, RepairJournal::Error, ArgumentError, SystemCallError, IOError => error
        Verdict.result("INCONCLUSIVE", error.message)
      end

      # High-risk scopes touch the constitution, core libraries or the
      # checkout's own tooling. Those repairs need candidate-level council
      # consensus before a model writes any file.
      def high_risk_scope?(paths)
        return false unless paths

        Array(paths).any? do |path|
          Fix::CORE_PATHS.any? { |core| path == core || path.start_with?("#{core}/") || File.fnmatch?(core, path) }
        end
      end

      # Candidate-level council consensus for the most recent recorded council
      # receipt. Two affirmative votes and no veto per candidate; abstention is
      # not consent. Returns false when no reviewable receipt exists.
      def council_consensus_ok?(ledger, io:)
        CouncilReport.council_consensus_ok?(ledger, io: io)
      end

      # Judgment: council consensus for the given ledger.
      def judge(ledger, io:)
        council_consensus_ok?(ledger, io: io)
      end
    end
  end

  # Turns a reply plus observed receipts into a status. The model proposes a
  # status; receipts decide whether PASS stands.
  module Verdict
    STATUS_LINE = /^[ \t]*status:[ \t]*(PASS|FAIL|INCONCLUSIVE|REFUSED)[ \t]*\r?$/i
    HYPOTHETICAL = /\b(would|could|might|should|will|shall|plan|intend|expect|hope|probably|likely|perhaps|maybe)\b/i
    UNVERIFIED = "no passing check ran after the last change"

    module_function

    def judge(reply, ledger, scope:)
      claimed = claimed_status(reply)
      return result("INCONCLUSIVE", "reply requires exactly one final status line", reply) unless claimed
      return result(claimed, "reported by the model", reply) if %w[FAIL REFUSED].include?(claimed)

      gaps = evidence_gaps(reply)
      return result("INCONCLUSIVE", "declared evidence gaps: #{gaps.join('; ')}", reply) if gaps.any?
      return result(claimed, "reported by the model", reply) unless claimed == "PASS"

      gap = ledger.integration_gap
      return result("INCONCLUSIVE", "SEAMLESS_INTEGRATION: #{gap}", reply) if gap

      check = ledger.verification
      if ledger.writes.any? && check.nil?
        return result("INCONCLUSIVE", "changed #{ledger.written_paths.join(', ')}; #{UNVERIFIED}", reply, cause: :verification_pending)
      end

      observed = ledger.receipts.select(&:observation?)
      return result("INCONCLUSIVE", "PASS reported without a successful observation", reply) if observed.empty?

      assess_claim(reply, ledger, check, observed)
    end

    # The repair engine supplies observations and lazy review instruments.
    # Per-pass critique reviews writes inside the loop; the closing gates
    # still spend on perception or council only after the cheap deterministic
    # floors, and recorded critique objections stay visible on those floors.
    def repair(changed:, verified:, remaining:, outcomes:, stop_reason:, architecture:, unadmitted:, evidence:, perception:, council:, critique: nil)
      objection = critique&.call
      suffix = objection ? "; pass critique raised: #{objection}" : ""
      worst = outcomes.map(&:status).find { |status| %w[REFUSED FAIL].include?(status) }
      return result(worst, "the model reported #{worst}#{suffix}") if worst
      return result("FAIL", "#{remaining.findings.size} findings remain#{suffix}") if remaining.findings.any?
      return result("INCONCLUSIVE", stop_reason) if stop_reason
      return result("INCONCLUSIVE", "#{changed.size} files changed; no passing test run#{suffix}", cause: :verification_failed) unless verified
      return result("INCONCLUSIVE", "#{remaining.skipped.size} files not scanned") if remaining.skipped.any?
      return result("INCONCLUSIVE", "unadmitted paths: #{unadmitted.join(', ')}") if unadmitted.any?

      dangling = Array(architecture[:missing_local_dependencies]).select { |_, target| evidence.removed_paths.include?(target) }
      if dangling.any?
        return result("INCONCLUSIVE", "removed source still has literal callers: #{dangling.map { |from, to| "#{from} -> #{to}" }.join(', ')}")
      end
      gap = evidence.integration_gap
      return result("INCONCLUSIVE", "SEAMLESS_INTEGRATION: #{gap}") if gap

      surfaces = perception.call
      return result("INCONCLUSIVE", "rendered or listening evidence unavailable for #{surfaces.join(', ')}", cause: :perception_pending) if surfaces.any?

      open = outcomes.find { |outcome| outcome.status == "INCONCLUSIVE" && !closing_test_resolves?(outcome, verified) }
      return result("INCONCLUSIVE", "a repair pass ended INCONCLUSIVE: #{open.reason}") if open

      council_gap = council.call
      return result("INCONCLUSIVE", council_gap, cause: :council_review) if council_gap

      summary = changed.empty? ? "no findings, nothing changed" : "#{changed.size} files changed; checks passed"
      result("PASS", "#{summary}; scoped checks only, not proof of every law")
    end

    # A model can identify a missing observation, not manufacture its proof.
    # Keep all declared gaps; even malformed declarations block acceptance.
    def claimed_status(reply)
      text = reply.to_s
      statuses = text.scan(STATUS_LINE).flatten
      return unless statuses.size == 1 && text.rstrip.lines.last&.match?(STATUS_LINE)

      statuses.first.upcase
    end

    def evidence_gaps(reply)
      reply.to_s.each_line.filter_map do |line|
        next unless line.match?(/\A[ \t]*evidence-gap:/i)

        detail = line.sub(/\A[ \t]*evidence-gap:[ \t]*/i, "").strip
        detail.empty? ? "unspecified evidence gap" : detail
      end
    end

    def closing_test_resolves?(outcome, verified)
      verified && outcome.status == "INCONCLUSIVE" && outcome.cause == :verification_pending
    end

    def assess_claim(reply, ledger, check, observed)
      evidence_id = (check || observed.last).id
      if (word = closing(reply)[HYPOTHETICAL])
        return result("FAIL", "ANTI_SIMULATION: hypothetical language in a completion claim: #{word}", reply)
      end
      return result("FAIL", "TRUTHFUL_STATUS: claim cites no evidence", reply) unless evidence_id
      unless observed.any? { |receipt| receipt.id == evidence_id }
        return result("FAIL", "TRUTHFUL_STATUS: claim cites unknown evidence #{evidence_id}", reply)
      end

      review = ledger.writes.any? ? "; model contextual review recorded, not independent proof" : ""
      review += "; syntax only, behavior unverified" if check&.verification == "syntax"
      result("PASS", "supported by #{evidence_id} (#{ledger.receipts.size} receipts)#{review}", reply)
    end

    # The paragraph that states the outcome: the last one before the status line.
    def closing(reply)
      body = reply.to_s.sub(STATUS_LINE, "")
      body.split(/\n\s*\n/).map(&:strip).reject(&:empty?).last.to_s
    end

    def result(status, reason, reply = "", cause: nil) = Result.new(status: status, reason: reason, reply: reply, cause: cause)
  end
end
