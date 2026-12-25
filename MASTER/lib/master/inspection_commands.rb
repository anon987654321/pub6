# frozen_string_literal: true

require "time"

require "json"
require "open3"
require "shellwords"
require_relative "log"
require_relative "repair"
require_relative "refinements"
require_relative "receipts"

module Master
  # Explicit inspection commands; share the CLI's root, ledger and output.
  module InspectionCommands
    # A flag-shaped token no parse consumes would silently become a path.
    def unknown_flags(args, known)
      args.grep(/\A--/) - known
    end

    def check(paths)
      return Result.new(status: "REFUSED", reason: "repository scans are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)
      unless (unknown = unknown_flags(paths, [])).empty?
        return Result.new(status: "REFUSED", reason: "unknown flag: #{unknown.join(' ')}; usage: master check [PATH]", reply: "")
      end

      scope = paths.empty? ? Fix.core_paths(@root) : paths
      # BASE=ref restricts the scan to files changed since that revision
      # (committed + index + working tree), matching the rails_lint pattern.
      # Full-tree behaviour is unchanged when BASE is unset.
      files = if ENV["BASE"].to_s.strip.empty?
                Scan.files(@root, scope)
              else
                Scan.changed_files(@root, paths: scope, base: ENV["BASE"])
              end
      scan = Scan.new(files, root: @root).run
      heat_tag(scan.findings).each { |f| Log.finding(f, io: @io) }
      detail = ENV["BASE"].to_s.strip.empty? ? nil : "incremental since #{ENV['BASE'].strip}"
      scan_result(scan, detail: detail)
    rescue ArgumentError, SystemCallError, IOError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    end

    def scan_result(scan, detail: nil)
      # The summary counts the fixtures; only a gap needs its path named.
      gaps = scan.skipped.reject { |_, reason| reason == Scan::FIXTURE_REASON }
      gaps.each { |path, reason| Log.out("law", "not scanned #{path}: #{reason}", io: @io) }
      measured = scan.files.size - scan.skipped.size
      # Host capability gaps are named skips, not silent "0 findings".
      caps = Array(scan.capability_skips)
      caps.each { |name| Log.out("law", "capability skip: #{name}", io: @io) }
      status = scan.findings.any? ? "FAIL" : measured.zero? || gaps.any? ? "INCONCLUSIVE" : "PASS"
      summary = "#{scan.findings.size} findings; #{measured} measured#{binary_note(scan)}, #{gaps.size} unmeasured#{gap_tally(gaps)}, " \
                "#{scan.skipped.size - gaps.size} intentional fixtures"
      cap_note = caps.empty? ? nil : "capability-skips: #{caps.join(',')}"
      Result.new(status: status, reason: [summary, detail, cap_note].compact.join("; "), reply: "")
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
      unless (unknown = unknown_flags(paths, %w[--json])).empty?
        return Result.new(status: "REFUSED", reason: "unknown flag: #{unknown.join(' ')}; usage: master refinements [TREE|PATH] [--json]", reply: "")
      end

      json = paths.delete("--json")
      candidates = Master::Refinements.discover(root: @root, paths: paths, limit: Master::Refinements::MAX_LEADS)
      if json
        @io.write(JSON.generate(schema: 1, candidates: candidates.map(&:to_h)))
        @io.write("\n")
      else
        # Leads that share one proposal, acceptance and evidence print that
        # block once. Repeating identical text per path buries the paths, so the
        # remaining locations follow on one line.
        detail = ->(lead) { [lead.dimension, lead.kind, lead.confidence, lead.proposed, lead.acceptance, lead.evidence] }
        candidates.chunk_while { |left, right| detail.call(left) == detail.call(right) }.each do |group|
          lead = group.first
          Log.out("refinements", "#{Copyable.path(lead.path, line: lead.line)} #{lead.dimension} #{lead.kind} #{lead.confidence}: #{lead.proposed}", io: @io)
          Log.out("refinements", "  acceptance: #{lead.acceptance}", io: @io)
          Log.out("refinements", "  evidence: #{lead.evidence}", io: @io)
          next if group.one?

          Log.out("refinements", "  also: #{group.drop(1).map { |other| Copyable.path(other.path, line: other.line) }.join(', ')}", io: @io)
        end
      end
      Result.new(status: "PASS",
                 reason: "#{candidates.size} refinement leads; advisory, nothing changed",
                 reply: candidates.first(3).map { |lead| "#{Copyable.path(lead.path, line: lead.line)} #{lead.kind}" }.join(", "))
    rescue ArgumentError, SystemCallError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    end

    def plan(paths)
      return Result.new(status: "REFUSED", reason: "repository scans are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)
      unless (unknown = unknown_flags(paths, [])).empty?
        return Result.new(status: "REFUSED", reason: "unknown flag: #{unknown.join(' ')}; usage: master plan [TREE|PATH]", reply: "")
      end

      files = Scan.files(@root, paths.empty? ? Fix.core_paths(@root) : paths)
      scan = Scan.new(files, root: @root).run
      planned = scan.findings.count { |finding| emit_plan(finding) }
      survey = emit_architecture_survey(scan.measure)
      scan_result(scan, detail: "#{planned} with extraction plans; #{survey.size} counterfactual strategies measured")
    rescue ArgumentError, SystemCallError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    end

    # The same six-strategy measure /fix uses to reject unjustified growth,
    # shown to the operator without a model. Counts are leads, never deletion
    # orders: each candidate still needs behaviour proof.
    def emit_architecture_survey(measure)
      survey = Scan.architecture_survey(measure)
      counts = Scan.architecture_counts(measure.fetch(:architecture))
      Log.out("plan", "architecture survey: #{survey.map { |name, count| "#{name}=#{count}" }.join(' ')}", io: @io)
      Log.out("plan", "architecture inventory: files=#{counts[:files]} directories=#{counts[:directories]} " \
                      "depth=#{counts[:depth]} duplicate_excess_paths=#{counts[:duplicate_excess_paths]} " \
                      "duplicate_excess_methods=#{counts[:duplicate_excess_methods]}", io: @io)
      survey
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
          finding.path = Copyable.relative(@root, file)
          findings << finding
          Log.finding(finding, io: @io)
        end
        scan.skipped.each { |_, reason| skipped[file] = reason }
        observed[:binaries] += scan.binaries.size
        observed[:declared] += scan.declared.size
      end
      skipped.each { |file, reason| Log.out("law", "not scanned #{Copyable.relative(@root, file)}: #{reason}", io: @io) }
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

      text = RepoTools.read_file(@root, args.first)
      @io.write(text)
      Result.new(status: "PASS", reason: "#{text.bytesize} bytes read locally; no model", reply: "")
    rescue ArgumentError, SystemCallError, IOError => error
      Result.new(status: "REFUSED", reason: error.message, reply: "")
    end

    # master affected [--base REF] [--json]: tests selected by working or committed changes.
    def affected(args)
      return Result.new(status: "REFUSED", reason: "repository scans are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      args = args.dup
      json = !args.reject! { |arg| arg == "--json" }.nil?
      unless args.empty? || (args.size == 2 && args.first == "--base" && !args.last.start_with?("-"))
        return Result.new(status: "REFUSED", reason: "usage: master affected [--base REF] [--json]", reply: "")
      end

      changes = args.empty? ? RepoTools.changed(@root) : RepoTools.changed(@root, base: args.last)
      commands = RepoTools.affected(@root, changes)
      if json
        suites = commands.map { |dir, command| { root: dir, command: } }
        @io.puts(JSON.generate(schema: 1, base: args.last, changes: changes.sort, suites:, proof: false))
      else
        commands.each do |dir, command|
          Log.out("affected", "#{Shellwords.join(['cd', dir])} && #{Shellwords.join(command)}", io: @io)
        end
        Log.out("affected", "a selection for quick iteration, not proof; run the full suites before committing", io: @io)
      end
      Result.new(status: "PASS", reply: "", reason: "#{commands.size} suites selected")
    rescue ArgumentError => e
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    end

    # master ext-tracked ROOT [PATH ...] — tracked text files in an authorised
    # external git root, read-only; nothing crosses the boundary.
    def ext_tracked(args)
      return Result.new(status: "REFUSED", reason: "external root observation is prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)
      return Result.new(status: "REFUSED", reason: "usage: master ext-tracked ROOT [PATH ...]", reply: "") unless args.any?

      root = args.shift
      paths = RepoTools.pathspecs(root, args)
      files = ExternalRoot.tracked(root, paths)
      files.each { |path| @io.puts path }
      Result.new(status: "PASS", reply: "", reason: "#{files.size} tracked files observed read-only")
    rescue ArgumentError, SystemCallError, IOError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    end

    # master ext-read ROOT PATH — read one tracked file from an authorised
    # external git root, read-only.
    def ext_read(args)
      return Result.new(status: "REFUSED", reason: "external root reads are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)
      return Result.new(status: "REFUSED", reason: "usage: master ext-read ROOT PATH", reply: "") unless args.size == 2

      root, path = args
      text = ExternalRoot.read_file(root, path)
      @io.write(text)
      Result.new(status: "PASS", reason: "#{text.bytesize} bytes read read-only; no local effect", reply: "")
    rescue ArgumentError, SystemCallError, IOError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    end

    # master ext-grep ROOT REGEX [PATH ...] — grep tracked files in an
    # authorised external git root, read-only and bounded.
    def ext_grep(args)
      return Result.new(status: "REFUSED", reason: "external root searches are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)
      return Result.new(status: "REFUSED", reason: "usage: master ext-grep ROOT REGEX [PATH ...]", reply: "") unless args.size >= 2

      root = args.shift
      pattern = args.shift
      paths = RepoTools.pathspecs(root, args)
      hits, more = ExternalRoot.grep(root, pattern, paths)
      hits.each { |hit| @io.puts hit }
      Log.out("grep", "#{more} more matches not shown; narrow the pattern or the paths", io: @io) if more.positive?
      Result.new(status: "PASS", reply: "", reason: "#{hits.size + more} matches observed read-only")
    rescue RegexpError, ArgumentError => e
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    end

    # master ext-changed ROOT — changed files in an authorised external git
    # root, read-only.
    def ext_changed(args)
      return Result.new(status: "REFUSED", reason: "external root change inventory is prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)
      return Result.new(status: "REFUSED", reason: "usage: master ext-changed ROOT", reply: "") unless args.one?

      changes = ExternalRoot.changed(args.first)
      changes.each { |path| @io.puts path }
      Result.new(status: "PASS", reply: "", reason: "#{changes.size} changed files observed read-only")
    rescue ArgumentError, SystemCallError, IOError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    end

    # master probe URL SELECTOR ... [--width N] [--theme dark|light]
    def probe(args)
      return Result.new(status: "REFUSED", reason: "probe is prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      require_relative "probe"
      args = args.dup
      width = args.index("--width") ? Integer(args.slice!(args.index("--width"), 2).last) : 390
      theme = args.index("--theme") ? args.slice!(args.index("--theme"), 2).last : "dark"
      proof = args.delete("--proof")
      url, *selectors = args
      found = Probe.new(root: @root, url:, selectors:, width:, theme:).run
      found.each do |selector, elements|
        Log.out("probe", "#{selector}: #{elements.size} matched at #{width} #{theme}", io: @io)
        elements.each_with_index { |element, index| report_probe(selector, index, element) }
      end
      if proof
        timing = found.values.flat_map(&:itself).map { |el| el["timing"] }.compact
        @io.puts JSON.generate(proof: { url:, width:, theme:, elements: found.values.sum(&:size), timing: })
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
        Log.out("sandbox", "usage: master sandbox [--images] [--json]", io: @io)
        return 1
      end

      require_relative "execution"
      report = Sandbox.inspect_host(images: args.include?("--images"))
      @ledger.record(tool: "sandbox_probe", target: "sandbox", ok: report.fetch(:status) == "PASS", output: JSON.generate(report))
      if args.include?("--json")
        @io.puts JSON.pretty_generate({ schema: 1, **report })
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
      return law_reload(args.drop(1)) if args.first == "--reload" || args.first == "reload"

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
      raise ArgumentError, "usage: master law --diff REF" unless args.size == 1 && !args.first.empty?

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
      candidates = after.contradiction_candidates(before)
      candidates.each do |row|
        @io.puts "contradiction-candidate: #{row.fetch(:kind)} #{row.fetch(:location)}: #{row.fetch(:flip)}"
      end
      @io.write(patch)
      0
    rescue KeyError, Psych::Exception => error
      raise ArgumentError, "invalid constitution: #{error.message}"
    end

    # master law reload PATH --reason REASON — reload the constitution from a
    # path and record why, where and what changed. Read-only diagnosis; no
    # change to the working tree.
    def law_reload(args)
      raise ArgumentError, "usage: master law reload PATH --reason REASON" unless args.size >= 2

      path = args.first
      reason_idx = args.index("--reason")
      raise ArgumentError, "usage: master law reload PATH --reason REASON" unless reason_idx && reason_idx + 1 < args.size
      reason = args[reason_idx + 1]

      snapshot = Constitution.reload(path, reason: reason)
      event = Constitution.reload_history.last
      @io.puts "law0: reload recorded at #{event.fetch(:at)}"
      @io.puts "law0: reason: #{event.fetch(:reason)}"
      @io.puts "law0: root: #{event.fetch(:root)}"
      @io.puts "law0: changed_paths: #{event.fetch(:changed_paths).size}"
      event.fetch(:changed_paths).each { |row| @io.puts "law0:   #{row.fetch(:state)}: #{row.fetch(:location)}" }
      @io.puts "law0: constitution digest #{snapshot.digest[0, 12]} source_blob #{snapshot.source_blob[0, 12]}"
      0
    rescue ArgumentError => e
      Log.out("law", "INCONCLUSIVE #{e.message}", io: @io)
      2
    end

    # master dmesg — every receipt as one plain event line from the existing
    # journal. --follow tails appends; --failed, --mission, --json and --last
    # bound the view. Nothing here writes a second log.
    def dmesg(args)
      return Result.new(status: "REFUSED", reason: "receipts are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      report = Dmesg.new(base: state_dir, io: @io, input: @input, env: @env).run(args)
      warnings = report.fetch(:warnings)
      if warnings.any?
        Result.new(status: "INCONCLUSIVE",
                   reason: "#{report.fetch(:count)} events; #{warnings.join('; ')}", reply: "")
      else
        Result.new(status: "PASS", reason: "#{report.fetch(:count)} events", reply: "")
      end
    rescue Dmesg::Error => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    rescue ArgumentError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    end

    # master render --toolkit — one deterministic line for the whole visual
    # surface. The tokens are the manifest; no screenshot or second report.
    def render(args)
      unless args == ["--toolkit"]
        return Result.new(status: "REFUSED", reason: "usage: master render --toolkit", reply: "")
      end

      require_relative "fix_targets"
      Log.out("render", Render.toolkit, io: @io)
      Result.new(status: "PASS", reason: "toolkit manifest", reply: "")
    rescue ArgumentError, Psych::Exception => e
      Result.new(status: "REFUSED", reason: "invalid design tokens: #{e.message}", reply: "")
    end

    # master receipts — redacted run-specific receipt of the event ledger;
    # metadata only, no file content, safe to expose.
    def receipts(_args)
      return Result.new(status: "REFUSED", reason: "receipts are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      require_relative "receipts"
      ledger = Ledger.new(dir: state_dir, read_only: true)
      redacted = ledger.redacted_receipts
      redacted.each { |r| @io.puts JSON.generate(r) }
      summary = ledger.redacted_summary
      Log.out("receipts", "receipts:#{summary[:receipts]} writes:#{summary[:writes]} unreviewed:#{summary[:unreviewed]} verification:#{summary[:verification]}", io: @io)
      Result.new(status: "PASS", reply: "", reason: "#{summary[:receipts]} receipts redacted and exposed")
    rescue ArgumentError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    end

    # master provenance [--json] — measured model performance and per-accepted
    # repair cost and latency from the existing receipt ledger. Read-only;
    # no prompt text or credentials.
    def provenance(args)
      return Result.new(status: "REFUSED", reason: "provenance is prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)
      return Result.new(status: "REFUSED", reason: "unknown flag: #{unknown_flags(args, %w[--json --outcomes]).join(' ')}", reply: "") unless unknown_flags(args, %w[--json --outcomes]).empty?

      json = args.delete("--json")
      outcomes = args.delete("--outcomes")
      require_relative "receipts"
      ledger = Ledger.new(dir: state_dir, read_only: true)
      rows = Provenance.stats(ledger.receipts)
      accepted = Provenance.accepted_repair_stats(ledger.receipts)
      return Result.new(status: "INCONCLUSIVE", reply: "", reason: "no provenance receipts") if rows.empty? && accepted.empty?

      report_provenance(json, rows, accepted, outcomes ? Provenance.outcome_stats(ledger.receipts) : nil)
      reason = "#{rows.size} model routes measured"
      reason += "; #{accepted.size} accepted repairs measured" unless accepted.empty?
      Result.new(status: "PASS", reply: "", reason: reason)
    rescue ArgumentError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    end

    def report_provenance(json, rows, accepted, outcome_rows)
      if json
        payload = { schema: 1, routes: rows, accepted_repairs: accepted }
        payload[:outcomes] = outcome_rows if outcome_rows
        @io.puts JSON.generate(payload)
        return
      end
      rows.each do |row|
        detail = row.slice(:calls, :measured, :avg_latency_ms, :input_tokens, :output_tokens,
                           :cache_read_tokens, :cache_write_tokens, :cost, :cost_currency,
                           :cost_mixed_currencies, :cost_unavailable).map { |key, value| "#{key} #{value}" }
        @io.puts("provenance: #{row[:provider]}:#{row[:model]} #{row[:role]}; #{detail.join('; ')}")
      end
      accepted.each do |row|
        detail = row.slice(:calls, :measured, :latency_ms, :cost, :cost_currency, :cost_mixed_currencies,
                           :cost_unavailable, :input_tokens, :output_tokens, :cache_read_tokens, :cache_write_tokens)
                    .map { |key, value| "#{key} #{value}" }
        @io.puts("provenance: accepted repair #{row[:commit]}; #{detail.join('; ')}")
      end
      (outcome_rows || []).each do |row|
        detail = row.slice(:calls, :measured, :avg_latency_ms, :input_tokens, :output_tokens,
                           :cache_read_tokens, :cache_write_tokens, :cost, :cost_currency,
                           :cost_mixed_currencies, :cost_unavailable).map { |key, value| "#{key} #{value}" }
        @io.puts("outcome: #{row[:outcome]}; #{detail.join('; ')}")
      end
    end

    # master council-admit — check candidate-level consensus for council
    # admission. Two affirmative votes and no explicit veto; abstention is
    # not consent. Metadata only; never runs a reviewer.
    def council_admit(args)
      return Result.new(status: "REFUSED", reason: "council inspection is local and off production", reply: "") if ProductionHost.detected?(env: @env)
      return Result.new(status: "REFUSED", reason: "usage: master council-admit RECEIPT_ID [CANDIDATE_ID ...]", reply: "") unless args.any?

      require_relative "council"
      report = CouncilReport.new(base: state_dir, root: @root, session: @ledger, env: @env, io: @io)

      receipt = report.send(:find_receipt, args.first)
      return Result.new(status: "REFUSED", reason: "council receipt not found: #{args.first}", reply: "") unless receipt

      candidates = report.send(:candidates_from_receipt, receipt)
      return Result.new(status: "REFUSED", reason: "no candidates recorded on receipt #{args.first}", reply: "") if candidates.empty?

      requested = args[1..].empty? ? candidates.keys : args[1..]
      admissions = requested.map { |id| Council.candidate_admission(receipt, id, candidates) }

      admissions.each { |a| @io.puts("#{a[:id]}: #{a[:decision]} (#{a[:keep]}/#{a[:total]} keep#{a[:reject] ? '; veto present' : ''})") }

      all_kept = admissions.all? { |a| a[:decision] == "KEEP" }
      Result.new(status: all_kept ? "PASS" : "INCONCLUSIVE", reply: "",
                 reason: "#{admissions.size} candidate(s) admitted; #{admissions.count { |a| a[:decision] != 'KEEP' }} not admitted")
    rescue JSON::ParserError, KeyError, TypeError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    end

    # master event-replay [RECEIPT_ID] — replay ledger events in canonical
    # order, metadata only, read-only. Without an ID replays from the start.
    def event_replay(args)
      return Result.new(status: "REFUSED", reason: "event replay is prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      require_relative "receipts"
      ledger = Ledger.new(dir: state_dir, read_only: true)
      receipts = ledger.receipts
      return Result.new(status: "PASS", reply: "", reason: "no events recorded") if receipts.empty?

      if args.any?
        start_id = args.first
        idx = receipts.index { |r| r.id == start_id }
        return Result.new(status: "REFUSED", reason: "receipt not found: #{start_id}", reply: "") unless idx
        receipts = receipts[idx..]
      end

      receipts.each do |r|
        @io.puts("#{r.at} #{r.id} #{r.tool} #{r.target || '-'} ok=#{r.ok} exit=#{r.exit}")
      end
      Result.new(status: "PASS", reply: "", reason: "#{receipts.size} events replayed")
    rescue ArgumentError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    end

    # master capability-graph — list the capability ownership graph:
    # every runtime capability, its owner module, execution boundary, and
    # production restriction. Metadata only; never grants or revokes.
    def capability_graph(_args)
      return Result.new(status: "REFUSED", reason: "capability graph is prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      Master::CapabilityGraph.capabilities.each do |name, meta|
        @io.puts("#{name}: owner=#{meta[:owner]} boundary=#{meta[:boundary]} production=#{meta[:production]}")
      end
      @io.puts(Master::CapabilityGraph.summary)
      Result.new(status: "PASS", reply: "", reason: "#{Master::CapabilityGraph.capabilities.size} capabilities mapped")
    rescue ArgumentError => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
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
        Log.out("law", "usage: master agent-contracts --check | --write", io: @io)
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

  # `master dmesg` reads the receipt journal as plain events. It owns no
  # second log: every line comes from an existing receipt, and nothing is
  # written back.
  class Dmesg
    Error = Class.new(StandardError)
    USAGE = "usage: master dmesg [--follow] [--failed] [--mission ID] [--json] [--last N]"
    JOURNAL = "receipts.jsonl"
    MISSION_ID = /\A[0-9a-f]{32}\z/
    STATUSES = %w[PASS FAIL INCONCLUSIVE REFUSED].freeze

    Event = Struct.new(:source, :at, :id, :status, :target, :action, :exit, :verification, :verified,
                       keyword_init: true)

    def initialize(base:, io:, input: $stdin, env: ENV, clock: -> { Time.now.utc }, sleeper: ->(seconds) { sleep seconds })
      @base = base
      @io = io
      @input = input
      @env = env
      @clock = clock
      @sleeper = sleeper
    end

    def run(args, stop: nil)
      options = parse(args)
      events, warnings = read_events(options.fetch(:dir))
      events = events.select { |event| event.status != "PASS" } if options.fetch(:failed)
      events = events.last(options.fetch(:last)) if options.fetch(:last)
      emit(events, json: options.fetch(:json))
      follow(options, stop: stop) if options.fetch(:follow)
      { count: events.size, warnings: warnings }
    end

    private

    def parse(args)
      options = { dir: @base, follow: false, failed: false, json: false, last: nil }
      until args.empty?
        argument = args.shift
        case argument
        when "--follow" then options[:follow] = true
        when "--failed" then options[:failed] = true
        when "--json" then options[:json] = true
        when "--mission" then options[:dir] = mission_dir(args.shift)
        when "--last" then options[:last] = count(args.shift)
        else raise Error, USAGE
        end
      end
      options
    end

    def mission_dir(id)
      raise Error, USAGE unless id&.match?(MISSION_ID)

      dir = File.join(@base, "repair", id)
      raise Error, "mission not found: #{id}" unless File.directory?(dir) && !File.symlink?(dir)

      dir
    end

    def count(value)
      raise Error, USAGE unless value&.match?(/\A[1-9][0-9]*\z/)

      value.to_i
    end

    def read_events(dir)
      warnings = []
      events = journal_paths(dir).flat_map do |path|
        receipts, notes = read_journal(path)
        warnings.concat(notes)
        receipts.map { |receipt| event(receipt) }
      end
      [events, warnings]
    end

    # Newest rotation first, then the live journal. A crash may leave one
    # incomplete tail; stop there and name it rather than dropping the rest.
    def journal_paths(dir)
      current = File.join(dir, JOURNAL)
      rotated = Dir.glob("#{current}.*").select { |path| path.match?(/\A#{Regexp.escape(current)}\.[0-9]+\z/) }
      rotated.sort_by { |path| -path[/\.([0-9]+)\z/, 1].to_i } + [current]
    end

    def read_journal(path)
      return [[], []] unless File.exist?(path) || File.symlink?(path)

      receipts = []
      notes = []
      File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
        validate_private(file, path)
        file.flock(File::LOCK_SH)
        file.each_line.with_index(1) do |line, number|
          unless line.end_with?("\n")
            notes << "interrupted receipt tail in #{File.basename(path)} at line #{number}"
            break
          end
          begin
            fields = ReceiptSchema.validate!("receipt", JSON.parse(line, symbolize_names: true))
            receipts << Receipt.new(**fields)
          rescue JSON::ParserError, ArgumentError
            notes << "unreadable receipt in #{File.basename(path)} at line #{number}"
            break
          end
        end
      end
      [receipts, notes]
    rescue SystemCallError => error
      [[], ["unreadable receipt journal #{File.basename(path)}: #{error.class}"]]
    end

    def validate_private(file, path)
      stat = file.stat
      return if stat.file? && stat.uid == Process.euid && stat.nlink == 1 && (stat.mode & 0o077).zero?

      raise Error, "receipt journal must be a private regular file: #{File.basename(path)}"
    end

    def event(receipt)
      Event.new(source: source(receipt), at: utc_at(receipt.at), id: identifier(receipt.id),
                status: status(receipt), target: target(receipt.target), action: action(receipt),
                exit: receipt.exit, verification: clean(receipt.verification, nil), verified: verification(receipt))
    end

    def source(receipt)
      value = receipt.tool.to_s.downcase
      value.match?(/\A[a-z][a-z0-9_]*\z/) ? value : "receipt"
    end

    def identifier(value)
      value.to_s.match?(/\Ar[1-9][0-9]*\z/) ? value.to_s : "receipt"
    end

    def utc_at(value)
      Time.iso8601(value.to_s).utc.iso8601
    rescue ArgumentError
      clean(value, "-")
    end

    def status(receipt)
      declared = receipt.respond_to?(:status) ? receipt.status : nil
      return declared if STATUSES.include?(declared)

      observed = output_status(receipt.output)
      return observed if observed

      receipt.ok ? "PASS" : "FAIL"
    end

    def output_status(output)
      return unless output.is_a?(String) && output.lstrip.start_with?("{")

      parsed = JSON.parse(output)
      parsed["status"] if parsed.is_a?(Hash) && STATUSES.include?(parsed["status"])
    rescue JSON::ParserError
      nil
    end

    def action(receipt)
      case receipt.tool.to_s
      when "read", "list", "search" then "observed"
      when "write", "edit", "remove" then "changed"
      when "run" then "ran"
      when "mission_result" then "result"
      else "recorded"
      end
    end

    def verification(receipt)
      return if receipt.verification.nil?

      receipt.ok ? "yes" : "no"
    end

    def target(value)
      text = clean(value, "-")
      text.match?(/(?:token|secret|password|passwd|api[_-]?key|credential)/i) ? "[redacted]" : text
    end

    def clean(value, fallback)
      return fallback if value.nil? || value.to_s.empty?

      value.to_s.gsub(/\e\[[0-9;?]*[ -\/]*[@-~]/, "").gsub(/[\x00-\x1f\x7f]/) do |character|
        case character
        when "\n" then "\\n"
        when "\r" then "\\r"
        when "\t" then "\\t"
        else format("\\x%02X", character.ord)
        end
      end
    end

    def emit(events, json:)
      events.each do |event|
        @io.puts(json ? JSON.generate(event.to_h) : line(event))
        @io.flush
      end
    end

    def line(event)
      parts = [event.at, event.id, event.status, "target=#{event.target}", "action=#{event.action}"]
      parts << "exit=#{clean(event.exit, '-')}" unless event.exit.nil?
      parts << "verification=#{event.verification}" if event.verification
      parts << "verified=#{event.verified}" if event.verified
      "#{event.source}: #{parts.join(' ')}"
    end

    def follow(options, stop:)
      path = File.join(options.fetch(:dir), JOURNAL)
      offset = File.size?(path).to_i
      loop do
        break if stop&.call

        @sleeper.call(1)
        offset = follow_once(path, offset, options)
      end
    rescue Interrupt
      nil
    end

    def follow_once(path, offset, options)
      return offset unless File.exist?(path)

      size = File.size(path)
      return 0 if size < offset

      return offset if size == offset

      File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
        validate_private(file, path)
        file.flock(File::LOCK_SH)
        file.seek(offset)
        data = file.read.to_s
        complete = data.rindex("\n") ? data.rindex("\n") + 1 : 0
        events = complete_receipts(data[0, complete]).map { |receipt| event(receipt) }
        events = events.select { |event| event.status != "PASS" } if options.fetch(:failed)
        emit(events, json: options.fetch(:json))
        offset + complete
      end
    rescue SystemCallError => error
      raise Error, "unreadable receipt journal: #{error.class}"
    end

    def complete_receipts(data)
      data.lines.filter_map do |line|
        next unless line.end_with?("\n")

        Receipt.new(**ReceiptSchema.validate!("receipt", JSON.parse(line, symbolize_names: true)))
      rescue JSON::ParserError, ArgumentError
        nil
      end
    end
  end

  # Capability ownership graph: maps each runtime capability to its
  # authoritative owner module, the execution boundary (local/shared/native),
  # and any production restriction. Read-only introspection; never grants
  # or revokes anything.
  module CapabilityGraph
    module_function

    # Every capability the runtime exposes, with its owner and boundary.
    def capabilities
      read_capabilities.merge(write_capabilities).merge(inspect_capabilities)
        .merge(external_capabilities).merge(off_host_capabilities)
        .merge(native_capabilities).merge(shared_capabilities).freeze
    end

    def read_capabilities
      {
        "read" => { owner: "Master::RepoTools", boundary: :local, production: :refused },
        "grep" => { owner: "Master::RepoTools", boundary: :local, production: :refused },
        "affected" => { owner: "Master::RepoTools", boundary: :local, production: :refused },
        "law" => { owner: "Master::Constitution", boundary: :local, production: :refused },
        "check" => { owner: "Master::Scan", boundary: :local, production: :refused },
        "receipts" => { owner: "Master::Ledger", boundary: :local, production: :refused },
        "event-replay" => { owner: "Master::Ledger", boundary: :local, production: :refused },
        "task-outcome" => { owner: "Master::TaskOutcome", boundary: :local, production: :refused },
        "council-admit" => { owner: "Master::Council", boundary: :local, production: :refused },
      }.freeze
    end

    def write_capabilities
      {
        "edit" => { owner: "Master::Fix", boundary: :local, production: :refused },
        "remove" => { owner: "Master::Fix", boundary: :local, production: :refused },
        "run" => { owner: "Master::CLI#shell_escape", boundary: :local, production: :refused },
        "fix" => { owner: "Master::Fix", boundary: :local, production: :refused },
        "sandbox" => { owner: "Master::CLI#sandbox", boundary: :local, production: :refused },
      }.freeze
    end

    def inspect_capabilities
      {
        "probe" => { owner: "Master::Probe", boundary: :local, production: :refused },
        "capture" => { owner: "Master::Capture", boundary: :local, production: :refused },
        "voice" => { owner: "Master::Voice", boundary: :local, production: :restricted },
        "browser" => { owner: "Master::Browser", boundary: :shared, production: :refused },
      }.freeze
    end

    def external_capabilities
      {
        "ext-tracked" => { owner: "Master::ExternalRoot", boundary: :external, production: :refused },
        "ext-read" => { owner: "Master::ExternalRoot", boundary: :external, production: :refused },
        "ext-grep" => { owner: "Master::ExternalRoot", boundary: :external, production: :refused },
        "ext-changed" => { owner: "Master::ExternalRoot", boundary: :external, production: :refused },
      }.freeze
    end

    def off_host_capabilities
      {
        "deploy" => { owner: "Master::CLI#deploy", boundary: :off_host, production: :restricted },
        "dnssec" => { owner: "Master::CLI#dnssec", boundary: :off_host, production: :restricted },
      }.freeze
    end

    def native_capabilities
      {
        "ask" => { owner: "Master::PublicCompute", boundary: :native, production: :restricted },
        "work" => { owner: "Master::CLI#workspace_request", boundary: :native, production: :restricted },
        "auth" => { owner: "Master::PublicCompute", boundary: :native, production: :restricted },
      }.freeze
    end

    def shared_capabilities
      {
        "council" => { owner: "Master::Council", boundary: :shared, production: :refused },
        "status" => { owner: "Master::CLI#terminal_status", boundary: :shared, production: :restricted },
        "help" => { owner: "Master::CLI#show_prompt", boundary: :shared, production: :restricted },
      }.freeze
    end

    # Capabilities owned by a given module.
    def owned_by(module_name)
      capabilities.select { |_, meta| meta[:owner].to_s.include?(module_name) }
    end

    # Capabilities at a given boundary.
    def at_boundary(boundary)
      capabilities.select { |_, meta| meta[:boundary] == boundary }
    end

    # Is a capability refused on production hosts?
    def refused_on_production?(capability)
      meta = capabilities[capability.to_s]
      return false unless meta
      meta[:production] == :refused
    end

    # One-line dmesg summary of the graph.
    def summary
      caps = capabilities
      local = caps.count { |_, m| m[:boundary] == :local }
      shared = caps.count { |_, m| m[:boundary] == :shared }
      native = caps.count { |_, m| m[:boundary] == :native }
      external = caps.count { |_, m| m[:boundary] == :external }
      off_host = caps.count { |_, m| m[:boundary] == :off_host }
      refused = caps.count { |_, m| m[:production] == :refused }
      restricted = caps.count { |_, m| m[:production] == :restricted }
      "capability0: #{caps.size} capabilities; local:#{local} shared:#{shared} native:#{native} external:#{external} off_host:#{off_host}; refused_on_production:#{refused} restricted_on_production:#{restricted}"
    end
  end

  # Read-only observation of an authorised external Git root. No local effect
  # may cross into it: only read-only git commands run, and nothing is ever
  # written to the external root. Roots are authorised through
  # MASTER_EXTERNAL_ROOTS (comma-separated absolute paths).
  module ExternalRoot
    # Authorized external roots from the environment.
    def self.authorized_roots(env: ENV)
      raw = env["MASTER_EXTERNAL_ROOTS"].to_s
      raw.split(",").map(&:strip).reject(&:empty?).filter_map do |path|
        File.realpath(path)
      rescue Errno::ENOENT
        nil # a stale entry authorizes nothing; it must not revoke the valid roots beside it
      end
    end

    # Is root authorized for read-only external observation?
    def self.authorized?(root, env: ENV)
      authorized_roots(env: env).include?(File.realpath(root))
    rescue Errno::ENOENT
      false
    end

    # List tracked text files in an authorized external root.
    def self.tracked(root, paths = [], env: ENV)
      ensure_authorized!(root, env: env)
      RepoTools.tracked(root, paths)
    end

    # Read one tracked file from an authorized external root.
    def self.read_file(root, path, env: ENV)
      ensure_authorized!(root, env: env)
      RepoTools.read_file(root, path)
    end

    # Grep tracked files in an authorized external root.
    def self.grep(root, pattern, paths = [], limit: 200, env: ENV)
      ensure_authorized!(root, env: env)
      RepoTools.grep(root, pattern, paths, limit: limit)
    end

    # Changed files in an authorized external root.
    def self.changed(root, env: ENV)
      ensure_authorized!(root, env: env)
      RepoTools.changed(root)
    end

    # Authorize and validate the root; raise if it is not an authorized git root.
    def self.ensure_authorized!(root, env: ENV)
      real = File.realpath(root)
      unless authorized?(real, env: env)
        raise ArgumentError, "external git root not authorized: #{real}"
      end
      unless File.directory?(File.join(real, ".git"))
        raise ArgumentError, "not a git repository: #{real}"
      end
    end

    private_class_method :ensure_authorized!
  end

  # Two shell chores this tree forbids doing with grep and friends, done in
  # Ruby: searching tracked files, and choosing which tests a change touches.
  module RepoTools
    module_function

    # Names every app has many of: they select every test, and so select nothing.
    GENERIC = %w[application routes schema index show create update destroy layout helper controller
                 header footer legal].freeze

    def tracked(root, paths = [])
      root = File.realpath(root)
      out, status = Open3.capture2("git", "-C", root, "ls-files", "-z", "--", *paths)
      raise ArgumentError, "git ls-files failed in #{root}" unless status.success?

      out.split("\0").select { |path| working_text?(root, path) }
    end

    # Git lists index entries, not necessarily current regular files. Both
    # commands inspect worktree bytes; a removed file is not a test target.
    def working_text?(root, path)
      return false if path.match?(/\.(png|jpe?g|webp|gif|ico|woff2?|ttf|otf|pdf|zip|gz|sqlite3?|db)\z/i)

      full = File.join(root, path)
      File.lstat(full).file? && File.realpath(full).start_with?("#{root}/")
    rescue Errno::ENOENT, Errno::ENOTDIR
      false
    end

    # Paths as an operator types them, relative to where they stand, or else
    # to the root. A path found in neither raises rather than matching
    # nothing, so a mistyped path never reads as a clean search.
    def pathspecs(root, paths, cwd: Dir.pwd, globs: true)
      top = File.realpath(root)
      paths.map do |path|
        next path if globs && path.match?(/[*?\[]/)

        here = File.expand_path(path, cwd)
        if File.exist?(here)
          relative = Pathname(File.realpath(here)).relative_path_from(Pathname(top)).to_s
          raise ArgumentError, "#{path} lies outside #{root}" if relative == ".." || relative.start_with?("../")

          relative
        elsif File.exist?(File.join(top, path))
          relative = Pathname(File.realpath(File.join(top, path))).relative_path_from(Pathname(top)).to_s
          raise ArgumentError, "#{path} lies outside #{root}" if relative == ".." || relative.start_with?("../")

          relative
        else
          raise ArgumentError, "no such path: #{path}"
        end
      end
    end

    # Explicit read, not a context tool. Do not print partial or terminal-control
    # bytes. The caller gets either the original text or a refusal.
    def read_file(root, path)
      relative = pathspecs(root, [path], globs: false).fetch(0)
      raise ArgumentError, "not a tracked text file: #{relative}" unless tracked(root, [":(literal)#{relative}"]).include?(relative)

      full = File.join(root, relative)
      File.open(full, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
        raise ArgumentError, "not a regular file: #{relative}" unless file.stat.file?

        text = (file.read(Scan::MAX_BYTES + 1) || "").force_encoding(Encoding::UTF_8)
        raise ArgumentError, "larger than #{Scan::MAX_BYTES} bytes: #{relative}" if text.bytesize > Scan::MAX_BYTES
        if !text.valid_encoding? || text.match?(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\u009f]|\r(?!\n)/)
          raise ArgumentError, "not safe UTF-8 text: #{relative}"
        end

        text
      end
    end

    # Matching lines as "path:line: text", at most limit of them; the count of
    # the rest is returned too, so a bounded view says what it left out.
    def grep(root, pattern, paths = [], limit: 200)
      regex = Regexp.new(pattern)
      hits = []
      more = 0
      tracked(root, paths).each do |path|
        File.foreach(File.join(root, path)).with_index(1) do |line, number|
          next unless line.valid_encoding? && line.match?(regex)

          hits.size < limit ? hits << "#{Copyable.path(path, line: number)}: #{line.chomp}" : more += 1
        end
      rescue ArgumentError, Errno::ENOENT, Errno::EISDIR
        next
      end
      [hits, more]
    end

    def changed(root, base: nil)
      targets = ["HEAD"]
      if base
        revision, _error, status = Open3.capture3("git", "-C", root, "rev-parse", "--verify", "--end-of-options", "#{base}^{commit}")
        raise ArgumentError, "unknown change base: #{base}" unless status.success?

        targets.unshift("#{revision.strip}...HEAD")
      end
      diffs = targets.map { |target| Open3.capture2("git", "-C", root, "diff", "--name-only", "-z", target) }
      untracked, untracked_status = Open3.capture2("git", "-C", root, "ls-files", "-z", "--others", "--exclude-standard")
      unless diffs.all? { |_, status| status.success? } && untracked_status.success?
        raise ArgumentError, "git change inventory failed in #{root}"
      end

      (diffs.flat_map { |diff, _| diff.split("\0") } + untracked.split("\0")).uniq
    end

    # Test files that mention a changed file by its stem, per runner. A
    # selection to iterate quickly, never proof: the full suites still run
    # before a commit.
    def affected(root, changes = changed(root))
      changes = changes.reject { |path| path.match?(/\.(png|jpe?g|webp|gif)\z/i) }
      commands = {}
      commands["MASTER"] = %w[rake test] if changes.any? { |path| path.start_with?("MASTER/") }
      shared = changes.select { |path| path.start_with?("RAILS/__shared/") }
      shared_test = shared.select { |path| path.start_with?("RAILS/__shared/test/") }
      apps = Dir[File.join(root, "RAILS", "*", "bin", "rails")].map { |rails| rails.split("/")[-3] }.sort
      apps.each do |app|
        # An app sees its own files and __shared; another app's change cannot touch it.
        pattern = stem_pattern(changes.select { |path| path.start_with?("RAILS/#{app}/") } + shared)
        next unless pattern || shared_test.any?

        tests = tracked(root, ["RAILS/#{app}/test", "RAILS/#{app}/engines"])
                .select { |path| path.end_with?("_test.rb") }
                .select do |path|
                  (pattern && (path.match?(pattern) || matches_source?(root, path, pattern))) ||
                    loads_test_support?(root, path, shared_test)
                end
        commands["RAILS/#{app}"] = ["bin/rails", "test", *tests.map { |path| path.delete_prefix("RAILS/#{app}/") }] unless tests.empty?
      end
      pattern = stem_pattern(changes.select { |path| path.start_with?("RAILS/") })
      contracts = pattern ? tracked(root, ["RAILS/test"]).select { |path| path.end_with?("_test.rb") && matches_source?(root, path, pattern) } : []
      commands["RAILS"] = ["ruby", "-e", "ARGV.each { |file| load file }", *contracts.map { |path| path.delete_prefix("RAILS/") }] unless contracts.empty?
      commands
    end

    def loads_test_support?(root, path, support_paths, seen = Set.new)
      return false if support_paths.empty? || !seen.add?(path)

      required_test_files(root, path).any? do |dependency|
        support_paths.include?(dependency) || loads_test_support?(root, dependency, support_paths, seen)
      end
    end

    def required_test_files(root, path)
      source = File.read(File.join(root, path))
      source.scan(/^\s*require(_relative)?\s*\(?\s*["']([^"']+)["']/).filter_map do |relative, name|
        candidates = if relative
                       [File.expand_path("#{name}.rb", File.dirname(File.join(root, path)))]
                     elsif %w[test_helper application_system_test_case].include?(name)
                       [File.join(root, File.dirname(path), "#{name}.rb"),
                        File.join(root, "RAILS", path.split("/")[1], "test", "#{name}.rb")]
                     else
                       []
                     end
        candidates.filter_map do |candidate|
          next unless File.file?(candidate)

          dependency = Pathname(candidate).relative_path_from(Pathname(root)).to_s
          dependency if test_support_path?(dependency)
        end
      end.flatten.uniq
    rescue Errno::ENOENT, Errno::ENOTDIR
      []
    end

    def test_support_path?(path)
      path.start_with?("RAILS/__shared/test/") || path.match?(%r{\ARAILS/[^/]+/(?:test|engines/.+/test)/})
    end

    def matches_source?(root, path, pattern)
      File.read(File.join(root, path)).match?(pattern)
    rescue Errno::ENOENT, Errno::ENOTDIR
      false
    end

    def stem_pattern(paths)
      stems = paths.map { |path| File.basename(path).sub(/\A_/, "").sub(/(\.[a-z]+)+\z/, "") }
                   .reject { |stem| stem.size < 6 || GENERIC.include?(stem) }.uniq
      /(?<![a-z0-9_])(?:#{Regexp.union(stems).source})(?![a-z0-9])/ unless stems.empty?
    end
  end
end
