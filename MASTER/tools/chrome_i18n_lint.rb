# frozen_string_literal: true

require_relative "../lib/operator/baseline_ratchet"
require_relative "../checks/support/brgen_vertical_surfaces"

module Operator
  # Ratchet: empty-state titles and live-search placeholders must go through
  # I18n (t(...)), not hardcoded English. Default locale is :nb across the
  # family — raw "No …" / "Search …" re-introduces EN chrome on every surface.
  #
  # Mirrors empty_state_lint: baseline 0, never raise to silence new debt.
  # Opt out a deliberate EN-only string with: <%# chrome_i18n: ok %>
  #
  # MASTER playbook: laws.yml#ui_polish + surface_rules ERB_HARDCODED_CHROME.
  module ChromeI18nLint
    # title: "No …" / title: "Nothing …" without t(
    EMPTY_TITLE = /
      title:\s*
      (?:
        "(?:No\s|Nothing\s)[^"]{0,80}"
        |
        '(?:No\s|Nothing\s)[^']{0,80}'
      )
    /x

    # placeholder: "Search …" without t(
    SEARCH_PLACEHOLDER = /
      placeholder:\s*
      (?:
        "Search[^"]{0,80}"
        |
        'Search[^']{0,80}'
      )
    /x

    # aria-label="…" / aria: { label: "…" } with a literal string.
    #
    # MASTER/checks/CHECK_ADEQUACY.md gap 2: "chrome_i18n_lint only empty titles +
    # search placeholders; secondary aria-labels still EN." A screen-reader user on
    # :nb hears English for every one of them, and until this rule existed the number
    # was unknown — which is the actual problem. It is 172 (measured 2026-08-01, all
    # three apps plus the shared engine), so the baseline is 172, not 0: translating
    # them needs Norwegian copy, not a regex, and 172 is the debt this measures rather
    # than pretends away.
    #
    # Same ratchet contract as empty_state_lint, which went 48 → 0 this way.
    ARIA_LABEL = /
      (?:aria-label|aria-roledescription)\s*=\s*"[^"<%]{2,80}"
      |
      aria:\s*\{[^}]*?label:\s*"[^"<%]{2,80}"
    /x

    # notice:/alert: with a literal string, in a controller.
    #
    # The three rules above read views, and that scope was the whole blind spot:
    # chrome i18n was recorded as landed and is, while every successful
    # create/update/destroy still answered with an English toast over a Norwegian
    # page. A class nothing measures is a class nobody is holding, so this rule
    # exists before the copy does — the strings can then come down one at a time
    # against a number that can only fall.
    CONTROLLER_FLASH = /
      (?:notice|alert):\s*
      (?:
        "[A-Z][^"]{2,120}"
        |
        '[A-Z][^']{2,120}'
      )
    /x

    # t("key", default: "English") in a shipped view.
    #
    # The most effective hiding place in the codebase. This lint skips any line
    # containing t( (it looks for strings that never reach I18n at all), and
    # config.i18n.raise_on_missing_translations does not fire — a default IS the
    # translation as far as Rails is concerned. i18n_resolution_test still requires
    # the primary key in nb and en, so what this rule catches is the English
    # fallback left behind once the key exists: dead today, live the day a key is
    # renamed.
    #
    # So the ambient chat widget shipped fourteen English strings to amber and
    # bsdports, including every "why you are not in #nearby" recovery message, and
    # nothing in the tree could report it. A default belongs in library code that
    # cannot know its host's locales; in a view it is a hardcoded string with an
    # alibi.
    TRANSLATE_DEFAULT = /\bt\(\s*["'][\w.]+["']\s*,\s*default:/

    # The rest of the empty state, and the rest of every option that carries a
    # sentence: body:, an action's label:, and the titles EMPTY_TITLE cannot see.
    #
    # EMPTY_TITLE asks for "No …" and "Nothing …" because that is the grammar an
    # empty state usually opens with, and it holds at 0. It reads only the title,
    # so the body under a translated title stayed English — the marketplace has
    # shipped `title: t("empty.no_listings")` above `body: "No listings match
    # this search."` for as long as the locale key has existed, and every sibling
    # empty state in the same locale file already carries a *_search body beside
    # its title. It also misses a title that opens any other way: tv's "Video
    # coming soon" is English on a Norwegian page and matches nothing above.
    #
    # aria: { label: } is aria_label's, and stays there — VIEW_RULES is ordered
    # and the first pattern to match owns the line.
    EMPTY_COPY = /
      (?:^|[\s{(])(?:body|title|label):\s*
      (?:
        "[A-Z][^"]{2,160}"
        |
        '[A-Z][^']{2,160}'
      )
    /x
    OPT_OUT = "chrome_i18n: ok"

    # All six categories reached zero in pub5. Zero is a ban, not a target
    # to relax. Measure on a settled tree: concurrent edits previously caused
    # false ratchet regressions that blocked unrelated deployments.
    # Historical measurements and reasons remain in Git, including the
    # engine-discovery correction and the 2026-08/09 translation campaigns.
    BASELINES = {
      "empty_title" => 0,
      "search_placeholder" => 0,
      "aria_label" => 0,
      "controller_flash" => 0,
      "translate_default" => 0,
      "empty_copy" => 0,
    }.freeze

    Finding = Struct.new(:file, :line, :kind)

    extend Operator::BaselineRatchet

    module_function

    def run
      return false if view_paths.empty? || controller_paths.empty?

      findings = scan
      report_counts(findings)
      exceeded = over_baseline(findings)
      offenders = findings.select { |f| exceeded.any? { |line| line.start_with?("#{f.kind}:") } }
      offenders.each { |f| puts "  #{f.file}:#{f.line} [#{f.kind}]" }
      propose(findings) if ARGV.include?("--propose")

      return true if exceeded.empty?

      warn "chrome_i18n_lint: exceeds baseline - #{exceeded.join("; ")}"
      warn "chrome_i18n_lint: use t(\"empty.*\") / t(\"search.*\") / t(\"a11y.*\") or mark #{OPT_OUT}"
      false
    end

    def report_counts(findings)
      counts(findings).each do |kind, count|
        baseline = BASELINES.fetch(kind)
        note = count < baseline ? " - under baseline, lower it" : ""
        puts "chrome_i18n_lint: #{kind} #{count} (baseline #{baseline})#{note}"
      end
    end

    # Proposals never edit baselines; ratchet only on a settled tree.
    def propose(findings)
      counts(findings).each do |kind, count|
        baseline = BASELINES.fetch(kind)
        next unless count < baseline

        puts "chrome_i18n_lint: propose #{kind} #{baseline} -> #{count}:"
        puts "  \"#{kind}\" => #{count},"
      end
      under = counts(findings).count { |kind, count| count < BASELINES.fetch(kind) }
      puts "chrome_i18n_lint: no baseline can move on this run" if under.zero?
      puts "chrome_i18n_lint: settle first — ratchet once, at the end of a session, on a quiet tree"
    end

    def rails_root
      File.expand_path("../../RAILS", __dir__)
    end

    # brgen's verticals moved to engines/<name>/app/views, which the single-level
    # glob never matched. The aria_label count fell 169 -> 89 on the extraction and
    # read as an 80-finding improvement; it was the lint going blind to 57 views.
    def view_paths
      # EngineRoots owns the traversal; a local copy of the engine glob is how
      # the nested takeaway engine went unseen once already.
      EngineRoots.app_view_paths(rails_root)
    end

    # Controllers, for CONTROLLER_FLASH. Same two-level shape as view_paths, and
    # for the same reason: a single-level glob goes blind to the five engines.
    def controller_paths
      EngineRoots.app_controller_paths(rails_root)
    end

    VIEW_RULES = { "empty_title" => EMPTY_TITLE, "search_placeholder" => SEARCH_PLACEHOLDER,
                   "aria_label" => ARIA_LABEL, "empty_copy" => EMPTY_COPY }.freeze
    CONTROLLER_RULES = { "controller_flash" => CONTROLLER_FLASH }.freeze
    DEFAULT_RULES = { "translate_default" => TRANSLATE_DEFAULT }.freeze

    def scan
      # Doc comment inside the partial itself is not a call site.
      views = view_paths.sort.reject { |path| path.end_with?("shared/_empty_state.html.erb") }

      views.flat_map { |path| findings_in(path, VIEW_RULES) } +
        controller_paths.sort.flat_map { |path| findings_in(path, CONTROLLER_RULES) } +
        # skip_translated: false — this rule looks FOR a t( call rather than for a
        # string that never reached one.
        views.flat_map { |path| findings_in(path, DEFAULT_RULES, skip_translated: false) }
    end

    def findings_in(path, rules, skip_translated: true)
      lines = File.readlines(path, encoding: "UTF-8")
      lines.each_with_index.filter_map do |line, i|
        next if skip_translated && (line.include?("t(") || line.include?("I18n.t"))
        next if comment_or_opt_out?(lines, i)

        kind, = rules.find { |_, pattern| line.match?(pattern) }
        Finding.new(rel(path), i + 1, kind) if kind
      end
    end

    def rel(path)
      path.sub("#{rails_root}/", "")
    end

    # The marker may sit on the line above; being a comment may not. The window
    # form of this check read "the previous line opens a comment" as "this line
    # is a comment", so writing any ERB comment above a call excused the call —
    # twenty-five destructive-action markers landed above button_to calls and
    # silently took two live translate_default findings with them. A preceding
    # comment only reaches this line when it has not closed.
    def comment_or_opt_out?(lines, index)
      return true if lines[[ index - 1, 0 ].max..index].join.include?(OPT_OUT)
      return true if lines[index].lstrip.start_with?("<%#", "#")

      index.positive? && lines[index - 1].lstrip.start_with?("<%#") && !lines[index - 1].include?("%>")
    end
  end
end

exit(Operator::ChromeI18nLint.run ? 0 : 1) if $PROGRAM_NAME == __FILE__
