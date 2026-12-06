# frozen_string_literal: true

class Dependency < ApplicationRecord
  include Shared::Notifiable
  include Shared::Reactable
  belongs_to :port
  belongs_to :depends_on, class_name: "Port"

  TYPES = %w[build run test lib].freeze
  DEFAULT_TYPE = "run"
  MAX_GRAPH_DEPTH = 6
  MAX_GRAPH_NODES = 60

  validates :dep_type, inclusion: { in: TYPES }, allow_nil: true
  validates :port_id, uniqueness: { scope: %i[depends_on_id dep_type] }

  scope :runtime, -> { where(dep_type: DEFAULT_TYPE) }
  scope :buildtime, -> { where(dep_type: "build") }

  def label
    [ dep_type.presence || DEFAULT_TYPE, depends_on&.name ].compact.join(": ")
  end

  def self.tree_for(port, seen: Set.new, depth: 0)
    return [] if depth > MAX_GRAPH_DEPTH || seen.include?(port.id)

    seen = seen.dup.add(port.id)
    includes(:depends_on).where(port: port).map do |dependency|
      child_port = dependency.depends_on
      {
        id: dependency.id,
        label: dependency.label,
        pkgpath: child_port&.pkgpath,
        param: child_port&.to_param,
        children: child_port ? tree_for(child_port, seen:, depth: depth + 1) : [],
      }
    end
  end

  # The compact visual counterpart of the text tree, built only from facts
  # already in the local index; it never imports or invents a dependency.
  def self.graph_for(port) = Graph.new(port).to_h

  # Breadth-first walk of the local index, bounded by depth and node count so a
  # wide or cyclic tree cannot exhaust the request.
  class Graph
    def initialize(port)
      @nodes = { port.id => node_for(port, depth: 0) }
      @edges = []
      @frontier = [ port ]
      @depth = 0
      @truncated = false
    end

    def to_h
      walk
      { nodes: @nodes.values, edges: @edges, truncated: @truncated }
    end

    private

    def walk
      while @frontier.any?
        if @depth >= MAX_GRAPH_DEPTH
          @truncated ||= Dependency.where(port_id: @frontier.map(&:id)).exists?
          return
        end

        @frontier = descend
        @depth += 1
      end
    end

    def descend
      next_frontier = []
      frontier_edges.each do |dependency|
        child = dependency.depends_on
        next unless child

        if @nodes.key?(child.id)
          @edges << edge_for(dependency, child)
        elsif adopt(child)
          @edges << edge_for(dependency, child)
          next_frontier << child
        end
      end
      next_frontier
    end

    def frontier_edges
      Dependency.includes(:depends_on).where(port_id: @frontier.map(&:id)).order(:port_id, :id)
    end

    # Answer whether a child new to the graph fits the node budget.
    def adopt(child)
      if @nodes.size >= MAX_GRAPH_NODES
        @truncated = true
        return false
      end

      @nodes[child.id] = node_for(child, depth: @depth + 1)
      true
    end

    def node_for(port, depth:)
      { id: port.id, name: port.name, pkgpath: port.pkgpath, version: port.version, depth: }
    end

    def edge_for(dependency, child)
      {
        id: dependency.id,
        from: dependency.port_id,
        to: child.id,
        type: dependency.dep_type.presence || DEFAULT_TYPE,
      }
    end
  end
end
