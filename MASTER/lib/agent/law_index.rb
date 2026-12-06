# frozen_string_literal: true

# Read the current Law dictionary without loading the full runtime.

require "yaml"
require "json"
require "digest"

# Agent::Base lives in agent_cli.rb; loaded first or this file cannot load alone.
require_relative "agent_cli"

module Master
  module Agent
    module LawIndex
      extend Base

      INDEX_FILE = "laws_index.json"

      class << self
        include Base

        def run(argv)
          flags = argv.grep(/\A--/)
          argv.delete_if { |a| a.start_with?("--") }
          return reindex if flags.include?("--reindex")
          id = argv.first
          if flags.include?("--json") || !id.nil?
            id ? one(id) : all_json
          else
            all_text
          end
        end

        def index_path
          @index_path ||= data_path(INDEX_FILE)
        end

        # The committed JSON is a derived projection, not law authority.
        def index = current_index

        def saved_index
          JSON.parse(File.read(index_path))
        rescue Errno::ENOENT, JSON::ParserError
          nil
        end

        def projection_current?(snapshot, fingerprint)
          snapshot.is_a?(Hash) && snapshot["schema"] == 1 &&
            snapshot["input_fingerprint"] == fingerprint &&
            snapshot["laws"].is_a?(Hash) && !snapshot["laws"].empty? &&
            snapshot["law_count"] == snapshot["laws"].size &&
            snapshot["laws"].all? { |id, row| row.is_a?(Hash) && row["id"] == id }
        end

        def input_paths
          [
            File.expand_path(__FILE__),
            File.expand_path("bare_law_loader.rb", __dir__),
            File.expand_path("../../law/lexical.rb", __dir__),
            File.expand_path("../../checks/data/law_fixtures.yml", __dir__),
            data_path("law_kinds.yml"),
            data_path("incidents.yml"),
            data_path("soul.yml"),
            data_path("laws.yml"),
            File.expand_path("agent_cli.rb", __dir__),
          ]
        end

        def input_fingerprint
          material = input_paths.sort.map do |path|
            relative = path.delete_prefix("#{master_root}/")
            digest = File.file?(path) ? Digest::SHA256.file(path).hexdigest : nil
            [relative, digest]
          end
          Digest::SHA256.hexdigest(JSON.generate(material))
        end

        # Rebuild stale evidence in memory; read-only callers never rewrite the index.
        def current_index
          fingerprint = input_fingerprint
          saved = saved_index
          return saved if projection_current?(saved, fingerprint)

          # Keep only the last source-derived projection. Serialized bytes
          # give each caller its own mutable result without retaining ASTs.
          receipt = @rebuilt_projection
          if receipt&.first != fingerprint
            receipt = [fingerprint, JSON.generate(rebuild_index(fingerprint))]
            @rebuilt_projection = receipt
          end
          JSON.parse(receipt.last)
        end

        def rebuild_index(fingerprint = input_fingerprint)
          @laws_yml = nil
          current = build_index
          unless projection_current?(current, fingerprint)
            raise "Law sources changed or dictionary is incomplete"
          end

          current
        end

        def lookup(id, index: current_index)
          laws = index.fetch("laws")
          laws[id] || laws.values.find { |law| law["id"].casecmp?(id) }
        end

        def one(id)
          row = lookup(id)
          unless row
            warn "laws: no law named #{id}; the nearest ids are listed under laws --json"
            exit(64)
          end
          emit(row)
          0
        end

        def all_json
          emit(current_index)
          0
        end

        def all_text
          snapshot = current_index
          laws = snapshot.fetch("laws")
          puts "#{laws.size} laws, index #{snapshot.fetch('generated_at')} at #{snapshot.fetch('revision')}"
          laws.each_value { |row| puts format("%-44s %-8s %-10s %s", row["id"], row["severity"], row["lifecycle"], row["statement"].to_s.lines.first.to_s.strip[0, 60]) }
          0
        end

        def reindex
          write_index!
          puts "laws: index regenerated at #{index_path}"
          0
        end

        def revision
          require "open3"
          output, status = Open3.capture2("git", "-C", repo_root, "rev-parse", "HEAD", err: File::NULL)
          status.success? ? output.strip : "unknown"
        rescue SystemCallError
          "unknown"
        end

        def build_index
          require_relative "bare_law_loader"
          require "prism"
          law_index_payload(law_index_rows(law_index_inputs))
        end

        def write_index!
          require_relative "../io/atomic_write"
          payload = rebuild_index
          Master::Io::AtomicWrite.write_atomic(index_path, "#{JSON.pretty_generate(payload)}\n")
          payload
        end

        def law_index_inputs
          corpus = Master::Agent::BareCorpus.new([input_paths.fetch(2)], document: laws_yml)
          fixtures = load_yaml(input_paths.fetch(3)).fetch("laws", {})
          kind_path = input_paths.fetch(4)
          incident_path = input_paths.fetch(5)
          kinds = File.file?(kind_path) ? load_yaml(kind_path).fetch("kinds", []) : []
          incidents = File.file?(incident_path) ? load_yaml(incident_path).fetch("incidents", []) : []
          {
            corpus:, fixtures:, statements: laws_yml, kinds:, incidents:,
            incident_by_law: incident_law_index(incidents),
            defaults: catalogue.fetch("defaults", {}),
          }
        end

        def incident_law_index(incidents)
          incidents.each_with_object({}) do |incident, map|
            Array(incident["laws_governed"]).each { |law| (map[law] ||= []) << incident["id"] }
            Array(incident["laws_born"]).each { |law| (map[law] ||= []) << incident["id"] }
          end
        end

        def law_index_rows(inputs)
          catalogue_entries.each_with_object({}) do |(id, entry), rows|
            next unless entry.is_a?(Hash)

            rows[id] = law_index_row(id, entry, inputs)
          end
        end

        def law_index_row(id, entry, inputs)
          statement = inputs[:statements][id].is_a?(Hash) ? inputs[:statements][id] : {}
          parent = statement["parent"]
          parent_row = inputs[:statements][parent]
          inherited = parent_row["statement"] if parent_row.is_a?(Hash)
          row = {
            "id" => id,
            "statement" => statement["statement"] || inherited,
            "parent" => parent,
            "severity" => entry["severity"],
            "mode" => entry["mode"] || inputs[:defaults]["mode"] || "violation",
            "lifecycle" => entry["lifecycle"] || inputs[:defaults]["lifecycle"] || "active",
            "autofix" => entry["autofix"] || inputs[:defaults]["autofix"] || "review",
            "languages" => Array(entry["languages"]),
            "surfaces" => Array(entry["surfaces"]),
            "path_scope" => entry["path_scope"],
            "exemptions" => law_index_exemptions(id, entry, inputs[:kinds]),
            "fixtures" => inputs[:fixtures][id],
            "proved_by" => statement["proved_by"] || entry["proved_by"] || inputs[:fixtures].dig(id, "proof"),
            "definition_sources" => Array(entry["definition_sources"]),
            "bare_detector" => inputs[:corpus].laws.key?(id),
            "incidents" => inputs[:incident_by_law][id],
          }
          row.delete_if { |_key, value| value.nil? }
          row
        end

        def law_index_exemptions(id, entry, kinds)
          {
            "path_exclude" => Array(entry["path_exclude"]),
            "kinds" => kinds.select { |kind| (kind["exemptions"] || {}).key?(id) }.map { |kind| kind["id"] },
          }
        end

        def law_index_payload(rows)
          {
            "schema" => 1,
            "generated_at" => Time.now.utc.strftime("%Y-%m-%dT%H:%M:%SZ"),
            "revision" => revision,
            "input_fingerprint" => input_fingerprint,
            "law_count" => rows.size,
            "laws" => rows,
          }
        end
      end
    end
  end
end
