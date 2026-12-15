# frozen_string_literal: true

module Shared
  # destroy_cascade_examples asks whether a declared cascade can load what it
  # must delete. This asks one step earlier: whether it is declared at all.
  # SQLite enforces the schema's foreign keys, so destroying a parent whose
  # model does not say what happens to the rows pointing at it raises
  # InvalidForeignKey — a 500 on a delete button, not an error a form can show.
  #
  # An app includes this in its own test and defines KNOWN_GAPS: the keys
  # somebody looked at and left, each with its reason.
  module ForeignKeyExamples
    module_function

    def tables
      Rails.application.eager_load!
      ActiveRecord::Base.descendants.reject(&:abstract_class?).select(&:table_exists?)
                        .select { |model| model.base_class == model }
                        .sort_by { |model| [ model.table_name, model.name ] }.group_by(&:table_name)
    end

    # Every constraint as [parent model, key], in the app's own schema.
    def keys
      by_table = tables
      by_table.keys.flat_map do |table|
        ActiveRecord::Base.connection.foreign_keys(table).filter_map do |key|
          parent = by_table[key.to_table]&.first
          [ parent, key ] if parent && key.on_delete.nil?
        end
      end
    end

    def covered?(parent, key)
      parent.reflect_on_all_associations.any? do |reflection|
        reflection.options[:dependent] && !reflection.polymorphic? &&
          reflection.klass.table_name == key.from_table && reflection.foreign_key.to_s == key.column.to_s
      end
    end

    def gaps
      keys.reject { |parent, key| covered?(parent, key) }
          .map { |parent, key| "#{parent.name} <- #{key.from_table}.#{key.column}" }.sort
    end

    def self.included(base)
      base.class_eval do
        test "no foreign key is left without a dependent option" do
          assert_empty Shared::ForeignKeyExamples.gaps - self.class::KNOWN_GAPS,
                       "destroying the parent of these raises InvalidForeignKey"
        end

        test "every known foreign key gap is still one" do
          assert_empty self.class::KNOWN_GAPS - Shared::ForeignKeyExamples.gaps,
                       "covered now: remove them from KNOWN_GAPS"
        end

        # If the scan stops finding keys, both tests above pass having measured nothing.
        test "the foreign key scan reads the schema" do
          assert_operator Shared::ForeignKeyExamples.keys.size, :>, 30
        end
      end
    end
  end
end
