# frozen_string_literal: true

require "digest"
require "json"
require "time"
require "yaml"
require_relative "../../trace/log"

module Master
  module Review
    module Council
      # Request/response contract for peer-model turns, and the ledger that
      # measures them. The ledger keeps hashes and outcomes only; raw model text
      # is never persisted as a metric.
      module InterModelContract
        MASTER_ROOT = File.expand_path("../../..", __dir__).freeze
        REPO_ROOT = File.expand_path("../../../..", __dir__).freeze
        LEDGER_RELATIVE_PATH = File.join(".master", "metrics", "inter_model.jsonl").freeze
        MAX_RESPONSE_BYTES = 32_768
        LEDGER_MAX_BYTES = 5 * 1024 * 1024
        RATE_PLACES = 4
        NO_ACTIONABLE_CLAIM = "no actionable issue under charge"
        NO_ACTIONABLE_REPAIR = "none"
        POSITIONS_AGAINST_PRIOR = %w[concur dissent mixed].freeze
        AUTHORITY_BOUNDARIES = {
          "judge" => "Synthesize supplied findings only; do not invent evidence or claim tests passed.",
          "repair" => "Return a schema-valid repair response only; do not edit files or widen scope.",
        }.freeze
        PEER_AUTHORITY = "Return evidence-backed findings only; do not edit files or claim completion."

        class InvalidResponse < StandardError
          attr_reader :violations

          def initialize(violations)
            @violations = Array(violations).map(&:to_s).freeze
            super("inter-model response failed schema validation: #{@violations.join(', ')}")
          end
        end

        module_function

        def config(master_root: MASTER_ROOT)
          YAML.safe_load_file(File.join(master_root, "data", "inter_model.yml"), permitted_classes: [], aliases: false)
        rescue StandardError => e
          raise "inter-model contract unreadable: #{e.class}: #{e.message}"
        end

        def artifact_ref(content)
          "sha256:#{Digest::SHA256.hexdigest(content.to_s)}"
        end

        def outbound_message(role:, task:, success_criteria:, constraints:, artifact:, prior_findings: nil,
                             forbidden: [], budget: nil, master_root: MASTER_ROOT)
          schema = config(master_root:)
          message = {
            "role" => role.to_s,
            "authority_boundary" => authority_boundary(role),
            "task" => task.to_s,
            "success_criteria" => success_criteria.to_s,
            "constraints" => Array(constraints).map(&:to_s).uniq,
            "artifact_ref" => artifact_ref(artifact),
          }
          message["prior_findings"] = Array(prior_findings) if prior_findings && !Array(prior_findings).empty?
          message["budget"] = budget.to_s if budget
          message["forbidden"] = Array(forbidden).map(&:to_s) unless Array(forbidden).empty?
          validate_envelope(message, schema)
          message
        end

        def validate_envelope(message, schema)
          missing = Array(schema.dig("message", "required")).reject { |key| !message[key].to_s.strip.empty? }
          unless missing.empty?
            raise ArgumentError, "invalid outbound envelope: missing #{missing.join(', ')}"
          end
          raise ArgumentError, "invalid outbound envelope: unsupported role" unless
            Array(schema.dig("message", "roles")).include?(message["role"])
          return unless message["constraints"].is_a?(Array) && message["constraints"].empty?

          raise ArgumentError, "invalid outbound envelope: constraints must be a non-empty list"
        end

        def wrap_prompt(prompt, role:, task:, success_criteria:, constraints:, artifact:, prior_findings: nil,
                        forbidden: [], budget: "one response plus one schema-repair retry maximum",
                        master_root: MASTER_ROOT)
          schema = config(master_root:)
          envelope = outbound_message(
            role:, task:, success_criteria:, constraints:, artifact:, prior_findings:,
            forbidden:, budget:, master_root:
          )
          response_shape = {
            "response_required" => schema.dig("response", "required"),
            "positions" => schema.dig("response", "positions"),
            "position_evidence_required" => schema.dig("response", "position_evidence", "required"),
            "finding_required" => schema.dig("finding", "required"),
            "severity_values" => schema.dig("finding", "severity"),
            "additional_properties" => false,
          }

          <<~PROMPT
            #{prompt}

            INTER-MODEL CONTRACT
            REQUEST ENVELOPE (JSON):
            #{JSON.pretty_generate(envelope)}

            RESPONSE CONTRACT (JSON ONLY; no Markdown fence or prose):
            #{JSON.pretty_generate(response_shape)}
            Return exactly one JSON object with position, position_reason, position_evidence,
            and a non-empty findings array. Each finding contains severity, location, evidence,
            claim, and proposed_repair only. Position evidence contains location and evidence.
            Use independent when no prior findings were supplied. If prior findings were supplied,
            choose concur, dissent, or mixed and state the evidence for that position. Vague
            agreement, greeting, thanks, self-description, or shared-team language is not a finding.
            If no actionable issue exists, return exactly one info finding whose claim is
            "#{NO_ACTIONABLE_CLAIM}" and whose proposed_repair is "#{NO_ACTIONABLE_REPAIR}".
          PROMPT
        end

        def validate_response(content, prior_findings: nil, master_root: MASTER_ROOT)
          schema = config(master_root:)
          text = content.to_s
          return invalid("response_too_large") if text.bytesize > MAX_RESPONSE_BYTES

          begin
            data = JSON.parse(text)
          rescue JSON::ParserError
            return invalid("invalid_json")
          end
          return invalid("response_must_be_object") unless data.is_a?(Hash)

          errors = response_errors(data, schema, prior_findings:).uniq
          return { "ok" => false, "errors" => errors } unless errors.empty?

          { "ok" => true, "errors" => [], "data" => data, "feedback" => render_feedback(data) }
        rescue StandardError => e
          raise "inter-model validation failed: #{e.class}: #{e.message}"
        end

        def response_errors(data, schema, prior_findings:)
          response_schema = schema.fetch("response")
          required = Array(response_schema.fetch("required"))
          errors = required.reject { |key| data.key?(key) }.map { |key| "missing_response_field:#{key}" }
          errors << "unexpected_response_field" unless (data.keys - required).empty?
          return errors unless errors.empty?

          position_errors(data, response_schema, prior_findings:) +
            finding_errors(data["findings"], schema.fetch("finding"))
        end

        def position_errors(data, response_schema, prior_findings:)
          position = data["position"]
          errors = []
          errors << "invalid_position" unless Array(response_schema.fetch("positions")).include?(position)
          errors << "empty_position_reason" unless nonblank?(data["position_reason"])
          errors.concat(evidence_errors(data["position_evidence"], response_schema))
          errors.concat(alignment_errors(position, prior_findings))
          errors
        end

        def evidence_errors(position_evidence, response_schema)
          required = Array(response_schema.dig("position_evidence", "required"))
          errors = []
          unless position_evidence.is_a?(Array)
            errors << "position_evidence_must_be_array"
            position_evidence = []
          end
          errors << "position_evidence_missing" if position_evidence.empty?
          return errors unless errors.empty?

          complete = position_evidence.all? do |entry|
            entry.is_a?(Hash) && (required - entry.keys).empty? && (entry.keys - required).empty? &&
              nonblank?(entry["location"]) && nonblank?(entry["evidence"])
          end
          complete ? [] : ["invalid_position_evidence"]
        end

        def alignment_errors(position, prior_findings)
          if Array(prior_findings).any?
            POSITIONS_AGAINST_PRIOR.include?(position) ? [] : ["position_not_explicit_against_prior_findings"]
          else
            position == "independent" ? [] : ["position_must_be_independent_without_prior_findings"]
          end
        end

        def finding_errors(findings, finding_schema)
          return ["findings_must_be_nonempty_array"] unless findings.is_a?(Array) && !findings.empty?

          required = Array(finding_schema.fetch("required"))
          allowed = Array(finding_schema.fetch("severity"))
          findings.flat_map { |finding| one_finding_errors(finding, required:, allowed:) } +
            no_actionable_errors(findings)
        end

        def one_finding_errors(finding, required:, allowed:)
          return ["finding_must_be_object"] unless finding.is_a?(Hash)

          errors = (required - finding.keys).map { |key| "missing_finding_field:#{key}" }
          errors << "unexpected_finding_field" unless (finding.keys - required).empty?
          errors << "invalid_finding_severity" unless allowed.include?(finding["severity"])
          (required - ["severity"]).each do |key|
            errors << "empty_finding_field:#{key}" unless nonblank?(finding[key])
          end
          errors
        end

        def no_actionable_errors(findings)
          claims = findings.select do |finding|
            finding.is_a?(Hash) && finding["claim"] == NO_ACTIONABLE_CLAIM
          end
          return [] if claims.empty?

          single = claims.first
          return [] if findings.size == 1 && single["severity"] == "info" &&
                       single["proposed_repair"] == NO_ACTIONABLE_REPAIR

          ["no_actionable_must_be_single_info_finding"]
        end

        # `spent` is the caller's own wall-clock budget as a predicate. A repair
        # is another model call, and a model call is exactly what that budget
        # governs; once it has elapsed the retry would spend past the deadline
        # the run is being cut on, so the rejection stands unretried. Every
        # council turn runs under the dispatcher's PassClock, so that is the
        # default and a caller with its own budget passes its own predicate.
        def exchange(prompt:, role:, bus: nil, root: REPO_ROOT, master_root: MASTER_ROOT,
                     prior_findings: nil, model: nil, spent: -> { spent_by_pass_budget? })
          state = {
            role:, bus:, root:, master_root:, prior_findings:, model:, spent:,
            started: false, repaired: false, first_valid: false, accepted: false, hashes: [],
          }
          begin
            state[:started] = true
            result = negotiate(prompt, state) { |text, repair| yield(text, repair) }
            result.merge("repair_attempted" => state[:repaired], "first_response_valid" => state[:first_valid])
          ensure
            record_outcome(state) if state[:started]
          end
        end

        def negotiate(prompt, state, &send_turn)
          response = send_turn.call(prompt, false)
          state[:hashes] << Digest::SHA256.hexdigest(response.to_s)
          result = check_response(response, state)
          state[:first_valid] = result["ok"]
          unless result["ok"]
            state[:repaired] = true
            response = repair_turn(prompt, response, result["errors"], state, &send_turn)
            result = check_response(response, state)
          end
          state[:accepted] = result["ok"]
          raise InvalidResponse.new(result["errors"]) unless result["ok"]

          result
        end

        def check_response(response, state)
          validate_response(response, prior_findings: state[:prior_findings], master_root: state[:master_root])
        end

        def repair_turn(prompt, observed, errors, state, &send_turn)
          # The receipt says whether a repair will actually be tried. A rejection
          # reported as retryable after the budget was spent would make a
          # cut-short council look like a stalled one.
          retry_allowed = !state[:spent]&.call
          rejection = rejection_payload(observed:, errors:, master_root: state[:master_root])
          state[:bus]&.publish(
            :inter_model_rejected, role: state[:role].to_s, model: state[:model].to_s,
            violated_rule: rejection["violated_rule"], violations: errors, retry_allowed:
          )
          raise InvalidResponse.new(errors) unless retry_allowed

          response = send_turn.call(repair_prompt(prompt, rejection:, master_root: state[:master_root]), true)
          state[:hashes] << Digest::SHA256.hexdigest(response.to_s)
          response
        end

        def record_outcome(state)
          record_turn(
            root: state[:root], role: state[:role], model: state[:model], outbound_schema_valid: true,
            first_response_valid: state[:first_valid], accepted: state[:accepted],
            repair_attempted: state[:repaired], response_hashes: state[:hashes], bus: state[:bus]
          )
          state[:bus]&.publish(
            :inter_model_turn, role: state[:role].to_s, model: state[:model].to_s,
            first_response_valid: state[:first_valid], accepted: state[:accepted],
            repair_attempted: state[:repaired], response_hashes: state[:hashes]
          )
        end

        def spent_by_pass_budget?
          Master::Review::PassClock.expired?
        rescue StandardError
          false
        end

        def rejection_payload(observed:, errors:, master_root: MASTER_ROOT)
          schema = config(master_root:)
          excerpt = observed.to_s.byteslice(0, schema.dig("rejection", "max_observed_bytes").to_i).to_s.scrub
          {
            "violated_rule" => "INTER_MODEL_CONTRACT.response_schema",
            "observed" => excerpt,
            "observed_sha256" => Digest::SHA256.hexdigest(observed.to_s),
            "validation_errors" => Array(errors),
            "required_shape" => { "response" => schema.fetch("response"), "finding" => schema.fetch("finding") },
            "retry_allowed" => true,
          }
        end

        def repair_prompt(original_prompt, rejection:, master_root: MASTER_ROOT)
          <<~PROMPT
            #{original_prompt}

            STRUCTURED REJECTION (JSON):
            #{JSON.pretty_generate(rejection)}
            Correct the response according to required_shape. Address every validation error.
            Return only one raw JSON object. This is the single permitted repair attempt;
            do not discuss or negotiate the rejection.
          PROMPT
        end

        def record_turn(root: REPO_ROOT, role:, model: nil, outbound_schema_valid:, first_response_valid:,
                        accepted:, repair_attempted:, response_hashes: [], bus: nil)
          record = {
            "at" => Time.now.utc.iso8601(6), "role" => role.to_s,
            "model" => model.to_s.empty? ? nil : model.to_s,
            "outbound_schema_valid" => !!outbound_schema_valid,
            "first_response_valid" => !!first_response_valid,
            "accepted" => !!accepted, "repair_attempted" => !!repair_attempted,
            "response_sha256" => Array(response_hashes).last(2)
          }
          Master::Trace::Log.append_jsonl(
            File.join(root, LEDGER_RELATIVE_PATH),
            record, max_bytes: LEDGER_MAX_BYTES, mode: 0o600, directory_mode: 0o700
          )
          true
        rescue StandardError => e
          bus&.publish(:inter_model_metric_write_failed, error_class: e.class.name)
          false
        end

        def measure(root: REPO_ROOT, master_root: MASTER_ROOT)
          path = File.join(root, LEDGER_RELATIVE_PATH)
          return unmeasured unless File.file?(path)

          records = ledger_records(path)
          return unmeasured if records.empty?

          rates(records, handoff_ceiling(master_root:))
        rescue StandardError => e
          { "status" => "unreadable", "error_class" => e.class.name, "ratchet" => "inconclusive" }
        end

        def measure_line(root: REPO_ROOT, master_root: MASTER_ROOT)
          report = measure(root:, master_root:)
          return "not measured; inter-model ledger has no turns; ratchet baseline pending" if
            report["status"] == "not_measured"
          return "unreadable; inter-model metric is inconclusive" unless report["status"] == "measured"

          "turns=#{report.fetch('turns')} " \
            "handoff_cleanliness=#{format_rate(report.fetch('handoff_cleanliness_rate'))} " \
            "schema_compliance=#{format_rate(report.fetch('schema_compliance_rate'))} " \
            "first_response_schema=#{format_rate(report.fetch('first_response_schema_compliance_rate'))} " \
            "ratchet=#{report.fetch('ratchet')}"
        end

        def ledger_records(path)
          stat = File.lstat(path)
          unless stat.file? && !stat.symlink? && stat.nlink == 1
            raise ArgumentError, "inter-model ledger must be a singly linked regular file"
          end
          raise ArgumentError, "inter-model ledger exceeds #{LEDGER_MAX_BYTES}-byte cap" if stat.size > LEDGER_MAX_BYTES

          Master::Trace::Log.with_private_file(
            path, File::RDONLY, mode: 0o600, label: "inter-model ledger"
          ) do |file|
            Master::Trace::Log.verify_file_identity!(file, path, "inter-model ledger")
            file.each_line.filter_map { |line| JSON.parse(line) unless line.strip.empty? }
          end
        end

        def rates(records, ceiling)
          turns = records.size
          repairs = records.count { |record| record["repair_attempted"] }
          cleanliness = rate(repairs, turns)
          {
            "status" => "measured", "turns" => turns, "repair_turns" => repairs,
            "handoff_cleanliness_rate" => cleanliness,
            "schema_compliance_rate" => rate(records.count { |record| record["outbound_schema_valid"] }, turns),
            "first_response_schema_compliance_rate" =>
              rate(records.count { |record| record["first_response_valid"] }, turns),
            "ratchet_ceiling" => ceiling, "ratchet" => ratchet(cleanliness, ceiling)
          }
        end

        def ratchet(cleanliness, ceiling)
          return "baseline_pending" if ceiling.nil?

          cleanliness <= Float(ceiling) ? "within_ceiling" : "ceiling_exceeded"
        end

        def unmeasured
          {
            "status" => "not_measured", "turns" => 0, "handoff_cleanliness_rate" => nil,
            "schema_compliance_rate" => nil, "first_response_schema_compliance_rate" => nil,
            "ratchet" => "baseline_pending"
          }
        end

        def handoff_ceiling(master_root: MASTER_ROOT)
          config(master_root:).dig("measures", "handoff_cleanliness", "ceiling")
        end

        def authority_boundary(role)
          AUTHORITY_BOUNDARIES.fetch(role.to_s, PEER_AUTHORITY)
        end

        def render_feedback(data)
          evidence = Array(data["position_evidence"]).map do |entry|
            "position evidence #{entry.fetch('location')}: #{entry.fetch('evidence')}"
          end
          findings = Array(data["findings"]).map do |finding|
            "#{finding.fetch('severity').upcase} #{finding.fetch('location')}: #{finding.fetch('claim')}\n" \
              "  evidence: #{finding.fetch('evidence')}\n  proposed repair: #{finding.fetch('proposed_repair')}"
          end
          (["position=#{data.fetch('position')}: #{data.fetch('position_reason')}"] + evidence + findings).join("\n")
        end

        def invalid(error)
          { "ok" => false, "errors" => [error] }
        end

        def nonblank?(value) = value.is_a?(String) && !value.strip.empty?

        def rate(numerator, denominator)
          return if denominator.zero?

          (numerator.to_f / denominator).round(RATE_PLACES)
        end

        def format_rate(value)
          value.nil? ? "not_measured" : "#{(value * 100).round(1)}%"
        end
      end
    end
  end
end
