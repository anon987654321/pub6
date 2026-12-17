# frozen_string_literal: true

class Dependency < ApplicationRecord
  # Engine-ize Shared
  include Shared::Notifiable
  include Shared::Reactable
  belongs_to :port
  belongs_to :depends_on, class_name: "Port"

  TYPES = %w[build run test lib].freeze
  MAX_GRAPH_DEPTH = 6
  MAX_GRAPH_NODES = 60
  # tree_for shows the root plus MAX_GRAPH_DEPTH expansions.
  MAX_TREE_LEVELS = MAX_GRAPH_DEPTH + 1

  validates :dep_type, inclusion: { in: TYPES }, allow_nil: true
  validates :port_id, uniqueness: { scope: %i[depends_on_id dep_type] }

  scope :runtime, -> { where(dep_type: "run") }
  scope :buildtime, -> { where(dep_type: "build") }

  def label
    [ dep_type.presence || "run", depends_on&.name ].compact.join(": ")
  end

  # A nested view of recorded dependency paths, bounded by the same depth and
  # node caps as graph_for. Depth alone does not bound the work: `seen` is
  # branch-local, so a diamond-shaped graph re-expands the shared subtree under
  # every parent, one query per visit. Callers may pass a budget and read its
  # remaining count afterwards to say whether the cap cut the tree.
  def self.tree_for(port, seen: Set.new, depth: 0, budget: { remaining: MAX_GRAPH_NODES })
    return [] if depth > MAX_GRAPH_DEPTH || budget[:remaining].zero? || seen.include?(port.id)

    budget[:remaining] -= 1
    seen = seen.dup.add(port.id)
    includes(:depends_on).where(port: port).map do |dependency|
      child_port = dependency.depends_on
      {
        id: dependency.id,
        label: dependency.label,
        pkgpath: child_port&.pkgpath,
        param: child_port&.to_param,
        children: child_port ? tree_for(child_port, seen:, depth: depth + 1, budget:) : [],
      }
    end
  end

  # Return a bounded graph of facts already present in the local index.
  # The text tree remains the accessible source of truth; this is its compact
  # visual counterpart, not a replacement or an independent data importer.
  def self.graph_for(port)
    nodes = { port.id => graph_node(port, 0) }
    edges = []
    frontier = [ port ]
    truncated = false

    MAX_GRAPH_DEPTH.times do |depth|
      break if frontier.empty?

      frontier, level_truncated = graph_level(frontier, depth, nodes, edges)
      truncated ||= level_truncated
    end
    truncated ||= frontier.any? && where(port_id: frontier.map(&:id)).exists?

    { nodes: nodes.values, edges:, truncated: }
  end

  # One breadth-first level: adds unseen children to nodes, every edge to
  # edges, and returns the next frontier and whether the node cap cut it.
  def self.graph_level(frontier, depth, nodes, edges)
    next_frontier = []
    truncated = false
    includes(:depends_on).where(port_id: frontier.map(&:id)).order(:port_id, :id).each do |dependency|
      child = dependency.depends_on
      next unless child

      unless nodes.key?(child.id)
        if nodes.size >= MAX_GRAPH_NODES
          truncated = true
          next
        end

        nodes[child.id] = graph_node(child, depth + 1)
        next_frontier << child
      end

      edges << { id: dependency.id, from: dependency.port_id, to: child.id, type: dependency.dep_type.presence || "run" }
    end
    [ next_frontier, truncated ]
  end

  def self.graph_node(port, depth)
    { id: port.id, name: port.name, pkgpath: port.pkgpath, version: port.version, depth: }
  end
  private_class_method :graph_level, :graph_node
end
