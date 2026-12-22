# frozen_string_literal: true

require "json"
require "yaml"

module Master
  # Strict parsing and validation for model JSON. The provider's promise of
  # valid JSON is not evidence; duplicate keys, trailing prose, control tokens
  # and unexpected fields are refused here.
  module StructuredOutput
    Invalid = Class.new(StandardError)
    DuplicateKey = Class.new(Invalid)
    SCHEMA = YAML.safe_load_file(File.expand_path("../../data/structured_output.yml", __dir__)).freeze
    CONTROL_TOKEN = /\x00|<\|[^>]*\|>|\[INST\]|\[\/INST\]|<<SYS>>/i.freeze

    class StrictHash
      def initialize
        @pairs = {}
      end

      def []=(key, value)
        raise DuplicateKey, "duplicate JSON key #{key.inspect}" if @pairs.key?(key)

        @pairs[key] = value
      end

      def to_h
        @pairs.transform_values do |value|
        case value
        when StrictHash then value.to_h
        when Array then value.map { |item| item.is_a?(StrictHash) ? item.to_h : item }
        else value
        end
      end
      end
    end

    module_function

    def parse(text, contract:, constitution: nil, ledger: nil)
      validate!(parse_json(text), contract, constitution: constitution, ledger: ledger)
    end

    def parse_json(text)
      source = extract_json(text)
      raise Invalid, "control token in model JSON" if source.match?(CONTROL_TOKEN)

      deep_hash(JSON.parse(source, object_class: StrictHash, max_nesting: 32, allow_nan: false))
    rescue JSON::ParserError => error
      # json 3.1 refuses duplicate keys itself, before StrictHash sees them.
      raise DuplicateKey, error.message if error.message.start_with?("duplicate key")

      raise Invalid, "malformed JSON"
    rescue TypeError
      raise Invalid, "malformed JSON"
    end

    def json_schema(contract_name)
      contract = SCHEMA.fetch("contracts").fetch(contract_name.to_s)
      type = contract.fetch("type")
      return proposal_schema if type == "proposal_set"
      return claim_list_schema if type == "claim_list"
      return { "type" => "object", "additionalProperties" => json_schema(contract.fetch("each_contract")) } if type == "map" && contract.key?("each_contract")
      return { "type" => "object", "additionalProperties" => { "type" => "string", "minLength" => 1 } } if type == "map"
      return law_schema if type == "law_citation"
      return evidence_schema if type == "evidence_ref"

      properties = contract.fetch("fields", {}).to_h { |name, field| [name, field_schema(field)] }
      { "type" => "object", "properties" => properties,
        "required" => contract.fetch("required"), "additionalProperties" => false }.compact
    end

    def proposal_schema
      { "type" => "array", "items" => { "type" => "string", "minLength" => 1 }, "minItems" => 3, "maxItems" => 3 }
    end

    def claim_list_schema
      { "type" => "array", "minItems" => 1, "items" => json_schema("claim") }
    end

    def field_schema(field)
      case field.fetch("kind")
      when "enum" then { "type" => "string", "enum" => field.fetch("values") }
      when "nonempty_string" then { "type" => "string", "minLength" => 1 }
      when "proposal_set" then proposal_schema
      when "claim_list" then claim_list_schema
      when "contract_ref" then json_schema(field.fetch("contract"))
      when "string_list" then { "type" => "array", "items" => { "type" => "string", "minLength" => 1 }, "minItems" => field.fetch("min", 1) }
      when "any" then {}
      else raise ArgumentError, "unknown structured-output field kind #{field.fetch('kind')}"
      end
    end

    def law_schema
      { "type" => "object", "properties" => { "id" => { "type" => "string", "minLength" => 1 },
                                           "quote" => { "type" => "string" } },
        "required" => ["id"], "additionalProperties" => false }
    end

    def evidence_schema
      { "type" => "object", "properties" => { "receipt" => { "type" => "string", "minLength" => 1 },
                                           "sha256" => { "type" => "string", "pattern" => "\A[0-9a-f]{64}\z" } },
        "required" => ["receipt"], "additionalProperties" => false }
    end

    def validate!(data, contract_name, constitution: nil, ledger: nil)
      contract = SCHEMA.fetch("contracts").fetch(contract_name.to_s)
      validate_value!(data, contract, "$", constitution: constitution, ledger: ledger)
      data
    end

    # Validation as a question, for optional ballot fields: present-and-invalid
    # is refused like any other malformed field, absent stays absent.
    def valid?(data, contract_name, constitution: nil, ledger: nil)
      validate!(data, contract_name, constitution: constitution, ledger: ledger)
      true
    rescue Invalid
      false
    end

    def with_repair(text, contract:, attempts: 1, constitution: nil, ledger: nil)
      attempts.times do |attempt|
        begin
          return parse(text, contract: contract, constitution: constitution, ledger: ledger)
        rescue Invalid => e
          raise if attempt + 1 >= attempts

          text = yield(e, attempt) || text
        end
      end
      parse(text, contract: contract, constitution: constitution, ledger: ledger)
    end

    def extract_json(text)
      source = text.to_s.strip
      match = /\A\x60{3}(?:json)?[ \t]*\r?\n(.*?)\r?\n\x60{3}\s*\z/mi.match(source)
      return match[1] if match

      source
    end

    def deep_hash(value)
      case value
      when StrictHash then value.to_h
      when Array then value.map { |item| deep_hash(item) }
      else value
      end
    end

    def validate_value!(value, contract, path, constitution:, ledger:)
      case contract.fetch("type")
      when "object" then validate_object!(value, contract, path, constitution: constitution, ledger: ledger)
      when "map" then validate_map!(value, contract, path, constitution: constitution, ledger: ledger)
      when "proposal_set" then validate_proposal_set!(value, path)
      when "claim_list" then validate_claim_list!(value, path)
      when "law_citation" then validate_law_citation!(value, constitution, path)
      when "evidence_ref" then validate_evidence_ref!(value, ledger, path)
      else raise ArgumentError, "unknown structured-output contract type #{contract.fetch('type')}"
      end
    end

    def validate_object!(value, contract, path, constitution:, ledger:)
      raise Invalid, "#{path} must be an object" unless value.is_a?(Hash)

      keys = value.keys.map(&:to_s)
      required = contract.fetch("required")
      optional = contract.fetch("optional", [])
      missing = required - keys
      unknown = keys - required - optional
      unless missing.empty? && unknown.empty?
        raise Invalid, "#{path} fields: missing #{missing.join(', ')}; unknown #{unknown.join(', ')}"
      end

      contract.fetch("fields", {}).each do |name, field|
        next unless value.key?(name) || value.key?(name.to_sym)

        validate_field!(value[name] || value[name.to_sym], field, "#{path}.#{name}", constitution: constitution, ledger: ledger)
      end
      value
    end

    def validate_map!(value, contract, path, constitution:, ledger:)
      raise Invalid, "#{path} must be an object" unless value.is_a?(Hash)
      raise Invalid, "#{path} must not be empty" if value.empty?

      item_contract = if contract.key?("each_contract")
                       SCHEMA.fetch("contracts").fetch(contract.fetch("each_contract"))
                     else
                       { "type" => "object", "required" => [], "optional" => [] }
                     end
      value.each do |key, item|
        raise Invalid, "#{path} key must be a nonempty string" unless key.is_a?(String) && !key.empty?

        if contract.key?("each_field")
          validate_field!(item, { "kind" => contract.fetch("each_field") }, "#{path}.#{key}", constitution: constitution, ledger: ledger)
        else
          validate_value!(item, item_contract, "#{path}.#{key}", constitution: constitution, ledger: ledger)
        end
      end
      value
    end

    def validate_field!(value, field, path, constitution:, ledger:)
      kind = field.fetch("kind")
      case kind
      when "enum"
        raise Invalid, "#{path} must be one of #{field.fetch('values').join(', ')}" unless field.fetch("values").include?(value)
      when "nonempty_string"
        raise Invalid, "#{path} must be a nonempty string" unless value.is_a?(String) && !value.strip.empty?
      when "proposal_set"
        validate_proposal_set!(value, path)
      when "claim_list"
        validate_claim_list!(value, path)
      when "contract_ref"
        validate!(value, field.fetch("contract"), constitution: constitution, ledger: ledger)
      when "any"
        value
      when "string_list"
        raise Invalid, "#{path} must be an array of nonempty strings" unless value.is_a?(Array) &&
          value.size >= field.fetch("min", 1) && value.all? { |item| item.is_a?(String) && !item.strip.empty? }
      else raise ArgumentError, "unknown structured-output field kind #{kind}"
      end
    end

    # Each claim names its epistemic kind: what was observed, what is inferred,
    # what is recommended. The labels stay recorded; they are the seat's own
    # classification, never runtime evidence.
    def validate_claim_list!(value, path)
      valid = value.is_a?(Array) && !value.empty? && value.all? do |claim|
        contract = SCHEMA.fetch("contracts").fetch("claim")
        validate_value!(claim, contract, "#{path}[]", constitution: nil, ledger: nil)
        true
      end
      raise Invalid, "#{path} must be a nonempty array of typed claims" unless valid

      value
    rescue Invalid => e
      raise Invalid, e.message.start_with?(path) ? e.message : "#{path} must be a nonempty array of typed claims"
    end

    def validate_proposal_set!(value, path)
      valid = value.is_a?(Array) && value.size == 3 &&
                value.all? { |idea| idea.is_a?(String) && !idea.strip.empty? } &&
                value.map { |idea| idea.downcase.gsub(/\s+/, " ").strip }.uniq.size == 3
      raise Invalid, "#{path} must be three distinct nonempty proposals" unless valid

      value
    end

    def validate_law_citation!(value, constitution, path)
      raise Invalid, "#{path} must be an object" unless value.is_a?(Hash)
      raise Invalid, "#{path} requires a law id" unless value["id"].is_a?(String) && !value["id"].empty?
      raise Invalid, "#{path} requires a constitution" unless constitution.respond_to?(:law_ids)
      raise Invalid, "#{path} cites unknown law #{value['id']}" unless constitution.law_ids.include?(value["id"])
      raise Invalid, "#{path} quote must be a string" if value.key?("quote") && !value["quote"].is_a?(String)

      value
    end

    def validate_evidence_ref!(value, ledger, path)
      raise Invalid, "#{path} must be an object" unless value.is_a?(Hash)
      raise Invalid, "#{path} requires a receipt id" unless value["receipt"].is_a?(String) && !value["receipt"].empty?
      raise Invalid, "#{path} requires the receipt ledger" unless ledger.respond_to?(:receipts)
      raise Invalid, "#{path} cites unobserved receipt #{value['receipt']}" unless ledger.receipts.any? { |r| r.id == value["receipt"] }
      return value unless value.key?("sha256")

      raise Invalid, "#{path} sha256 must be a digest" unless value["sha256"].is_a?(String) && value["sha256"].match?(/\A[0-9a-f]{64}\z/)

      value
    end
  end
end
