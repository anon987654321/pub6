# frozen_string_literal: true

require "digest"
require "bigdecimal"
require "cgi"
require "json"
require_relative "../MASTER/lib/master/production_host"
require_relative "../MASTER/lib/master/process_runner"
require_relative "../MASTER/lib/master/log"

module Master
  # Structural checks only; print and editorial acceptance require separate evidence.
  class BizVerify
    CLAIM_REGISTER = "propulsion_claims.json"
    CLAIM_FIELDS = %w[claim_id source claim adversarial_finding next_test]
    CLAIM_ID_PATTERN = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
    FAMILY_REGISTER = "data/families.json"
    FAMILY_KINDS = %w[plan funding legal corporate financial].freeze
    FAMILY_ID = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/

    def initialize(root: __dir__, io: $stdout, runner: ProcessRunner, compare: false)
      @root, @io, @runner, @compare = root, io, runner, compare
    end

    def run
      return refused_on_production if ProductionHost.detected?
      return refused_symlink_root if File.symlink?(@root)

      @root = File.realpath(@root)
      paths = Dir.glob("**/*", base: @root).sort
      links = paths.select { |path| File.symlink?(File.join(@root, path)) }
      links.each { |path| report("FAIL: symbolic link #{path}") }
      documents = paths.grep(/\.(?:html|pdf)\z/i)
      pairs = documents.group_by { |path| path.sub(/\.(?:html|pdf)\z/i, "") }
      baseline = document_snapshot(documents)
      results = pairs.map { |name, members| verify_pair(name, members) }
      claims = verify_claims
      families = verify_families
      # A later document check must not invalidate an earlier observation.
      stable = stable_documents?(baseline)
      report("FAIL: document inventory or bytes changed during verification") unless stable
      ok = links.empty? && !pairs.empty? && results.all?(true) && stable && claims && families
      report("#{verdict(ok, links, stable, claims, results, families)}: #{pairs.size} document pairs; visual, content and financial acceptance unverified")
      ok
    rescue SystemCallError => error
      report("FAIL: #{error.class}")
      false
    end

    def refused_on_production
      report("REFUSED: production host")
      false
    end

    def refused_symlink_root
      report("FAIL: symbolic link document root")
      false
    end

    private

    def verdict(ok, links, stable, claims, results, families)
      return "PASS" if ok
      return "INCONCLUSIVE" if links.empty? && stable && claims && families && results.include?(:blocked) && !results.include?(false)

      "FAIL"
    end

    # An unbuilt PDF is a build step, not a defect; the other three are defects.
    def admissible_pair(name, members)
      html, pdf = ["#{name}.html", "#{name}.pdf"]
      unsafe = members.reject { |path| owned_file?(path) }
      unless unsafe.empty?
        report("FAIL: #{name}: unsafe document #{unsafe.join(', ')}")
        return false
      end
      unless (members - [html, pdf]).empty?
        report("FAIL: #{name}: unexpected or duplicate document member")
        return false
      end
      if members.include?(html) && !members.include?(pdf)
        report("BLOCKED: #{name}: PDF not built; print #{html} and rerun")
        return :blocked
      end
      unless members.include?(html)
        report("FAIL: #{name}: missing HTML source")
        return false
      end

      true
    end

    def verify_pair(name, members)
      admitted = admissible_pair(name, members)
      return admitted unless admitted == true

      html, pdf = ["#{name}.html", "#{name}.pdf"]
      source = File.read(File.join(@root, html), encoding: "UTF-8")
      unless source.valid_encoding? && source.match?(/<html(?:\s|>)/i) && source.match?(%r{</html\s*>}i)
        report("FAIL: #{name}: incomplete HTML document")
        return false
      end

      hashes = [Digest::SHA256.hexdigest(source), digest(pdf)]
      template = name.start_with?("__templates/")
      markup = authored_markup(source) unless template
      prose = template || verify_prose(name, markup, final_newline: source.end_with?("\n"))
      financial = template || verify_finance(name, markup)
      accessible = verify_accessibility(name, source)
      printed = verify_pdf(name, html, pdf, hashes)
      compared = !@compare || (printed && compare_editions(name, source, pdf))
      if @compare && printed && hashes != [html, pdf].map { |path| digest(path) }
        report("FAIL: #{name}: document changed during edition comparison")
        return false
      end
      prose && financial && accessible && printed && compared
    end

    # The claim register separates hypothesis, consistency and null results.
    # This checks its structure and that every claim still points at a
    # working source in this checkout; it never grades the physics.
    def verify_claims
      path = File.join(@root, CLAIM_REGISTER)
      stat = claim_register_stat(path)
      return true unless stat
      unless stat.file?
        report("FAIL: claim register: expected a regular file")
        return false
      end

      observed = Digest::SHA256.file(path).hexdigest
      register = JSON.parse(File.read(path, encoding: "UTF-8"))
      problems = claim_problems(register)
      problems.each { |problem| report("FAIL: claim register: #{problem}") }
      return false if problems.any?

      if Digest::SHA256.file(path).hexdigest != observed
        report("FAIL: claim register: changed during verification")
        return false
      end

      report("claim register: #{register.fetch("claims").size} claims; adversarial findings retained; sources resolve")
      true
    rescue JSON::ParserError, SystemCallError => error
      report("FAIL: claim register: #{error.class}: #{error.message}")
      false
    end

    def claim_register_stat(path)
      File.lstat(path)
    rescue Errno::ENOENT
      nil
    end

    # The document-family pipeline: distinct business profiles (plan, funding,
    # legal, corporate, financial) declared in one register, each publishing a
    # coherent HTML/PDF pair from its own template. An absent register opts
    # out; a present register with any defect fails the run. An unbuilt PDF
    # stays a build step, reported as awaiting print.
    def verify_families
      register = read_family_register
      return true if register.nil?
      return false if register == false

      problems = family_problems(register)
      problems.each { |problem| report("FAIL: family register: #{problem}") }
      return false if problems.any?

      states = register.fetch("families").map { |family| verify_family(family) }
      awaiting = states.count(:awaiting)
      report("families: #{states.size} profiles; #{states.count(:coherent)} coherent#{awaiting.positive? ? "; #{awaiting} awaiting print" : ""}")
      states.none?(:defective)
    rescue JSON::ParserError, SystemCallError => error
      report("FAIL: family register: #{error.class}: #{error.message}")
      false
    end

    def read_family_register
      path = File.join(@root, FAMILY_REGISTER)
      stat = File.lstat(path)
      return nil unless stat

      unless stat.file?
        report("FAIL: family register: expected a regular file")
        return false
      end
      JSON.parse(File.read(path, encoding: "UTF-8"))
    rescue Errno::ENOENT
      nil
    end

    def family_problems(register)
      return ["schema must be 1"] unless register.is_a?(Hash) && register["schema"] == 1

      families = register["families"]
      return ["families must be a non-empty array"] unless families.is_a?(Array) && !families.empty?

      profiles = families.filter_map { |family| family.is_a?(Hash) ? family["profile"] : nil }
      families.each_with_index.flat_map { |family, index| family_problems_for(family, index) }
               .concat(profiles.select { |id| !id.match?(FAMILY_ID) }.map { |id| "#{id}: invalid profile id" })
               .concat(profiles.group_by(&:itself).select { |_, group| group.size > 1 }.keys.map { |id| "#{id}: duplicate profile" })
    end

    def family_problems_for(family, index)
      return ["family #{index}: not an object"] unless family.is_a?(Hash)

      id = family["profile"].is_a?(String) ? family["profile"] : "family #{index}"
      problems = %w[profile kind title template].select { |field| !family[field].is_a?(String) || family[field].strip.empty? }
                 .map { |field| "#{id}: #{field} must be a non-empty string" }
      problems << "#{id}: unknown kind #{family['kind'].inspect}" unless FAMILY_KINDS.include?(family["kind"])
      problems << "#{id}: template must name an authored HTML file" unless family_template_path(family["template"])
      problems
    end

    # The template stays inside the checkout's own template directory; a
    # realpath-equal regular file keeps the pipeline from escaping the tree.
    def family_template_path(template)
      return nil unless template.is_a?(String) && !template.empty? && !template.start_with?("/") &&
                        !template.include?("\0") && !template.split("/").include?("..") &&
                        template.end_with?(".html") && template.start_with?("__templates/")

      full = File.join(@root, template)
      File.file?(full) && File.realpath(full) == full
    rescue SystemCallError
      nil
    end

    def verify_family(family)
      template = family["template"]
      unless family_template_path(template)
        report("FAIL: family #{family['profile']}: template missing or unsafe")
        return :defective
      end

      source = File.read(File.join(@root, template), encoding: "UTF-8")
      findings = family_findings(family, source)
      findings.each { |finding| report("FAIL: family #{family['profile']}: #{finding}") }
      return :defective if findings.any?

      family_pair_state(family, template, source)
    rescue SystemCallError, ArgumentError => error
      report("FAIL: family #{family['profile']}: #{error.class}: #{error.message}")
      :defective
    end

    # Coherence: the document names its profile, carries the register's title
    # as its one leading h1, and holds the same prose and accessibility floor
    # as every published document.
    def family_findings(family, source)
      findings = []
      unless source.valid_encoding? && source.match?(/<html(?:\s|>)/i) && source.match?(%r{</html\s*>}i)
        return ["incomplete HTML document"]
      end

      meta = source[/<meta\s+name\s*=\s*["']biz-family["']\s+content\s*=\s*["']([^"']+)["']/i, 1]
      findings << "missing or wrong biz-family meta" unless meta == family["profile"]
      markup = authored_markup(source)
      heading = markup[/<h1\b[^>]*>(.*?)<\/h1\s*>/im, 1]
      findings << "leading h1 must carry the register title" unless heading && cell_text(heading) == family["title"]
      findings.concat(prose_problems(markup, final_newline: source.end_with?("\n")))
      findings.concat(accessibility_problems(source))
      findings
    end

    def family_pair_state(family, template, _source)
      # The PDF floor itself belongs to the pair checks, which see the same
      # file as a document pair; the family only answers coherence.
      owned_file?("#{template.delete_suffix('.html')}.pdf") ? :coherent : :awaiting
    end

    def claim_problems(register)
      return ["schema must be 1"] unless register.is_a?(Hash) && register["schema"] == 1
      claims = register["claims"]
      return ["claims must be a non-empty array"] unless claims.is_a?(Array) && !claims.empty?

      claims.each_with_index.flat_map { |claim, index| claim_problems_for(claim, index) }
             .concat(claim_id_problems(claims))
    end

    def claim_problems_for(claim, index)
      return ["claim #{index}: not an object"] unless claim.is_a?(Hash)

      id = claim["claim_id"].is_a?(String) ? claim["claim_id"] : "claim #{index}"
      missing = CLAIM_FIELDS.select { |field| !claim[field].is_a?(String) || claim[field].strip.empty? }
      missing.map { |field| "#{id}: #{field} must be a non-empty string" }
             .concat(evidence_problems(id, claim["evidence"]))
             .concat(source_problems(id, claim["source"]))
    end

    def evidence_problems(id, evidence)
      evidence.is_a?(Hash) ? [] : ["#{id}: evidence must be an object"]
    end

    def claim_id_problems(claims)
      ids = claims.filter_map { |claim| claim.is_a?(Hash) && claim["claim_id"].is_a?(String) ? claim["claim_id"] : nil }
      ids.reject { |id| id.match?(CLAIM_ID_PATTERN) }.map { |id| "#{id}: invalid claim_id" }
         .concat(ids.group_by(&:itself).select { |_, group| group.size > 1 }.keys.map { |id| "#{id}: duplicate claim_id" })
    end

    # Sources resolve beside the register or beside the owning directory;
    # a realpath-equal regular file keeps provenance inside the checkout.
    def source_problems(id, source)
      return [] if claim_source_path(source)

      ["#{id}: unresolved claim source: #{source.inspect}"]
    end

    def claim_source_path(source)
      return nil unless source.is_a?(String) && !source.empty? && !source.start_with?("/") && !source.include?("\0")

      [File.join(@root, source), File.join(File.dirname(@root), source)].find do |candidate|
        File.file?(candidate) && File.realpath(candidate) == candidate
      rescue SystemCallError
        nil
      end
    end

    # Draft examples and raw text are not authored tables or headings.
    def authored_markup(source)
      source.gsub(/<!--.*?(?:-->|\z)|<(script|style|textarea|title)\b[^>]*>.*?(?:<\/\1\s*>|\z)/mi, "")
    end

    # Check the authored HTML hierarchy, not its rendered typography. Templates
    # may deliberately contain several examples.
    def verify_prose(name, source, final_newline:)
      findings = prose_problems(source, final_newline:)
      findings.each { |finding| report("FAIL: #{name}: #{finding}") }
      findings.empty?
    end

    def prose_problems(source, final_newline:)
      headings = source.scan(/<h([1-6])\b/i).flatten.map(&:to_i)
      findings = []
      findings << "expected one leading h1" unless headings.first == 1 && headings.count(1) == 1
      headings.each_cons(2) do |before, after|
        findings << "heading jumps from h#{before} to h#{after}" if after > before + 1
      end
      # Separate block content without breaking words split by inline emphasis.
      prose = source.gsub(%r{</?(?:address|article|aside|blockquote|br|caption|dd|div|dl|dt|fieldset|figcaption|figure|footer|form|h[1-6]|header|hr|li|main|nav|ol|p|pre|section|table|tbody|td|tfoot|th|thead|tr|ul)\b[^>]*>}i, " ")
      markers = cell_text(prose).scan(/\b(?:TODO|FIXME|XXX)\b|【[^】]*】/).uniq
      findings << "unresolved editorial markers: #{markers.join(', ')}" unless markers.empty?
      findings << "final newline missing" unless final_newline
      findings
    end

    # This is a source-level floor, not a screen-reader acceptance claim.
    # Raster images need an explicit text alternative (empty is permitted for
    # decoration). Inline SVG must either be hidden or expose an image role and
    # a non-empty name; otherwise a printed figure becomes anonymous in HTML.
    def verify_accessibility(name, source)
      findings = accessibility_problems(source)
      findings.each { |finding| report("FAIL: #{name}: #{finding}") }
      findings.empty?
    end

    def accessibility_problems(source)
      image_problems(source) + svg_problems(source) + table_problems(source)
    end

    def image_problems(source)
      source.scan(/<img\b[^>]*>/mi).each_with_index.filter_map do |tag, index|
        "image #{index + 1} has no alt attribute" unless tag.match?(/\balt\s*=\s*["'][^"']*["']/i)
      end
    end

    def svg_problems(source)
      source.scan(/<svg\b[^>]*>/mi).each_with_index.filter_map do |tag, index|
        hidden = tag.match?(/\baria-hidden\s*=\s*["']true["']/i)
        named = tag.match?(/\brole\s*=\s*["']img["']/i) &&
                tag.match?(/\baria-label\s*=\s*["']\s*\S[^"']*["']/i)
        "SVG #{index + 1} is neither hidden nor named" unless hidden || named
      end
    end

    def table_problems(source)
      source.scan(/<th\b[^>]*>/mi).each_with_index.filter_map do |tag, index|
        scoped = tag.match?(/\bscope\s*=\s*["'](?:col|row|colgroup|rowgroup)["']/i)
        "table header #{index + 1} has no valid scope" unless scoped
      end + source.scan(/<table\b[^>]*>.*?<\/table\s*>/mi).each_with_index.filter_map do |table, index|
        unnamed_table_problem(table, index)
      end
    end

    def unnamed_table_problem(table, index)
      opening = table[/\A<table\b[^>]*>/mi]
      caption = table[/<caption\b[^>]*>(.*?)<\/caption\s*>/mi, 1]
      label = opening[/\saria-label\s*=\s*(["'])(.*?)\1/mi, 2]
      references = opening[/\saria-labelledby\s*=\s*(["'])(.*?)\1/mi, 2].to_s.split
      resolved = references.any? && references.all? do |id|
        source.match?(/<[a-z][\w:-]*\b[^>]*\sid\s*=\s*(["'])#{Regexp.escape(id)}\1[^>]*>/i)
      end
      named = !cell_text(caption.to_s).strip.empty? || !cell_text(label.to_s).strip.empty? || resolved
      "table #{index + 1} has no accessible name" unless named
    end

    # Read the existing authored tables, not a second ledger of invented amounts.
    # This recognises the current Norwegian table profiles, not arbitrary HTML.
    # Unsupported table shapes are gaps rather than zero-valued amounts.
    def verify_finance(name, source)
      tables = financial_tables(source)
      financing = tables.select { |caption, rows| caption.start_with?("Finansieringskilder", "Bevegelsens finansiering") || rows.first == ["Kilde", "Beløp"] }
      allocations = tables.select { |caption, rows| caption == "Budsjettallokering" || rows.first == ["Kategori", "Beløp (NOK)", "Andel"] }
      results = tables.select { |caption, _| caption.start_with?("Resultatbudsjett") }
      liquidity = tables.select { |caption, _| caption.start_with?("Likviditetsbudsjett") }
      return true if [financing, allocations, results, liquidity].all?(&:empty?)

      unless financing.all? { |caption, _| ["", "Finansieringskilder, NOK", "Bevegelsens finansiering, NOK"].include?(caption) }
        raise ArgumentError, "unsupported financing currency or units"
      end
      total, grant = funding_total(one_table!(financing, "financing"))
      check_allocation(one_table!(allocations, "investment budget"), total)
      request = grant ? "#{grant.to_s('F')} NOK; not verified or approved" : "not declared"
      report("#{name}: declared Innovasjon Norge request: #{request}")
      return false unless verify_budgets(name, results, liquidity, total)

      report("#{name}: financing, allocation, result and liquidity arithmetic checked; assumptions unverified")
      true
    rescue ArgumentError => error
      report("FAIL: #{name}: #{error.message}")
      false
    end

    def financial_tables(source)
      source.scan(/<table\b[^>]*>(.*?)<\/table\s*>/mi).flatten.map do |table|
        caption = table[/<caption\b[^>]*>(.*?)<\/caption\s*>/mi, 1]
        rows = table.scan(/<tr\b[^>]*>(.*?)<\/tr\s*>/mi).flatten.map do |row|
          row.scan(/<t[dh]\b[^>]*>(.*?)<\/t[dh]\s*>/mi).flatten.map { |cell| cell_text(cell) }
        end
        [cell_text(caption.to_s), rows]
      end
    end

    def verify_budgets(name, results, liquidity, total)
      if results.empty? || liquidity.empty?
        missing = []
        missing << "result" if results.empty?
        missing << "liquidity" if liquidity.empty?
        report("INCONCLUSIVE: #{name}: missing budget tables: #{missing.join(", ")}")
        return false
      end
      unless results.all? { |caption, _| caption == "Resultatbudsjett, NOK millioner" } &&
             liquidity.all? { |caption, _| caption == "Likviditetsbudsjett, NOK millioner" }
        raise ArgumentError, "unsupported budget currency or units"
      end

      years = check_result(one_table!(results, "result budget"))
      check_liquidity(one_table!(liquidity, "liquidity budget"), years, total)
      true
    end

    def cell_text(text)
      CGI.unescapeHTML(text.gsub(/<[^>]*>/, "")).tr("\u00a0\u202f", "  ").strip.gsub(/\s+/, " ")
    end

    def one_table!(tables, label)
      raise ArgumentError, "missing or duplicate #{label}" unless tables.size == 1

      tables.first.last
    end

    def amount(text)
      value = text.to_s.tr("\u2212", "-")
      unless value.match?(/\A-?(?:\d+|\d{1,3}(?: \d{3})+)(?:,\d+)?\z/)
        raise ArgumentError, "invalid amount: #{text.inspect}"
      end

      BigDecimal(value.delete(" ").tr(",", "."))
    end

    def equal_amount!(actual, expected, label)
      raise ArgumentError, "#{label}: #{actual.to_s('F')} != #{expected.to_s('F')}" unless actual == expected
    end

    def funding_total(rows)
      entries = rows.drop(1)
      unless rows.first == ["Kilde", "Beløp"] && entries.size >= 2 && entries.all? { |row| row.size == 2 } &&
             entries.last.first == "Samlet kapitalbehov" && entries.map(&:first).uniq.size == entries.size
        raise ArgumentError, "unsupported financing rows"
      end

      total = amount(entries.pop.last)
      raise ArgumentError, "capital need must be positive" unless total.positive?

      grants = entries.select { |label, _| ["Innovasjon Norge", "Innovasjon Norge (innovasjonsstøtte)"].include?(label) }
      raise ArgumentError, "duplicate Innovasjon Norge rows" if grants.size > 1

      amounts = entries.filter_map do |label, value|
        next if label == "Egeninnsats (operatørens utviklingsarbeid, ukompensert)" && value == "bærende"

        amount(value).tap { |sum| raise ArgumentError, "negative financing: #{label}" if sum.negative? }
      end
      equal_amount!(amounts.sum(BigDecimal("0")), total, "capital need")
      [total, grants.empty? ? nil : amount(grants.first.last)]
    end

    def check_allocation(rows, total)
      entries = rows.drop(1)
      unless rows.first == ["Kategori", "Beløp (NOK)", "Andel"] && entries.size >= 2 && entries.all? { |row| row.size == 3 } &&
             entries.last.first == "Sum" && entries.map(&:first).uniq.size == entries.size
        raise ArgumentError, "unsupported allocation rows"
      end

      _, declared_total, declared_share = entries.pop
      equal_amount!(amount(declared_total), total, "allocation total")
      equal_amount!(percentage(declared_share), BigDecimal("100"), "declared allocation share")
      amounts, shares = entries.map do |label, value, share|
        cost = amount(value)
        fraction = percentage(share)
        raise ArgumentError, "negative allocation: #{label}" if cost.negative? || fraction.negative?

        equal_amount!(cost * 100, total * fraction, "allocation share: #{label}")
        [cost, fraction]
      end.transpose
      equal_amount!(amounts.sum, total, "allocation sum")
      equal_amount!(shares.sum, BigDecimal("100"), "allocation percentage sum")
    end

    def percentage(text)
      raise ArgumentError, "missing percentage sign" unless text.end_with?(" %")

      amount(text.delete_suffix(" %"))
    end

    def budget_columns(rows, labels)
      header, *entries = rows
      years = header&.drop(1)
      unless header&.first == "Post" && years.size == 3 &&
             years.all? { |year| year.match?(/\A\d{4}\z/) } &&
             years.map(&:to_i).each_cons(2).all? { |a, b| b == a + 1 } &&
             entries.size == labels.size && entries.all? { |row| row.size == 4 } &&
             entries.map(&:first).zip(labels).all? { |label, pattern| pattern.match?(label) }
        raise ArgumentError, "unsupported budget headings, periods or rows"
      end

      [years, entries.map { |row| row.drop(1).map { |value| amount(value) } }.transpose]
    end

    def check_result(rows)
      years, columns = budget_columns(rows, [
        /\AInntekter(?: \(milepælsbokført og lisenser\))?\z/,
        /\A(?:Varekostnad og drift|Kostnader, utvikling, produksjon og drift)\z/,
        /\ADriftsresultat\z/, /\AFinansposter\z/, /\AResultat før skatt\z/
      ])
      columns.each_with_index do |(income, cost, operating, finance, profit), index|
        equal_amount!(income + cost, operating, "operating result #{years[index]}")
        equal_amount!(operating + finance, profit, "result before tax #{years[index]}")
      end
      years
    end

    def check_liquidity(rows, result_years, total)
      years, columns = budget_columns(rows, [
        /\AInngående saldo\z/, /\AInnbetalinger(?: \(inkl\. forskudd\))?\z/,
        /\AUtbetalinger, drift\z/, /\AInvesteringer\z/,
        /\AKapitalinnbetaling\z/, /\AUtgående saldo\z/
      ])
      raise ArgumentError, "budget years differ" unless years == result_years

      columns.each_with_index do |(opening, revenue, costs, investments, capital, closing), index|
        equal_amount!(opening + revenue + costs + investments + capital, closing, "closing balance #{years[index]}")
        equal_amount!(closing, columns[index + 1].first, "carry-forward #{years[index]}") if index + 1 < columns.size
      end
      equal_amount!(columns.sum { |column| column[4] } * 1_000_000, total, "capital contributions")
    end

    def verify_pdf(name, html, pdf, hashes)
      output, status = @runner.capture([{ "LC_ALL" => "C" }, "pdfinfo", File.join(@root, pdf)], cwd: @root, timeout: 30)
      pages = output[/^Pages:\s+(\d+)\s*$/, 1].to_i
      if !status.zero? || pages.zero? || output.match?(/^Encrypted:\s+yes\b/i)
        report("FAIL: #{name}: unreadable, empty or encrypted PDF")
        return false
      end
      if hashes != [html, pdf].map { |path| digest(path) }
        report("FAIL: #{name}: document changed during verification")
        return false
      end

      report("#{name}: #{pages} pages; HTML sha256 #{hashes[0]}; PDF sha256 #{hashes[1]}")
      true
    rescue SystemCallError => error
      report("FAIL: #{name}: PDF verification unavailable (#{error.class})")
      false
    end

    # Layout extraction preserves word boundaries in the existing booklets.
    # Compare multiplicities, not sets: repeated amounts are meaningful.
    # This is a lexical observation, never a claim of visual or semantic parity.
    def compare_editions(name, source, pdf)
      require "nokogiri"
      document = Nokogiri::HTML5(source)
      # local-name(), not at_css: Nokogiri translates CSS selectors through the
      # document's namespace, and the translated form is not accepted by every
      # libxml2 build. This expression means the same thing everywhere.
      body = document.at_xpath("//*[local-name()='body']")
      raise ArgumentError, "missing HTML body" unless body

      body.xpath(".//*[local-name()='script' or local-name()='style' or local-name()='template' " \
                 "or local-name()='noscript' or local-name()='svg' or @hidden]").remove
      authored = edition_words(body.xpath(".//text()").map(&:text).join(" ")).tally
      extracted, status = @runner.capture([{ "LC_ALL" => "C" }, "pdftotext", "-layout", File.join(@root, pdf), "-"], cwd: @root, timeout: 30)
      printed = edition_words(extracted).tally
      if !status.zero? || authored.empty? || printed.empty?
        report("INCONCLUSIVE: #{name}: edition text extraction failed or empty")
        return false
      end

      matching = authored.sum { |word, count| [count, printed.fetch(word, 0)].min }
      if matching.zero?
        report("INCONCLUSIVE: #{name}: no shared lexical evidence between HTML and PDF")
        return false
      end
      report("#{name}: lexical overlap: #{matching}/#{authored.values.sum} HTML words; #{matching}/#{printed.values.sum} PDF words; order, numbers and visual parity unverified")
      true
    rescue LoadError, SystemCallError, ArgumentError => error
      report("INCONCLUSIVE: #{name}: edition comparison unavailable (#{error.class})")
      false
    end

    def edition_words(text)
      text.unicode_normalize(:nfkc).delete("\u00ad\u200b\u200c\u200d")
          .gsub(/(?<=\p{L})-\s*\n\s*(?=\p{L})/, "").downcase.scan(/[\p{L}\p{N}]+/)
    end

    def stable_documents?(baseline)
      paths = Dir.glob("**/*", base: @root).sort
      documents = paths.grep(/\.(?:html|pdf)\z/i)
      baseline == document_snapshot(documents) &&
        paths.none? { |path| File.symlink?(File.join(@root, path)) }
    end

    def document_snapshot(paths)
      snapshot = paths.to_h { |path| [path, owned_file?(path) ? digest(path) : nil] }
      snapshot[CLAIM_REGISTER] = owned_file?(CLAIM_REGISTER) ? digest(CLAIM_REGISTER) : nil
      snapshot
    end

    def owned_file?(path)
      full = File.join(@root, path)
      File.file?(full) && File.realpath(full) == full
    end

    def digest(path) = Digest::SHA256.file(File.join(@root, path)).hexdigest
    def report(message) = Log.out("biz", message, io: @io)
  end
end

if $PROGRAM_NAME == __FILE__
  unless ARGV.empty? || ARGV == ["--compare"]
    warn "usage: ruby BIZ/verify.rb [--compare]"
    exit 2
  end
  exit(Master::BizVerify.new(compare: ARGV == ["--compare"]).run ? 0 : 1)
end
