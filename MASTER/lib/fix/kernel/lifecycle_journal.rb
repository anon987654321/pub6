# frozen_string_literal: true

require "fileutils"
require "digest"
require "json"
require "set"
require "securerandom"
require "socket"
require "time"
require_relative "../../io/atomic_write"
require_relative "../../boot/paths"
require_relative "../../trace/mutation_observer"
require_relative "../outcome_policy"
# The re-opened parts of this class, one responsibility each; every path is
# listed in data/autoload.yml under autoload.reopens_a_constant_defined_elsewhere.

module Master
  module Fix
    class Kernel
      # Durable lifecycle journal for /fix runs.
      #
      # The journal is deliberately metadata-only. It never tries to reconstruct
      # files from JSON; Git, Checkpoint and the write journal remain the sources
      # of truth for content. Its job is to make interruption visible and let the
      # next run resume from a known completed pass instead of pretending the
      # previous run finished. This file holds the core run lifecycle and the
      # shared surface; the lifecycle_journal/ parts carry plan and pass
      # mutations, report persistence and verification, artifact safety, state
      # persistence and legacy migration.
      class LifecycleJournal
        public

        # Every dimension a plan generation is bound by; a change in any of
        # them invalidates persisted convergence rather than resuming it.
        PLAN_PROVENANCE_DIMENSIONS = %w[
          scope_digest source_digest law_digest law_source_digest authority_digest
          toolchain_digest exclusion_digest adapter_digest identity_digest
        ].freeze

        # Bind immutable evidence provenance to the existing durable run. A
        # source, scope, Law, authority, toolchain or adapter change invalidates
        # persisted convergence rather than resuming an old clean streak.
        def bind_plan(run_id, plan)
          manifest = plan.respond_to?(:to_h) ? plan.to_h : plan
          raise ArgumentError, "fix plan manifest must be a hash" unless manifest.is_a?(Hash)

          receipt = nil
          update(run_id) do |run|
            raise "transition_missing: plan binding requires active run #{run_id}" unless run["state"] == "active"

            previous = run["plan"]
            changed = bind_plan_changed_dimensions(run, previous, manifest)
            receipt = bind_plan_apply!(run, manifest, previous, changed)
          end || raise("transition_missing: plan binding has no run #{run_id}")
          emit(
            "fix:plan_bound",
            run_id:,
            plan_digest: manifest["digest"],
            source_digest: manifest["source_digest"],
            scope_digest: manifest["scope_digest"],
            generation: receipt && receipt[:generation],
            convergence_invalidated: receipt && receipt[:invalidated],
            changed_dimensions: receipt && receipt[:dimensions],
          )
          receipt
        end

        def pass_start(run_id, pass, transaction_id:)
          update(run_id) do |run|
            raise "transition_missing: pass #{pass} cannot start in #{run["state"]} run #{run_id}" unless run["state"] == "active"
            raise "transition_missing: pass #{pass} has no transaction ID for #{run_id}" if transaction_id.to_s.strip.empty?

            run["passes"] << {
              "pass" => pass.to_i,
              "state" => "active",
              "transaction_id" => transaction_id.to_s,
              "started_at" => Time.now.utc.iso8601,
            }
          end || raise("transition_missing: pass #{pass} has no run #{run_id}")
        end

        def phase_start(run_id, name)
          update(run_id) do |run|
            raise "transition_missing: #{name} cannot start in #{run["state"]} run #{run_id}" unless run["state"] == "active"
            if run.dig("phase", "state") == "active"
              raise "transition_missing: #{name} cannot start before #{run.dig("phase", "name")} finishes for #{run_id}"
            end

            run["phase"] = { "name" => name.to_s, "state" => "active", "started_at" => Time.now.utc.iso8601 }
          end || raise("transition_missing: #{name} has no run #{run_id}")
        end

        def phase_finish(run_id, name)
          update(run_id) do |run|
            phase = run["phase"]
            unless run["state"] == "active" && phase.is_a?(Hash) && phase["name"] == name.to_s && phase["state"] == "active"
              raise "transition_missing: #{name} has no active phase for #{run_id}"
            end

            phase["state"] = "done"
            phase["finished_at"] = Time.now.utc.iso8601
            run["last_completed_phase"] = phase.dup
          end || raise("transition_missing: #{name} has no run #{run_id}")
        end

        def save_convergence_state(run_id, checkpoint, pass_state: nil)
          raise ArgumentError, "convergence checkpoint must be a hash" unless checkpoint.is_a?(Hash)
          raise ArgumentError, "pass state must be a hash" if !pass_state.nil? && !pass_state.is_a?(Hash)

          update(run_id) do |run|
            raise "transition_missing: convergence checkpoint requires active run #{run_id}" unless run["state"] == "active"

            run["convergence_state"] = checkpoint
            run["pass_state"] = pass_state if pass_state
          end || raise("transition_missing: convergence checkpoint has no run #{run_id}")
        end

        def pass_finish(run_id, pass, status:, message: nil)
          update(run_id) do |run|
            entry = Array(run["passes"]).reverse.find { |row| row["pass"].to_i == pass.to_i }
            unless run["state"] == "active" && entry && %w[active delivery_failed].include?(entry["state"])
              raise "transition_missing: pass #{pass} has no active or pending-delivery receipt for #{run_id}"
            end

            entry["state"] = status.to_s
            entry["message"] = message.to_s[0, 400] unless message.nil?
            entry["finished_at"] = Time.now.utc.iso8601
          end || raise("transition_missing: pass #{pass} has no run #{run_id}")
        end

        def terminal(run_id, state, message: nil, evidence: nil)
          terminal_state = OutcomePolicy.normalize_state(state)
          unless terminal_state
            raise ArgumentError, "unknown /fix terminal state: #{state.inspect}"
          end

          update(run_id) do |run|
            interrupt_active_phase!(run)
            run["state"] = terminal_state.to_s
            run["message"] = message.to_s[0, 400] unless message.nil?
            run["evidence"] = evidence if evidence.is_a?(Hash)
            run["finished_at"] = Time.now.utc.iso8601
          end
        end

        def crash(run_id, error)
          update(run_id) do |run|
            interrupt_active_phase!(run)
            run["state"] = "crashed"
            run["error"] = error.to_s[0, 800]
            run["finished_at"] = Time.now.utc.iso8601
          end
        end

        # Closes the newest resumable run as interrupted, so the next /fix starts fresh instead of
        # resuming it. A run left delivery_failed with its recovery manifest gone could not be
        # resumed or replaced, and clearing it meant editing this file by hand. A run whose
        # process is alive is refused. Returns the closed run's id, or nil when none was open.
        def abandon!(reason:)
          with_lock do
            journal = load
            stranded = journal["runs"].reverse.find { |row| RESUMABLE_STATES.include?(row["state"].to_s) }
            next unless stranded
            pid = stranded["pid"]
            raise "fix run #{stranded['id']} is still running as pid #{pid}" if process_alive?(pid)

            close_abandoned!(stranded, reason)
            persist(journal, run_id: stranded["id"])
            stranded["id"]
          end
        end

        private

        def interrupt_active_phase!(run)
          phase = run["phase"]
          return unless phase.is_a?(Hash) && phase["state"] == "active"

          phase["state"] = "interrupted"
          phase["finished_at"] = Time.now.utc.iso8601
          run["last_interrupted_phase"] = phase.dup
        end

        def update(run_id)
          with_lock do
            data = load
            run = data["runs"].find { |row| row["id"] == run_id }
            return unless run

            yield run
            persist(data, run_id:)
          end
        end

        def bind_plan_changed_dimensions(run, previous, manifest)
          return PLAN_PROVENANCE_DIMENSIONS.select { |key| previous[key] != manifest[key] } if previous.is_a?(Hash)
          return ["missing_prior_plan"] if run.key?("convergence_state") || run.key?("pass_state")

          []
        end

        def bind_plan_invalidate!(run, previous, manifest, changed)
          run.delete("convergence_state")
          run.delete("pass_state")
          run["convergence_invalidated"] = {
            "at" => Time.now.utc.iso8601,
            "dimensions" => changed,
            "previous_source_digest" => previous.is_a?(Hash) ? previous["source_digest"] : nil,
            "current_source_digest" => manifest["source_digest"],
          }
        end

        def bind_plan_apply!(run, manifest, previous, changed)
          invalidated = changed.any?
          bind_plan_invalidate!(run, previous, manifest, changed) if invalidated

          plans = Array(run["plan_generations"])
          generation = if previous.nil? || invalidated
                         bind_plan_record_generation!(run, plans, manifest)
                       else
                         (plans.map { |row| row["generation"].to_i }.max || 0).to_i
                       end

          run["plan"] = manifest
          { invalidated:, dimensions: changed, generation:, plan: manifest }
        end

        def bind_plan_record_generation!(run, plans, manifest)
          generation = (plans.map { |row| row["generation"].to_i }.max || -1).to_i + 1
          plans << {
            "generation" => generation,
            "digest" => manifest["digest"],
            "scope_digest" => manifest["scope_digest"],
            "source_digest" => manifest["source_digest"],
            "law_digest" => manifest["law_digest"],
            "created_at" => manifest["created_at"],
          }
          run["plan_generations"] = plans.last(8)
          generation
        end

        public

        # Persist the full Law × stream × surface ledger as an independent audit
        # artifact. The artifact write, journal receipt and reclamation share the
        # journal lock: cleanup cannot mistake an in-flight publication for an orphan.
        def persist_assessment_report(run_id, target:, report:)
          id = run_id.to_s
          raise ArgumentError, "invalid fix run id" unless id.match?(/\A[a-f0-9]{20}\z/)
          raise ArgumentError, "assessment report must be a hash" unless report.is_a?(Hash)

          with_lock { persist_assessment_report_locked!(id, target, report) }
        end

        # Re-check a saved receipt whenever a later tool needs to rely on it.
        # Status takes a shared lock on the existing journal and never prepares state.
        def verify_assessment_report(run_id, read_only: false)
          lock = read_only ? method(:with_read_lock) : method(:with_lock)
          lock.call { verify_locked_assessment_report(run_id.to_s) }
        rescue JSON::ParserError => e
          { "status" => "invalid_json", "message" => e.message.to_s[0, 180] }
        rescue StandardError => e
          { "status" => "verification_failed", "error_class" => e.class.name, "message" => e.message.to_s[0, 180] }
        end

        # Keep evidence storage aligned with the bounded run journal. A stale caller's
        # keep_ids may preserve extra files, but can never make it delete a newly indexed report.
        def prune_assessment_reports!(keep_ids:)
          with_lock do
            data = load
            retained = Array(keep_ids).map(&:to_s) |
                       Array(data["runs"]).last(MAX_RUNS).map { |entry| entry["id"].to_s }
            prune_assessment_reports_locked!(retained.to_set)
          end
        rescue StandardError => e
          emit("fix:assessment_prune_failed", error_class: e.class.name, message: e.message.to_s[0, 160])
          nil
        end

        private

        def persist_assessment_report_locked!(id, target, report)
          data = load
          run = assessment_report_run!(data, id)
          stored = write_assessment_artifact!(id, target, report)
          receipt = assessment_report_receipt(id, report, stored)
          run["assessment_receipt"] = receipt
          persist(data, run_id: id)
          emit(
            "fix:assessment_receipt_persisted",
            run_id: id, path: receipt["path"], sha256: receipt["sha256"],
            cells: receipt["cells"], readings: receipt["readings"], status: receipt["matrix_status"],
            quality_status: receipt["quality_status"], compliance_status: receipt["compliance_status"]
          )
          prune_assessment_reports_locked!(Array(data["runs"]).last(MAX_RUNS).map { |entry| entry["id"] }.to_set)
          receipt
        end

        def assessment_report_run!(data, id)
          run = Array(data["runs"]).find { |entry| entry["id"] == id }
          raise "fix run disappeared before assessment report was written" unless run

          run
        end

        def write_assessment_artifact!(id, target, report)
          assessment_dir = File.join(@state_root, ASSESSMENT_DIR)
          prepare_artifact_directory!(assessment_dir)
          path = File.join(assessment_dir, "#{id}.json")
          refuse_unsafe_artifact_slot!(path, label: "assessment report")
          payload = JSON.pretty_generate(assessment_envelope(id, target, report)) + "\n"
          write_atomic(path, payload, mode: 0o600)
          digest = verify_written_assessment_artifact!(path, payload)
          { path:, payload:, digest: }
        end

        def assessment_envelope(id, target, report)
          {
            "schema_version" => 1,
            "run_id" => id,
            "target" => relative(target),
            "created_at" => Time.now.utc.iso8601,
            "report" => json_safe_value(report),
          }
        end

        def verify_written_assessment_artifact!(path, payload)
          stored_payload = read_private_artifact(path, label: "assessment report")
          digest = Digest::SHA256.hexdigest(payload)
          raise "assessment artifact read-back mismatch" unless stored_payload == payload
          raise "assessment artifact checksum mismatch after write" unless Digest::SHA256.hexdigest(stored_payload) == digest

          digest
        end

        def assessment_report_receipt(_id, report, stored)
          ledger = report[:ledger] || report["ledger"]
          summary = ledger && (ledger[:summary] || ledger["summary"])
          cells = ledger && (ledger[:cells] || ledger["cells"])
          receipt = assessment_report_receipt_base(stored, report, cells)
          assessment_report_provenance_keys(receipt, report)
          receipt["expected_cells"] = summary[:expected_cells] || summary["expected_cells"] if summary
          receipt["generation"] = summary[:generation] || summary["generation"] if summary
          receipt
        end

        def assessment_report_receipt_base(stored, report, cells)
          {
            "status" => "persisted",
            "readback_verified" => true,
            "path" => state_relative(stored[:path]),
            "sha256" => stored[:digest],
            "bytes" => stored[:payload].bytesize,
            "matrix_status" => (report[:status] || report["status"]).to_s,
            "quality_status" => assessment_report_quality_status(report, :overall_status),
            "compliance_status" => assessment_report_quality_status(report, :compliance_status),
            "cells" => Array(cells).size,
            "readings" => Array(cells).sum { |cell| Array(cell[:readings] || cell["readings"]).size },
          }
        end

        def assessment_report_quality_status(report, key)
          quality = report[:quality_contract] || report["quality_contract"] || {}
          (quality[key] || quality[key.to_s]).to_s
        end

        def assessment_report_provenance_keys(receipt, report)
          %w[plan_digest identity_digest scope_digest source_digest law_digest law_source_digest authority_digest toolchain_digest exclusion_digest adapter_digest].each do |key|
            value = report[key.to_sym] || report[key]
            receipt[key] = json_safe_value(value) unless value.nil?
          end
        end

        def verify_locked_assessment_report(id)
          context, failure = assessment_report_receipt_context(id)
          return failure if failure

          artifact, failure = assessment_report_payload(context)
          return failure if failure

          document = JSON.parse(artifact[:payload])
          report, failure = assessment_report_identity(document, context)
          return failure if failure

          failure = assessment_report_provenance_failure(report, context)
          return failure if failure

          assessment_report_verified_summary(report, context, artifact)
        end

        def assessment_report_receipt_context(id)
          return [nil, { "status" => "invalid_run_id" }] unless id.match?(/\A[a-f0-9]{20}\z/)

          assessment_dir = File.join(@state_root, ASSESSMENT_DIR)
          return [nil, { "status" => "journal_directory_symlink" }] if File.symlink?(@state_root)
          return [nil, { "status" => "assessment_directory_symlink" }] if File.symlink?(assessment_dir)

          run = read_journal.fetch("runs").last(MAX_RUNS).find { |entry| entry["id"] == id }
          return [nil, { "status" => "run_not_found" }] unless run

          receipt = run["assessment_receipt"]
          return [nil, { "status" => "receipt_missing" }] unless receipt.is_a?(Hash)

          expected_path = File.join(assessment_dir, "#{id}.json")
          relative_path = state_relative(expected_path)
          return [nil, { "status" => "receipt_path_mismatch" }] unless receipt["path"] == relative_path

          [{ id:, run:, receipt:, expected_path:, relative_path: }, nil]
        end

        def assessment_report_payload(context)
          begin
            payload = read_private_artifact(context[:expected_path], label: "assessment report")
          rescue ArtifactReadError => error
            return [nil, { "status" => error.status }.merge(error.details)]
          end
          actual_digest = Digest::SHA256.hexdigest(payload)
          unless actual_digest == context[:receipt]["sha256"]
            return [nil, {
              "status" => "checksum_mismatch",
              "expected_sha256" => context[:receipt]["sha256"],
              "actual_sha256" => actual_digest,
            }]
          end
          [{ payload:, actual_digest: }, nil]
        end

        def assessment_report_identity(document, context)
          unless document["schema_version"].to_i == 1 && document["run_id"] == context[:id]
            return [nil, { "status" => "artifact_identity_mismatch" }]
          end
          return [nil, { "status" => "artifact_target_mismatch" }] unless
            document["target"].to_s == context[:run]["target"].to_s

          report = document["report"]
          return [nil, { "status" => "artifact_report_missing" }] unless report.is_a?(Hash)

          [report, nil]
        end

        def assessment_report_provenance_failure(report, context)
          failure = assessment_report_receipt_provenance_failure(report, context[:receipt])
          return failure if failure

          assessment_report_plan_provenance_failure(context[:receipt], context[:run]["plan"])
        end

        def assessment_report_receipt_provenance_failure(report, receipt)
          matrix_validation = validate_assessment_matrix_report(report)
          return matrix_validation if matrix_validation
          return { "status" => "artifact_status_mismatch" } unless
            report["status"].to_s == receipt["matrix_status"].to_s

          dimensions = %w[plan_digest identity_digest scope_digest source_digest law_digest law_source_digest authority_digest toolchain_digest exclusion_digest adapter_digest]
          dimensions.each do |key|
            expected = receipt[key]
            actual = report[key]
            next if expected.nil? && actual.nil?
            return { "status" => "provenance_mismatch", "dimension" => key } unless expected == actual
          end
          nil
        end

        def assessment_report_plan_provenance_failure(receipt, plan)
          if plan.is_a?(Hash)
            failure = assessment_report_journal_plan_mismatch(receipt, plan)
            return failure if failure
          elsif receipt["matrix_status"].to_s == "complete"
            return { "status" => "journal_plan_missing" }
          end
          assessment_report_complete_receipt_dimensions(receipt)
        end

        def assessment_report_journal_plan_mismatch(receipt, plan)
          journal_dimensions = {
            "plan_digest" => plan["digest"],
            "identity_digest" => plan["identity_digest"],
            "scope_digest" => plan["scope_digest"],
            "source_digest" => plan["source_digest"],
            "law_digest" => plan["law_digest"],
            "law_source_digest" => plan["law_source_digest"],
            "authority_digest" => plan["authority_digest"],
            "toolchain_digest" => plan["toolchain_digest"],
            "exclusion_digest" => plan["exclusion_digest"],
            "adapter_digest" => plan["adapter_digest"],
          }
          journal_dimensions.each do |key, expected|
            next if expected.nil?
            return { "status" => "journal_plan_mismatch", "dimension" => key } unless receipt[key] == expected
          end
          nil
        end

        def assessment_report_complete_receipt_dimensions(receipt)
          return unless receipt["matrix_status"].to_s == "complete"

          dimensions = %w[plan_digest identity_digest scope_digest source_digest law_digest law_source_digest authority_digest toolchain_digest exclusion_digest adapter_digest]
          missing = dimensions.select { |key| receipt[key].to_s.empty? }
          { "status" => "receipt_provenance_incomplete", "dimensions" => missing } unless missing.empty?
        end

        def assessment_report_verified_summary(report, context, artifact)
          ledger = report["ledger"].is_a?(Hash) ? report["ledger"] : {}
          matrix_summary = ledger["summary"].is_a?(Hash) ? ledger["summary"] : {}
          cells = Array(ledger["cells"])
          surface_report = report["surface_coverage"].is_a?(Hash) ? report["surface_coverage"] : {}
          surface_rows = surface_report["surfaces"].is_a?(Hash) ? surface_report["surfaces"] : {}
          {
            "status" => "verified",
            "path" => context[:relative_path],
            "sha256" => artifact[:actual_digest],
            "bytes" => artifact[:payload].bytesize,
            "matrix_status" => context[:receipt]["matrix_status"],
            "matrix_summary" => assessment_report_matrix_summary(matrix_summary),
            "surface_coverage" => assessment_report_surface_summary(surface_report, surface_rows),
            "blockers" => assessment_report_blockers(cells),
          }
        end

        def assessment_report_matrix_summary(summary)
          {
            "laws" => summary["laws"].to_i,
            "expected_cells" => summary["expected_cells"].to_i,
            "recorded_cells" => summary["recorded_cells"].to_i,
            "pending_cells" => summary["unassessed_cells"].to_i,
            "inconclusive_cells" => summary["inconclusive_cells"].to_i,
            "finding_cells" => summary["finding_cells"].to_i,
          }
        end

        def assessment_report_surface_summary(surface_report, surface_rows)
          {
            "status" => surface_report["complete"] == true ? "complete" : "incomplete",
            "digest" => surface_report["digest"],
            "measured" => surface_rows.count { |_name, row| %w[assessed_clean not_applicable].include?(row["status"].to_s) },
            "expected" => surface_rows.size,
            "blockers" => assessment_report_surface_blockers(surface_rows),
            "surfaces" => surface_rows,
          }
        end

        def assessment_report_blockers(cells)
          cells.filter_map do |cell|
            next unless cell.is_a?(Hash)
            next unless %w[pending inconclusive violation_found opportunity_found].include?(cell["status"].to_s)

            latest = Array(cell["readings"]).last
            {
              "law" => cell["law"].to_s,
              "stream" => cell["stream"].to_s,
              "surface" => cell["surface"].to_s,
              "status" => cell["status"].to_s,
              "reason" => (latest.is_a?(Hash) ? latest["reason"] : nil).to_s.gsub(/\s+/, " ").strip[0, 180],
            }
          end.first(5)
        end

        def assessment_report_surface_blockers(surface_rows)
          surface_rows.filter_map do |name, row|
            next unless row.is_a?(Hash)
            next if %w[assessed_clean not_applicable].include?(row["status"].to_s)

            { "surface" => name, "status" => row["status"].to_s, "reason" => row["reason"].to_s[0, 180] }
          end.first(8)
        end

        def prune_assessment_reports_locked!(retained)
          directory = File.join(@state_root, ASSESSMENT_DIR)
          return 0 if File.symlink?(@state_root) || File.symlink?(directory) || !File.directory?(directory)

          removed = 0
          Dir.children(directory).each do |name|
            match = name.match(/\A([a-f0-9]{20})\.json\z/)
            next unless match && !retained.include?(match[1])

            path = File.join(directory, name)
            stat = File.lstat(path)
            next unless stat.file? && !stat.symlink? && stat.nlink == 1

            File.delete(path)
            removed += 1
          rescue SystemCallError => e
            emit("fix:assessment_prune_entry_failed", path: name, error: e.message.to_s[0, 160])
          end
          emit("fix:assessment_reports_pruned", removed:) if removed.positive?
          removed
        end

        public

        # Persist every stage of the architecture tournament, including its complete accepted
        # candidate population. Keep publication, receipt indexing and pruning under
        # one lock so an unindexed in-flight revision cannot be reclaimed.
        def persist_architecture_report(run_id, target:, report:, provenance:)
          id = run_id.to_s
          raise ArgumentError, "invalid fix run id" unless id.match?(/\A[a-f0-9]{20}\z/)
          raise ArgumentError, "architecture report must be a hash" unless report.is_a?(Hash)
          raise ArgumentError, "architecture provenance must be a hash" unless provenance.is_a?(Hash)

          with_lock { persist_architecture_report_locked!(id, target, report, provenance) }
        end

        # The tournament may be resumed only from an indexed artifact whose path, permissions,
        # checksum, target, schema and provenance digest all still agree. The journal lock
        # keeps the indexed receipt and its file stable for the complete verification.
        def verify_architecture_report(run_id)
          with_lock { verify_architecture_report_locked!(run_id.to_s) }
        rescue JSON::ParserError => e
          { "status" => "invalid_json", "message" => e.message.to_s[0, 180] }
        rescue StandardError => e
          { "status" => "verification_failed", "error_class" => e.class.name, "message" => e.message.to_s[0, 180] }
        end

        # Retain only the latest indexed artifact for each retained run. Pruning
        # shares the run-journal lock with publication, receipt indexing and verification.
        def prune_architecture_reports!
          with_lock { prune_architecture_reports_locked!(load) }
        rescue StandardError => e
          emit("fix:architecture_prune_failed", error_class: e.class.name, message: e.message.to_s[0, 160])
          nil
        end

        private

        def persist_architecture_report_locked!(id, target, report, provenance)
          data = load
          run = architecture_report_run!(data, id)
          stored = write_architecture_artifact!(id, target, report, provenance)
          receipt = architecture_report_receipt(stored)
          run["architecture_receipt"] = receipt
          persist(data, run_id: id)
          emit("fix:architecture_receipt_persisted",
               run_id: id, path: receipt["path"], sha256: receipt["sha256"],
               status: receipt["report_status"], targets: receipt["target_count"],
               accepted_candidates: receipt["accepted_candidates"])
          prune_architecture_reports_locked!(data)
          receipt
        end

        def architecture_report_run!(data, id)
          run = Array(data["runs"]).find { |entry| entry["id"] == id }
          raise "fix run disappeared before architecture report was written" unless run

          run
        end

        def write_architecture_artifact!(id, target, report, provenance)
          directory = File.join(@state_root, ARCHITECTURE_DIR)
          prepare_artifact_directory!(directory)

          safe_provenance = json_safe_value(provenance)
          provenance_digest = Digest::SHA256.hexdigest(JSON.generate(safe_provenance.sort.to_h))
          revision = SecureRandom.hex(6)
          name = "#{id}-#{provenance_digest[0, 12]}-#{revision}.json"
          path = File.join(directory, name)
          refuse_unsafe_artifact_slot!(path, label: "architecture report")
          envelope, payload = architecture_envelope_payload(id, target, report, safe_provenance)
          @lifecycle_observer.mutate(operation: "persist_architecture_report",
                                     item_count: Array(envelope.dig("report", "targets")).size) do
            write_atomic(path, payload, mode: 0o600)
          end
          digest = verify_written_architecture_artifact!(path, payload)
          { path:, envelope:, payload:, digest:, provenance_digest: }
        end

        def architecture_envelope_payload(id, target, report, safe_provenance)
          envelope = {
            "schema_version" => 1,
            "run_id" => id,
            "target" => relative(target),
            "created_at" => Time.now.utc.iso8601,
            "provenance" => safe_provenance,
            "report" => json_safe_value(report),
          }
          [envelope, JSON.pretty_generate(envelope) + "\n"]
        end

        def verify_written_architecture_artifact!(path, payload)
          stored_payload = read_private_artifact(path, label: "architecture report")
          digest = Digest::SHA256.hexdigest(payload)
          raise "architecture report read-back mismatch" unless stored_payload == payload
          raise "architecture report checksum mismatch after write" unless Digest::SHA256.hexdigest(stored_payload) == digest
          file_mode = File.stat(path).mode & 0o777
          raise "architecture report permissions are not private" unless (file_mode & 0o077).zero?

          digest
        end

        def architecture_report_receipt(stored)
          targets = Array(stored[:envelope].dig("report", "targets"))
          {
            "status" => "persisted",
            "readback_verified" => true,
            "path" => state_relative(stored[:path]),
            "sha256" => stored[:digest],
            "bytes" => stored[:payload].bytesize,
            "target" => stored[:envelope]["target"],
            "report_status" => stored[:envelope].dig("report", "status").to_s,
            "target_count" => targets.size,
            "accepted_candidates" => targets.sum { |row| row.is_a?(Hash) ? row["accepted"].to_i : 0 },
            "provenance_digest" => stored[:provenance_digest][0, 12],
            "updated_at" => Time.now.utc.iso8601,
          }
        end

        def verify_architecture_report_locked!(id)
          return { "status" => "invalid_run_id" } unless id.match?(/\A[a-f0-9]{20}\z/)

          directory = File.join(@state_root, ARCHITECTURE_DIR)
          return { "status" => "journal_directory_symlink" } if File.symlink?(@state_root)
          return { "status" => "architecture_directory_symlink" } if File.symlink?(directory)

          run = history(limit: MAX_RUNS).find { |entry| entry["id"] == id }
          return { "status" => "run_not_found" } unless run
          receipt = run["architecture_receipt"]
          return { "status" => "receipt_missing" } unless receipt.is_a?(Hash)

          expected_path, match, failure = architecture_receipt_slot(id, directory, receipt)
          return failure if failure

          verify_architecture_payload!(id, receipt, run, expected_path, match)
        end

        def architecture_receipt_slot(id, directory, receipt)
          relative_path = receipt["path"].to_s
          name = File.basename(relative_path)
          match = name.match(/\A#{Regexp.escape(id)}-([a-f0-9]{12})-([a-f0-9]{12})\.json\z/)
          return [nil, nil, { "status" => "receipt_path_mismatch" }] unless match
          expected_path = File.join(directory, name)
          return [nil, nil, { "status" => "receipt_path_mismatch" }] unless state_relative(expected_path) == relative_path

          [expected_path, match, nil]
        end

        def verify_architecture_payload!(id, receipt, run, expected_path, match)
          payload, failure = architecture_artifact_payload(expected_path)
          return failure if failure

          actual_digest = Digest::SHA256.hexdigest(payload)
          return { "status" => "checksum_mismatch" } unless actual_digest == receipt["sha256"]

          envelope = JSON.parse(payload)
          failure = architecture_envelope_failure(id, receipt, run, envelope, match)
          return failure if failure

          { "status" => "verified", "path" => receipt["path"].to_s, "sha256" => actual_digest,
            "target" => envelope["target"], "provenance" => envelope["provenance"], "report" => envelope["report"] }
        end

        def architecture_artifact_payload(expected_path)
          payload = read_private_artifact(expected_path, label: "architecture report")
          [payload, nil]
        rescue ArtifactReadError => error
          [nil, { "status" => error.status }.merge(error.details)]
        end

        def architecture_envelope_failure(id, receipt, run, envelope, match)
          return { "status" => "schema_unsupported" } unless envelope["schema_version"].to_i == 1
          return { "status" => "artifact_run_mismatch" } unless envelope["run_id"] == id
          return { "status" => "target_mismatch" } unless envelope["target"] == run["target"]

          provenance = envelope["provenance"]
          return { "status" => "provenance_malformed" } unless provenance.is_a?(Hash)
          fingerprint = Digest::SHA256.hexdigest(JSON.generate(provenance.sort.to_h))
          return { "status" => "provenance_digest_mismatch" } unless fingerprint[0, 12] == match[1]
          return { "status" => "receipt_provenance_mismatch" } unless receipt["provenance_digest"] == match[1]

          report = envelope["report"]
          return { "status" => "report_malformed" } unless report.is_a?(Hash)
          return { "status" => "report_status_mismatch" } unless report["status"].to_s == receipt["report_status"].to_s
          return { "status" => "report_target_mismatch" } unless Array(report["targets"]).all? do |row|
            row.is_a?(Hash) && !row["tree"].to_s.empty?
          end

          nil
        end

        def prune_architecture_reports_locked!(data)
          directory = File.join(@state_root, ARCHITECTURE_DIR)
          return 0 if File.symlink?(@state_root) || File.symlink?(directory) || !File.directory?(directory)

          retained_paths = Array(data["runs"]).last(MAX_RUNS).filter_map do |run|
            receipt = run["architecture_receipt"]
            receipt["path"].to_s if receipt.is_a?(Hash)
          end.to_set
          removed = 0
          Dir.children(directory).each do |name|
            next unless name.match?(/\A[a-f0-9]{20}-[a-f0-9]{12}-[a-f0-9]{12}\.json\z/)

            path = File.join(directory, name)
            next if retained_paths.include?(state_relative(path))

            stat = File.lstat(path)
            next unless stat.file? && !stat.symlink? && stat.nlink == 1

            File.delete(path)
            removed += 1
          rescue SystemCallError => e
            emit("fix:architecture_prune_entry_failed", path: name, error: e.message.to_s[0, 160])
          end
          emit("fix:architecture_reports_pruned", removed:) if removed.positive?
          removed
        end

        public

        private

        def validate_assessment_matrix_report(report)
          return { "status" => "matrix_report_schema_unsupported" } unless report["schema_version"].to_i == 3

          status = report["status"].to_s
          return { "status" => "matrix_status_unknown" } unless %w[complete incomplete not_measured].include?(status)
          surface_failure = validate_surface_coverage_report(report, required: status == "complete")
          return surface_failure if surface_failure

          validate_assessment_matrix_ledger(report, status)
        rescue ArgumentError, TypeError, NoMethodError
          { "status" => "matrix_report_value_invalid" }
        end

        def validate_assessment_matrix_ledger(report, status)
          ledger = report["ledger"]
          unless ledger.is_a?(Hash)
            return { "status" => "matrix_ledger_missing" } if status == "complete"

            return
          end
          return { "status" => "matrix_ledger_schema_unsupported" } unless ledger["schema_version"].to_i == 2

          context, failure = assessment_matrix_context(ledger)
          return failure if failure

          keys, failure = assessment_matrix_cell_keys(context)
          return failure if failure

          counts, failure = assessment_matrix_cell_states(report, context, keys)
          return failure if failure

          validate_assessment_matrix_summary(report, status, context, counts)
        end

        def assessment_matrix_context(ledger)
          summary = ledger["summary"]
          cells = ledger["cells"]
          streams = Array(ledger["streams"]).map(&:to_s)
          surfaces = Array(ledger["surfaces"]).map(&:to_s)
          law_ids = ledger["laws"]
          unless summary.is_a?(Hash) && cells.is_a?(Array) && streams.any? && surfaces.any? && law_ids.is_a?(Array)
            return [nil, { "status" => "matrix_ledger_malformed" }]
          end
          return [nil, { "status" => "matrix_duplicate_axes" }] unless streams.uniq == streams && surfaces.uniq == surfaces
          unless law_ids.all? { |law| law.is_a?(String) && !law.strip.empty? } && law_ids.uniq == law_ids
            return [nil, { "status" => "matrix_law_population_invalid" }]
          end

          dimensions, failure = assessment_matrix_dimensions(summary, law_ids, streams, surfaces, cells)
          return [nil, failure] if failure

          [{
            summary:, cells:, streams:, surfaces:, law_ids:,
            allowed_readings: %w[assessed_clean violation_found opportunity_found not_applicable inconclusive],
            **dimensions,
          }, nil]
        end

        def assessment_matrix_dimensions(summary, law_ids, streams, surfaces, cells)
          required_clean_passes = Integer(summary["clean_passes_required"])
          generation = Integer(summary["generation"])
          last_mutation = Integer(summary["last_mutation_iteration"])
          laws = Integer(summary["laws"])
          expected_cells = Integer(summary["expected_cells"])
          return [nil, { "status" => "matrix_dimensions_invalid" }] unless required_clean_passes.positive? && laws.positive?
          return [nil, { "status" => "matrix_law_population_mismatch" }] unless law_ids.size == laws
          unless expected_cells == laws * streams.size * surfaces.size && cells.size == expected_cells
            return [nil, { "status" => "matrix_cell_count_mismatch" }]
          end

          [{ required_clean_passes:, generation:, last_mutation:, laws:, expected_cells: }, nil]
        end

        def assessment_matrix_cell_keys(context)
          keys = context[:cells].map do |cell|
            return [nil, { "status" => "matrix_cell_malformed" }] unless cell.is_a?(Hash)

            law = cell["law"].to_s
            stream = cell["stream"].to_s
            surface = cell["surface"].to_s
            if [law, stream, surface].any?(&:empty?)
              return [nil, { "status" => "matrix_cell_identity_missing" }]
            end
            unless context[:streams].include?(stream) && context[:surfaces].include?(surface)
              return [nil, { "status" => "matrix_cell_out_of_domain" }]
            end

            [law, stream, surface]
          end
          return [nil, { "status" => "matrix_duplicate_cells" }] unless keys.uniq.size == keys.size
          return [nil, { "status" => "matrix_law_count_mismatch" }] unless keys.map(&:first).uniq.size == context[:laws]

          expected = context[:law_ids].product(context[:streams], context[:surfaces]).to_set
          return [nil, { "status" => "matrix_cartesian_product_mismatch" }] unless keys.to_set == expected

          [keys, nil]
        end

        def assessment_matrix_cell_states(report, context, keys)
          totals = {
            recorded_cells: 0, unassessed_cells: 0, inconclusive_cells: 0,
            finding_cells: 0, complete: true, clean: true,
          }
          context[:cells].each_with_index do |cell, index|
            state, failure = assessment_matrix_cell_state(report, cell, keys[index], context)
            return [nil, failure] if failure

            %i[recorded_cells unassessed_cells inconclusive_cells finding_cells].each do |key|
              totals[key] += state[key]
            end
            totals[:complete] &&= state[:complete]
            totals[:clean] &&= state[:clean]
          end
          [totals, nil]
        end

        def assessment_matrix_cell_state(report, cell, key, context)
          reading_state, failure = assessment_matrix_cell_readings(cell, key, context)
          return [nil, failure] if failure

          readings = reading_state[:readings]
          return [{ recorded_cells: 0, unassessed_cells: 1, inconclusive_cells: 0,
                    finding_cells: 0, complete: false, clean: false }, nil] if readings.empty?

          failure = validate_assessment_matrix_reading_history(report, readings, key, context)
          return [nil, failure] if failure

          streak = assessment_matrix_clean_streak(readings, context)
          return [nil, { "status" => "matrix_clean_streak_mismatch", "cell" => key }] unless
            Integer(cell["clean_streak"]) == streak

          [assessment_matrix_cell_verdict(reading_state, streak, context), nil]
        end

        def assessment_matrix_cell_readings(cell, key, context)
          readings = cell["readings"]
          return [nil, { "status" => "matrix_readings_malformed", "cell" => key }] unless readings.is_a?(Array)

          cell_status = cell["status"].to_s
          unless (context[:allowed_readings] + ["pending"]).include?(cell_status)
            return [nil, { "status" => "matrix_cell_status_unknown", "cell" => key }]
          end
          if readings.empty?
            return [nil, { "status" => "matrix_pending_has_readings", "cell" => key }] unless cell_status == "pending"

            return [{ status: cell_status, readings:, latest: nil }, nil]
          end

          latest = readings.last
          unless latest.is_a?(Hash) && latest["status"].to_s == cell_status
            return [nil, { "status" => "matrix_latest_reading_mismatch", "cell" => key }]
          end
          [{ status: cell_status, readings:, latest: }, nil]
        end

        def validate_assessment_matrix_reading_history(report, readings, key, context)
          previous_iteration = 0
          previous_generation = 0
          readings.each do |reading|
            failure, iteration, generation = assessment_matrix_reading_failure(
              report, reading, key, context, previous_iteration, previous_generation
            )
            return failure if failure

            previous_iteration = iteration
            previous_generation = generation
          end
          nil
        end

        def assessment_matrix_reading_failure(report, reading, key, context, previous_iteration, previous_generation)
          return [{ "status" => "matrix_reading_malformed", "cell" => key }, nil, nil] unless reading.is_a?(Hash)

          iteration = Integer(reading["iteration"])
          generation = Integer(reading["generation"])
          reading_status = reading["status"].to_s
          failure = assessment_matrix_reading_order_failure(
            key, iteration, generation, reading_status, context, previous_iteration, previous_generation
          )
          return [failure, nil, nil] if failure

          failure = assessment_matrix_opportunity_receipt_failure(report, reading, key, reading_status)
          return [failure, nil, nil] if failure

          failure = assessment_matrix_reading_content_failure(reading, key, reading_status)
          return [failure, nil, nil] if failure

          [nil, iteration, generation]
        end

        def assessment_matrix_reading_order_failure(key, iteration, generation, status, context, previous_iteration, previous_generation)
          return if iteration.positive? && iteration > previous_iteration && generation >= previous_generation &&
                    generation <= context[:generation] && context[:allowed_readings].include?(status)

          { "status" => "matrix_reading_order_invalid", "cell" => key }
        end

        def assessment_matrix_opportunity_receipt_failure(report, reading, key, status)
          required = key == %w[CONVERGENCE_OPPORTUNITY lexical_opportunities whole_file] &&
                     %w[assessed_clean opportunity_found].include?(status)
          return unless required

          failure = validate_opportunity_reading(report, reading)
          failure&.merge("cell" => key)
        end

        def assessment_matrix_reading_content_failure(reading, key, status)
          evidence = Array(reading["evidence"])
          findings = Array(reading["findings"])
          reason = reading["reason"].to_s.strip
          return { "status" => "matrix_clean_without_evidence", "cell" => key } if status == "assessed_clean" && evidence.empty?
          return { "status" => "matrix_reason_missing", "cell" => key } if %w[not_applicable inconclusive].include?(status) && reason.empty?
          if %w[violation_found opportunity_found].include?(status) && evidence.empty? && findings.empty?
            { "status" => "matrix_finding_without_evidence", "cell" => key }
          end
        end

        def assessment_matrix_clean_streak(readings, context)
          readings.reverse.take_while do |reading|
            reading["status"] == "assessed_clean" &&
              reading["generation"].to_i == context[:generation] &&
              reading["iteration"].to_i > context[:last_mutation]
          end.size
        end

        def assessment_matrix_cell_verdict(reading_state, streak, context)
          status = reading_state[:status]
          state = {
            recorded_cells: 1, unassessed_cells: 0, inconclusive_cells: 0,
            finding_cells: 0,
          }
          state[:inconclusive_cells] = 1 if status == "inconclusive"
          state[:finding_cells] = 1 if %w[violation_found opportunity_found].include?(status)
          state.merge(assessment_matrix_cell_completion(status, reading_state[:latest], streak, context))
        end

        def assessment_matrix_cell_completion(status, latest, streak, context)
          complete = true
          clean = true
          case status
          when "inconclusive", "violation_found", "opportunity_found"
            clean = false
          when "not_applicable"
            complete = false unless latest["generation"].to_i == context[:generation] &&
                                    !latest["reason"].to_s.strip.empty?
            clean = false unless complete
          when "assessed_clean"
            complete = false unless streak >= context[:required_clean_passes] &&
                                    latest["generation"].to_i == context[:generation] &&
                                    latest["iteration"].to_i > context[:last_mutation]
            clean = false unless complete
          else
            complete = false
            clean = false
          end
          { complete:, clean: }
        end

        def validate_assessment_matrix_summary(report, status, context, counts)
          counts.slice(:recorded_cells, :unassessed_cells, :inconclusive_cells, :finding_cells).each do |key, actual|
            return { "status" => "matrix_summary_count_mismatch", "field" => key.to_s } unless
              Integer(context[:summary][key.to_s]) == actual
          end
          failure = validate_assessment_matrix_stream_summary(context)
          return failure if failure

          complete = counts[:complete] && assessment_matrix_cells_complete?(context)
          clean = counts[:clean] && complete && context[:cells].all? do |cell|
            %w[assessed_clean not_applicable].include?(cell["status"])
          end
          unless context[:summary]["complete"] == complete && context[:summary]["clean"] == clean
            return { "status" => "matrix_summary_truth_mismatch" }
          end
          surface_coverage = report["surface_coverage"]
          surface_complete = surface_coverage.is_a?(Hash) && surface_coverage["complete"] == true
          unless (status == "complete") == (clean && surface_complete)
            return { "status" => "matrix_status_claim_mismatch" }
          end
          nil
        end

        def validate_assessment_matrix_stream_summary(context)
          stream_summary = context[:summary]["streams"]
          return { "status" => "matrix_stream_summary_missing" } unless stream_summary.is_a?(Hash)
          return { "status" => "matrix_stream_population_mismatch" } unless stream_summary.keys.sort == context[:streams].sort

          context[:streams].each do |stream|
            rows = context[:cells].select { |cell| cell["stream"] == stream }
            stream_row = stream_summary[stream]
            return { "status" => "matrix_stream_summary_malformed", "stream" => stream } unless stream_row.is_a?(Hash)
            return { "status" => "matrix_stream_cell_count_mismatch", "stream" => stream } unless
              Integer(stream_row["cells"]) == rows.size
            states = stream_row["states"]
            return { "status" => "matrix_stream_states_missing", "stream" => stream } unless states.is_a?(Hash)
            (context[:allowed_readings] + ["pending"]).each do |state|
              actual = rows.count { |cell| cell["status"] == state }
              return { "status" => "matrix_stream_state_count_mismatch", "stream" => stream, "state" => state } unless
                Integer(states[state]) == actual
            end
          end
          nil
        end

        def assessment_matrix_cells_complete?(context)
          context[:cells].all? do |cell|
            (cell["status"] == "not_applicable" &&
              cell["readings"].last&.fetch("generation", nil).to_i == context[:generation]) ||
              (cell["status"] == "assessed_clean" &&
                cell["clean_streak"].to_i >= context[:required_clean_passes])
          end
        end

        public

        # Surfaces a complete assessment must measure, and the states each
        # surface's evidence receipt may claim.
        SURFACE_COVERAGE_SURFACES = %w[
          repository_tree directories file_names paths cross_file media_assets compiled_assets
          rendered_ui interactive_behavior tests runtime deployment
        ].freeze
        SURFACE_EVIDENCE_STATES = %w[assessed_clean not_applicable violation_found inconclusive].freeze

        private

        def validate_surface_coverage_report(report, required:)
          surface = report["surface_coverage"]
          return { "status" => "surface_coverage_missing" } if required && !surface.is_a?(Hash)
          return unless surface.is_a?(Hash)

          failure = surface_coverage_header_failure(report, surface)
          return failure if failure

          rows = surface["surfaces"]
          details = surface["details"]
          failure = surface_coverage_population_failure(rows, details)
          return failure if failure

          failure = surface_coverage_rows_failure(rows, details)
          return failure if failure

          surface_coverage_snapshot_failure(surface, rows, details)
        rescue ArgumentError, TypeError, NoMethodError
          { "status" => "surface_coverage_malformed" }
        end

        def surface_coverage_header_failure(report, surface)
          return { "status" => "surface_coverage_schema_unsupported" } unless surface["schema_version"].to_i == 1
          return { "status" => "surface_coverage_target_mismatch" } unless surface["target_absolute"].to_s == report["target"].to_s
          %w[plan_digest source_digest].each do |key|
            return { "status" => "surface_coverage_provenance_mismatch", "dimension" => key } unless surface[key] == report[key]
          end

          nil
        end

        def surface_coverage_population_failure(rows, details)
          return { "status" => "surface_coverage_population_mismatch" } unless
            rows.is_a?(Hash) && details.is_a?(Hash) &&
            rows.keys.sort == SURFACE_COVERAGE_SURFACES.sort &&
            details.keys.sort == SURFACE_COVERAGE_SURFACES.sort

          nil
        end

        def surface_coverage_rows_failure(rows, details)
          details.each do |name, receipt|
            row = rows[name]
            return { "status" => "surface_coverage_row_malformed", "surface" => name } unless row.is_a?(Hash) && receipt.is_a?(Hash)
            status = receipt["status"].to_s
            return { "status" => "surface_coverage_state_unknown", "surface" => name } unless SURFACE_EVIDENCE_STATES.include?(status)
            evidence = receipt["evidence"] || {}
            return { "status" => "surface_coverage_evidence_malformed", "surface" => name } unless evidence.is_a?(Hash)
            evidence_sha = Digest::SHA256.hexdigest(JSON.generate(evidence))
            return { "status" => "surface_coverage_evidence_digest_mismatch", "surface" => name } unless evidence_sha == receipt["evidence_sha256"]
            %w[status reason evidence_sha256 counts].each do |key|
              expected = receipt[key]
              actual = row[key]
              next if expected.nil? && actual.nil?
              return { "status" => "surface_coverage_summary_mismatch", "surface" => name, "field" => key } unless expected == actual
            end
          end

          nil
        end

        def surface_coverage_snapshot_failure(surface, rows, details)
          inventory = surface["inventory"]
          source_manifest = surface["source_manifest"]
          snapshot_stable = surface_coverage_snapshot_stable?(inventory, source_manifest)
          return { "status" => "surface_coverage_snapshot_incomplete" } if !snapshot_stable && surface["complete"] == true

          calculated_complete = snapshot_stable && details.values.all? do |receipt|
            %w[assessed_clean not_applicable].include?(receipt["status"].to_s)
          end
          return { "status" => "surface_coverage_truth_mismatch" } unless surface["complete"] == calculated_complete

          surface_coverage_digest_failure(surface, inventory, rows)
        end

        def surface_coverage_snapshot_stable?(inventory, source_manifest)
          inventory.is_a?(Hash) && source_manifest.is_a?(Hash) &&
            inventory["status"] == "captured" && inventory["truncated"] == false &&
            source_manifest["status"] == "captured" && source_manifest["verified_after_assessment"] == true &&
            source_manifest["digest"] == source_manifest["digest_after_assessment"]
        end

        def surface_coverage_digest_failure(surface, inventory, rows)
          expected_digest = Digest::SHA256.hexdigest(JSON.generate(
            "schema_version" => surface["schema_version"],
            "target" => surface["target"],
            "plan_digest" => surface["plan_digest"],
            "source_digest" => surface["source_digest"],
            "inventory_digest" => inventory.is_a?(Hash) ? inventory["digest"] : nil,
            "surface_rows" => rows.sort.map { |name, row| [name, row["status"], row["evidence_sha256"]] },
          ))
          return { "status" => "surface_coverage_digest_mismatch" } unless surface["digest"] == expected_digest

          nil
        end

        # Validate the opportunity pass's nested scope receipt before accepting
        # any clean or positive finding from the aggregate heuristic adapter.
        def validate_opportunity_reading(report, reading)
          receipt, failure = opportunity_reading_receipt(reading)
          return failure if failure

          failure = opportunity_receipt_provenance_failure(report, receipt)
          return failure if failure

          inventory, dependencies, source_rows, failure = opportunity_receipt_manifests(receipt)
          return failure if failure

          failure = opportunity_inventory_failure(inventory)
          return failure if failure

          failure = opportunity_dependencies_failure(dependencies)
          return failure if failure

          failure = opportunity_checksum_failure(receipt, inventory, dependencies)
          return failure if failure

          failure = opportunity_sources_failure(source_rows, dependencies)
          return failure if failure

          opportunity_digest_failure(receipt, source_rows)
        rescue ArgumentError, TypeError, NoMethodError
          { "status" => "opportunity_receipt_malformed" }
        end

        def opportunity_reading_receipt(reading)
          candidates = Array(reading["evidence"]).select { |entry| entry.is_a?(Hash) }
          receipt = candidates.find do |entry|
            entry["schema_version"].to_i == 1 &&
              entry["status"].to_s == "complete"
          end
          return [nil, { "status" => "opportunity_receipt_missing" }] unless receipt

          [receipt, nil]
        end

        def opportunity_receipt_provenance_failure(report, receipt)
          return { "status" => "opportunity_receipt_provenance_mismatch" } unless
            receipt["plan_digest"] == report["plan_digest"] &&
            receipt["source_digest"] == report["source_digest"] &&
            receipt["scope_digest"] == report["scope_digest"] &&
            receipt["target"] == report["target"] &&
            receipt["source_hashes_verified"] == true &&
            receipt["snapshot_sha256"].to_s.match?(/\A[a-f0-9]{64}\z/) &&
            receipt["snapshot_sha256"] == receipt["snapshot_after_sha256"]

          nil
        end

        def opportunity_receipt_manifests(receipt)
          inventory = receipt["inventory"]
          dependencies = receipt["dependencies"]
          source_rows = receipt["source_rows"]
          unless inventory.is_a?(Array) && dependencies.is_a?(Array) && source_rows.is_a?(Array)
            return [nil, nil, nil, { "status" => "opportunity_receipt_manifest_missing" }]
          end
          unless Integer(receipt["inventory_count"]) == inventory.size &&
                 Integer(receipt["dependency_count"]) == dependencies.size &&
                 Integer(receipt["eligible_files"]) == source_rows.size
            return [nil, nil, nil, { "status" => "opportunity_receipt_count_mismatch" }]
          end

          [inventory, dependencies, source_rows, nil]
        end

        def opportunity_inventory_failure(inventory)
          inventory_valid = inventory.all? do |row|
            row.is_a?(Array) && row.size == 2 &&
              row.all? { |value| value.is_a?(String) } &&
              %w[file directory symlink other].include?(row[1])
          end
          return { "status" => "opportunity_inventory_malformed" } unless inventory_valid
          return { "status" => "opportunity_inventory_duplicate" } unless inventory.uniq.size == inventory.size

          nil
        end

        def opportunity_dependencies_failure(dependencies)
          dependencies_valid = dependencies.all? do |row|
            row.is_a?(Hash) && row["path"].is_a?(String) &&
              row["sha256"].to_s.match?(/\A[a-f0-9]{64}\z/) &&
              Integer(row["bytes"]) >= 0
          end
          return { "status" => "opportunity_dependencies_malformed" } unless dependencies_valid
          dependency_paths = dependencies.map { |row| row["path"] }
          return { "status" => "opportunity_dependency_duplicate" } unless dependency_paths.uniq.size == dependency_paths.size

          nil
        end

        def opportunity_checksum_failure(receipt, inventory, dependencies)
          inventory_digest = Digest::SHA256.hexdigest(JSON.generate(inventory))
          return { "status" => "opportunity_inventory_checksum_mismatch" } unless inventory_digest == receipt["inventory_sha256"]
          dependency_digest = Digest::SHA256.hexdigest(JSON.generate(dependencies))
          return { "status" => "opportunity_dependency_checksum_mismatch" } unless dependency_digest == receipt["dependency_sha256"]
          snapshot_digest = Digest::SHA256.hexdigest(JSON.generate([inventory_digest, dependency_digest]))
          return { "status" => "opportunity_snapshot_checksum_mismatch" } unless snapshot_digest == receipt["snapshot_sha256"]

          nil
        end

        def opportunity_sources_failure(source_rows, dependencies)
          dependencies_by_path = dependencies.to_h { |row| [row["path"], row] }
          sources_valid = source_rows.all? do |row|
            next false unless row.is_a?(Hash) && row["path"].is_a?(String)
            next false unless row["expected_sha256"].to_s.match?(/\A[a-f0-9]{64}\z/)
            next false unless row["expected_sha256"] == row["actual_sha256"]
            next false unless Integer(row["expected_bytes"]) >= 0
            next false unless row["expected_bytes"] == row["actual_bytes"]

            dependency = dependencies_by_path[row["path"]]
            dependency && dependency["sha256"] == row["actual_sha256"] &&
              dependency["bytes"] == row["actual_bytes"]
          end
          return { "status" => "opportunity_source_hash_mismatch" } unless sources_valid

          nil
        end

        def opportunity_digest_failure(receipt, source_rows)
          source_paths = source_rows.map { |row| row["path"] }
          unless source_paths.uniq.size == source_paths.size &&
                 source_paths == source_paths.sort &&
                 Digest::SHA256.hexdigest(JSON.generate(source_paths)) == receipt["scope_digest"]
            return { "status" => "opportunity_scope_digest_mismatch" }
          end
          source_manifest = source_rows.map do |row|
            [row["path"], row["expected_sha256"], Integer(row["expected_bytes"])]
          end
          unless Digest::SHA256.hexdigest(JSON.generate(source_manifest)) == receipt["source_digest"]
            return { "status" => "opportunity_source_digest_mismatch" }
          end

          nil
        end

        public

        private

        def prepare_artifact_directory!(directory)
          root = File.expand_path(@state_root)
          full_directory = File.expand_path(directory)
          expected_prefix = "#{root}#{File::SEPARATOR}"
          unless full_directory.start_with?(expected_prefix)
            raise IOError, "artifact directory escapes persistent fix state"
          end

          ensure_state_directory!
          FileUtils.mkdir_p(full_directory, mode: 0o700)
          directory_stat = File.lstat(full_directory)
          unless directory_stat.directory? && !directory_stat.symlink?
            raise IOError, "artifact path is not a real directory"
          end
          File.chmod(0o700, full_directory) unless (directory_stat.mode & 0o7777) == 0o700
          final_stat = File.lstat(full_directory)
          raise IOError, "artifact directory permissions are not private" unless
            final_stat.directory? && !final_stat.symlink? && (final_stat.mode & 0o077).zero?
          full_directory
        rescue SystemCallError => error
          raise IOError, "cannot prepare artifact directory safely: #{error.class}: #{error.message}"
        end

        def refuse_unsafe_artifact_slot!(path, label:)
          parent = File.dirname(File.expand_path(path))
          unless parent == File.expand_path(File.join(@state_root, ASSESSMENT_DIR)) ||
                 parent == File.expand_path(File.join(@state_root, ARCHITECTURE_DIR))
            raise IOError, "#{label} path is outside its dedicated artifact directory"
          end

          return unless File.exist?(path) || File.symlink?(path)

          stat = File.lstat(path)
          unless stat.file? && !stat.symlink? && stat.nlink == 1
            raise IOError, "refusing symlinked, hard-linked or non-regular #{label}"
          end
        rescue SystemCallError => error
          raise IOError, "cannot inspect #{label} path safely: #{error.class}: #{error.message}"
        end

        def read_private_artifact(path, label:)
          root = File.expand_path(@state_root)
          expanded = File.expand_path(path)
          root_prefix = "#{root}#{File::SEPARATOR}"
          unless expanded.start_with?(root_prefix)
            raise ArtifactReadError.new("artifact_path_unsafe", "#{label} escapes persistent fix state")
          end

          verify_artifact_root!(root, label)
          verify_artifact_parents!(root, expanded, label)
          verify_artifact_entry!(expanded, label)
          read_stable_artifact(expanded, label)
        rescue ArtifactReadError
          raise
        rescue SystemCallError => error
          raise ArtifactReadError.new("artifact_read_failed",
                                      "#{label} cannot be read safely: #{error.class}: #{error.message}")
        end

        def verify_artifact_root!(root, label)
          root_stat = File.lstat(root)
          unless root_stat.directory? && !root_stat.symlink?
            raise ArtifactReadError.new("artifact_directory_unsafe", "#{label} state root is not a real directory")
          end
          return unless (root_stat.mode & 0o022).positive?

          raise ArtifactReadError.new("artifact_directory_unsafe", "#{label} state root is group/world writable")
        end

        def verify_artifact_parents!(root, expanded, label)
          relative_parent = File.dirname(expanded).delete_prefix(root + File::SEPARATOR)
          cursor = root
          relative_parent.split(File::SEPARATOR).each do |component|
            cursor = File.join(cursor, component)
            stat = File.lstat(cursor)
            unless stat.directory? && !stat.symlink?
              raise ArtifactReadError.new("artifact_directory_unsafe", "#{label} parent is not a real directory")
            end
            if (stat.mode & 0o022).positive?
              raise ArtifactReadError.new("artifact_directory_unsafe", "#{label} state directory is group/world writable")
            end
            next unless cursor == File.dirname(expanded) && (stat.mode & 0o077).positive?

            raise ArtifactReadError.new("artifact_directory_permissions_insecure",
                                        "#{label} directory permissions are not private",
                                        "mode" => format("%04o", stat.mode & 0o777))
          end
        end

        def verify_artifact_entry!(expanded, label)
          unless File.exist?(expanded) || File.symlink?(expanded)
            raise ArtifactReadError.new("artifact_unavailable", "#{label} is missing")
          end

          before = File.lstat(expanded)
          unless before.file? && !before.symlink? && before.nlink == 1
            raise ArtifactReadError.new("artifact_path_unsafe", "#{label} must be a singly linked regular file")
          end
          return unless (before.mode & 0o077).positive?

          raise ArtifactReadError.new("artifact_permissions_insecure", "#{label} permissions are not private",
                                      "mode" => format("%04o", before.mode & 0o777))
        end

        def read_stable_artifact(expanded, label)
          flags = File::RDONLY
          flags |= File::NOFOLLOW if File.const_defined?(:NOFOLLOW)
          File.open(expanded, flags) do |file|
            opened = file.stat
            current = File.lstat(expanded)
            unless current.file? && !current.symlink? && current.nlink == 1 &&
                   current.dev == opened.dev && current.ino == opened.ino
              raise ArtifactReadError.new("artifact_path_changed", "#{label} path changed while opening")
            end

            payload = file.read
            after = File.lstat(expanded)
            unless after.file? && !after.symlink? && after.nlink == 1 &&
                   after.dev == opened.dev && after.ino == opened.ino &&
                   after.size == opened.size && after.mtime == opened.mtime && after.ctime == opened.ctime
              raise ArtifactReadError.new("artifact_changed_during_read", "#{label} changed while reading")
            end
            verify_artifact_payload_encoding!(payload, label)
            payload
          end
        end

        def verify_artifact_payload_encoding!(payload, label)
          payload.force_encoding(Encoding::UTF_8)
          return if payload.valid_encoding?

          raise ArtifactReadError.new("artifact_invalid_encoding", "#{label} contains invalid UTF-8")
        end

        # Receipt paths retain the historical workspace-relative .master
        # namespace even when the bytes live outside the checkout.
        def state_relative(path)
          full = File.expand_path(path.to_s)
          root = File.expand_path(@state_root)
          return ".master" if full == root
          return path.to_s unless full.start_with?(root + File::SEPARATOR)

          ".master/#{full.delete_prefix(root + File::SEPARATOR).tr(File::SEPARATOR, "/")}"
        rescue ArgumentError
          nil
        end

        # Report payloads may carry model-shaped values (symbols, floats, objects);
        # the artifact and journal only store JSON-safe primitives.
        def json_safe_value(value)
          case value
          when NilClass, TrueClass, FalseClass, String, Integer
            value
          when Float
            value.finite? ? value : value.to_s
          when Symbol
            value.to_s
          when Array
            value.map { |entry| json_safe_value(entry) }
          when Hash
            value.each_with_object({}) do |(key, entry), normalized|
              normalized[key.to_s] = json_safe_value(entry)
            end
          else
            value.respond_to?(:to_h) ? json_safe_value(value.to_h) : value.to_s
          end
        end

        public

        MARKER_INCOMPLETE = "fix journal lifecycle audit is incomplete; manual review required"

        private

        def ensure_state_directory!
          root = File.expand_path(@state_root)
          missing, cursor = existing_state_ancestor(root)
          unless missing.empty?
            stat = File.lstat(cursor)
            unless stat.directory? && !stat.symlink?
              raise IOError, "refusing non-directory or symlinked fix state parent"
            end

            create_missing_state_directories!(missing)
          end

          enforce_state_root_privacy!(root, verify_journal_directory!(root))
          root
        rescue SystemCallError => error
          raise IOError, "cannot prepare persistent fix state safely: #{error.class}: #{error.message}"
        end

        def existing_state_ancestor(root)
          missing = []
          cursor = root
          until File.exist?(cursor) || File.symlink?(cursor)
            missing.unshift(cursor)
            parent = File.dirname(cursor)
            raise IOError, "fix state has no existing parent directory" if parent == cursor

            cursor = parent
          end
          [missing, cursor]
        end

        def create_missing_state_directories!(missing)
          missing.each do |directory|
            Dir.mkdir(directory, 0o700)
            created = File.lstat(directory)
            unless created.directory? && !created.symlink? && (created.mode & 0o077).zero?
              raise IOError, "new fix state directory is not private"
            end
          end
        end

        def enforce_state_root_privacy!(root, final)
          return if @local_state_root || (final.mode & 0o077).zero?

          if File.owned?(root)
            File.chmod(0o700, root)
          else
            raise IOError, "persistent fix state directory permissions must be private (0700)"
          end
        end

        def load
          ensure_state_directory!
          read_journal
        end

        def read_journal
          directory = File.expand_path(@state_root)
          path = File.join(directory, PATH)
          return empty_journal if journal_directory_absent?(directory, path)
          verify_journal_directory!(directory)
          return empty_journal unless File.exist?(path) || File.symlink?(path)

          parse_journal(path)
        rescue JSON::ParserError => e
          emit("fix:journal_corrupt", error: e.message)
          raise "fix journal is corrupt: #{e.message}"
        end

        def empty_journal
          { "version" => VERSION, "runs" => [] }
        end

        def journal_directory_absent?(directory, path)
          return false if File.exist?(directory) || File.symlink?(directory)
          return true unless File.exist?(path) || File.symlink?(path)

          raise IOError, "fix journal exists without its state directory"
        end

        def verify_journal_directory!(directory)
          directory_stat = File.lstat(directory)
          unless directory_stat.directory? && !directory_stat.symlink?
            raise IOError, "refusing non-directory or symlinked journal state directory"
          end
          if (directory_stat.mode & 0o022).positive?
            raise IOError, "refusing group/world-writable journal state directory"
          end

          directory_stat
        end

        def parse_journal(path)
          path_stat = File.lstat(path)
          unless path_stat.file? && !path_stat.symlink? && path_stat.nlink == 1
            raise IOError, "refusing symlinked, hard-linked or non-regular fix journal"
          end
          raise IOError, "fix journal permissions must be private (0600 or stricter)" if (path_stat.mode & 0o077).positive?

          raw = JSON.parse(read_stable_journal(path))
          raise "fix journal version #{raw["version"]} is unsupported" unless raw["version"].to_i == VERSION
          runs = raw["runs"]
          raise "fix journal runs must be an array" unless runs.is_a?(Array)

          { "version" => VERSION, "runs" => runs }
        end

        def read_stable_journal(path)
          flags = File::RDONLY
          flags |= File::NOFOLLOW if File.const_defined?(:NOFOLLOW)
          content = File.open(path, flags) do |file|
            opened_stat = file.stat
            verify_journal_open_stat!(path, opened_stat)
            text = verify_journal_encoding!(file.read)
            verify_journal_after_stat!(path, opened_stat)
            text
          end
          content
        end

        def verify_journal_open_stat!(path, opened_stat)
          current_stat = File.lstat(path)
          unless current_stat.file? && !current_stat.symlink? &&
                 current_stat.nlink == 1 &&
                 current_stat.dev == opened_stat.dev && current_stat.ino == opened_stat.ino
            raise IOError, "fix journal path changed while opening"
          end
        end

        def verify_journal_encoding!(bytes)
          text = bytes.force_encoding(Encoding::UTF_8)
          raise EncodingError, "fix journal contains invalid UTF-8" unless text.valid_encoding?

          text
        end

        def verify_journal_after_stat!(path, opened_stat)
          after_stat = File.lstat(path)
          unless after_stat.file? && !after_stat.symlink? &&
                 after_stat.nlink == 1 &&
                 after_stat.dev == opened_stat.dev && after_stat.ino == opened_stat.ino &&
                 after_stat.size == opened_stat.size &&
                 after_stat.mtime == opened_stat.mtime && after_stat.ctime == opened_stat.ctime
            raise IOError, "fix journal changed while reading"
          end
        end

        # Callers hold the journal lock, so no writer is mid-persist while this runs.
        def persist(data, run_id: active_run_id(data))
          resolve_pending_marker!

          path = File.join(@state_root, PATH)
          ensure_state_directory!
          @lifecycle_observer.mutate(operation: "persist", item_count: Array(data["runs"]).size) do
            create_pending_marker!(run_id)
            write_atomic(path, JSON.pretty_generate(data) + "\n", mode: 0o600)
          end.tap do
            remove_pending_marker! if @pending_marker_owned
          end
        end

        def pending_marker_path = File.join(@state_root, PENDING_MARKER)

        def active_run_id(data)
          Array(data["runs"]).reverse.find { |run| run["state"] == "active" }&.fetch("id", nil)
        end

        # A marker left by a process that is gone is a write that process cannot
        # finish. The write is atomic, so once fix_runs.json parses the journal is
        # whole and the marker goes; a marker a live process holds, a symlink, or a
        # journal that does not parse stays refused for review.
        def resolve_pending_marker!
          marker = Master::Trace::MutationObserver::PendingMarker

          refusal = marker.resolve(pending_marker_path, label: state_relative(pending_marker_path)) do
            load
            "#{PATH} parses"
          end

          raise "#{MARKER_INCOMPLETE}: #{refusal}" if refusal
        end

        def create_pending_marker!(run_id)
          marker = Master::Trace::MutationObserver::PendingMarker
          marker.write!(pending_marker_path, operation: "persist", subject: run_id)
          @pending_marker_owned = true
        end

        def remove_pending_marker!
          path = pending_marker_path
          File.delete(path) if File.exist?(path) || File.symlink?(path)
          @pending_marker_owned = false
          true
        end

        def with_lock
          ensure_state_directory!
          with_journal_lock(File::RDWR | File::CREAT, File::LOCK_EX) do
            migrate_legacy_state!
            yield
          end
        end

        def with_read_lock(&)
          with_journal_lock(File::RDONLY, File::LOCK_SH, &)
        end

        def with_journal_lock(flags, lock_mode)
          directory = File.expand_path(@state_root)
          lock_path = File.join(directory, LOCK)
          verify_lock_directory!(directory)
          raise IOError, "refusing symlinked journal lock" if File.symlink?(lock_path)

          flags |= File::NOFOLLOW if File.const_defined?(:NOFOLLOW)
          File.open(lock_path, flags, 0o600) do |io|
            opened_stat = io.stat
            verify_lock_file!(lock_path, opened_stat)
            raise IOError, "could not acquire journal lock" unless io.flock(lock_mode)

            hold_journal_lock(lock_path, io, opened_stat) { yield }
          end
        end

        def verify_lock_directory!(directory)
          directory_stat = File.lstat(directory)
          unless directory_stat.directory? && !directory_stat.symlink?
            raise IOError, "refusing non-directory or symlinked journal state path"
          end
          return unless (directory_stat.mode & 0o022).positive?

          raise IOError, "refusing group/world-writable journal state directory"
        end

        def verify_lock_file!(lock_path, opened_stat)
          raise IOError, "journal lock is not a regular file" unless opened_stat.file?
          raise IOError, "journal lock permissions must be private (0600 or stricter)" unless
            (opened_stat.mode & 0o077).zero?

          current_stat = File.lstat(lock_path)
          return if current_stat.file? && !current_stat.symlink? &&
                    current_stat.dev == opened_stat.dev && current_stat.ino == opened_stat.ino

          raise IOError, "journal lock path changed while opening"
        end

        def hold_journal_lock(lock_path, io, opened_stat)
          current_stat = File.lstat(lock_path)
          unless current_stat.file? && !current_stat.symlink? &&
                 current_stat.dev == opened_stat.dev && current_stat.ino == opened_stat.ino
            raise IOError, "journal lock path changed while waiting for its lock"
          end
          yield
        ensure
          io.flock(File::LOCK_UN)
        end

        public

        LEGACY_FILES = %w[
          fix_runs.json .fix_runs.pending log.jsonl mission.json costs.jsonl
        ].freeze
        LEGACY_GLOBS = %w[mission-*.json fix-*.log triangle-*.log].freeze
        LEGACY_DIRECTORIES = %w[
          fix_assessments fix_architecture checkpoints fix_transcripts
        ].freeze
        LEGACY_LOCKS = %w[
          fix-execution.lock fix_runs.lock mission.lock
        ].freeze

        private

        # One-time, copy-verified import from the old checkout-local state.
        # The old files remain untouched as a rollback source. A live old lock
        # or an unexpired mission is a hard stop: two state roots must never
        # become concurrent writers for the same repository.
        def migrate_legacy_state!
          return if @migration_complete

          return accept_existing_migration_receipt! if migration_receipt_present?

          import_legacy_state!
        rescue JSON::ParserError => error
          raise IOError, "persistent /fix migration receipt is corrupt: #{error.message}"
        end

        def migration_receipt_present?
          marker_path = File.join(@state_root, MIGRATION_MARKER)
          File.exist?(marker_path) || File.symlink?(marker_path)
        end

        def accept_existing_migration_receipt!
          marker_path = File.join(@state_root, MIGRATION_MARKER)
          raise IOError, "refusing symlinked /fix migration receipt" if File.symlink?(marker_path)

          receipt_stat = File.lstat(marker_path)
          unless receipt_stat.file? && receipt_stat.nlink == 1 && (receipt_stat.mode & 0o077).zero?
            raise IOError, "unsafe /fix migration receipt"
          end
          JSON.parse(File.read(marker_path, encoding: "UTF-8"))
          @migration_complete = true
          true
        end

        def import_legacy_state!
          legacy = @legacy_state_roots.reject { |directory| File.expand_path(directory) == @state_root }
          locked = []
          copied = []
          begin
            legacy.each { |directory| import_legacy_root!(directory, locked, copied) }
            write_migration_receipt!(legacy, copied)
          ensure
            locked.reverse_each do |io|
              io.flock(File::LOCK_UN)
              io.close
            rescue IOError, SystemCallError
              nil
            end
          end
        end

        def import_legacy_root!(directory, locked, copied)
          return unless File.exist?(directory) || File.symlink?(directory)

          raise IOError, "refusing symlinked legacy /fix state directory: #{directory}" if File.symlink?(directory)
          stat = File.lstat(directory)
          unless stat.directory? && (stat.mode & 0o022).zero?
            raise IOError, "unsafe legacy /fix state directory: #{directory}"
          end
          locked.concat(lock_legacy_state!(directory))
          refuse_live_legacy_runs!(directory)
          copied.concat(copy_legacy_state!(directory))
        end

        def write_migration_receipt!(legacy, copied)
          receipt = {
            "schema_version" => 1,
            "status" => "verified",
            "repository_state" => File.basename(File.dirname(@state_root)),
            "sources" => legacy.select { |directory| File.directory?(directory) },
            "copied" => copied.sort_by { |row| [row.fetch("source"), row.fetch("path")] },
            "created_at" => Time.now.utc.iso8601,
          }
          write_atomic(File.join(@state_root, MIGRATION_MARKER), JSON.pretty_generate(receipt) + "\n", mode: 0o600)
          @migration_complete = true
          emit("fix:legacy_state_imported", roots: receipt["sources"].size,
               files: receipt["copied"].size, state_root: @state_root)
          true
        end

        def lock_legacy_state!(directory)
          paths = LEGACY_LOCKS.map { |name| File.join(directory, name) }
          paths.concat(Dir.glob(File.join(directory, "mission-*.lock")).sort)
          paths.uniq.filter_map { |path| lock_legacy_lock!(path) }
        rescue SystemCallError => error
          raise IOError, "cannot safely inspect legacy /fix locks: #{error.class}: #{error.message}"
        end

        def lock_legacy_lock!(path)
          return unless File.exist?(path) || File.symlink?(path)
          raise IOError, "refusing symlinked legacy /fix lock: #{path}" if File.symlink?(path)

          flags = File::RDWR
          flags |= File::NOFOLLOW if File.const_defined?(:NOFOLLOW)
          io = File.open(path, flags)
          stat = io.stat
          unless stat.file? && stat.nlink == 1
            io.close
            raise IOError, "legacy /fix lock is not a singly linked file: #{path}"
          end
          return io if io.flock(File::LOCK_EX | File::LOCK_NB)

          io.close
          raise IOError, "legacy /fix process still owns #{File.basename(path)}; refusing state cutover"
        end

        def refuse_live_legacy_runs!(directory)
          refuse_live_legacy_journal!(directory)
          refuse_live_legacy_missions!(directory)
        rescue JSON::ParserError => error
          raise IOError, "legacy /fix state is corrupt and cannot be migrated: #{error.message}"
        end

        def refuse_live_legacy_journal!(directory)
          journal = File.join(directory, "fix_runs.json")
          return unless File.file?(journal) && !File.symlink?(journal)

          data = JSON.parse(File.read(journal, encoding: "UTF-8"))
          Array(data["runs"]).each do |run|
            next unless run["state"].to_s == "active"
            next unless process_alive?(run["pid"])

            raise IOError, "legacy /fix run #{run["id"]} is still active; refusing state cutover"
          end
        end

        def refuse_live_legacy_missions!(directory)
          mission_paths = [File.join(directory, "mission.json")] + Dir.glob(File.join(directory, "mission-*.json"))
          mission_paths.each do |path|
            next unless File.file?(path) && !File.symlink?(path)

            refuse_live_legacy_mission!(path)
          rescue ArgumentError
            raise IOError, "legacy /fix mission has an invalid lease; refusing state cutover"
          end
        end

        def refuse_live_legacy_mission!(path)
          record = JSON.parse(File.read(path, encoding: "UTF-8"))
          return unless %w[running waiting].include?(record["state"].to_s)
          return if Time.parse(record["lease_until"].to_s) <= Time.now.utc

          owner = record["lease_owner"].to_s
          pid = owner.split(":")[1].to_i if owner.start_with?("#{Socket.gethostname}:")
          return if pid && pid.positive? && !process_alive?(pid)

          raise IOError, "legacy /fix mission #{record["id"]} has an unexpired lease; refusing state cutover"
        end

        def copy_legacy_state!(directory)
          entries = []
          candidates = LEGACY_FILES.map { |name| File.join(directory, name) }
          LEGACY_GLOBS.each { |pattern| candidates.concat(Dir.glob(File.join(directory, pattern))) }
          LEGACY_DIRECTORIES.each { |name| candidates << File.join(directory, name) }
          candidates.uniq.sort.each do |source|
            next unless File.exist?(source) || File.symlink?(source)

            relative = source.delete_prefix(directory + File::SEPARATOR)
            destination = File.join(@state_root, relative)
            entries.concat(copy_legacy_entry!(source, destination, directory))
          end
          entries
        end

        def copy_legacy_entry!(source, destination, legacy_root)
          stat = File.lstat(source)
          raise IOError, "refusing symlink in legacy /fix state: #{source}" if stat.symlink?

          return copy_legacy_directory!(source, destination, legacy_root, stat) if stat.directory?

          copy_legacy_file!(source, destination, legacy_root, stat)
        rescue SystemCallError => error
          raise IOError, "cannot import legacy /fix artifact #{source}: #{error.class}: #{error.message}"
        end

        def copy_legacy_directory!(source, destination, legacy_root, stat)
          raise IOError, "unsafe legacy /fix directory permissions: #{source}" if (stat.mode & 0o022).positive?
          ensure_state_child_directory!(destination)
          rows = []
          Dir.children(source).sort.each do |name|
            child = File.join(source, name)
            target = File.join(destination, name)
            rows.concat(copy_legacy_entry!(child, target, legacy_root))
          end
          rows
        end

        def copy_legacy_file!(source, destination, legacy_root, stat)
          unless stat.file? && stat.nlink == 1
            raise IOError, "legacy /fix artifact must be a singly linked regular file: #{source}"
          end
          # Older fix-here logs inherited the process umask and may be 0644.
          # The destination is always private (0600 under a 0700 state root);
          # preserve evidence without carrying the source's broad mode forward.
          source_mode = format("%04o", stat.mode & 0o777)

          payload = read_legacy_state_file(source, stat)
          digest = Digest::SHA256.hexdigest(payload)
          ensure_state_child_directory!(File.dirname(destination))
          if File.exist?(destination) || File.symlink?(destination)
            verify_existing_legacy_artifact!(destination, digest)
          else
            write_atomic(destination, payload, mode: 0o600)
          end
          [legacy_copied_row(source, destination, legacy_root, digest, payload, source_mode)]
        end

        def verify_existing_legacy_artifact!(destination, digest)
          raise IOError, "refusing symlink at persistent /fix destination: #{destination}" if File.symlink?(destination)
          existing = File.lstat(destination)
          unless existing.file? && existing.nlink == 1 && (existing.mode & 0o077).zero?
            raise IOError, "unsafe existing persistent /fix artifact: #{destination}"
          end
          existing_digest = Digest::SHA256.file(destination).hexdigest
          return if existing_digest == digest

          raise IOError, "conflicting legacy /fix artifacts at #{destination}"
        end

        def legacy_copied_row(source, destination, legacy_root, digest, payload, source_mode)
          {
            "source" => source.delete_prefix(legacy_root + File::SEPARATOR),
            "path" => state_relative(destination),
            "sha256" => digest,
            "bytes" => payload.bytesize,
            "source_mode" => source_mode,
          }
        end

        def read_legacy_state_file(path, before)
          flags = File::RDONLY
          flags |= File::NOFOLLOW if File.const_defined?(:NOFOLLOW)
          File.open(path, flags) do |io|
            opened = io.stat
            current = File.lstat(path)
            unless current.file? && !current.symlink? && current.nlink == 1 &&
                   current.dev == opened.dev && current.ino == opened.ino &&
                   opened.dev == before.dev && opened.ino == before.ino
              raise IOError, "legacy /fix artifact changed while opening: #{path}"
            end
            payload = io.read
            after = File.lstat(path)
            unless after.file? && !after.symlink? && after.nlink == 1 &&
                   after.dev == opened.dev && after.ino == opened.ino &&
                   after.size == opened.size && after.mtime == opened.mtime && after.ctime == opened.ctime
              raise IOError, "legacy /fix artifact changed while reading: #{path}"
            end
            payload
          end
        end

        def ensure_state_child_directory!(directory)
          root = File.expand_path(@state_root)
          target = File.expand_path(directory)
          unless target == root || target.start_with?(root + File::SEPARATOR)
            raise IOError, "persistent /fix path escapes state root: #{target}"
          end
          return root if target == root

          relative = target.delete_prefix(root + File::SEPARATOR)
          cursor = root
          relative.split(File::SEPARATOR).each do |component|
            cursor = File.join(cursor, component)
            raise IOError, "refusing symlink in persistent /fix state: #{cursor}" if File.symlink?(cursor)
            Dir.mkdir(cursor, 0o700) unless File.exist?(cursor)
            stat = File.lstat(cursor)
            unless stat.directory? && !stat.symlink? && (stat.mode & 0o077).zero?
              raise IOError, "persistent /fix directory must be private: #{cursor}"
            end
          end
          target
        rescue SystemCallError => error
          raise IOError, "cannot create persistent /fix directory: #{error.class}: #{error.message}"
        end

        public

        include ::Master::Io::AtomicWrite

        VERSION = 1
        PATH = "fix_runs.json"
        LOCK = "fix_runs.lock"
        PENDING_MARKER = ".fix_runs.pending"
        MIGRATION_MARKER = ".legacy-migration.json"
        MAX_RUNS = 24
        ASSESSMENT_DIR = "fix_assessments"
        ARCHITECTURE_DIR = "fix_architecture"
        RESUMABLE_STATES = %w[active crashed delivery_failed].freeze

        class ArtifactReadError < StandardError
          attr_reader :status, :details

          def initialize(status, message, details = {})
            @status = status
            @details = details
            super(message)
          end
        end

        def self.instance_id
          return @instance_id if @instance_pid == Process.pid

          @instance_pid = Process.pid
          @instance_id = "#{Process.pid}:#{SecureRandom.hex(8)}"
        end

        def initialize(root:, bus: nil, state_root: nil)
          @root = File.expand_path(root)
          workspace = File.basename(@root) == "MASTER" ? File.dirname(@root) : @root
          @legacy_state_roots = [File.join(@root, ".master"), File.join(workspace, ".master"),
                                 File.join(workspace, "MASTER", ".master")].uniq
          @state_root = File.expand_path(state_root || MasterPaths.fix_state(root: @root))
          @local_state_root = @legacy_state_roots.include?(@state_root)
          @bus = bus
          @lifecycle_observer = Master::Trace::MutationObserver.new(
            root: @root, namespace: "fix:journal_lifecycle",
            subject_type: "run_journal", subject_id: "runs", bus: @bus
          )
          @pending_marker_owned = false
        end

        def start_or_resume(target:, files:, max_passes:, budget_seconds:)
          with_lock do
            data = load
            resumable = data["runs"].reverse.find { |run| RESUMABLE_STATES.include?(run["state"].to_s) }
            resumable = nil if resumable && (release_elsewhere(resumable, target) || release_spent(resumable) ||
                                             release_orphan(resumable))
            next resume_existing_run(resumable, target, data) if resumable

            create_new_run(target:, files:, max_passes:, budget_seconds:, data:)
          end
        rescue StandardError => e
          emit("fix:journal_error", operation: "start", error: e.message)
          raise
        end

        # A reaped wrapper child cannot finish its phase. Preserve the run and
        # pass identities for transaction recovery, but stop reporting it active.
        def reconcile_reaped_run!(pid:, target:, spawned_at:)
          return false unless pid.is_a?(Integer) && pid.positive? && spawned_at.is_a?(Numeric)

          with_lock do
            next false if process_alive?(pid)

            data = load
            run = data["runs"].reverse.find do |entry|
              entry["state"] == "active" && entry["pid"] == pid && entry["target"] == relative(target)
            end
            next false unless run

            claimed_at = Time.iso8601(run["resumed_at"] || run["started_at"]).to_f
            next false if claimed_at < spawned_at.floor

            interrupt_active_phase!(run)
            run["state"] = "crashed"
            run["error"] = "wrapper reaped process without a terminal lifecycle receipt"
            run["finished_at"] = Time.now.utc.iso8601
            persist(data, run_id: run["id"])
            emit("fix:interrupted", run_id: run["id"], target: run["target"], previous_state: "active")
            true
          end
        end

        def active_pass(run)
          latest_pass_receipts(run).find { |row| %w[active delivery_failed].include?(row["state"].to_s) }
        end

        def next_pass(run)
          completed = latest_pass_receipts(run).reject { |row| %w[active delivery_failed].include?(row["state"].to_s) }
          completed.map { |row| row["pass"].to_i }.max.to_i + 1
        end

        private def latest_pass_receipts(run)
          Array(run["passes"]).reverse.uniq { |row| row["pass"].to_i }
        end

        def remaining_seconds(run_id)
          run = load["runs"].find { |row| row["id"] == run_id }
          return 0.0 unless run

          remaining_for(run)
        rescue ArgumentError
          0.0
        end

        def history(limit: MAX_RUNS)
          load["runs"].last(limit)
        end

        # Called by Kernel before /fix status or execution first reads the
        # journal. Migration is serialized with all journal writers and has a
        # stable receipt, so later reads are cheap.
        def prepare_state!
          with_lock { load }
          true
        end

        private

        def close_abandoned!(run, reason)
          previous = run["state"]
          interrupt_active_phase!(run)
          run["state"] = "interrupted"
          run["message"] = "abandoned from #{previous} by the operator: #{reason}"
          run["finished_at"] = Time.now.utc.iso8601
          emit("fix:interrupted", run_id: run["id"], target: run["target"], previous_state: previous)
        end

        # A resumable run on another target whose process is gone would block
        # every other target until someone reran exactly that one: a MASTER/tools run
        # that crashed on dilla.rb's length refused /fix RAILS for good. It is
        # closed as interrupted, with the reason, and a live one still refuses.
        # True when the run was released.
        def release_elsewhere(run, target)
          return false if run["target"] == relative(target)
          same_process = run["process_token"].to_s == self.class.instance_id
          return false if !same_process && process_alive?(run["pid"])

          previous = run["state"]
          interrupt_active_phase!(run)
          run["state"] = "interrupted"
          run["message"] = same_process ? "left #{previous}; #{relative(target)} followed in the same process" : "left #{previous}; #{relative(target)} started while its process was gone"
          run["finished_at"] = Time.now.utc.iso8601
          emit("fix:interrupted", run_id: run["id"], target: run["target"], previous_state: previous)
          true
        end

        # A run whose budget ran out while no process held it is over, not resumable. A MASTER run
        # that stopped on 2026-10-21 with thirty minutes of budget was resumed the next morning
        # with none left, and every /fix after it ended "budget exhausted before resume" without
        # trying a file. A live run keeps its own deadline, and one stopped mid-pass is resumed so its
        # transaction is recovered. True when the run was released.
        def release_spent(run)
          return false if process_alive?(run["pid"]) || active_pass(run) || remaining_for(run).positive?

          previous = run["state"]
          interrupt_active_phase!(run)
          run["state"] = "interrupted"
          run["message"] = "left #{previous} with its budget spent; a new run started"
          run["finished_at"] = Time.now.utc.iso8601
          emit("fix:interrupted", run_id: run["id"], target: run["target"], previous_state: previous)
          true
        end

        # A run whose process is gone, when the operator started a fresh one (bin/fix-here sets
        # MASTER_FIX_FRESH=1 unless --resume). A run stopped by hand was resumed with its leftover
        # budget, 201 seconds once, and every restart began by closing it in the journal by hand.
        # An open or pending-delivery pass must retain its journal identity until recovery.
        def release_orphan(run)
          return false unless ENV["MASTER_FIX_FRESH"] == "1"
          return false if process_alive?(run["pid"]) || active_pass(run)

          previous = run["state"]
          interrupt_active_phase!(run)
          run["state"] = "interrupted"
          run["message"] = "left #{previous} when its process ended; a fresh run started"
          run["finished_at"] = Time.now.utc.iso8601
          emit("fix:interrupted", run_id: run["id"], target: run["target"], previous_state: previous)
          true
        end

        def resume_existing_run(active, target, data)
          unless active["target"] == relative(target)
            raise "another fix run is active: #{active["id"]} for #{active["target"]}"
          end
          if active["state"] == "active" && active["pid"].to_i != Process.pid && process_alive?(active["pid"])
            raise "another fix process is active: #{active["id"]} pid=#{active["pid"]}"
          end
          previous_state = active["state"]
          interrupt_active_phase!(active)
          active["state"] = "active"
          active["resumed_from"] = previous_state unless previous_state == "active"
          active["resume_count"] = active.fetch("resume_count", 0).to_i + 1
          claim_resumed_run!(active)
          remaining = remaining_for(active)
          persist(data)
          emit("fix:resume", run_id: active["id"], pass: next_pass(active),
                        resume_count: active["resume_count"], remaining_seconds: remaining)
          active.merge("resumed" => true, "remaining_seconds" => remaining)
        end

        def create_new_run(target:, files:, max_passes:, budget_seconds:, data:)
          now = Time.now.utc
          run = new_run_record(target, files, max_passes, budget_seconds, now)
          append_new_run(data, run)
          persist(data)
          emit("fix:start", run_id: run["id"], target: run["target"])
          run.merge("resumed" => false, "remaining_seconds" => Integer(budget_seconds).to_f)
        end

        # A resumed receipt belongs to this process, not the dead writer that
        # created it. Keeping the former PID makes a healthy recovery look
        # interrupted to /fix status and can cause a later invocation to
        # reason about the wrong owner.
        def claim_resumed_run!(run)
          resumed_at = Time.now.utc.iso8601
          run["resumed_at"] = resumed_at
          run["pid"] = Process.pid
          run["process_token"] = self.class.instance_id
          run["last_seen_at"] = resumed_at
        end

        def new_run_record(target, files, max_passes, budget_seconds, now)
          {
            "id" => SecureRandom.hex(10),
            "state" => "active",
            "target" => relative(target),
            "files" => Array(files).filter_map { |path| relative(path) }.uniq.sort,
            "max_passes" => Integer(max_passes),
            "budget_seconds" => Integer(budget_seconds),
            "started_at" => now.iso8601,
            "deadline_at" => (now + Integer(budget_seconds)).iso8601,
            "last_seen_at" => now.iso8601,
            "pid" => Process.pid,
            "process_token" => self.class.instance_id,
            "passes" => [],
          }
        end

        def append_new_run(data, run)
          data["runs"] << run
          data["runs"] = data["runs"].last(MAX_RUNS)
        end

        def active
          load["runs"].reverse.find { |run| run["state"] == "active" }
        end

        # No external caller (checked: only start_or_resume calls this, without
        # an explicit receiver, which private allows).
        def remaining_for(run)
          deadline = Time.iso8601(run["deadline_at"].to_s)
          now = Time.now.utc
          last = run["last_seen_at"] && Time.iso8601(run["last_seen_at"].to_s)
          return 0.0 if last && now < last

          remaining = [deadline - now, 0.0].max
          run["last_seen_at"] = now.iso8601
          remaining
        rescue ArgumentError
          0.0
        end

        def emit(event, **payload)
          @bus&.publish(event, **payload)
        rescue StandardError => e
          Master::Trace::Dmesg.once("fix0", "journal publish failed, #{e.class}: #{e.message}") if ENV["MASTER_TRACE_STRICT"] == "1"
          nil
        end

        def process_alive?(pid)
          value = pid.to_i
          return false if value <= 0

          Process.kill(0, value)
          true
        rescue Errno::ESRCH
          false
        rescue Errno::EPERM
          true
        end

        def relative(path)
          value = path.to_s
          return if value.empty?

          full = File.expand_path(value, @root)
          root = File.expand_path(@root)
          return value unless full == root || full.start_with?(root + File::SEPARATOR)

          full.delete_prefix(root + File::SEPARATOR)
        rescue ArgumentError
          nil
        end
      end
    end
  end
end
