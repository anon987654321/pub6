# frozen_string_literal: true

require_relative "production_host"
require_relative "council_report"
require_relative "verdict"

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
end
