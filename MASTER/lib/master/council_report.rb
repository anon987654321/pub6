# frozen_string_literal: true

require_relative "repair_journal"
require_relative "production_host"

module Master
  # Inspect recorded engineering judgments, not hidden model reasoning.
  # Never run a reviewer, load source, disclose browser data or change a mission.
  class CouncilReport
    TOOLS = %w[council council_patch visual_candidates visual_candidate_apply perceptual_review].freeze
    SECTIONS = {
      "proposals" => %w[proposals candidates],
      "critiques" => %w[critiques votes ballots views observations],
      "synthesis" => %w[basis synthesis parents qualified shortlist selected],
      "evidence" => %w[task_sha256 model models specialists distinct_models editor engine source_sha256 screenshots status reason acceptance evidence critiques votes ballots views]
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
        (section && !SECTIONS.key?(section))

      reviews = records.select { |receipt| TOOLS.include?(receipt.tool) }
      return emit("INCONCLUSIVE", "no recorded council or perceptual review", **identity) if reviews.empty?

      if selector.nil?
        return emit("PASS", "recorded reviews; select a receipt or last", **identity,
                    reviews: reviews.map { |receipt| metadata(receipt) })
      end

      selected = selector == "last" ? reviews.last : reviews.find { |receipt| receipt.id == selector }
      return emit("INCONCLUSIVE", "review receipt not found in selected journal", **identity) unless selected

      # A synthesis links to its original review. Preserve both sides of the
      # comparison, even when rejected. Never merge IDs across missions.
      linked = [selected]
      seen = [selected.id]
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
      data = data.slice(*SECTIONS.fetch(section)) if section
      metadata(receipt).merge(before: receipt.before, after: receipt.after, judgment: data,
                              missing_section: section && data.empty? ? section : nil)
    end

    def emit(status, reason, **data)
      # JSON escapes terminal control characters and preserves full text.
      @io.puts(JSON.pretty_generate({ status: status, reason: reason, **data }))
      EXIT_CODES.fetch(status)
    end

    def usage
      emit("REFUSED", "usage: master council [last|rN] [proposals|critiques|synthesis|evidence] [--session|--mission ID]")
    end
  end
end
