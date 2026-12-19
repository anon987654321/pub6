# frozen_string_literal: true

require "date"
require "yaml"

module Master
  # FixMetrics reads and reports /fix pipeline measurements from
  # data/fix_metrics.yml. Each record names the ledger or receipt that
  # establishes it; only runtime observations establish an evidence class
  # (data/review_evidence_classes.yml). Baselines may fall and never rise
  # (lib/operator/baseline_ratchet.rb). The prose companion is
  # COUNCIL_LOGS/fix_ledger.md. This module never edits.
  module FixMetrics
    MASTER_ROOT = File.expand_path("../..", __dir__).freeze
    LEDGER_PATH = File.join(MASTER_ROOT, "data/fix_metrics.yml").freeze

    Error = Class.new(StandardError)

    REQUIRED = %w[at kind target status source].freeze
    OPTIONAL = %w[head repairs findings receipt_output_bytes].freeze

    module_function

    def load(path = LEDGER_PATH)
      data = YAML.safe_load_file(File.expand_path(path))
      validate_document!(data)
    end

    def validate_document!(data)
      unless data.is_a?(Hash)
        raise Error, "fix_metrics: expected a mapping"
      end

      unless data["schema"] == 1
        raise Error, "fix_metrics: unknown schema #{data["schema"].inspect}"
      end

      %w[statuses record_kinds baselines records].each do |key|
        raise Error, "fix_metrics: missing #{key}" unless data.key?(key)
      end

      validate_baselines!(data.fetch("baselines"))
      data.fetch("records").each { |record| validate_record!(data, record) }
      data
    end

    def validate_baselines!(baselines)
      baselines.each do |metric, rule|
        raise Error, "fix_metrics baseline #{metric}: expected a mapping" unless rule.is_a?(Hash)

        missing = %w[ceiling since] - rule.keys
        unless missing.empty?
          raise Error, "fix_metrics baseline #{metric}: missing #{missing.join(", ")}"
        end

        ceiling = rule.fetch("ceiling")
        unless ceiling.is_a?(Numeric) && ceiling >= 0
          raise Error, "fix_metrics baseline #{metric}: ceiling must be a nonnegative number"
        end

        begin
          Date.iso8601(rule.fetch("since"))
        rescue Date::Error
          raise Error, "fix_metrics baseline #{metric}: since must be an ISO date"
        end
      end
    end

    def validate_record!(data, record)
      unless record.is_a?(Hash)
        raise Error, "fix_metrics record: expected a mapping"
      end

      validate_fields!(record)
      validate_enumerations!(data, record)
      validate_measurements!(record)
      record
    end

    def validate_fields!(record)
      missing = REQUIRED - record.keys
      unknown = record.keys - REQUIRED - OPTIONAL
      unless missing.empty? && unknown.empty?
        parts = []
        parts << "missing #{missing.join(", ")}" unless missing.empty?
        parts << "unknown #{unknown.join(", ")}" unless unknown.empty?
        raise Error, "fix_metrics record: #{parts.join("; ")}"
      end
    end

    def validate_enumerations!(data, record)
      unless data.fetch("record_kinds").include?(record.fetch("kind"))
        raise Error, "fix_metrics record: unknown kind #{record["kind"].inspect}"
      end

      unless data.fetch("statuses").include?(record.fetch("status"))
        raise Error, "fix_metrics record: unknown status #{record["status"].inspect}"
      end

      begin
        Date.iso8601(record.fetch("at"))
      rescue Date::Error
        raise Error, "fix_metrics record: at must be an ISO date"
      end

      unless record.fetch("findings", {}).is_a?(Hash)
        raise Error, "fix_metrics record: findings must be a mapping"
      end
    end

    def validate_measurements!(record)
      repairs = record["repairs"]
      if repairs && !(repairs.is_a?(Integer) && repairs >= 0)
        raise Error, "fix_metrics record: repairs must be a nonnegative integer"
      end

      bytes = record["receipt_output_bytes"]
      if bytes && !(bytes.is_a?(Integer) && bytes >= 0)
        raise Error, "fix_metrics record: receipt_output_bytes must be a nonnegative integer"
      end
    end

    # Baseline breaches: records on or after each baseline's `since` date
    # whose measurement exceeds the ceiling. Earlier breaches are history,
    # not violations; the ceiling exists so the count cannot climb back.
    def over_baseline(data = load)
      data.fetch("baselines").filter_map do |metric, rule|
        since = Date.iso8601(rule.fetch("since"))
        breaches = data.fetch("records").select do |record|
          record.key?(metric) && Date.iso8601(record.fetch("at")) >= since &&
            record.fetch(metric) > rule.fetch("ceiling")
        end
        [metric, breaches] unless breaches.empty?
      end
    end
  end
end
