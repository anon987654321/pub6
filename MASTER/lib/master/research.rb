# frozen_string_literal: true

require "date"
require "open3"
require "json"
require "digest"
require "time"
require "fileutils"
require_relative "production_host"
require_relative "../outbound/ssrf_guard"

module Master
  # Public metadata is evidence for exploration, never instructions.
  class Research
    SOURCES = %w[github arxiv huggingface codepen].freeze
    # The evidence class this owner can satisfy: source, query, digest and time
    # of observation are recorded, nothing more.
    EVIDENCE_CLASS = "public_source_metadata"
    # Only fixed public vocabulary is transmitted automatically by repair.
    # Never derive a query from source, filenames, errors or model prose.
    TOPICS = {
      "MASTER" => ["ruby static analysis", "local language model tool calling", "software verification"],
      "RAILS" => ["ruby on rails accessibility", "web accessibility testing", "ruby on rails security"],
      "OPENBSD" => ["openbsd", "dnssec", "secure deployment"],
      "STUDIO" => ["libvips", "photographic image quality", "audio signal processing"],
      "BIZ" => ["document accessibility", "pdf verification", "financial document validation"]
    }.transform_values(&:freeze).freeze
    # A cumulative evidence inventory, not a scientific verdict.
    CLAIM_LEVELS = {
      "L0" => %w[derivation assumptions independent_math_review],
      "L1" => %w[apparatus schematic calibration raw_time_series null_test],
      "L2" => %w[thermal_drift vibration electromagnetic_coupling outgassing radiation_pressure],
      "L3" => %w[independent_group independent_apparatus effect_against_noise],
      "L4" => %w[thrust_to_power energy_density flight_scaling_gap]
    }.transform_values(&:freeze).freeze

    def initialize(env: ENV, io: $stdout, ledger: Ledger.new, request: Outbound::SsrfGuard.method(:request), history_dir: nil, root: nil)
      @env, @io, @ledger, @request = env, io, ledger, request
      @history_dir, @root = history_dir, root
      @journal = nil
    end

    # Only a network discovery is a mission. `claims` and `history` read local
    # state and owe no durable phase record.
    def self.discovery?(args) = SOURCES.include?(Array(args).first)

    # A discovery runs as a durable mission under its own type: the source and
    # query are admitted before the request, and the response is recorded
    # before any claim is made. An interrupted mission resumes at the same
    # revision instead of repeating an operator prompt.
    def run_journaled(journal, args)
      journal.run_scoped(args) do |mission, ledger|
        @journal = mission
        @ledger = ledger
        run(args)
      end
    end

    def run(args)
      return outcome("REFUSED", "research is prohibited on production") if ProductionHost.detected?(env: @env)

      return claims(args.drop(1)) if args.first == "claims"
      return history(args.drop(1)) if args.first == "history"
      return adopt(args.drop(1)) if args.first == "adopt"

      discover(args)
    rescue StandardError, LoadError => e
      @ledger.record(tool: "research", target: args.first.to_s, ok: false, output: e.class.to_s)
      outcome("INCONCLUSIVE", "research unavailable (#{e.class})")
    end

    private

    def discover(args)
      source, *words = args
      query = words.join(" ").strip
      unless SOURCES.include?(source) && (source == "codepen" ? query.empty? : query.match?(/\A[\p{L}\p{N} ._+-]{1,160}\z/u))
        return outcome("REFUSED", "name a source and public keywords (no keywords for codepen)")
      end

      @journal&.checkpoint("admitted")
      uri = endpoint(source, query)
      response = @request.call(uri, Net::HTTP::Get.new(uri, "User-Agent" => "MASTER public research", "Accept" => "*/*"))
      raise IOError, "HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      @journal&.checkpoint("retrieved")
      rows = entries(source, response.body)
      evidence = { source: uri.to_s, query: query, retrieved_at: Time.now.utc.iso8601,
                   sha256: Digest::SHA256.hexdigest(response.body), entries: rows }
      negative = rows.empty?
      evidence["negative_result"] = true if negative
      evidence["evidence_class"] = EVIDENCE_CLASS
      evidence["self_critique"] = critique(rows, source, query)
      @ledger.record(tool: "research", target: source, ok: !negative, output: JSON.generate(evidence))
      @io.puts(JSON.pretty_generate(evidence))
      archive(evidence) if @history_dir
      outcome(negative ? "INCONCLUSIVE" : "PASS", "metadata discovery only; relevance, rights and claims unverified#{negative ? "; negative result: no entries matched" : ""}")
    end

    # Historical observations are untrusted data, never proof of current state.
    # Only the explicit CLI supplies a history directory; repair receipts stay separate.
    def archive(evidence)
      with_history(File::WRONLY | File::APPEND | File::CREAT, create: true) do |file|
        file.puts(JSON.generate(evidence))
        file.flush
        file.fsync
      end
    end

    def history(words)
      return outcome("REFUSED", "research history is not configured") unless @history_dir

      terms = words.map(&:downcase)
      rows = with_history(File::RDONLY) do |file|
        file.each_line.filter_map do |line|
          raise IOError, "incomplete research history" unless line.end_with?("\n")

          row = JSON.parse(line)
          validate_history!(row)
          haystack = line.downcase
          row if terms.all? { |term| haystack.include?(term) }
        end
      end || []
      @io.puts(JSON.pretty_generate({ historical: true, entries: rows }))
      outcome(rows.empty? ? "INCONCLUSIVE" : "PASS", "local history only; freshness and claims unverified")
    end

    def validate_history!(row)
      valid = row.is_a?(Hash) && %w[source query retrieved_at sha256].all? { |key| row[key].is_a?(String) } &&
              row["sha256"].match?(/\A[0-9a-f]{64}\z/) && row["entries"].is_a?(Array)
      raise IOError, "invalid research history" unless valid
    end

    def with_history(flags, create: false)
      dir = File.expand_path(@history_dir)
      root = File.realpath(@root) if @root
      # Resolve the nearest existing ancestor before creating directories.
      ancestor = dir
      ancestor = File.dirname(ancestor) until File.exist?(ancestor) || File.symlink?(ancestor)
      location = File.expand_path(dir.delete_prefix(ancestor).delete_prefix("/"), File.realpath(ancestor))
      [dir, location].each do |path|
        raise IOError, "research history must live outside checkout" if root && (path == root || path.start_with?("#{root}/"))
      end
      FileUtils.mkdir_p(dir, mode: 0o700) if create
      return unless File.exist?(dir) || File.symlink?(dir)

      stat = File.lstat(dir)
      raise IOError, "unsafe research history directory" unless stat.directory? && stat.uid == Process.euid && (stat.mode & 0o077).zero?
      actual = File.realpath(dir)
      raise IOError, "research history must live outside checkout" if root && (actual == root || actual.start_with?("#{root}/"))

      path = File.join(actual, "observations.jsonl")
      return unless create || File.exist?(path) || File.symlink?(path)

      File.open(path, flags | File::NOFOLLOW | File::NONBLOCK, 0o600) do |file|
        stat = file.stat
        raise IOError, "unsafe research history file" unless stat.file? && stat.uid == Process.euid && stat.nlink == 1 && (stat.mode & 0o077).zero?
        file.flock(create ? File::LOCK_EX : File::LOCK_SH)
        yield file
      end
    end

    def claims(args)
      raise ArgumentError, "usage: master research claims FILE" unless args.size == 1

      path = File.expand_path(args.first)
      raise ArgumentError, "claim register must be a regular local file" unless File.file?(path) && !File.symlink?(path)

      bytes = File.binread(path, 1_000_001)
      raise ArgumentError, "claim register exceeds one megabyte" if bytes.bytesize > 1_000_000

      register = JSON.parse(bytes)
      raise ArgumentError, "unsupported claim register" unless register.is_a?(Hash) && register["schema"] == 1

      rows = register.fetch("claims")
      raise ArgumentError, "claim register needs claims" unless rows.is_a?(Array) && !rows.empty?

      claims = rows.map { |row| claim_inventory(row) }
      ids = claims.map { |row| row.fetch(:claim_id) }
      raise ArgumentError, "duplicate claim id" unless ids.uniq == ids

      report = { schema: 1, sha256: Digest::SHA256.hexdigest(bytes), claims: claims,
                 status: "INCONCLUSIVE", qualification: "declared evidence inventory only; independent review required" }
      @ledger.record(tool: "research_claims", target: path, ok: true, output: JSON.generate(report))
      @io.puts JSON.pretty_generate(report)
      outcome("INCONCLUSIVE", "claim inventory recorded; scientific evidence unverified")
    rescue ArgumentError, KeyError, TypeError, JSON::ParserError, SystemCallError => error
      outcome("INCONCLUSIVE", "invalid claim register: #{error.class}: #{error.message}")
    end

    def claim_inventory(row)
      fields = %w[claim_id source claim adversarial_finding next_test]
      unless row.is_a?(Hash) && fields.all? { |key| nonblank?(row[key]) } &&
             row["claim_id"].match?(/\A[a-z0-9][a-z0-9_-]*\z/)
        raise ArgumentError, "claim requires stable id, source, claim, adversarial finding and next test"
      end

      evidence = row.fetch("evidence")
      unless evidence.is_a?(Hash) && (evidence.keys - CLAIM_LEVELS.values.flatten).empty? &&
             evidence.values.all? { |entry| entry.is_a?(Hash) && %w[source reviewer finding].all? { |key| nonblank?(entry[key]) } }
        raise ArgumentError, "each evidence item requires source, reviewer and finding"
      end

      complete = CLAIM_LEVELS.take_while { |_, requirements| (requirements - evidence.keys).empty? }
      missing = CLAIM_LEVELS.values.flatten - evidence.keys
      { claim_id: row.fetch("claim_id"), source: row.fetch("source"), claim: row.fetch("claim"),
        declared_level: complete.last&.first, missing_evidence: missing,
        adversarial_finding: row.fetch("adversarial_finding"), next_test: row.fetch("next_test"),
        status: "INCONCLUSIVE" }
    end

    def nonblank?(value) = value.is_a?(String) && !value.strip.empty?

    # Adoption is a decision, not a discovery. A lesson is admitted only when
    # the discovery names its source and digest and carries a local proof that
    # ran at this revision. Generalization stays unverified: one source and one
    # proof cannot establish it.
    def adopt(args)
      raise ArgumentError, "usage: master research adopt FILE" unless args.size == 1

      path = File.expand_path(args.first)
      raise ArgumentError, "discovery must be a regular local file" unless File.file?(path) && !File.symlink?(path)

      bytes = File.binread(path, 1_000_001)
      raise ArgumentError, "discovery exceeds one megabyte" if bytes.bytesize > 1_000_000

      record = adoption_record(JSON.parse(bytes), bytes)
      @ledger.record(tool: "research_adoption", target: path, ok: record.fetch(:adopted),
                     output: JSON.generate(record))
      @io.puts JSON.pretty_generate(record)
      outcome(record.fetch(:adopted) ? "PASS" : "INCONCLUSIVE", record.fetch(:reason))
    rescue ArgumentError, KeyError, TypeError, JSON::ParserError, SystemCallError => error
      outcome("INCONCLUSIVE", "invalid discovery: #{error.class}: #{error.message}")
    end

    def adoption_record(row, bytes)
      raise ArgumentError, "discovery must be an object" unless row.is_a?(Hash)

      source = row["source"].to_s
      raise ArgumentError, "discovery needs an http source" unless source.match?(%r{\Ahttps?://\S+\z})
      raise ArgumentError, "discovery needs a sha256" unless row["sha256"].to_s.match?(/\A[0-9a-f]{64}\z/)

      gaps = adoption_gaps(row)
      { schema: 1, source: source, sha256: Digest::SHA256.hexdigest(bytes),
        lesson: row["generalizable_lesson"].to_s.strip, proof: row["proof"],
        adopted: gaps.empty?, gaps: gaps, status: gaps.empty? ? "PASS" : "INCONCLUSIVE",
        reason: gaps.empty? ? "lesson adopted on a local proof only; generalization unverified" : "not adopted: #{gaps.join(', ')}" }
    end

    def adoption_gaps(row)
      gaps = []
      gaps << "no generalizable lesson" unless nonblank?(row["generalizable_lesson"])
      proof = row["proof"]
      return gaps << "no proof" unless proof.is_a?(Hash)

      gaps << "no proof command" unless nonblank?(proof["command"])
      gaps << "no proof observation" unless nonblank?(proof["observed"])
      gaps << "proof did not pass" unless proof["exit"] == 0
      gaps << "proof is from another revision" unless proof_revision_matches?(proof["revision"])
      gaps
    end

    # The proof must have run at the checkout this adoption reads. A missing
    # revision is a gap, never a pass.
    def proof_revision_matches?(revision)
      return false unless revision.to_s.match?(/\A[0-9a-f]{7,64}\z/)
      return true unless @root

      current = current_revision
      return false unless current

      current.start_with?(revision.to_s) || revision.to_s.start_with?(current[0, 12])
    end

    def current_revision
      out, status = Open3.capture2("git", "-C", File.realpath(@root), "rev-parse", "HEAD")
      status.success? ? out.strip : nil
    rescue SystemCallError
      nil
    end

    def endpoint(source, query)
      case source
      when "github"
        uri = URI("https://api.github.com/search/repositories")
        params = { q: "#{query} is:public pushed:>=#{Date.today - 90}", sort: "stars", order: "desc", per_page: 10 }
      when "arxiv"
        uri = URI("https://export.arxiv.org/api/query")
        params = { search_query: "all:\"#{query}\"", sortBy: "submittedDate", sortOrder: "descending", max_results: 10 }
      when "huggingface"
        uri = URI("https://huggingface.co/api/models")
        params = { search: query, sort: "downloads", direction: -1, limit: 10 }
      when "codepen"
        return URI("https://codepen.io/popular/feed/")
      end
      uri.query = URI.encode_www_form(params)
      uri
    end

    def critique(rows, source, query)
      limitations = []
      limitations << "no source metadata matched the query" if rows.empty?
      limitations << "public metadata is discovery only; claims and rights unverified"
      limitations << "single source #{source} cannot establish generalizability" unless rows.empty?
      { limitations: limitations,
        falsifier: "a reproduction or graded benchmark that contradicts #{source} metadata for \"#{query}\"",
        generalizable_lesson: rows.empty? ? nil : "metadata availability only, not an adoption signal",
        adoption: "none; an improvement needs the claim levels' evidence before use" }
    end

    def entries(source, body)
      case source
      when "github"
        data = JSON.parse(body)
        raise IOError, "incomplete search" if data.fetch("incomplete_results")

        data.fetch("items").map do |row|
          row.slice("full_name", "html_url", "description", "stargazers_count", "pushed_at", "license")
        end
      when "huggingface"
        JSON.parse(body).map { |row| row.slice("id", "sha", "downloads", "likes", "createdAt", "pipeline_tag", "tags") }
      else
        feed_entries(source, body)
      end
    end

    def feed_entries(source, body)
      require "rexml/document"
      raise IOError, "unsafe XML" if body.match?(/<!DOCTYPE|<!ENTITY/i)

      doc = REXML::Document.new(body)
      path, fields = source == "arxiv" ? ["feed/entry", %w[id title summary published updated]] : ["rss/channel/item", %w[title link pubDate]]
      expected = source == "arxiv" ? "feed" : "rss"
      raise IOError, "unexpected feed" unless doc.root&.name == expected

      REXML::XPath.match(doc, path).map do |entry|
        row = fields.to_h { |field| [field, entry.elements[field]&.text] }
        if source == "arxiv"
          id = row["id"].to_s[%r{\Ahttps?://arxiv\.org/abs/((?:\d{4}\.\d{4,5}|[a-z-]+(?:\.[A-Z]{2})?/\d{7})(?:v\d+)?)\z}, 1]
          row["html_url"] = "https://ar5iv.org/html/#{id}" if id
        end
        row
      end
    end

    def outcome(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end
end
