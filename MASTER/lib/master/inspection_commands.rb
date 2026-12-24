# frozen_string_literal: true

require "json"
require "open3"
require "shellwords"
require_relative "copyable"
require_relative "repair_plan"
require_relative "refinements"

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

    # master affected [--base REF] [--json]: tests selected by working or committed changes.
    def affected(args)
      return Result.new(status: "REFUSED", reason: "repository scans are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      args = args.dup
      json = !args.reject! { |arg| arg == "--json" }.nil?
      unless args.empty? || (args.size == 2 && args.first == "--base" && !args.last.start_with?("-"))
        return Result.new(status: "REFUSED", reason: "usage: master affected [--base REF] [--json]", reply: "")
      end

      require_relative "repo_tools"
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

      require_relative "external_root"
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

      require_relative "external_root"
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

      require_relative "external_root"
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

      require_relative "external_root"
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

      require_relative "sandbox"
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

      require_relative "dmesg"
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

      require_relative "render"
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

      require_relative "council_report"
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

      require_relative "capability_graph"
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
end
