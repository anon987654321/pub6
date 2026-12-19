# frozen_string_literal: true

require "json"
require "open3"
require_relative "repair_plan"
require_relative "refinements"

module Master
  # Explicit inspection commands; share the CLI's root, ledger and output.
  module InspectionCommands
    def check(paths)
      return Result.new(status: "REFUSED", reason: "repository scans are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      files = Scan.files(@root, paths.empty? ? Fix.core_paths(@root) : paths)
      scan = Scan.new(files, root: @root).run
      heat_tag(scan.findings).each { |f| Log.finding(f, io: @io) }
      scan_result(scan)
    rescue ArgumentError, SystemCallError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    end

    def scan_result(scan, detail: nil)
      scan.skipped.each { |path, reason| Log.out("law", "not scanned #{path}: #{reason}", io: @io) }
      gaps = scan.skipped.reject { |_, reason| reason == Scan::FIXTURE_REASON }
      measured = scan.files.size - scan.skipped.size
      status = scan.findings.any? ? "FAIL" : measured.zero? || gaps.any? ? "INCONCLUSIVE" : "PASS"
      summary = "#{scan.findings.size} findings; #{measured} measured#{binary_note(scan)}, #{gaps.size} unmeasured#{gap_tally(gaps)}, " \
                "#{scan.skipped.size - gaps.size} intentional fixtures"
      Result.new(status: status, reason: [summary, detail].compact.join("; "), reply: "")
    end

    def binary_note(scan)
      observed_note(binaries: scan.binaries.size, declared: scan.declared.size)
    end

    # One wording for every command that reports how a file was observed.
    def observed_note(binaries: 0, declared: 0)
      parts = []
      parts << "#{binaries} at binary level" if binaries.positive?
      parts << "#{declared} by declared allowance" if declared.positive?
      parts.empty? ? "" : " (#{parts.join(", ")})"
    end

    # The tally derives from the same gap map as the detailed lines above:
    # one observation, two views, never a restated count.
    def gap_tally(gaps)
      return "" if gaps.empty?

      tally = gaps.values.group_by { |reason| reason.start_with?("larger than") ? "oversized" : reason }
                     .transform_values(&:size).sort_by { |reason, count| [-count, reason] }
      " (#{tally.map { |reason, count| "#{count} #{reason}" }.join(", ")})"
    end

    HEAT_WINDOW = "14 days ago"
    HEAT_FLOOR = 5

    # Upstream-active files are merge magnets: a finding on a hot path
    # should land early or be deferred, never marinate across rebases.
    def heat_tag(findings, root: @root)
      heat = findings.map(&:path).uniq.to_h { |path| [path, file_heat(path, root:)] }
      findings.each do |finding|
        count = heat.fetch(finding.path)
        finding.message = "#{finding.message} [hot: #{count} commits in #{HEAT_WINDOW}]" if count >= HEAT_FLOOR
      end
      findings
    end

    def file_heat(path, root: @root)
      # Git pathspecs are relative to the -C dir, so pass scan paths through
      # untouched; only absolute paths need the checkout prefix removed.
      relative = path.sub(%r{\A#{Regexp.escape(File.realpath(root))}/}, "")
      out, = Open3.capture2("git", "-C", root, "log", "--oneline", "--since=#{HEAT_WINDOW}", "--", relative)
      out.lines.size
    end

    # Mechanical extraction scaffold for long-method findings; the model
    # pass reviews, renames and proves. No model, no changes.
    def refinements(paths)
      return Result.new(status: "REFUSED", reason: "repository scans are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      json = paths.delete("--json")
      candidates = Master::Refinements.discover(root: @root, paths: paths, limit: Master::Refinements::MAX_LEADS)
      if json
        @io.write(JSON.generate(candidates.map(&:to_h)))
        @io.write("\n")
      else
        candidates.each do |lead|
          Log.out("refinements", "#{lead.path}:#{lead.line} #{lead.dimension} #{lead.kind} #{lead.confidence}: #{lead.proposed}", io: @io)
          Log.out("refinements", "  acceptance: #{lead.acceptance}", io: @io)
          Log.out("refinements", "  evidence: #{lead.evidence}", io: @io)
        end
      end
      Result.new(status: "PASS",
                 reason: "#{candidates.size} refinement leads; advisory, nothing changed",
                 reply: candidates.first(3).map { |lead| "#{lead.path}:#{lead.line} #{lead.kind}" }.join(", "))
    rescue ArgumentError, SystemCallError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    end

    def plan(paths)
      return Result.new(status: "REFUSED", reason: "repository scans are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      files = Scan.files(@root, paths.empty? ? Fix.core_paths(@root) : paths)
      scan = Scan.new(files, root: @root).run
      planned = scan.findings.count { |finding| emit_plan(finding) }
      scan_result(scan, detail: "#{planned} with extraction plans")
    rescue ArgumentError, SystemCallError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    end

    def emit_plan(finding)
      source_lines = File.readlines(File.join(@root, finding.path), encoding: "UTF-8")
      blocks = RepairPlan.blocks(source_lines, finding.line)
      return false if blocks.empty?

      detail = blocks.map { |block| "extract #{block[:name]} at #{block[:first_line]} (#{block[:body_lines]} lines)" }.join(", ")
      Log.out("plan", "#{finding.path}:#{finding.line}: #{detail}", io: @io)
      true
    rescue SystemCallError
      false
    end

    # Build tools can check explicitly named artifacts outside the checkout.
    # No directory walk, model, write or implicit scope is permitted.
    def lint(paths)
      return Result.new(status: "REFUSED", reason: "lint is prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)
      return Result.new(status: "REFUSED", reason: "lint requires explicit files", reply: "") if paths.empty?

      findings = []
      skipped = {}
      observed = { binaries: 0, declared: 0 }
      files = paths.map { |path| File.expand_path(path) }.uniq
      files.each do |file|
        scan = Scan.new([File.basename(file)], root: File.dirname(file)).run
        scan.findings.each do |finding|
          finding.path = file
          findings << finding
          Log.finding(finding, io: @io)
        end
        scan.skipped.each { |_, reason| skipped[file] = reason }
        observed[:binaries] += scan.binaries.size
        observed[:declared] += scan.declared.size
      end
      skipped.each { |file, reason| Log.out("law", "not scanned #{file}: #{reason}", io: @io) }
      measured = files.size - skipped.size
      status = findings.any? ? "FAIL" : measured.zero? || skipped.any? ? "INCONCLUSIVE" : "PASS"
      Result.new(status: status,
                 reason: "#{findings.size} findings; #{measured} measured#{observed_note(**observed)}, " \
                         "#{skipped.size} unmeasured files", reply: "")
    end

    def photo_review(paths)
      if ProductionHost.detected?(env: @env)
        return finish(Result.new(status: "REFUSED", reason: "photographic review is prohibited on vm23", reply: ""))
      end

      council = Provider.council_from_env(@env)
      perception = Perception.from_env(root: @root, ledger: @ledger, env: @env,
                                       council: council, photos_only: true)
      unless perception && council
        return finish(Result.new(status: "INCONCLUSIVE", reason: "configure MASTER_VISION_MODEL and three MASTER_COUNCIL_MODELS; local-only by default, or set MASTER_ALLOW_EXTERNAL_REVIEW=1 for configured external vision", reply: ""))
      end

      review = perception.compare_photographs(paths)
      @io.puts JSON.pretty_generate(review)
      EXIT_CODES.fetch(review.fetch(:status))
    rescue Provider::Error, ArgumentError, SystemCallError => e
      finish(Result.new(status: "INCONCLUSIVE", reason: e.message, reply: ""))
    end

    # Deterministic screen evidence for one Rails app; no model runs.
    def capture(args)
      return Result.new(status: "REFUSED", reason: "Rails capture is prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      app, flag, value = args
      limit = Integer(value, 10, exception: false) if value
      unless app && !app.start_with?("-") && (args.one? || (args.size == 3 && flag == "--limit" && limit&.positive?))
        return Result.new(status: "REFUSED", reason: "usage: master capture RAILS/APP [--limit POSITIVE_INTEGER]", reply: "")
      end

      require_relative "../../tools/rails/operator/capture"
      options = limit ? { limit: limit } : {}
      outcome = RailsCapture.new(root: @root, app:, ledger: @ledger, io: @io, **options).run
      verb = outcome[:removed] ? "removed obsolete" : "not reached, kept"
      outcome[:stale].each { |path| Log.out("capture", "#{verb} #{path}", io: @io) }
      Log.out("capture", "evidence #{outcome[:evidence]}", io: @io)
      Result.new(status: outcome[:status], reply: "",
                 reason: "#{outcome[:pages]} route shapes; #{outcome[:stale].size} screenshots #{outcome[:removed] ? "removed as obsolete" : "kept: crawl stopped before reaching them"}")
    rescue ArgumentError, KeyError, LoadError, SystemCallError => e
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    end

    # master grep REGEX [PATH ...]: tracked text files only, Ruby only.
    def repo_grep(args)
      return Result.new(status: "REFUSED", reason: "repository searches are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      require_relative "repo_tools"
      pattern, *paths = args
      return Result.new(status: "REFUSED", reason: "grep needs a pattern", reply: "") if pattern.to_s.empty?

      hits, more = RepoTools.grep(@root, pattern, RepoTools.pathspecs(@root, paths))
      hits.each { |hit| @io.puts hit }
      Log.out("grep", "#{more} more matches not shown; narrow the pattern or the paths", io: @io) if more.positive?
      Result.new(status: "PASS", reply: "", reason: "#{hits.size + more} matches")
    rescue RegexpError, ArgumentError => e
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    end

    def repo_read(args)
      return Result.new(status: "REFUSED", reason: "repository reads are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)
      return Result.new(status: "REFUSED", reason: "usage: master read PATH", reply: "") unless args.one? && !args.first.empty?

      require_relative "repo_tools"
      text = RepoTools.read_file(@root, args.first)
      @io.write(text)
      Result.new(status: "PASS", reason: "#{text.bytesize} bytes read locally; no model", reply: "")
    rescue ArgumentError, SystemCallError, IOError => error
      Result.new(status: "REFUSED", reason: error.message, reply: "")
    end

    # master affected: the test commands a working change most likely touches.
    def affected(_args)
      return Result.new(status: "REFUSED", reason: "repository scans are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      require_relative "repo_tools"
      commands = RepoTools.affected(@root)
      commands.each { |dir, command| Log.out("affected", "#{dir}: #{command.join(' ')}", io: @io) }
      Log.out("affected", "a selection for quick iteration, not proof; run the full suites before committing", io: @io)
      Result.new(status: "PASS", reply: "", reason: "#{commands.size} suites selected")
    rescue ArgumentError => e
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    end

    # master probe URL SELECTOR ... [--width N] [--theme dark|light]
    def probe(args)
      return Result.new(status: "REFUSED", reason: "probe is prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      require_relative "probe"
      args = args.dup
      width = args.index("--width") ? Integer(args.slice!(args.index("--width"), 2).last) : 390
      theme = args.index("--theme") ? args.slice!(args.index("--theme"), 2).last : "dark"
      url, *selectors = args
      found = Probe.new(root: @root, url:, selectors:, width:, theme:).run
      found.each do |selector, elements|
        Log.out("probe", "#{selector}: #{elements.size} matched at #{width} #{theme}", io: @io)
        elements.each_with_index { |element, index| report_probe(selector, index, element) }
      end
      Result.new(status: "PASS", reply: "", reason: "#{found.values.sum(&:size)} elements measured")
    rescue ArgumentError, KeyError, IndexError, TypeError, LoadError => e
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    end

    def report_probe(selector, index, element)
      unit = "probe"
      Log.out(unit, "[#{index}] #{selector} \"#{element['text']}\" box #{element['box'].join(',')} ground #{element['ground']} " \
                    "contrast #{element['contrast'] || 'unknown'}", io: @io)
      element["computed"].each { |name, value| Log.out(unit, "computed #{name}: #{value}", io: @io) }
      element["rules"].each do |rule|
        Log.out(unit, "rule #{rule['selector']} (#{rule['sheet']}) #{rule['declarations'].join('; ')}", io: @io)
        rule["sources"].each { |source| Log.out(unit, "source #{source}", io: @io) }
      end
    end

    # Applies the council rule to three members' ballots: a measured cause, two
    # KEEP and no REJECT. BALLOTS.json: {"candidates": {id: {"text": ..., "cause": ...}},
    # "members": {role: {"label": text, "votes": {id: ballot}}}}
    def council_tally(args)
      file = args.fetch(0)
      data = JSON.parse(File.read(file))
      candidates = data.fetch("candidates")
      members = data.fetch("members")
      labels = members.values.map { |member| member.fetch("label").to_s }
      raise ArgumentError, "a council has three members with distinct labels" unless members.size == 3 && labels.uniq.size == 3

      ballots = members.transform_values { |member| tally_votes(member.fetch("votes"), candidates) }
      unproven = candidates.reject { |_, candidate| candidate.is_a?(Hash) && !candidate["cause"].to_s.strip.empty? }.keys
      qualified = Council.shortlist(candidates, ballots) - unproven
      candidates.each_key do |id|
        decisions = ballots.values.map { |votes| votes.fetch(id).fetch("decision") }
        verdict = if qualified.include?(id) then "qualified"
                  elsif unproven.include?(id) then "not qualified: no measured cause"
                  else "not qualified"
                  end
        Log.out("council", "#{id} #{decisions.join(' ')} #{verdict}", io: @io)
      end
      @ledger.record(tool: "screen_council", target: File.expand_path(file), ok: true,
                     before: Digest::SHA256.file(file).hexdigest,
                     output: JSON.generate(members: members.transform_values { |member| member.fetch("label") }, qualified:))
      Result.new(status: "PASS", reply: "",
                 reason: "#{qualified.size} of #{candidates.size} candidates qualified; members #{labels.join(', ')}")
    rescue ArgumentError, KeyError, IndexError, JSON::ParserError, SystemCallError => e
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    end

    def tally_votes(votes, candidates)
      raise ArgumentError, "every member votes on every candidate" unless votes.keys.sort == candidates.keys.sort
      unless votes.values.all? { |vote| Council.valid_vote?(vote) }
        raise ArgumentError, "a ballot needs KEEP, REJECT or INCONCLUSIVE and a reason"
      end

      votes
    end

    def sandbox(args)
      unless args.uniq == args && (args - %w[--images --json]).empty?
        Log.out("sandbox", "usage: sandbox [--images] [--json]", io: @io)
        return 1
      end

      require_relative "sandbox"
      report = Sandbox.inspect_host(images: args.include?("--images"))
      @ledger.record(tool: "sandbox_probe", target: "sandbox", ok: report.fetch(:status) == "PASS", output: JSON.generate(report))
      if args.include?("--json")
        @io.puts JSON.pretty_generate(report)
      else
        report.each { |name, value| Log.out("sandbox", "#{name}: #{value}", io: @io) unless name == :deviations }
        report.fetch(:deviations).each do |gap|
          Log.out("sandbox", "#{gap.fetch(:rule)}: observed #{gap.fetch(:observed)}; expected #{gap.fetch(:expected)}", io: @io)
        end
      end
      EXIT_CODES.fetch(report.fetch(:status))
    end

    def law(args)
      return law_diff(args.drop(1)) if args.first == "--diff"

      constitution = Constitution.load
      if args.empty?
        @io.puts constitution.law_ids
      elsif args.first == "--evidence"
        law_evidence(constitution, args.drop(1))
      elsif args == ["--digest"]
        @io.puts constitution.digest_text
      elsif args == ["--audit"]
        law_audit(constitution)
      elsif args == ["--sources"]
        @io.puts craft_source_listing(constitution)
      elsif args.first == "--related" && args.size == 2
        @io.puts JSON.pretty_generate(constitution.related_laws(args.last))
      elsif args.first == "--search"
        @io.puts constitution.search_laws(args.drop(1).join(" "))
      else
        @io.puts args.map { |id| constitution.lookup_law(id) }.join("\n")
      end
      0
    rescue ArgumentError, SystemCallError => e
      Log.out("law", "INCONCLUSIVE #{e.message}", io: @io)
      2
    end

    # Craft lineages inform the laws; each reference carries its evidence class.
    def craft_source_listing(constitution)
      sources = constitution.data.fetch("craft_sources")
      JSON.pretty_generate(sources.fetch("references").transform_values do |entry|
        entry.merge("evidence_class" => entry.fetch("evidence_class", sources.fetch("evidence_class")))
      end)
    end

    # The index is semantic; the complete Git patch also exposes comments,
    # ordering, formatting and non-law metadata changes.
    def law_diff(args)
      raise ArgumentError, "usage: law --diff REF" unless args.size == 1 && !args.first.empty?

      path = "MASTER/constitution.yml"
      ref = law_git("rev-parse", "--verify", "--end-of-options", "#{args.first}^{commit}").strip
      before = Constitution.new(law_git("show", "#{ref}:#{path}"))
      current_path = File.join(@root, path)
      after = Constitution.load(current_path)
      patch = law_git("diff", "--no-ext-diff", "--no-textconv", "--no-color", ref, "--", path)
      raise ArgumentError, "constitution changed during review; retry" unless File.read(current_path, encoding: "UTF-8") == after.text

      @io.puts "base: #{ref}"
      @io.puts "working constitution: #{after.source_blob}"
      changes = after.changes_from(before)
      @io.puts "#{changes.size} law location(s) changed"
      changes.each { |row| @io.puts "#{row.fetch(:state)}: #{row.fetch(:location)}" }
      @io.write(patch)
      0
    rescue KeyError, Psych::Exception => error
      raise ArgumentError, "invalid constitution: #{error.message}"
    end

    def law_git(*args)
      output, error, status = Open3.capture3("git", "-C", @root, *args)
      raise ArgumentError, "git #{args.first} failed: #{error.strip}" unless status.success?

      output
    end

    def law_evidence(constitution, ids)
      guide = constitution.evidence_guide
      ids = guide.keys if ids.empty?
      ids.each do |id|
        row = guide.fetch(id) { raise ArgumentError, "unknown law #{id}" }
        Log.out("law", "#{id}: #{row.fetch('types').join(', ')}; #{row.fetch('criterion')}", io: @io)
      end
    end

    def law_audit(constitution)
      audit = constitution.law_audit
      Log.out("law", "#{audit.size} laws; #{audit.count { |_, row| row.fetch(:depth) }} with constitutional elaborations", io: @io)
      Log.out("law", "#{audit.count { |_, row| row.fetch(:detectors).any? }} laws have registered narrow detectors; not full-law proof", io: @io)
      audit.each do |id, row|
        names = row.fetch(:detectors)
        enforcement = names.empty? ? "judgment" : "detectors #{names.join(', ')}"
        Log.out("law", "#{id}: #{enforcement}; evidence #{row.fetch(:evidence).join(', ')}", io: @io)
      end
    end

    def agent_contracts(args)
      constitution = Constitution.load
      case args
      when ["--write"]
        constitution.write_contracts(@root)
      when ["--check"], []
        # Verify against the canonical source; no provider or model is needed.
      else
        Log.out("law", "usage: agent-contracts --check | --write", io: @io)
        return 1
      end
      errors = constitution.contract_errors(read: ->(path) do
        file = File.join(@root, path)
        File.file?(file) ? File.read(file, encoding: "UTF-8") : nil
      end)
      errors.each { |path| Log.out("law", "stale or missing agent contract: #{path}", io: @io) }
      Log.out("law", "constitution #{constitution.version} sha #{constitution.digest}: #{errors.empty? ? 'PASS' : 'FAIL'}", io: @io)
      errors.empty? ? 0 : 1
    end
  end
end
