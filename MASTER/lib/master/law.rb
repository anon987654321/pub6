# frozen_string_literal: true

require "ripper"

require "digest"
require_relative "log"

module Master
  class Law
    Finding = Struct.new(:law, :principle, :path, :line, :message) do
      # Severity mirrors Convergence::HIGH / HIGH_LAW / LOW_LAW so a finding
      # carries its weight without reparsing to_s. 3 = safety, 2 = default, 1 = craft.
      def severity
        return 3 if Convergence::HIGH.include?(principle.to_s)
        return 3 if Convergence::HIGH_LAW.match?("#{law} #{message}")
        return 1 if Convergence::LOW_LAW.match?("#{law} #{message}")

        2
      end

      # Stable id for receipt linkage: detector + path + line + message.
      # A later check proves closure when this fingerprint is absent from the
      # new scan. Line is included so two findings on the same path differ.
      def fingerprint
        Digest::SHA256.hexdigest([law, path, line, message].join("|"))[0, 16]
      end

      def to_h
        { law: law, principle: principle, path: path, line: line, message: message,
          severity: severity, fingerprint: fingerprint }
      end

      def to_s = "#{Copyable.path(path, line:)}: #{law} (#{principle}) #{message}"
    end

    FIXTURES = File.join(ROOT, "test", "fixtures", "laws")
    REGISTRY = {}

    attr_reader :id, :principle

    def self.define(id, principle:, files:, shebang: nil, &detect)
      REGISTRY[id] = new(id, principle, files, shebang, detect)
    end

    def self.all = REGISTRY.values

    def initialize(id, principle, files, shebang, detect)
      @id = id
      @principle = principle
      @files = Array(files)
      @shebang = shebang
      @detect = detect
    end

    def applies?(path, text)
      name = File.basename(path)
      return true if @files.any? { |glob| File.fnmatch?(glob, name, File::FNM_EXTGLOB) }

      !@shebang.nil? && text.start_with?("#!") && @shebang.match?(text.each_line.first)
    end

    def check(path, text)
      return [] unless applies?(path, text)

      Array(@detect.call(text, path)).map { |line, message| Finding.new(id, principle, path, line, message) }
    end

    def fixtures
      %w[bad good].map do |kind|
        Dir.glob(File.join(FIXTURES, id, "#{kind}{,.*}")).first
      end
    end

    def self.matching(text, pattern, message)
      text.each_line.with_index(1).filter_map { |line, n| [n, message] if line.valid_encoding? && pattern.match?(line) }
    end
  end

  Law.define("ruby_silent_rescue", principle: "NO_SILENT_RESCUE", files: ["*.rb", "Rakefile"]) do |text|
    next [] unless text.valid_encoding? && text.include?("rescue")

    # Tokenize only candidate sources: strings, comments and regexes are not code.
    begin
      tokens = Ripper.lex(text).reject { |_, kind, _, _| kind == :on_sp }
    rescue ArgumentError => error
      next [[1, "cannot establish rescue safety: #{error.message}"]]
    end
    separators = %i[on_nl on_semicolon on_comment]
    tokens.each_with_index.filter_map do |(position, kind, word, state), i|
      next unless kind == :on_kw && word == "rescue"

      line = position.first
      following = tokens[i + 1]
      boundary = tokens[i + 2]
      if state.to_i & Ripper::EXPR_LABEL != 0
        next unless following && following[1] == :on_kw && %w[nil next].include?(following[2])
        next unless boundary.nil? || %i[on_nl on_ignored_nl on_comment on_semicolon on_rbrace on_rparen on_rbracket].include?(boundary[1]) ||
                    (boundary[1] == :on_kw && %w[end if unless].include?(boundary[2]))

        [line, "rescue #{following[2]} swallows every error"]
      else
        # A clause header ends at its separator. An ignored newline may
        # continue the exception expression rather than begin the body.
        body = i + 1
        body += 1 while body < tokens.size && !separators.include?(tokens[body][1])
        body += 1 while body < tokens.size && (separators + [:on_ignored_nl]).include?(tokens[body][1])
        terminator = tokens[body]
        if terminator && terminator[1] == :on_kw && %w[end ensure else rescue].include?(terminator[2])
          [line, "empty rescue block swallows the error"]
        end
      end
    end
  end


  # Kernel.eval is the unsafe call even written with a receiver; a document's
  # own eval method is not.
  def self.kernel_receiver?(tokens, period)
    return false unless period && tokens[period][1] == :on_period

    before = period.pred.downto(0).find { |j| tokens[j][1] != :on_sp }
    return false unless before

    if tokens[before][1] == :on_op && tokens[before][2] == "::"
      before = (before + 1...tokens.size).find { |j| tokens[j][1] != :on_sp }
      return false unless before
    end
    tokens[before][1] == :on_const && tokens[before][2] == "Kernel"
  end

  # Shell sinks the unsafe call law inspects. The candidate guard and the
  # token walk read one list, so a new sink cannot reach one and miss the other.
  SHELL_SINKS = %w[system exec spawn capture2 capture2e capture3 popen2 popen2e popen3 popen].freeze
  SHELL_SINK_GUARD = /\b(?:#{SHELL_SINKS.join("|")})\b/

  Law.define("ruby_unsafe_call", principle: "UNSAFE_CALLS", files: ["*.rb", "Rakefile"]) do |text|
    next [] unless text.valid_encoding?
    next [] unless text.match?(/\beval\b|#{SHELL_SINK_GUARD}|`|%x/)

    # Token-based: strings, comments and regexes are never code. Catches
    # eval(...), system/exec/spawn with an interpolated string argument,
    # and backtick / %x commands that embed interpolation.
    begin
      tokens = Ripper.lex(text)
    rescue ArgumentError => error
      next [[1, "cannot establish call safety: #{error.message}"]]
    end

    findings = []
    i = 0
    while i < tokens.size
      pos, kind, word, = tokens[i]
      line = pos.first

      if kind == :on_ident && word == "eval"
        # Method call form: eval( or eval <arg>. A receiver field (obj.eval,
        # obj&.eval) and a symbol literal (:eval) are not Kernel#eval.
        prev = i.pred.downto(0).find { |j| tokens[j][1] != :on_sp }
        receiver = prev && (tokens[prev][1] == :on_period ||
                            (tokens[prev][1] == :on_op && tokens[prev][2] == "&."))
        symbol = prev && tokens[prev][1] == :on_symbeg
        if prev.nil? || !(receiver || symbol) || kernel_receiver?(tokens, prev)
          findings << [line, "eval or a shell command built from interpolated input"]
        end
      elsif kind == :on_ident && SHELL_SINKS.include?(word)
        # Shell sinks: Kernel system/exec/spawn, Open3 capture/popen, IO.popen.
        # Flag only when the first string argument is double-quoted with
        # interpolation. Multi-arg literal form stays clean.
        j = i + 1
        j += 1 while j < tokens.size && tokens[j][1] == :on_sp
        if j < tokens.size && tokens[j][1] == :on_lparen
          j += 1
          j += 1 while j < tokens.size && tokens[j][1] == :on_sp
        end
        if j < tokens.size && tokens[j][1] == :on_tstring_beg && tokens[j][2].start_with?('"')
          k = j + 1
          interpolated = false
          while k < tokens.size && tokens[k][1] != :on_tstring_end
            interpolated = true if tokens[k][1] == :on_embexpr_beg
            k += 1
          end
          findings << [line, "eval or a shell command built from interpolated input"] if interpolated
        end
      elsif kind == :on_backtick || (kind == :on_ident && word == "x" && i > 0 && tokens[i - 1][1] == :on_op && tokens[i - 1][2] == "%")
        # Backtick command or %x(...) — flag when the body contains embexpr.
        k = i + 1
        interpolated = false
        closer = kind == :on_backtick ? :on_tstring_end : :on_rparen
        # %x may use ( { [ delimiters; Ripper still emits embexpr inside.
        while k < tokens.size
          interpolated = true if tokens[k][1] == :on_embexpr_beg
          break if tokens[k][1] == closer || tokens[k][1] == :on_tstring_end
          k += 1
        end
        findings << [line, "eval or a shell command built from interpolated input"] if interpolated
      end
      i += 1
    end
    findings.uniq
  end

  Law.define("ruby_sql_string", principle: "UNSAFE_CALLS", files: ["*.rb"]) do |text|
    # Method list follows common ActiveRecord sinks that accept raw SQL
    # fragments (Airbnb RiskyActiverecordInvocation / Semgrep family).
    pattern = /(?<!I18n)\.(where|order|reorder|group|having|joins|select|from|find_by_sql|pluck|exists\?|update_all|delete_all|destroy_all)\s*\(\s*"[^"]*#\{/
    Law.matching(text, pattern, "SQL built by string interpolation; use bound parameters")
  end

  Law.define("ruby_debugger", principle: "LINT_BEAUTIFY", files: ["*.rb", "*.erb"]) do |text|
    Law.matching(text, /^\s*(binding\.(pry|irb)|byebug|debugger)\b/, "debugger call left in source")
  end

  # Yield each method's first line and its count of code lines. A signature may
  # span lines; an endless method has no body to measure.
  method_lengths = lambda do |lines, &found|
    lines.each_with_index do |line, i|
      indent = line[/\A(\s*)def\s+[\w.?!=\[\]<>+-]+(\(.*)?\s*(#.*)?\z/, 1]
      next unless indent

      last = i
      signature = line.dup
      while signature.count("(") > signature.count(")") && last + 1 < lines.size
        last += 1
        signature << lines[last]
      end
      next unless signature.match?(/\A\s*def\s+[\w.?!=\[\]<>+-]+(\(.*\))?\s*(#[^\n]*)?\s*\z/m)
      # An endless definition owns no end-matched body: "def f(x) = g(x)"
      # closes its argument list before the expression, so a body expression
      # carrying balanced parens can complete the signature above, and
      # measuring from here would absorb the following methods until their
      # next end at this indent. Skip only when the argument parens balance,
      # a bare " = " assignment follows and the expression itself balances;
      # the scan stays string-blind like the signature match, so a default
      # argument whose quoted text mimics the shape still measures.
      depth = 0
      endless = false
      signature.chars.each_with_index do |char, index|
        if char == "("
          depth += 1
        elsif char == ")"
          depth -= 1
          if depth.zero?
            rest = signature[(index + 1)..].to_s
            expression = rest.sub(/\A\s*=[^=]/m, "")
            endless = expression != rest && expression.count("(") == expression.count(")")
            break
          end
        end
      end
      next if endless

      closing = /\A#{indent}end\b/
      length = lines.drop(last + 1).take_while { |body| !closing.match?(body) }
      next if last + 1 + length.size >= lines.size

      found.call(i, length.count { |body| !body.strip.empty? && !body.lstrip.start_with?("#") })
    end
  end

  # A migration is applied history: it is never re-read as logic, and rewriting
  # one that has run changes nothing but its diff.
  Law.define("ruby_long_method", principle: "BOUNDED_LOAD", files: ["*.rb"]) do |text, path|
    next [] if %r{(\A|/)db/migrate/}.match?(path.to_s)

    limit = 25
    findings = []
    method_lengths.call(text.lines) do |i, length|
      findings << [i + 1, "method has #{length} body lines (review threshold #{limit}); inspect cognitive load"] if length > limit
    end
    findings
  end

  # Threshold extraction is only a repair while it removes cognitive load.
  # An extraction that leaves a marked helper under half the budget split
  # one cohesive phase into fragments; fold it back instead of keeping it.
  Law.define("ruby_over_eager_split", principle: "BOUNDED_LOAD", files: ["*.rb"]) do |text, path|
    next [] if %r{(\A|/)db/migrate/}.match?(path.to_s)

    limit = 25
    lines = text.lines
    findings = []
    method_lengths.call(lines) do |i, length|
      provenance = lines[[i - 3, 0].max...i].join
      next unless provenance.include?("under the review threshold") && length.positive? && length < limit / 2

      findings << [i + 1, "marked extraction has only #{length} body lines (under half the review threshold #{limit}); consider folding the split back"]
    end
    findings
  end

  # File size alone does not establish mixed responsibility. BOUNDED_LOAD
  # still requires semantic review; retain the old fixtures as counterexamples.

  Law.define("shell_strict_mode", principle: "STRICT_SHELL", files: ["*.{sh,zsh}"],
                                  shebang: /\b(ba|z|k)?sh\b/) do |text, path|
    # rc.subr owns status handling; changing its native ksh contract is not repair.
    native = %r{\AOPENBSD/mirror/etc/rc\.d/[^/]+\z}.match?(path.to_s) &&
             text.start_with?("#!/bin/ksh\n") && text.match?(%r{^\s*\.\s+/etc/rc\.d/rc\.subr\s*$})
    next [] if native

    # An explicit status capture must reach its failure report even on nonzero exit.
    header = text.lines.take_while { |line| line.strip.empty? || line.lstrip.start_with?("#") }.join
    receipt = header.match?(/^# scan: intentional - STRICT_SHELL: \S[^\n]*$/)
    captures = text.match?(/^status=\$\?\s*$/) && text.include?('if [ "$status" -ne 0 ]')
    next [] if receipt && captures

    # A file of functions alone is sourced; its options would leak into the caller's shell.
    code = text.lines.reject { |line| line.strip.empty? || line.lstrip.start_with?("#") }.join
    next [] if code.match?(/\A(?:\w+\(\) \{\n(?:[ \t]+[^\n]*\n)*\}\n)+\z/)

    # This sourced platform runtime has a top-level body; strict options belong
    # to its callers. A guarded exit alone does not exempt an executable script.
    selector = path.to_s == "OPENBSD/lib/ruby_select.sh" &&
               header.include?("sourced by sh, ksh and zsh") &&
               code.match?(/^\w+\(\)\s*\{/) &&
               code.match?(/\breturn\s+1\s+2>\/dev\/null\s*\|\|\s*exit\s+1/)
    next [] if selector

    # Strict mode must precede the first command, however long the header comment.
    head = text.each_line.reject { |line| line.strip.empty? || line.lstrip.start_with?("#") }.first(15).join
    strict = /set\s+-[a-z]*e|set\s+-o\s+errexit|setopt\s+(err_exit|errexit)/
    [[1, "script does not fail fast (set -eu or setopt err_exit)"]] unless strict.match?(head)
  end

  Law.define("shell_batch_delete", principle: "NEVER_BATCH_DELETE",
                                   files: ["*.{sh,zsh,rb,yml}", "Rakefile", "Makefile"],
                                   shebang: /\b(ba|z|k)?sh\b/) do |text|
    Law.matching(text, /\brm\s+-[a-zA-Z]*(rf|fr|Rf|fR)\b[^\n]*[*$]/,
                 "recursive forced delete of a glob or variable")
  end

  # Key-shaped values are secrets anywhere. A named assignment in a test file or
  # shared test examples is a test credential, and in a locale file it is a
  # field label. Seeds can run in production, so they get no exemption.
  Law.define("secret_in_source", principle: "SECRETS_STAY_OUT", files: ["*"]) do |text, path|
    keys = [
      /-----BEGIN (RSA |EC |DSA |OPENSSH )?PRIVATE KEY-----/,
      /\bAKIA[0-9A-Z]{16}\b/,
      /\b(sk-ant-[\w-]{20,}|sk-(proj-)?[A-Za-z0-9]{32,}|ghp_[A-Za-z0-9]{36}|github_pat_\w{40,}|xox[abp]-[\w-]{10,})/
    ]
    # The name carries its own prefix or suffix in real code: client_secret,
    # AWS_SECRET_ACCESS_KEY, DB_PASSWORD. The keyword must be a whole segment,
    # so `tokenize`, `tokens` and `token_prefix` are not credential names.
    name = /(?<![\w-])(?:[\w-]*[_-])?(?:password|passwd|secret|token|api[_-]?key|apikey|access[_-]?key|private[_-]?key)(?:[_-][\w-]*)*(?![\w-])\s*[:=]\s*/i
    # A literal, quoted or bare, without spaces or path separators: `params[:password]`,
    # `Rails.application.credentials.api_key` and `/oauth2/token` are references.
    assignment = /#{name}(?:"([A-Za-z0-9_+=-]{8,})"|'([A-Za-z0-9_+=-]{8,})'|([A-Za-z0-9_+=-]{8,})(?=\s|\z))/
    # A prefix (`ad-organ`), an identifier (`access_token`) or a name (`password`)
    # has no entropy. A secret carries a digit, or is long and mixed case.
    literal = ->(value) { value.match?(/\d/) || (value.length >= 20 && value.match?(/[a-z]/) && value.match?(/[A-Z]/)) }
    message = "credential in source; read it from the environment or a secret store"
    local = File.basename(path.to_s).match?(/(_test|_spec|_test_case|_examples)\.rb\z|\Atest_\w*\.rb\z/) ||
            %r{(\A|/)config/locales/}.match?(path.to_s)
    text.each_line.with_index(1).filter_map do |line, number|
      next unless line.valid_encoding?
      next [ number, message ] if keys.any? { |key| key.match?(line) }

      candidates = line.scan(assignment).filter_map { |captures| captures.flatten.compact.first }
      [ number, message ] if !local && candidates.any? { |candidate| literal.call(candidate) }
    end
  end

  # ERB tags are code, not markup: blank them, keeping newlines, before reading HTML.
  erb_markup = ->(text) { text.gsub(/<%.*?%>/m) { |tag| tag.gsub(/[^\n]/, " ") } }

  Law.define("html_img_alt", principle: "STRUCTURE", files: ["*.{html,erb}"]) do |text|
    Law.matching(erb_markup.call(text),/<img\b(?![^>]*\balt\s*=)[^>]*>/i, "image without alt text (use alt=\"\" if decorative)")
  end

  Law.define("html_lang", principle: "STRUCTURE", files: ["*.{html,erb}"]) do |text|
    Law.matching(erb_markup.call(text),/<html\b(?![^>]*\blang\s*=)/i, "document does not declare its language")
  end

  # Vendored and built sheets are not authored here. Reduced-motion and print
  # blocks are global guarantees that must beat every component, so they may
  # use !important; a comment that names it is prose.
  Law.define("css_important", principle: "CSS", files: ["*.{css,scss}"]) do |text, path|
    next [] if %r{(\A|/)(public|app/assets/builds)/|\.min\.css\z}.match?(path.to_s)

    guarantee = nil
    depth = 0
    comment = false
    text.each_line.with_index(1).filter_map do |line, n|
      code = line.sub(%r{//.*}, "")
      code = code.gsub(%r{/\*.*?\*/}, "")
      if comment
        comment = !code.include?("*/")
        code = comment ? "" : code.sub(%r{\A.*?\*/}, "")
      end
      if (open = code.index("/*"))
        comment = true
        code = code[0...open]
      end
      guarantee ||= depth if code.match?(/@media[^{]*(prefers-reduced-motion|\bprint\b)/)
      receipt = line.match?(%r{//\s*scan: intentional - css_important: \S[^\n]*$})
      flagged = guarantee.nil? && code.include?("!important") && !receipt
      depth += code.count("{") - code.count("}")
      guarantee = nil if guarantee && depth <= guarantee
      [n, "!important overrides the cascade layers"] if flagged
    end
  end

  # Node programs and JavaScript test harnesses speak through stdout; browser code does not.
  Law.define("js_debug", principle: "LINT_BEAUTIFY", files: ["*.{js,mjs,cjs,ts}"]) do |text, path|
    node = %r{(\A|/)test/javascript/}.match?(path.to_s) ||
           text.match?(/^\s*import\b[^\n]*\bfrom\s+["']node:/) ||
           text.match?(/^\s*(?:const|let|var)\s+[^\n=]+=\s*require\(\s*["']node:/)
    pattern = node ? /^\s*(console\.debug\(|debugger;?\s*$)/ : /^\s*(console\.(log|debug)\(|debugger;?\s*$)/
    Law.matching(text, pattern, "debug output left in source")
  end

  # The Rails products default to Norwegian, so their templates are Norwegian
  # copy: the text a reader sees and the string literals ERB prints. Comments
  # and code are blanked, keeping line numbers.
  norwegian_template = %r{(\A|/)RAILS/(?!master/)[^/]+/}
  # Named apart from the secret-literal test above; the two never share a value.
  erb_literal = /"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'/
  erb_copy = lambda do |text|
    blank = ->(span) { span.gsub(/[^\n]/, " ") }
    text.gsub(/<%#.*?%>|<!--.*?-->|<(script|style)\b[^>]*>.*?<\/\1\s*>/mi) { blank.(Regexp.last_match[0]) }
        .gsub(/<%.*?%>/m) { |tag| tag.gsub(/#{erb_literal}|[^\n]/) { |piece| piece.size > 1 ? piece : " " } }
  end

  # The brgen seed and prose corpus is Norwegian copy as well: the demo data,
  # the per-city content and the plausible-content pools the seeders store and
  # the feeds render. Ruby lexes it, so the extractor is exact where a regex
  # would guess: string literal contents are the copy, comments and the code
  # between literals are blanked, line numbers kept. Heredoc bodies and word
  # lists lex as string content and are read. Lexing is best effort: a source
  # that cannot lex is reported for review instead of being skipped silently.
  brgen_seed_corpus = %r{(\A|/)RAILS/brgen/lib/brgen/.*\.rb\z}
  ruby_copy = lambda do |text|
    next [] unless text.valid_encoding?

    begin
      tokens = Ripper.lex(text)
    rescue ArgumentError => error
      next [[1, "cannot lex seed source: #{error.message}"]]
    end
    lines = text.gsub(/[^\n]/, " ").split("\n", -1)
    tokens.each do |(line, col), kind, word, _|
      next unless kind == :on_tstring_content

      word.split("\n", -1).each_with_index do |piece, i|
        target = lines[line - 1 + i]
        next unless target

        at = i.zero? ? col : 0
        target[at, piece.length] = piece
      end
    end
    lines.join("\n")
  end

  Law.define("norwegian_em_dash", principle: "DASHES", files: ["*{nb,no}.yml", "*.{nb,no}.*", "*.erb", "*.rb"]) do |text, path|
    if path.to_s.end_with?(".erb")
      next [] unless norwegian_template.match?(path.to_s)

      text = erb_copy.(text)
    elsif path.to_s.end_with?(".rb")
      next [] unless brgen_seed_corpus.match?(path.to_s)

      extracted = ruby_copy.(text)
      next extracted if extracted.is_a?(Array)

      text = extracted
    end
    Law.matching(text, /—/, "em dash in Norwegian copy; use a spaced en dash")
  end

  # Inspect literal attributes only. Dynamic ERB values and raw-text elements
  # require rendered review; a static finding is not a DOM verdict.
  static_attributes = lambda do |text|
    clean = text.gsub(/<!--.*?-->|<%.*?%>/m) { |tag| tag.gsub(/[^\n]/, tag.start_with?("<%") ? "~" : " ") }
    clean = clean.gsub(/<(script|style|textarea|title)\b[^>]*>.*?<\/\1\s*>/mi) { |tag| tag.gsub(/[^\n]/, " ") }
    line = 1
    offset = 0
    clean.to_enum(:scan, /<[a-z][\w:-]*(?:[^<>"']|"[^"]*"|'[^']*')*>/im).flat_map do
      match = Regexp.last_match
      line += clean[offset...match.begin(0)].count("\n")
      offset = match.begin(0)
      tag = match[0]
      tag.scan(/\s+([^\s=\/<>]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>\x60]+))/).filter_map do |name, double, single, bare|
        value = double || single || bare
        [line, name.downcase, value] unless value.include?("~")
      end
    end
  end

  authored_markup = ->(path) { !%r{(\A|/)(public|vendor)/|app/assets/builds/|\.min\.html\z}.match?(path.to_s) }

  Law.define("html_duplicate_id", principle: "MARKUP", files: ["*.{html,erb}"]) do |text, path|
    next [] unless authored_markup.call(path)

    seen = {}
    static_attributes.call(text).filter_map do |line, name, id|
      next unless name == "id" && !id.empty? && !id.match?(/\s/)
      next [line, "literal id #{id} repeats; verify rendered uniqueness"] if seen.key?(id)

      seen[id] = line
      nil
    end
  end

  Law.define("markup_class_names", principle: "MARKUP", files: ["*.{html,erb}"]) do |text, path|
    next [] unless authored_markup.call(path)

    static_attributes.call(text).flat_map do |line, name, value|
      next [] unless name == "class"

      value.split.uniq.filter_map do |word|
        next unless word.include?("-")
        # Exact Swiper API classes are library contracts, not authored names.
        next if %w[swiper-wrapper swiper-slide swiper-button-next swiper-button-prev swiper-pagination
                   swiper-scrollbar swiper-no-mousewheel].include?(word)

        [line, "class #{word} uses dashes; review authored names, preserve library contracts"]
      end
    end
  end

  # A Ruby chain may continue on the next line, and a scope written there
  # binds the whole query. The tenant law reads the statement, not the line.
  def self.line_statements(text)
    statements = []
    start = nil
    buffer = +""
    text.each_line.with_index(1) do |line, n|
      stripped = line.lstrip
      continues = start && (stripped.start_with?(".", "&.") || buffer.rstrip.end_with?(".", ",", "("))
      if continues
        buffer << " " << stripped.strip
      else
        statements << [start, buffer] if start
        start, buffer = n, line.dup
      end
    end
    statements << [start, buffer] if start
    statements
  end

  # Lines that hold only literal text. A JavaScript heredoc can contain
  # Promise.all(...) that Ruby never runs.
  def self.literal_text_lines(text)
    kinds = Hash.new { |hash, key| hash[key] = [] }
    Ripper.lex(text).each { |(pos, kind, _, _)| kinds[pos.first] << kind unless kind == :on_sp }
    kinds.select do |_, seen|
      seen.all? { |kind| %i[on_tstring_content on_tstring_beg on_tstring_end on_heredoc_beg
                            on_heredoc_end on_embdoc on_embdoc_beg on_embdoc_end
                            on_ignored_sp].include?(kind) }
    end.keys
  rescue ArgumentError
    []
  end

  # Rails multi-tenant surfaces: prefer a named city scope (in_current_city) or
  # an explicit city_id / Current.city constraint when enumerating records that
  # look tenant-owned. acts_as_tenant default_scope is real but invisible at the
  # call site — the same reason CityScoped exists in RAILS.
  Law.define("rails_tenant_scoping", principle: "RAILS_QUERY_ECONOMY", files: ["*.rb"]) do |text, path|
    next [] unless text.valid_encoding?
    # Law fixtures live under test/fixtures/laws and must still fire.
    # The law governs Rails application code: an ActiveRecord relation with a
    # city column. MASTER tooling holds plain enumerables and constant lookups,
    # so it is out of scope. Skip app tests, specs, and schema history too.
    in_rails = !path.to_s[%r{(?:\A|/)RAILS/}].nil?
    next [] unless in_rails || path.to_s.include?("fixtures/laws/")

    # Scan paths arrive with or without a leading "./" and sometimes without
    # the tree prefix, so strip the prefix in either position before the skip.
    rel = path.to_s.sub(%r{\A\./}, "").sub(%r{\A(?:MASTER|RAILS)/}, "").sub(%r{\A.*?/(?:MASTER|RAILS)/}, "")
    next [] if rel.match?(%r{(?:\A|/)(?:test|spec)/}) && !rel.include?("fixtures/laws/")
    next [] if rel.match?(%r{db/(migrate|schema)})
    # City tenancy (CityScoped / acts_as_tenant :city) lives in Brgen and the
    # shared engine it loads. Amber wardrobe and BSDPorts package index are
    # not city-partitioned; flagging their global enumerations is noise.
    next [] if rel.match?(%r{\A(?:amber|bsdports)/})
    next [] unless text.match?(/\.(all|find_each|find_in_batches|in_batches)\b|\bwhere\s*\(/)

    # Explicit scoping tokens that satisfy the law for this line.
    # A record bound to one owner is not a tenant-wide read: erasure, billing
    # and inbox jobs key on the person and must cross every city.
    # A row bound by its primary key, its natural key, a foreign key to a
    # variable, an association to an object, a time window or a scalar read is
    # not a tenant-wide enumeration. A literal foreign key such as
    # category_id: 3 still fires: it names a cross-cutting dimension, not one
    # row.
    scoped = Regexp.union(/in_current_city|for_city\b|city_id\s*:|city:\s*Current|ActsAsTenant|current_tenant|unscoped\b/,
                          /\bfind_by\w*/,
                          /\b(?:id|slug|record|token|handle)\s*:/,
                          /\b\w+_id\s*:\s*[@$A-Za-z_.]/,
                          /\b\w+_at\s*:\s*[@$A-Za-z_.]/,
                          /\b(?:user|sender|recipient|owner|account)_id\s*:/,
                          /\b(?:user|owner|sender|recipient|follower|followed|blocker|blocked|actor|target)\s*:\s*[@$A-Za-z_]/,
                          /\b(?:count|sum|exists\?|pluck|pick|first|take|last|size|minimum|maximum|average|distinct)\b/,
                          /\bfind\b/,
                          /\b\w+\s*:\s*@\w+/,
                          /\b(?:email|domain)\s*:/)

    message = "tenanted enumeration without a visible city scope; prefer in_current_city or an explicit city_id constraint"
    literal_lines = literal_text_lines(text)
    findings = []
    line_statements(text).each do |first_line, statement|
      next if literal_lines.include?(first_line)
      next if statement.lstrip.start_with?("#")
      next if scoped.match?(statement)

      # Constant.relation enumeration without a visible city constraint.
      if statement.match?(/\b[A-Z][\w:]*(?:::[A-Z][\w:]*)*\.(all|find_each|find_in_batches|in_batches)\b/)
        findings << [first_line, message]
        next
      end

      # Model.where(...) that neither binds city_id nor chains a city scope.
      if statement.match?(/\b[A-Z][\w:]*(?:::[A-Z][\w:]*)*\.where\s*\(/) && !statement.match?(/city_id|city:\s/)
        findings << [first_line, message]
      end
    end
    findings
  end

  # Rails request boundary: GET-shaped actions must not mutate state.
  # Conventionally GET methods are index/show/new/edit. Flag mutator calls
  # inside those method bodies. Principle: RAILS_REQUEST_BOUNDARY.
  Law.define("rails_get_mutation", principle: "RAILS_REQUEST_BOUNDARY", files: ["*.rb"]) do |text, path|
    next [] unless text.valid_encoding?
    rel = path.to_s.sub(%r{\A.*?/(MASTER|RAILS)/}, "")
    fixture = rel.include?("fixtures/laws/")
    next [] unless fixture || path.to_s.match?(/_controller\.rb\z/)
    next [] if rel.match?(%r{\A(test|spec)/}) && !fixture

    get_actions = %w[index show new edit]
    mutators = /\.(save!?|update!?|destroy!?|delete|create!?|update_attribute|update_columns?|increment!?|decrement!?|touch|delete_all|update_all|insert_all|upsert)\b|\bupdate_attribute\b|\bupdate_columns?\b/
    # Navigation may append an analytics event or stamp a read receipt. Those
    # record that the page was reached, not state the page reads back. The event
    # class ends in Event; the receipt clears read_at. An unguarded
    # Tracking.create! or increment! still fires.
    blessed = /\b(?:\w*Event|\w+_events?)\.create!?(?:\(|\b)|\bupdate_all\([^)]*\bread_at\b/

    findings = []
    lines = text.each_line.to_a
    i = 0
    while i < lines.size
      line = lines[i]
      # Match "def index" / "def show" etc. at method definition depth.
      if (m = line.match(/\A(\s*)def\s+(#{Regexp.union(get_actions)})\b/))
        indent = m[1]
        action = m[2]
        i += 1
        while i < lines.size
          body = lines[i]
          # Method ends at next def/class/module at same or lower indent, or "end" at same indent.
          break if body.match?(/\A#{Regexp.escape(indent)}(def|class|module|end)\b/)
          if !body.lstrip.start_with?("#") && mutators.match?(body) && !blessed.match?(body)
            findings << [i + 1, "GET-shaped action ##{action} mutates state; use POST/PATCH/DELETE (RAILS_REQUEST_BOUNDARY)"]
            # One finding per action is enough signal.
            break
          end
          i += 1
        end
      else
        i += 1
      end
    end
    findings
  end

  # Rails persistence: external I/O belongs after_commit (or in a job enqueued
  # from after_commit). Flag before/after_save/create/update/destroy callbacks
  # whose body looks like mail, HTTP, or perform_later. Principle: RAILS_PERSISTENCE.
  Law.define("rails_after_commit_io", principle: "RAILS_PERSISTENCE", files: ["*.rb"]) do |text, path|
    next [] unless text.valid_encoding?
    rel = path.to_s.sub(%r{\A.*?/(MASTER|RAILS)/}, "")
    fixture = rel.include?("fixtures/laws/")
    next [] if rel.match?(%r{\A(test|spec)/}) && !fixture
    next [] if rel.match?(%r{db/(migrate|schema)})
    next [] unless text.match?(/after_(?:save|create|update|destroy|commit)|before_(?:save|create|update|destroy)/)

    # Callback macros that run inside the transaction (not after_commit).
    unsafe_cb = /\A\s*(before_validation|after_validation|before_save|after_save|before_create|after_create|before_update|after_update|before_destroy|after_destroy)\b/
    # after_commit is the safe home for side effects.
    safe_cb = /\A\s*after_commit\b/
    io_call = /\b(deliver(?:_now|_later)?|perform_later|perform_now|Net::HTTP|HTTParty|Faraday|RestClient|open_uri|URI\.open|HTTP\.(?:get|post|put|patch|delete)|request\(|Faraday\.|Excon\.|Typhoeus\.)\b|\.deliver\b/

    findings = []
    lines = text.each_line.to_a
    i = 0
    while i < lines.size
      line = lines[i]
      if safe_cb.match?(line)
        # Skip the after_commit block entirely (brace/do...end rough scan).
        i += 1
        if line.include?(" do") || line.rstrip.end_with?(" do") || lines[i]&.match?(/\A\s*(do|{)/)
          depth = 1
          while i < lines.size && depth > 0
            depth += lines[i].scan(/\bdo\b|\{/).size
            depth -= lines[i].scan(/\bend\b|\}/).size
            i += 1
          end
        end
        next
      end

      if (m = unsafe_cb.match?(line)) && (line.include?(" do") || line.rstrip.end_with?(" do") || (i + 1 < lines.size && lines[i + 1].match?(/\A\s*(do|{)/)))
        # Block form: scan body for I/O
        cb_name = line[/\b(before_\w+|after_\w+)/, 1]
        i += 1
        depth = 1
        while i < lines.size && depth > 0
          body = lines[i]
          if !body.lstrip.start_with?("#") && io_call.match?(body)
            findings << [i + 1, "#{cb_name} performs external I/O inside the transaction; move to after_commit or a job (RAILS_PERSISTENCE)"]
            # Continue scanning but only one finding per callback is enough
            # Mark and drain the block
            while i < lines.size && depth > 0
              depth += lines[i].scan(/\bdo\b|\{/).size
              depth -= lines[i].scan(/\bend\b|\}/).size
              i += 1
            end
            break
          end
          depth += body.scan(/\bdo\b|\{/).size
          depth -= body.scan(/\bend\b|\}/).size
          i += 1
        end
        next
      elsif unsafe_cb.match?(line) && line.include?(":")
        # Symbol form: after_create :send_mail — flag the registration line when
        # the method name looks like delivery/notification.
        if line.match?(/:\s*(send_|deliver_|notify_|mail_|email_|push_|webhook_|http_|request_)/) ||
           line.match?(/:\s*\w+(mail|email|notify|deliver|webhook)\w*/i)
          findings << [i + 1, "callback registers a side-effect method during the transaction; prefer after_commit (RAILS_PERSISTENCE)"]
        end
      end
      i += 1
    end
    findings.uniq
  end
end
