#!/usr/bin/env ruby
# frozen_string_literal: true

# What did the LoRA studio actually spend, and is it inside the envelope?
#
# Every training batch appends one record, with a result per subject, to the
# private ledger beside the subject directories (.cache/training-spend.jsonl,
# studio.lora.training_spend.v1; train.rb writes it) and every film
# render writes a receipt beside it carrying the provider-reported cost when
# the provider reported one. This tool walks those receipts - read-only - and
# sums them per subject per month against billing.monthly_envelope_usd from
# training_standards.yml.
#
#   ruby STUDIO/photo/selfie/spend.rb [--month 2026-11] [--json]
#
# The envelope is operator policy and is deliberately unset upstream
# (monthly_envelope_usd: null): the tool reports visibility now and an honest
# NOT_CONFIGURED until the operator chooses a number. Counted costs are
# provider-reported figures, not invoices; receipts without a reported cost
# are listed as unpriced, never guessed.

require "bigdecimal"
require "json"
require "optparse"
require "time"
require "yaml"
require_relative "validate"

module Studio
  module Lora
    module Spend
      ROOT = Validator::SUBJECTS
      STANDARDS_PATH = Validator::STANDARDS_PATH
      STANDARDS = YAML.safe_load_file(STANDARDS_PATH, permitted_classes: [], permitted_symbols: [], aliases: false).freeze
      SUBJECT_NAME = Validator::SUBJECT_NAME
      FILM_RECEIPT_GLOB = "*.mp4.json"
      WARNING_RATIO = BigDecimal("0.8")

      class Error < StandardError; end

      module_function

      def envelope
        value = STANDARDS.fetch("billing")["monthly_envelope_usd"]
        value.nil? ? nil : BigDecimal(value.to_s)
      end

      # Every cost row found for a subject: training ledger records and film
      # receipts. Rows carry month (YYYY-MM) so any window can aggregate them.
      def rows_for(subject_directory, receipt_root: File.dirname(subject_directory))
        rows = []
        return [unpriced_training_row] if File.symlink?(subject_directory)

        parent = File.realpath(File.dirname(subject_directory))
        subject_directory = File.join(parent, File.basename(subject_directory))
        receipt_root = File.realpath(receipt_root)
        ledger = File.join(parent, ".cache", "training-spend.jsonl")
        if File.file?(ledger) && File.realpath(ledger) == ledger
          rows.concat(training_ledger_rows(ledger, File.basename(subject_directory)))
        elsif File.exist?(ledger) || File.symlink?(ledger)
          rows << unpriced_training_row
        end

        rows.concat(film_rows(subject_directory, receipt_root:))
      end

      # A line nobody can read may hold anyone's spend, so it counts as an
      # undated, unpriced row for every subject rather than vanishing.
      def training_ledger_rows(ledger, subject)
        File.readlines(ledger, chomp: true).reject(&:empty?).flat_map do |line|
          record = JSON.parse(line)
          raise ArgumentError, "invalid training receipt" unless record.is_a?(Hash) && record["results"].is_a?(Array)

          record["results"].filter_map { |result| training_row(record, result, subject) }
        rescue JSON::ParserError, ArgumentError, TypeError
          [unpriced_training_row]
        end
      end
      private_class_method :training_ledger_rows

      # One subject's share of a batch, or nil when the result is another
      # subject's or never reached the provider.
      def training_row(record, result, subject)
        raise ArgumentError, "invalid training result" unless result.is_a?(Hash)
        return unless result["subject"] == subject && result["provider_request_dispatched"]

        cost = result.dig("billing", "calculated_cost_usd")
        cost = BigDecimal(cost.to_s) unless cost.nil?
        cost = nil if cost && (!cost.finite? || cost.negative?)
        { "kind" => "training", "month" => month_of(record["recorded_at"]), "cost_usd" => cost }
      end
      private_class_method :training_row

      def unpriced_training_row = { "kind" => "training", "month" => "unknown", "cost_usd" => nil }
      private_class_method :unpriced_training_row

      # Historical renders sit beside the subject directories. Local motion
      # sidecars are not paid predictions; a copied prediction counts once.
      def film_rows(subject_directory, receipt_root:)
        subject = File.basename(subject_directory)
        return [] unless SUBJECT_NAME.match?(subject)

        cache = File.join(subject_directory, ".cache")
        paths = Dir[File.join(File.dirname(subject_directory), "#{subject}_#{FILM_RECEIPT_GLOB}")]
        paths.concat(Dir[File.join(receipt_root, "#{subject}_#{FILM_RECEIPT_GLOB}")])
        paths.concat(Dir[File.join(cache, "**", FILM_RECEIPT_GLOB)]) unless File.symlink?(cache)
        film_receipt_rows(subject, paths)
      end

      def film_receipt_rows(subject, paths)
        rows = {}
        paths.sort.uniq.each do |receipt|
          begin
            next unless File.file?(receipt) && File.realpath(receipt) == File.expand_path(receipt)

            id, row = parse_film_receipt(subject, receipt)
            next if row.nil?

            if id.empty?
              rows[receipt] = row.merge("cost_usd" => nil)
            elsif rows.key?(id) && rows[id] != row
              month = rows[id]["month"] == row["month"] ? row["month"] : "unknown"
              rows[id] = row.merge("month" => month, "cost_usd" => nil)
            else
              rows[id] = row
            end
          rescue JSON::ParserError, ArgumentError, SystemCallError
            rows[receipt] = { "kind" => "film", "month" => "unknown", "cost_usd" => nil }
          end
        end
        rows.values
      end
      private_class_method :film_receipt_rows

      # One film receipt: its prediction id and cost row, or nil when the
      # sidecar names another schema or subject.
      def parse_film_receipt(subject, receipt)
        data = JSON.parse(File.read(receipt, encoding: "UTF-8"))
        raise ArgumentError, "not a receipt object" unless data.is_a?(Hash)
        return [nil, nil] unless data["schema"] == "studio.film_render.v1" && data["subject"] == subject

        prediction = data["provider_prediction"]
        raise ArgumentError, "missing provider receipt" unless prediction.is_a?(Hash)
        id = prediction["prediction_id"].to_s
        cost = prediction["actual_cost_usd"]
        cost = BigDecimal(cost.to_s) unless cost.nil?
        cost = nil if cost && (!cost.finite? || cost.negative?)
        [id, { "kind" => "film", "month" => month_of(data["created_at"]), "cost_usd" => cost }]
      end
      private_class_method :parse_film_receipt

      def month_of(timestamp)
        Time.parse(timestamp.to_s).utc.strftime("%Y-%m")
      rescue ArgumentError, TypeError
        "unknown"
      end

      # Pure aggregation so the envelope logic is testable without receipts.
      def summarize(rows, month:, envelope:)
        window = rows.select { |row| row["month"] == month }
        undated = rows.count { |row| row["month"] == "unknown" }
        priced = window.filter_map { |row| row["cost_usd"] }
        total = priced.reduce(BigDecimal("0"), :+)
        state = if envelope.nil?
                  "NOT_CONFIGURED"
                elsif total > envelope
                  "EXCEEDED"
                elsif priced.length < window.length || undated.positive?
                  "INCOMPLETE"
                elsif total >= envelope * WARNING_RATIO
                  "WARNING"
                else
                  "WITHIN_ENVELOPE"
                end
        {
          "month" => month,
          "state" => state,
          "priced_receipts" => priced.length,
          "unpriced_receipts" => window.length - priced.length,
          "undated_receipts" => undated,
          "total_usd" => total.to_s("F"),
          "envelope_usd" => envelope&.to_s("F"),
          "limits" => "Observed receipt costs, not invoices; unknown costs are not guessed. External render directories are outside this scan.",
        }
      end

      def report(month: Time.now.utc.strftime("%Y-%m"), root: ROOT, receipt_root: File.dirname(root))
        raise ArgumentError, "subject root must be a real directory" unless File.directory?(root) && !File.symlink?(root)
        raise ArgumentError, "invalid month" unless month.match?(/\A\d{4}-(?:0[1-9]|1[0-2])\z/)

        root = File.realpath(root)
        receipt_root = File.realpath(receipt_root)
        discovered = Validator.subject_names(root:)
        subjects = (Validator::BATCH_SUBJECTS | discovered).sort
        budget = envelope
        summaries = subjects.to_h do |name|
          rows = rows_for(File.join(root, name), receipt_root:)
          row = summarize(rows, month:, envelope: budget)
          row["profile_present"] = discovered.include?(name)
          row["state"] = "INCOMPLETE" if budget && !row["profile_present"] && row["state"] != "EXCEEDED"
          [name, row]
        end
        {
          "schema" => "studio.lora.spend.v1",
          "read_only" => true,
          "provider_calls" => 0,
          "month" => month,
          "state" => summaries.values.map { |row| row.fetch("state") }.then { |states| worst(states) },
          "subjects" => summaries,
        }
      end

      def worst(states)
        order = %w[EXCEEDED INCOMPLETE WARNING NOT_CONFIGURED WITHIN_ENVELOPE]
        order.find { |state| states.include?(state) } || "WITHIN_ENVELOPE"
      end

      def run_cli(argv)
        options = { month: nil, json: false }
        OptionParser.new do |parser|
          parser.banner = "Usage: ruby STUDIO/photo/selfie/spend.rb [--month YYYY-MM] [--json]"
          parser.on("--month YYYY-MM", "Sum one month (default: current)") { |value| options[:month] = value }
          parser.on("--json", "Print the full machine-readable report") { options[:json] = true }
          parser.on("-h", "--help", "Show this help") { puts parser; return 0 }
        end.parse!(argv)

        result = report(month: options[:month] || Time.now.utc.strftime("%Y-%m"))
        if options[:json]
          puts JSON.pretty_generate(result)
        else
          print_spend_report(result)
        end
        case result.fetch("state")
        when "EXCEEDED" then 1
        when "INCOMPLETE" then 2
        else 0
        end
      rescue ArgumentError, SystemCallError => error
        warn "spend0: #{error.message}"
        2
      end

      def print_spend_report(result)
        puts "spend #{result.fetch("month")}: #{result.fetch("state")}"
        result.fetch("subjects").each do |name, row|
          puts "  #{name}: $#{row.fetch("total_usd")} across #{row.fetch("priced_receipts")} priced receipts" \
               "#{row.fetch("unpriced_receipts").positive? ? " (+#{row.fetch("unpriced_receipts")} unpriced)" : ""}" \
               "#{row.fetch("undated_receipts").positive? ? " (+#{row.fetch("undated_receipts")} undated)" : ""}" \
               "#{row.fetch("envelope_usd") ? " of $#{row.fetch("envelope_usd")}" : " (no envelope configured)"}: #{row.fetch("state")}"
        end
      end
      private_class_method :print_spend_report
    end
  end
end

exit Studio::Lora::Spend.run_cli(ARGV) if $PROGRAM_NAME == __FILE__
