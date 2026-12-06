# frozen_string_literal: true

module Ports
  class ExploreAssistant
    SCOPE = "ports.explore_assistant"

    # The four dependency classes, in the order a reader meets them, with the
    # number of names worth listing: runtime first and longest, the rest short.
    DEPENDENCY_KINDS = {
      "run" => [ :runtime_deps, 6 ],
      "build" => [ :build_deps, 4 ],
      "test" => [ :test_deps, 4 ],
      "lib" => [ :lib_deps, 4 ],
    }.freeze

    def self.summarize(port)
      new(port).summarize
    end

    def initialize(port)
      @port = port
    end

    def summarize
      lines = []
      lines << t(:identity, name: port.name, version: port.version, category: category_name,
                             comment: port.comment.presence || t(:no_comment))
      lines << t(:maintainer, name: maintainer_label)
      lines << t(:pkgpath, pkgpath: port.pkgpath)
      lines << dependency_summary
      lines << advisory_summary
      lines << exploration_hint
      lines.compact.join(" ")
    end

    private

    attr_reader :port

    def t(key, **options) = I18n.t(key, scope: SCOPE, **options)

    def category_name
      # Prefer preloaded association; fall back without raising under strict_loading.
      name = if port.association(:category).loaded?
        port.category&.name
      else
        Category.where(id: port.category_id).pick(:name)
      end
      name || t(:uncategorized)
    end

    # The name, not the record: interpolating a Maintainer printed its inspect string.
    def maintainer_label
      name = if port.association(:maintainer).loaded?
        port.maintainer&.name
      elsif port.maintainer_id.present?
        Maintainer.where(id: port.maintainer_id).pick(:name)
      end
      name.presence || t(:unknown)
    end

    def dependency_summary
      by_type = Dependency.where(port_id: port.id).includes(:depends_on).group_by(&:dep_type)
      return t(:no_dependencies) if by_type.empty?

      parts = DEPENDENCY_KINDS.filter_map do |dep_type, (key, limit)|
        names = by_type.fetch(dep_type, []).filter_map { |dep| dep.depends_on&.name }
        t(key, names: names.first(limit).join(", ")) if names.any?
      end
      parts.join(". ").presence || t(:no_dependencies)
    end

    def advisory_summary
      advisories = port.security_advisories.order(created_at: :desc).limit(3).to_a
      return t(:no_advisories) if advisories.empty?

      t(:advisories, list: advisories.map { |adv| "#{adv.identifier} (#{adv.severity})" }.join(", "))
    end

    def exploration_hint
      names = Port.where(id: Dependency.where(depends_on_id: port.id).select(:port_id)).limit(3).pluck(:name)
      return if names.empty?

      t(:reverse_deps, names: names.join(", "))
    end
  end
end
