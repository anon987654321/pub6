# frozen_string_literal: true

require_relative "execution"

module Master
  # Immutable claim/evidence envelope shared by scan, review and check adapters.
  # This is intentionally not Master::Core::Proof: that object owns Fold evidence
  # scoring, generations, writes and council state. Stage 1 only gives consumers
  # one stable shape without changing those semantics.
  Proof = Data.define(:claim, :law, :subject, :evidence, :source, :status, :metadata)

  # Reopened rather than given a Data.define block: a constant assigned in that block
  # lands on Master, where every module nested in it would read Master::SOURCES.
  class Proof
    SOURCES = { deterministic: 0, council: 1, llm: 2 }.freeze
    STATUSES = %i[proven failed open].freeze

    ENVELOPE = %i[evidence source status metadata].freeze

    # The claim and what it is about, then the envelope: evidence, source (:deterministic),
    # status (:open) and metadata.
    def self.build(claim:, law: nil, subject: nil, **envelope)
      source, status = checked_envelope(envelope)
      metadata = envelope.fetch(:metadata, {})

      new(
        claim: claim.to_s,
        law: law&.to_s,
        subject: subject&.to_s,
        evidence: freeze_value(envelope[:evidence]),
        source:,
        status:,
        metadata: metadata.is_a?(Hash) ? freeze_value(metadata) : {}.freeze,
      )
    end

    def self.checked_envelope(envelope)
      unknown = envelope.keys - ENVELOPE
      raise ArgumentError, "unknown keyword: #{unknown.first}" if unknown.any?

      source = envelope.fetch(:source, :deterministic).to_sym
      status = envelope.fetch(:status, :open).to_sym
      raise ArgumentError, "unknown proof source: #{source}" unless SOURCES.key?(source)
      raise ArgumentError, "unknown proof status: #{status}" unless STATUSES.include?(status)

      [source, status]
    end

    def self.source_rank(source) = SOURCES.fetch(source.to_sym)

    def self.freeze_value(value)
      case value
      when Hash
        value.each_with_object({}) do |(key, item), copy|
          copy[freeze_value(key)] = freeze_value(item)
        end.freeze
      when Array
        value.map { |item| freeze_value(item) }.freeze
      when String
        value.dup.freeze
      else
        value.freeze
      end
    end
    private_class_method :freeze_value

    def proven? = status == :proven
    def failed? = status == :failed
    def open? = status == :open

    def to_h
      {
        claim:,
        law:,
        subject:,
        evidence:,
        source:,
        status:,
        metadata:,
      }.compact
    end

    # Map the claim's existing proof state into the shared execution outcome
    # vocabulary. The evidence payload itself is not copied into the result.
    def to_verification(id:, verifier: "master-proof", scope: nil)
      Master::Execution::Contract::VerificationResult.from_proof(
        self, id:, verifier:, scope:
      )
    end

    # Rolls per-mode proof rows into one verdict under data/core_spine.yml's
    # proof_policy. Pure: no I/O, no state. A row is
    # { mode:, status: :pass|:fail|:inconclusive|:skipped, required:, evidence_ok: }
    # with string or symbol keys and values. INCONCLUSIVE is never PASS.
    module Aggregator
      POLICIES = %i[strict_list opt_in].freeze

      module_function

      def aggregate(results, policy: :strict_list)
        raise ArgumentError, "unknown proof policy: #{policy}" unless POLICIES.include?(policy)
        return :inapplicable if results.nil?

        rows = Array(results).map { |row| normalize(row) }
        return :inconclusive if rows.empty?
        return :fail if rows.any? { |row| row[:status] == :fail }

        required = required_rows(rows, policy)
        return :inconclusive if required.empty?

        required.all? { |row| row[:status] == :pass } ? :pass : :inconclusive
      end

      def aggregate_subjects(statuses)
        values = Array(statuses).map { |status| status.to_s.to_sym }
        return :inapplicable if values.empty?
        return :fail if values.include?(:fail)
        return :inconclusive if values.include?(:inconclusive)

        values.all? { |status| %i[pass inapplicable].include?(status) } ? :pass : :inconclusive
      end

      # A pass or fail whose evidence is not the right class proves nothing.
      def normalize(row)
        value = ->(key) { row.fetch(key) { row[key.to_s] } }
        status = value.call(:status).to_s.to_sym
        demoted = %i[pass fail].include?(status) && value.call(:evidence_ok) == false
        { mode: value.call(:mode), status: demoted ? :inconclusive : status, required: value.call(:required) }
      end

      # strict_list: every row unless marked optional (all rows when that leaves
      # none); opt_in: only rows marked required, so none required proves nothing.
      def required_rows(rows, policy)
        return rows.select { |row| row[:required] == true } if policy == :opt_in

        listed = rows.reject { |row| row[:required] == false }
        listed.empty? ? rows : listed
      end
    end
  end
end
