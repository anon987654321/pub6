# frozen_string_literal: true

require "socket"

# Run-level orchestration and adapter factories for the canonical repair Kernel.
module Master
  module Fix
    class Kernel
      # The public FixLoop constant is an adapter name for this canonical
      # Kernel-owned convergence coordinator. The implementation is loaded only
      # after this identity exists, so every nested pass module opens the same class.
      #
      # Zeitwerk also maps fix/kernel/convergence_adapter.rb to this constant and
      # holds a pending autoload for it. Declaring the class would fire that
      # autoload, and the implementation head would then alias a constant that is
      # still pending, so the pending entry is cleared first. The same applies to
      # the RepairAdapter stub below.
      remove_const(:ConvergenceAdapter) if autoload?(:ConvergenceAdapter, false)
      class ConvergenceAdapter
        # Keep the public FixLoop constant lazy: read-only Kernel users must not
        # boot the full pass graph, but any real constructor or nested constant
        # access must load the implementation before dispatch.
        def self.new(...)
          require_relative "convergence_adapter"
          super
        end

        def self.const_missing(name)
          require_relative "convergence_adapter"
          return const_get(name, false) if const_defined?(name, false)

          super
        end
      end

      remove_const(:RepairAdapter) if autoload?(:RepairAdapter, false)
      class RepairAdapter; end unless const_defined?(:RepairAdapter, false)

      module Lifecycle
        # Kernel owns the durable lifecycle journal. The historical RunJournal
        # constant remains a separately loadable compatibility alias; runtime
        # code uses this accessor and never needs to load that alias.
        def lifecycle_journal
          @lifecycle_mutex.synchronize do
            @lifecycle_journal ||= LifecycleJournal.new(root: @root, bus: @bus)
          end
        end

        alias run_journal lifecycle_journal

        # Production factories make Kernel the shared owner while the old loop
        # classes remain behavior-preserving adapters until their parity gates pass.
        def build_fix_loop(**options)
          require_relative "convergence_adapter"
          Kernel::ConvergenceAdapter.new(**options, kernel: self)
        end

        def build_repair_loop(**options)
          require_relative "repair_adapter"
          Kernel::RepairAdapter.new(**options, kernel: self)
        end

        # Execute the convergence adapter under the single Kernel-owned lock and
        # lifecycle boundary. The adapter still owns the per-pass implementation,
        # but only Kernel starts, terminalizes, and correlates the overall run.
        def run_fix_loop(adapter, target:, max_passes:, budget_seconds:, incremental:, requested:, cancellation: nil)
          unless adapter.respond_to?(:with_cancellation)
            raise ArgumentError, "Fix adapter must implement #with_cancellation"
          end

          Master::Fix::Kernel.with_settings_lock do
            # The first writable entry performs the one-time, locked import of
            # checkout-local journal state. Read-only status construction stays
            # side-effect free and can still inspect the legacy location.
            lifecycle_journal.prepare_state!
            @execution_mutex.synchronize do
              previous_run_id = @current_run_id
              previous_attempt_id = @current_attempt_id

              adapter.with_cancellation(cancellation) do
                coordinator_run_id = nil
                attempt_id = SecureRandom.hex(12)
                prior_child_observer = Fiber[:master_fix_child_observer]
                Fiber[:master_fix_child_observer] = method(:record_fix_child_lifecycle)
                begin
                  @current_run_id = nil
                  @current_attempt_id = attempt_id
                  adapter.clear_terminal_receipt_identity if adapter.respond_to?(:clear_terminal_receipt_identity)
                  cancellation.activate! if cancellation&.respond_to?(:activate!)
                  reconcile_coordinated_runs!
                  result = adapter.run_unlocked(
                    target, max_passes:, budget_seconds:, incremental:, requested:
                  )

                  # A normal run binds its durable RunJournal ID from inside FixLoop
                  # before the first repair pass. Short preflight exits still receive
                  # a truthful coordinator receipt without inventing a second active ID.
                  coordinator_run_id = @current_run_id
                  unless coordinator_run_id
                    coordinator_run_id = begin_coordinated_run(
                      target:, max_passes:, budget_seconds:, requested:,
                      run_id: SecureRandom.hex(12), attempt_id: @current_attempt_id
                    )
                    @current_run_id = coordinator_run_id
                  end
                  current_attempt_id = @current_attempt_id || attempt_id
                  state = adapter.last_terminal_state || OutcomePolicy.terminal_state(result) || :unknown_outcome
                  finish_coordinated_run(
                    run_id: coordinator_run_id, attempt_id: current_attempt_id, state:, outcome: result,
                  )
                  adapter.capture_terminal_receipt_identity(
                    run_id: coordinator_run_id, attempt_id: current_attempt_id,
                  ) if adapter.respond_to?(:capture_terminal_receipt_identity)
                  result
                rescue StandardError => error
                  coordinator_run_id ||= @current_run_id
                  current_attempt_id = @current_attempt_id || attempt_id
                  begin
                    unless coordinator_run_id
                      coordinator_run_id = begin_coordinated_run(
                        target:, max_passes:, budget_seconds:, requested:,
                        run_id: SecureRandom.hex(12), attempt_id: current_attempt_id
                      )
                      @current_run_id = coordinator_run_id
                    end
                    finish_coordinated_run(
                      run_id: coordinator_run_id, attempt_id: current_attempt_id,
                      state: :unknown_outcome, error:
                    )
                    adapter.capture_terminal_receipt_identity(
                      run_id: coordinator_run_id, attempt_id: current_attempt_id,
                    ) if adapter.respond_to?(:capture_terminal_receipt_identity)
                  rescue StandardError => receipt_error
                    Master::Ground::Swallow.log(
                      receipt_error, context: "fix_kernel.coordinator_terminal", event_bus: @bus
                    )
                  end
                  raise
                ensure
                  Fiber[:master_fix_child_observer] = prior_child_observer
                  @current_run_id = previous_run_id
                  @current_attempt_id = previous_attempt_id
                end
              end
            end
          end
        end

        private :run_fix_loop

        # Link the receipt lifecycle to the durable RunJournal identity as soon
        # as it exists, before the pass runner can mutate source files.
        def bind_fix_run(adapter:, run_id:, target:, max_passes:, budget_seconds:, requested:)
          value = run_id.to_s
          raise ArgumentError, "Fix run ID must be present" if value.empty?
          return value if @current_run_id == value

          if @current_run_id
            previous_attempt = @current_attempt_id
            previous_state = adapter.respond_to?(:last_terminal_state) && adapter.last_terminal_state
            finish_coordinated_run(
              run_id: @current_run_id, attempt_id: previous_attempt,
              state: previous_state || :unknown_outcome
            )
            # A single operator invocation can close an expired journal row and
            # open a fresh one; each segment needs its own attempt receipt.
            @current_attempt_id = SecureRandom.hex(12)
          else
            @current_attempt_id ||= SecureRandom.hex(12)
          end

          begin_coordinated_run(
            target:, max_passes:, budget_seconds:, requested:,
            run_id: value, attempt_id: @current_attempt_id
          )
          @current_run_id = value
        end

        # Link the separate durable Mission objective to the journal run identity.
        # This is a metadata-only receipt; it never implies that source changes landed.
        def link_fix_mission(mission_id:, run_id: @current_run_id)
          value = run_id.to_s
          raise ArgumentError, "transition_missing: Mission link requires the active Fix run ID" if value.empty?
          raise "transition_missing: Mission link belongs to another Fix run" unless value == @current_run_id
          raise "transition_missing: Mission link has no attempt ID" if @current_attempt_id.to_s.empty?
          raise "transition_missing: Mission link has no mission ID" if mission_id.to_s.strip.empty?

          append_event("coordinator_mission_link", {
            mission_id: mission_id.to_s, attempt_id: @current_attempt_id
          }, run_id: value)
        end

        # Hash-chained operational evidence around the legacy convergence adapter.
        # Detailed pass and recovery state still lives in lifecycle_journal.
        def begin_coordinated_run(target:, max_passes:, budget_seconds:, requested:,
                                  run_id: nil, attempt_id: nil)
          reconcile_coordinated_runs!
          run_id ||= SecureRandom.hex(12)
          attempt_id ||= SecureRandom.hex(12)
          @current_attempt_id = attempt_id
          expanded = File.expand_path(target.to_s, @root)
          target_label = if expanded == @workspace_root
                           "."
                         elsif expanded.start_with?(@workspace_root + File::SEPARATOR)
                           expanded.delete_prefix(@workspace_root + File::SEPARATOR)
                         else
                           "(external target)"
                         end
          contract = TaskContract.current
          contract_digest = contract && Digest::SHA256.hexdigest(JSON.generate(contract.to_h))
          payload = {
            actor: @actor, target: target_label, max_passes: Integer(max_passes),
            budget_seconds: Integer(budget_seconds), requested: requested == true,
            host: Socket.gethostname, pid: Process.pid, process_token: kernel_process_token,
            attempt_id:
          }
          payload[:task_contract_digest] = contract_digest if contract_digest
          if contract
            # Keep the reconstructable execution boundary, not the complete
            # contract payload: OpenBSD preflight receipts can contain full
            # manual/source reads and belong in their dedicated evidence store.
            payload[:task_contract] = {
              schema: contract.schema,
              intent: contract.intent,
              scope: contract.scope,
              preserve: contract.preserve,
              proof: contract.proof,
              new_paths: contract.new_paths,
              documentation_pairs: contract.documentation_pairs,
            }
          end
          append_event("coordinator_started", payload, run_id:)
          run_id
        end

        def finish_coordinated_run(run_id:, state:, outcome: nil, error: nil, attempt_id: nil)
          attempt_id ||= @current_attempt_id
          if attempt_id
            existing = verify_log!.find do |row|
              next false unless row["kind"] == "coordinator_terminal" && row["run_id"] == run_id

              prior_payload = row["payload"].is_a?(Hash) ? row["payload"] : {}
              prior_payload["attempt_id"] == attempt_id
            end
            return existing if existing
          end
          payload = { state: state.to_s }
          payload[:attempt_id] = attempt_id if attempt_id
          if outcome
            payload[:result] = outcome.respond_to?(:err?) && outcome.err? ? "error" : "ok"
            payload[:category] = outcome.category.to_s if outcome.respond_to?(:category) && outcome.err?
          end
          payload[:error_class] = error.class.name if error
          append_event("coordinator_terminal", payload, run_id:)
        end

        # Bounded repair summary; no prompt, source text, or model output enters the
        # coordinator ledger. A failed write remains an error rather than a false
        # successful receipt.
        def record_repair_outcome(law:, status:, fixed:, breakdown:)
          counts = (breakdown || {}).to_h.to_h { |key, value| [key.to_s, Integer(value)] }
          append_event("repair_pass", {
            law: law.to_s, status: status.to_s, fixed: Integer(fixed), breakdown: counts,
            attempt_id: @current_attempt_id
          }, run_id: @current_run_id)
        end

        def record_fix_child_lifecycle(state, payload)
          return unless @current_run_id

          row = { pid: Integer(payload.fetch(:pid)), attempt_id: @current_attempt_id }
          if state == :started
            row[:command] = Array(payload.fetch(:command)).first(3).map(&:to_s)
          else
            status = payload.fetch(:status)
            row[:exitstatus] = status&.exitstatus
            row[:timed_out] = payload.fetch(:timed_out) == true
          end
          append_event("fix_child_#{state}", row, run_id: @current_run_id)
          @bus&.publish("fix:child_#{state}", row.merge(run_id: @current_run_id))
        end

        # Called by the wrapper after wait2 has reaped its child. If a new
        # repair already owns the execution lock, leave reconciliation to it.
        def reconcile_reaped_process!(pid:, scope:, spawned_at:)
          return false unless pid.is_a?(Integer) && pid.positive?
          require_relative "../mission" unless defined?(Mission)
          return false unless Mission.dead_local_pid?(pid)

          @execution_mutex.synchronize(nonblock: true) do
            return false unless Mission.dead_local_pid?(pid)

            reconcile_coordinated_runs!
            lifecycle_journal.reconcile_reaped_run!(pid:, target: scope, spawned_at:)
            released = Mission.new(root: @workspace_root, namespace: nil).release_reaped_owner!(pid:, scope:, spawned_at:)
            released ? :lease_released : true
          end
        end

        private

        # A writer that died between start and terminal left an open lifecycle
        # receipt. Reconcile only same-host processes that are known gone; never
        # turn a possibly live peer into an apparent completed or failed run.
        def reconcile_coordinated_runs!
          events = verify_log!
          terminal_ids = terminal_attempt_ids(events)
          events.each { |row| recover_orphaned_coordinator(row, terminal_ids) }
          reconcile_orphaned_fix_children!(events, terminal_ids)
          true
        end

        def terminal_attempt_ids(events)
          events.each_with_object({}) do |row, seen|
            next unless row["kind"] == "coordinator_terminal" && row["run_id"]

            attempt_key = event_attempt_key(row)
            seen[attempt_key] = true
          end
        end

        # A PID may have been reused after the old process died. A process-wide
        # random token distinguishes that case from another live Kernel instance
        # in this process; older receipts without a token remain conservative.
        def recover_orphaned_coordinator(row, terminal_ids)
          return unless row["kind"] == "coordinator_started" && row["run_id"]

          run_id = row.fetch("run_id")
          payload = event_payload(row)
          attempt_key = event_attempt_key(row)
          return if terminal_ids[attempt_key] || payload["host"].to_s != Socket.gethostname

          pid = process_id(payload["pid"])
          return unless stale_coordinator?(pid, payload["process_token"])

          append_event("coordinator_terminal", orphaned_coordinator_payload(pid, attempt_key), run_id:)
          terminal_ids[attempt_key] = true
        end

        def stale_coordinator?(pid, token)
          return false unless pid&.positive?
          return !token.to_s.empty? && token.to_s != kernel_process_token if pid == Process.pid

          !coordinator_process_alive?(pid)
        end

        def orphaned_coordinator_payload(pid, attempt_key)
          { state: "unknown_outcome", recovered: true,
            reason: "coordinator process ended without a terminal receipt",
            previous_process_id: pid, attempt_id: attempt_key }
        end

        # A hard crash can happen after Exec has recorded a child start but before
        # its ensure block writes the matching exit.  Do not guess that a live
        # child belongs to an old coordinator: PID reuse makes that unsafe.  Once
        # the same-host coordinator is known terminal, however, a gone child has
        # one truthful outcome — it ended without an observed exit receipt.
        def reconcile_orphaned_fix_children!(events, terminal_ids)
          hosts = coordinator_hosts(events)
          orphaned_fix_children(events).each do |run_id, attempt_key, pid_text|
            next unless terminal_ids[attempt_key]
            next unless hosts[[run_id, attempt_key]] == Socket.gethostname

            recover_gone_fix_child(run_id:, attempt_key:, pid: process_id(pid_text))
          end
        end

        def coordinator_hosts(events)
          events.each_with_object({}) do |row, hosts|
            next unless row["kind"] == "coordinator_started"

            hosts[[row["run_id"].to_s, event_attempt_key(row)]] = event_payload(row)["host"].to_s
          end
        end

        def orphaned_fix_children(events)
          open = events.each_with_object({}) do |row, children|
            next unless %w[fix_child_started fix_child_exited].include?(row["kind"])

            key = [row["run_id"].to_s, event_attempt_key(row), event_payload(row)["pid"].to_s]
            row["kind"] == "fix_child_started" ? children[key] = true : children.delete(key)
          end
          open.keys
        end

        def recover_gone_fix_child(run_id:, attempt_key:, pid:)
          return unless pid&.positive? && !coordinator_process_alive?(pid)

          payload = { pid:, attempt_id: attempt_key, exitstatus: nil, timed_out: true,
                      recovered: true, reason: "child process ended without an exit receipt" }
          append_event("fix_child_exited", payload, run_id:)
          @bus&.publish("fix:child_exited", **payload, run_id:)
        end

        def event_payload(row) = row["payload"].is_a?(Hash) ? row["payload"] : {}

        def event_attempt_key(row)
          attempt_key = event_payload(row)["attempt_id"].to_s
          attempt_key.empty? ? row["run_id"].to_s : attempt_key
        end

        def process_id(value)
          text = value.to_s
          return unless text.match?(/\A[1-9][0-9]*\z/)

          Integer(text)
        end

        def kernel_process_token
          self.class.instance_variable_get(:@process_token) ||
            self.class.instance_variable_set(:@process_token, SecureRandom.hex(12))
        end

        def coordinator_process_alive?(pid)
          Process.kill(0, pid)
          true
        rescue Errno::ESRCH, RangeError, TypeError, ArgumentError
          false
        rescue Errno::EPERM
          true
        end
      end
    end

  end
end
