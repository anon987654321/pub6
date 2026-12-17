# frozen_string_literal: true

require "test_helper"

class DependencyTreeTest < ActiveSupport::TestCase
  test "tree_for returns nested nodes without infinite recursion" do
    platform = platforms(:openbsd)
    category = Category.create!(platform:, name: "devel", slug: "devel", description: "devel")
    git = Port.create!(platform:, category:, name: "git", pkgpath: "devel/git", comment: "git", version: "1")
    gettext = Port.create!(platform:, category:, name: "gettext", pkgpath: "devel/gettext", comment: "gettext", version: "1")
    Dependency.create!(port: git, depends_on: gettext, dep_type: "build")

    tree = Dependency.tree_for(git)
    assert_kind_of Array, tree
    assert_equal "build: gettext", tree.first[:label]
    assert tree.first[:children].is_a?(Array)
  end

  test "tree_for bounds a fan-out graph by nodes, not depth alone" do
    platform = platforms(:openbsd)
    category = Category.create!(platform:, name: "fan", slug: "fan", description: "fan")
    children = 8.times.map do |i|
      Port.create!(platform:, category:, name: "fan#{i}", pkgpath: "fan/fan#{i}", comment: "fan", version: "1")
    end
    root = Port.create!(platform:, category:, name: "fanroot", pkgpath: "fan/root", comment: "root", version: "1")
    # Every child depends on every other child. A depth-capped walk visits this
    # graph 28,961 times, one load per visit, on a public page render.
    children.each do |child|
      Dependency.create!(port: root, depends_on: child, dep_type: "run")
      children.each do |grandchild|
        Dependency.create!(port: child, depends_on: grandchild, dep_type: "run") unless grandchild == child
      end
    end

    queries = 0
    count = lambda do |_name, _started, _finished, _id, payload|
      queries += 1 unless payload[:cached] || payload[:name] == "SCHEMA"
    end
    budget = { remaining: Dependency::MAX_GRAPH_NODES }
    tree = nil
    ActiveSupport::Notifications.subscribed(count, "sql.active_record") do
      tree = Dependency.tree_for(root, budget: budget)
    end

    assert_equal 8, tree.size, "the cap stops expansion, not the list of direct dependencies"
    assert_equal 0, budget[:remaining], "the node cap should be reached on this graph"
    assert_operator queries, :<=, 2 * Dependency::MAX_GRAPH_NODES,
                    "one row query and one preload per visited package, bounded by the cap"
  end

  test "tree_for terminates on cyclic dependencies" do
    platform = platforms(:openbsd)
    category = Category.create!(platform:, name: "cycle", slug: "cycle", description: "cycle")
    a = Port.create!(platform:, category:, name: "liba", pkgpath: "cycle/liba", comment: "a", version: "1")
    b = Port.create!(platform:, category:, name: "libb", pkgpath: "cycle/libb", comment: "b", version: "1")
    Dependency.create!(port: a, depends_on: b, dep_type: "run")
    Dependency.create!(port: b, depends_on: a, dep_type: "run")

    tree = Dependency.tree_for(a)
    assert_kind_of Array, tree
    assert_equal 1, tree.size
    assert_equal "run: libb", tree.first[:label]

    # Reverse edge appears once; seen set stops further expansion of a.
    cycle_back = tree.first[:children]
    assert_equal 1, cycle_back.size
    assert_equal "run: liba", cycle_back.first[:label]
    assert_equal [], cycle_back.first[:children]
  end
end
