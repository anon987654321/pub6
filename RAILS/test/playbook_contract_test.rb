# frozen_string_literal: true

# A playbook is procedure-shaped knowledge with provenance: it must name the
# receipts that earned it, state its evidence class from MASTER's vocabulary,
# and carry its own retirement rule (llm_technique_advisory_glm_20261219.md,
# candidate 3). The contract keeps a playbook from drifting into prose nobody
# can retire, and it refuses a citation to a ledger the tree does not have.

require "minitest/autorun"
require "yaml"

class PlaybookContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  PLAYBOOKS = Dir.glob(File.join(ROOT, "PLAYBOOKS", "*.md")).sort.freeze
  REQUIRED_SECTIONS = %w[Procedure Earning\ receipts Evidence\ class Retirement].freeze
  EVIDENCE_VOCABULARY = YAML.safe_load_file(
    File.expand_path("../../MASTER/data/evidence.yml", __dir__)
  ).fetch("review_evidence_classes").fetch("classes").keys.freeze

  def test_every_playbook_carries_its_required_sections
    PLAYBOOKS.each do |path|
      missing = REQUIRED_SECTIONS.reject { |section| File.read(path).include?("## #{section}") }
      assert_empty missing, "#{path}: missing sections #{missing.join(", ")}"
    end
  end

  def test_every_playbook_names_an_earning_receipt
    PLAYBOOKS.each do |path|
      receipts = section_body(File.read(path), "Earning receipts")
      refute_nil receipts, "#{path}: no Earning receipts section"
      assert_match(%r{RAILS/[\w./-]+\.md}, receipts, "#{path} names no earning receipt")
    end
  end

  def test_every_cited_ledger_exists
    PLAYBOOKS.each do |path|
      File.read(path).scan(%r{RAILS/[\w./-]+\.md}).each do |referenced|
        assert File.exist?(File.join(ROOT, referenced.delete_prefix("RAILS/"))),
               "#{path} cites #{referenced}, which does not exist"
      end
    end
  end

  def test_evidence_class_names_a_vocabulary_class
    PLAYBOOKS.each do |path|
      declared = section_body(File.read(path), "Evidence class")
      refute_nil declared, "#{path}: no Evidence class section"
      named = EVIDENCE_VOCABULARY.select { |klass| declared.include?(klass) }
      refute_empty named,
                   "#{path}: evidence class must name a class from MASTER/data/evidence.yml"
    end
  end

  private

  def section_body(body, name)
    body.split(/^## /).drop(1).find { |part| part.start_with?(name) }
  end
end
