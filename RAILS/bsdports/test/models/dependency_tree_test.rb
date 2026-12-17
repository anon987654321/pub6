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

  test "tree_for bounds rendered rows in a dense dependency graph" do
    platform = platforms(:openbsd)
    category = Category.create!(platform:, name: "fan", slug: "fan")
    ports = Array.new(9) do |index|
      Port.create!(platform:, category:, name: "fan#{index}", pkgpath: "fan/fan#{index}", version: "1")
    end
    ports.drop(1).each do |child|
      Dependency.create!(port: ports.first, depends_on: child, dep_type: "run")
      ports.drop(1).each do |other|
        Dependency.create!(port: child, depends_on: other, dep_type: "run") unless other == child
      end
    end

    budget = { remaining: Dependency::MAX_GRAPH_NODES, truncated: false }
    tree = Dependency.tree_for(ports.first, budget:)
    assert_equal 8, tree.size
    assert_equal Dependency::MAX_GRAPH_NODES, tree_size(tree)
    assert budget[:truncated]
  end

  test "tree_for distinguishes a full preview from an omitted row" do
    platform = platforms(:openbsd)
    category = Category.create!(platform:, name: "wide", slug: "wide")
    root = Port.create!(platform:, category:, name: "root", pkgpath: "wide/root", version: "1")
    children = Array.new(3) do |index|
      Port.create!(platform:, category:, name: "leaf#{index}", pkgpath: "wide/leaf#{index}", version: "1")
    end
    children.first(2).each { |child| Dependency.create!(port: root, depends_on: child, dep_type: "run") }
    exact = { remaining: 2, truncated: false }
    assert_equal 2, tree_size(Dependency.tree_for(root, budget: exact))
    refute exact[:truncated]
    Dependency.create!(port: root, depends_on: children.last, dep_type: "run")
    limited = { remaining: 2, truncated: false }
    assert_equal 2, tree_size(Dependency.tree_for(root, budget: limited))
    assert limited[:truncated]
  end

  def tree_size(tree) = tree.sum { |node| 1 + tree_size(node[:children]) }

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
