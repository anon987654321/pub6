# frozen_string_literal: true

require_relative "repair_journal"
require_relative "production_host"

module Master
  # Inspect recorded engineering judgments, not hidden model reasoning.
  # Never run a reviewer, load source, disclose browser data or change a mission.
  class CouncilReport
    TOOLS = %w[council council_patch visual_candidates visual_candidate_apply perceptual_review photographic_selection].freeze
    STAGE_TOOL = "council_stage"
    SECTIONS = {
      "proposals" => %w[proposals candidates critique_proposals followup_candidates votes roster alternative_review],
      "critiques" => %w[critiques votes ballots views observations first final photographic_observation editorial_council roster alternative_review],
      "synthesis" => %w[basis synthesis parents qualified shortlist selected selection ranking],
      "chats" => %w[chats chat alternative_review],
      "evidence" => %w[stage review_run task_sha256 model models specialists distinct_models quorum correlated_findings selection ranking evidence_status editor engine source_sha256 screenshots status reason acceptance evidence critiques votes ballots views first final photographic_observation editorial_council sha256 editorial_status roster chats chat]
    }.freeze

    def initialize(base:, root:, session:, env:, io:)
      @base, @root, @session, @env, @io = base, root, session, env, io
    end

    def run(args)
      return emit("REFUSED", "council inspection is local and off production") if ProductionHost.detected?(env: @env)

      args = args.dup
      @speak = args.delete("--speak")
      @text = (args.delete("--text") || @speak) && args.include?("dialogue")
      return usage if @speak && !@text

      parsed = parse_source(args)
      return usage unless parsed

      identity, records, selector, section = parsed
      reviews = recorded_reviews(records)
      return emit("INCONCLUSIVE", "no recorded council or perceptual review", **identity) if reviews.empty?

      if selector.nil?
        return emit("PASS", "recorded reviews; select all, last or a receipt", **identity,
                    reviews: reviews.map { |receipt| metadata(receipt) })
      end

      selected = select_reviews(reviews, selector)
      return emit("INCONCLUSIVE", "review receipt not found in selected journal", **identity) if selected.empty?

      reviews = selected.map { |receipt| describe(receipt, section) }
      status = emit("PASS", "recorded judgments only; not proof of independent weights or completed repair", **identity,
                    reviews: reviews)
      @speak ? speak(reviews, status) : status
    rescue RepairJournal::Error, SystemCallError, ArgumentError, KeyError, JSON::ParserError => error
      emit("INCONCLUSIVE", error.message)
    end

    private

    def speak(reviews, status)
      require_relative "voice"
      require_relative "council"
      events = reviews.flat_map { |review| Array(review.dig(:judgment, "events")) }
      reason = Voice.play_council(events, profiles: Council::VOICE_PROFILES, env: @env, cwd: @root)
      return status unless reason

      @io.puts("council0: INCONCLUSIVE #{JSON.generate(reason)}")
      EXIT_CODES.fetch("INCONCLUSIVE")
    end

    def select_reviews(reviews, selector)
      return reviews if selector == "all"

      selected = selector == "last" ? reviews.last : reviews.find { |receipt| receipt.id == selector }
      selected ? linked_reviews(reviews, selected) : []
    end

    def parse_source(args)
      source = args.index("--session")
      mission = args.index("--mission")
      return nil if (source && mission) || args.count("--session") > 1 || args.count("--mission") > 1
      if source
        args.delete_at(source)
        records = @session.receipts
        identity = { source: "current process; not a durable mission" }
      else
        id = args.slice!(mission, 2).last if mission
        return nil if mission && !id.to_s.match?(/\A[0-9a-f]{32}\z/)

        identity, records = mission_records(id)
      end
      selector, section, extra = args
      return nil if extra || (selector && !%w[all last].include?(selector) && !selector.match?(/\Ar[1-9][0-9]*\z/)) ||
                    (section && section != "dialogue" && !SECTIONS.key?(section))
      [identity, records, selector, section]
    end

    def recorded_reviews(records)
      closed = records.filter_map do |receipt|
        next unless TOOLS.include?(receipt.tool)

        data = evidence(receipt)
        [data["review_run"], data] if data["review_run"]
      end.to_h
      records.select do |receipt|
        next true if TOOLS.include?(receipt.tool)
        next false unless receipt.tool == STAGE_TOOL

        data = evidence(receipt)
        final = closed[data["review_run"] || receipt.id]
        !final || (persona_stage?(data) && !final["roster"].is_a?(Hash))
      end
    end

    def persona_stage?(data)
      %w[persona\ proposal persona\ peer\ critique].include?(data["stage"])
    end

    def linked_reviews(reviews, selected)
      linked = if selected.tool == STAGE_TOOL
                 run = evidence(selected)["review_run"] || selected.id
                 reviews.select { |receipt| receipt.tool == STAGE_TOOL && (evidence(receipt)["review_run"] || receipt.id) == run && receipt.id.delete_prefix("r").to_i <= selected.id.delete_prefix("r").to_i }
               else
                 run = evidence(selected)["review_run"]
                 stages = reviews.select do |receipt|
                   receipt.tool == STAGE_TOOL && run && evidence(receipt)["review_run"] == run &&
                     persona_stage?(evidence(receipt))
                 end
                 stages + [selected]
               end
      seen = linked.map(&:id)
      while (basis = evidence(linked.first)["basis"]).is_a?(String) && !seen.include?(basis)
        parent = reviews.find { |receipt| receipt.id == basis }
        break unless parent

        linked.unshift(parent)
        seen << basis
      end
      linked
    end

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
      # The recorded target is the lead for ordinary council exchanges.
      data["model"] ||= receipt.target if %w[council council_stage].include?(receipt.tool) && data["synthesis"].is_a?(Hash)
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
      events = dialogue_events(data)
      return {} if events.empty? && !data.values_at("stage", "status", "reason", "acceptance").any?

      { "stage" => data["stage"], "review_run" => data["review_run"], "events" => events, "qualified" => data["qualified"] || data["shortlist"], "status" => data["status"],
        "acceptance" => data["acceptance"], "reason" => data["reason"], "recorded_output" => data["recorded_output"] }.compact
    end

    def dialogue_events(data)
      models = data["specialists"] || data["models"] || {}
      events = data["roster"].is_a?(Hash) ? dialogue_events(data.fetch("roster")) : []
      add = lambda do |stage, role, subject, content|
        events << { stage: stage, specialist: role, model: models[role], subject: subject, content: content }
      end
      dialogue_proposals(data, add)
      dialogue_critiques(data, add)
      dialogue_critique_proposals(data, add)
      dialogue_synthesis(data, events)
      dialogue_votes(data, add)
      dialogue_patch_alternatives(data, add)
      dialogue_ballots(data, add)
      dialogue_views(data, events, add)
      dialogue_photographs(data, events, add)
      add.call("selection", nil, nil, data["selected"]) if data["selected"]
      add.call("selection", nil, nil, data["selection"]) if data["selection"]
      add.call("ranking", nil, nil, data["ranking"]) if data["ranking"]
      events
    end

    def dialogue_proposals(data, add)
      candidates = data.fetch("candidates", {})
      candidates.each do |id, candidate|
        next unless candidate.is_a?(Hash) && candidate["proposal"].is_a?(String)

        add.call("proposal", candidate["role"], id, candidate["proposal"])
      end
      return unless candidates.empty?

      data.fetch("proposals", {}).each do |role, proposals|
        Array(proposals).each do |proposal|
          add.call("proposal", role, nil, proposal) if proposal.is_a?(String)
        end
      end
    end

    def dialogue_critiques(data, add)
      Array(data["critiques"]).each_with_index do |round, index|
        round.each do |role, entries|
          entries.each { |id, content| add.call(index.zero? ? "peer critique" : "ballot", role, id, content) }
        end
      end
    end

    def dialogue_critique_proposals(data, add)
      followups = data.fetch("followup_candidates", {})
      if followups.empty?
        data.fetch("critique_proposals", {}).each do |role, entries|
          entries.each { |id, ideas| ideas.each { |idea| add.call("critique proposal", role, id, idea) } }
        end
      else
        followups.each { |id, idea| add.call("critique proposal", idea.fetch("role"), id, idea) }
      end
      data.fetch("votes", {}).each do |role, vote|
        Array(vote["critique_proposals"]).each { |idea| add.call("critique proposal", role, "final patch", idea) }
      end
    end

    def dialogue_synthesis(data, events)
      return unless data["synthesis"].is_a?(Hash)

      events << { stage: "synthesis submitted", specialist: nil, model: data["model"],
                  subject: data["basis"], content: data["synthesis"] }
    end

    def dialogue_votes(data, add)
      data.fetch("votes", {}).each { |role, vote| add.call("ballot", role, data["basis"] || "final patch", vote) }
    end

    def dialogue_patch_alternatives(data, add)
      review = data["alternative_review"]
      return unless review.is_a?(Hash)

      review.fetch("candidates", {}).each { |id, idea| add.call("revision proposal", idea.fetch("role"), id, idea) }
      review.fetch("ballots", {}).each do |role, votes|
        votes.each { |id, vote| add.call("revision ballot", role, id, vote) }
      end
      add.call("revision shortlist", nil, nil, review.fetch("qualified", []))
    end

    def dialogue_ballots(data, add)
      data.fetch("ballots", {}).each do |id, rounds|
        %w[first final].each do |round|
          rounds.fetch(round, {}).each { |role, vote| add.call("visual #{round}", role, id, vote) }
        end
      end
    end

    def dialogue_views(data, events, add)
      Array(data["views"]).each do |view|
        next unless view.is_a?(Hash)

        subject = view["viewport"]
        add.call("visual observation", nil, subject, view.except("council"))
        council = view["council"]
        next unless council.is_a?(Hash)

        dialogue_rounds(council, events, subject, "visual")
      end
    end

    def dialogue_photographs(data, events, add)
      if (observation = data["photographic_observation"])
        add.call("photographic observation", nil, observation["viewport"], observation)
        council = data["editorial_council"]
        dialogue_rounds(council, events, observation["viewport"], "photographic") if council.is_a?(Hash)
      elsif data.key?("editorial_status")
        dialogue_rounds(data, events, "collection", "photographic")
      end
    end

    def dialogue_rounds(council, events, subject, kind)
      %w[first final].each do |round|
        council.fetch(round, {}).each do |role, observation|
          events << { stage: "#{kind} #{round}", specialist: role, model: council.fetch("models", {})[role],
                      subject: subject, content: observation }
        end
      end
    end

    # Public: find a recorded receipt by id for council admission checks.
    public

    def find_receipt(id)
      @session.receipts.find { |r| r.id == id }
    end

    # Public: extract candidate proposals from a council receipt.
    def candidates_from_receipt(receipt)
      data = evidence(receipt)
      candidates = {}
      data.fetch("alternative_review", {}).fetch("candidates", {}).each do |id, idea|
        candidates[id] = idea
      end
      data.fetch("roster", {}).fetch("proposals", {}).each do |role, ideas|
        Array(ideas).each_with_index do |idea, index|
          candidates["p#{role[0].upcase}#{index + 1}"] = { role: role, proposal: idea }
        end
      end
      candidates
    end

    # Public: candidate admission decision for council admission checks.
    def candidate_admission(receipt, id, candidates)
      return { id: id, decision: "REFUSED", keep: 0, total: 0, reject: false } unless candidates.key?(id)

      ballots = receipt.output.is_a?(String) ? JSON.parse(receipt.output).fetch("votes", {}) : {}
      decisions = ballots.values.map { |votes| votes.fetch(id).fetch("decision") }
      keep_count = decisions.count("KEEP")
      has_reject = decisions.include?("REJECT")
      decision = keep_count >= 2 && !has_reject ? "KEEP" : "REJECT"
      { id: id, decision: decision, keep: keep_count, total: decisions.size, reject: has_reject }
    end

    # Public: true when every candidate on the latest reviewable receipt has
    # council consensus (>=2 KEEP, no REJECT). False when no receipt exists.
    def self.council_consensus_ok?(ledger, io:)
      report = new(base: nil, root: Dir.pwd, session: ledger, env: ENV, io: io)

      receipts = ledger.receipts
      council_receipts = receipts.filter_map do |receipt|
        next unless TOOLS.include?(receipt.tool)

        data = begin
          JSON.parse(receipt.output.to_s)
        rescue JSON::ParserError
          nil
        end
        next unless data&.key?("votes")

        receipt
      end
      return false if council_receipts.empty?

      latest = council_receipts.last
      candidates = report.candidates_from_receipt(latest)
      return false if candidates.empty?

      candidates.keys.all? do |id|
        admission = report.candidate_admission(latest, id, candidates)
        admission[:decision] == "KEEP"
      end
    end

    def emit(status, reason, **data)
      # JSON escapes terminal control characters and preserves full text.
      if @text
        emit_dialogue(status, reason, data)
      else
        @io.puts(JSON.pretty_generate({ status: status, reason: reason, **data }))
      end
      EXIT_CODES.fetch(status)
    end

    def emit_dialogue(status, reason, data)
      @io.puts("council0: #{JSON.generate(data.except(:reviews))}")
      Array(data[:reviews]).each do |review|
        judgment = review.fetch(:judgment, {})
        @io.puts("council0: #{JSON.generate(review.except(:judgment).merge(judgment: judgment.except("events")))}")
        Array(judgment["events"]).each do |event|
          @io.puts("council0: #{JSON.generate(event.merge(receipt: review.fetch(:receipt)))}")
        end
      end
      @io.puts("council0: #{status} #{JSON.generate(reason)}")
    end

    def usage
      emit("REFUSED", "usage: master council [all|last|rN] [dialogue|proposals|critiques|synthesis|evidence] [--session|--mission ID] [--text|--speak]")
    end
  end
end
