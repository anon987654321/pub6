# frozen_string_literal: true

require_relative "repair_journal"
require_relative "production_host"

module Master
  # Inspect recorded engineering judgments, not hidden model reasoning.
  # Never run a reviewer, load source, disclose browser data or change a mission.
  class CouncilReport
    TOOLS = %w[council council_patch visual_candidates visual_candidate_apply perceptual_review].freeze
    STAGE_TOOL = "council_stage"
    SECTIONS = {
      "proposals" => %w[proposals candidates],
      "critiques" => %w[critiques votes ballots views observations],
      "synthesis" => %w[basis synthesis parents qualified shortlist selected],
      "evidence" => %w[stage review_run task_sha256 model models specialists distinct_models editor engine source_sha256 screenshots status reason acceptance evidence critiques votes ballots views]
    }.freeze

    def initialize(base:, root:, session:, env:, io:)
      @base, @root, @session, @env, @io = base, root, session, env, io
    end

    def run(args)
      return emit("REFUSED", "council inspection is local and off production") if ProductionHost.detected?(env: @env)

      args = args.dup
      source = args.index("--session")
      mission = args.index("--mission")
      return usage if (source && mission) || args.count("--session") > 1 || args.count("--mission") > 1
      if source
        args.delete_at(source)
        records = @session.receipts
        identity = { source: "current process; not a durable mission" }
      else
        id = args.slice!(mission, 2).last if mission
        return usage if mission && !id.to_s.match?(/\A[0-9a-f]{32}\z/)

        identity, records = mission_records(id)
      end
      selector, section, extra = args
      return usage if extra || (selector && selector != "last" && !selector.match?(/\Ar[1-9][0-9]*\z/)) ||
        (section && section != "dialogue" && !SECTIONS.key?(section))

      # Completed reviews keep their existing IDs and output. An unclosed
      # staged exchange remains inspectable even after process termination.
      completed_runs = records.filter_map { |receipt| evidence(receipt)["review_run"] if TOOLS.include?(receipt.tool) }.uniq
      reviews = records.select do |receipt|
        TOOLS.include?(receipt.tool) || (receipt.tool == STAGE_TOOL && !completed_runs.include?(evidence(receipt)["review_run"] || receipt.id))
      end
      return emit("INCONCLUSIVE", "no recorded council or perceptual review", **identity) if reviews.empty?

      if selector.nil?
        return emit("PASS", "recorded reviews; select a receipt or last", **identity,
                    reviews: reviews.map { |receipt| metadata(receipt) })
      end

      selected = selector == "last" ? reviews.last : reviews.find { |receipt| receipt.id == selector }
      return emit("INCONCLUSIVE", "review receipt not found in selected journal", **identity) unless selected

      # A synthesis links to its original review. Preserve both sides of the
      # comparison, even when rejected. Never merge IDs across missions.
      linked = if selected.tool == STAGE_TOOL
                 run = evidence(selected)["review_run"] || selected.id
                 reviews.select { |receipt| receipt.tool == STAGE_TOOL && (evidence(receipt)["review_run"] || receipt.id) == run && receipt.id.delete_prefix("r").to_i <= selected.id.delete_prefix("r").to_i }
               else
                 [selected]
               end
      seen = linked.map(&:id)
      while (basis = evidence(linked.first)["basis"]).is_a?(String) && !seen.include?(basis)
        parent = reviews.find { |receipt| receipt.id == basis }
        break unless parent

        linked.unshift(parent)
        seen << basis
      end
      emit("PASS", "recorded judgments only; not proof of independent weights or completed repair", **identity,
           reviews: linked.map { |receipt| describe(receipt, section) })
    rescue RepairJournal::Error, SystemCallError, ArgumentError, KeyError, JSON::ParserError => error
      emit("INCONCLUSIVE", error.message)
    end

    private

    def mission_records(id)
      if id.nil?
        current = RepairJournal.current_record(base: @base)
        raise ArgumentError, "no current repair mission; use --session for this process" unless current

        id = current.first
      end
      directory = File.join(File.realpath(@base), "repair", id)
      raise ArgumentError, "unsafe mission path" unless File.realpath(directory) == directory

      [File.dirname(directory), directory].each do |path|
        stat = File.lstat(path)
        raise ArgumentError, "mission directory must be private" unless stat.directory? && stat.uid == Process.euid && (stat.mode & 0o077).zero?
      end
      state = private_state(directory)
      raise ArgumentError, "mission belongs to another checkout" unless state.fetch("root") == File.realpath(@root)

      identity = { source: "repair mission", mission: id, head: state.fetch("head"), phase: state.fetch("phase"),
                   mission_status: state["status"], constitution: state["constitution_digest"] }
      [identity, Ledger.new(dir: directory, read_only: true).receipts]
    end

    def private_state(directory)
      File.open(File.join(directory, "mission.json"), File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
        stat = file.stat
        raise ArgumentError, "unsafe mission checkpoint" unless stat.file? && stat.uid == Process.euid && stat.nlink == 1 && (stat.mode & 0o077).zero?

        ReceiptSchema.mission!(JSON.parse(file.read))
      end
    end

    def metadata(receipt)
      { receipt: receipt.id, at: receipt.at, kind: receipt.tool, target: receipt.target, recorded_ok: receipt.ok }
    end

    def evidence(receipt)
      value = JSON.parse(receipt.output.to_s)
      value.is_a?(Hash) ? value : { "recorded_output" => value }
    rescue JSON::ParserError
      { "recorded_output" => receipt.output, "reason" => "no structured review recorded" }
    end

    def describe(receipt, section)
      data = evidence(receipt)
      # Candidate source replacements are implementation bytes, not deliberation.
      # The original private receipt retains those bytes and the source digests.
      data.delete("selected_edits")
      data = if section == "dialogue"
               dialogue(data)
             elsif section
               data.slice(*SECTIONS.fetch(section))
             else
               data
             end
      metadata(receipt).merge(before: receipt.before, after: receipt.after, judgment: data,
                              missing_section: section && data.empty? ? section : nil)
    end

    # Ordered recorded utterances, never reconstructed speeches or a claim
    # about the private reasoning behind a model response.
    def dialogue(data)
      events = []
      models = data["specialists"] || data["models"] || {}
      add = lambda do |stage, role, subject, content|
        events << { stage: stage, specialist: role, model: models[role], subject: subject, content: content }
      end
      data.fetch("candidates", {}).each do |id, candidate|
        next unless candidate.is_a?(Hash) && candidate["proposal"].is_a?(String)

        add.call("proposal", candidate["role"], id, candidate["proposal"])
      end
      Array(data["critiques"]).each_with_index do |round, index|
        round.each do |role, entries|
          entries.each { |id, content| add.call(index.zero? ? "peer critique" : "ballot", role, id, content) }
        end
      end
      if data["synthesis"].is_a?(Hash)
        add.call("synthesis submitted", nil, data["basis"], data["synthesis"])
      end
      data.fetch("votes", {}).each { |role, vote| add.call("ballot", role, data["basis"] || "final patch", vote) }
      data.fetch("ballots", {}).each do |id, rounds|
        %w[first final].each do |round|
          rounds.fetch(round, {}).each { |role, vote| add.call("visual #{round}", role, id, vote) }
        end
      end
      Array(data["views"]).each do |view|
        next unless view.is_a?(Hash)

        subject = view["viewport"]
        add.call("visual observation", nil, subject, view.except("council"))
        council = view["council"]
        next unless council.is_a?(Hash)

        %w[first final].each do |round|
          council.fetch(round, {}).each do |role, observation|
            events << { stage: "visual #{round}", specialist: role, model: council.fetch("models", {})[role],
                        subject: subject, content: observation }
          end
        end
      end
      add.call("selection", nil, nil, data["selected"]) if data["selected"]
      return {} if events.empty? && !data["stage"]

      { "stage" => data["stage"], "review_run" => data["review_run"], "events" => events, "qualified" => data["qualified"] || data["shortlist"], "status" => data["status"],
        "acceptance" => data["acceptance"], "reason" => data["reason"] }
    end

    def emit(status, reason, **data)
      # JSON escapes terminal control characters and preserves full text.
      @io.puts(JSON.pretty_generate({ status: status, reason: reason, **data }))
      EXIT_CODES.fetch(status)
    end

    def usage
      emit("REFUSED", "usage: master council [last|rN] [dialogue|proposals|critiques|synthesis|evidence] [--session|--mission ID]")
    end
  end
end
