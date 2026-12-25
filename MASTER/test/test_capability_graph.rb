# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/inspection_commands"

class TestCapabilityGraph < Minitest::Test
  def test_capabilities_returns_all_known_capabilities
    caps = Master::CapabilityGraph.capabilities
    assert caps.is_a?(Hash)
    assert caps.size.positive?
    assert caps.key?("read")
    assert caps.key?("fix")
    assert caps.key?("deploy")
    assert caps.key?("council")
    assert caps.key?("browser")
    assert caps.key?("ext-tracked")
  end

  def test_each_capability_has_owner_boundary_production
    Master::CapabilityGraph.capabilities.each do |name, meta|
      assert meta.key?(:owner), "capability #{name} missing :owner"
      assert meta.key?(:boundary), "capability #{name} missing :boundary"
      assert meta.key?(:production), "capability #{name} missing :production"
      assert %i[local shared native external off_host].include?(meta[:boundary]),
             "capability #{name} has invalid boundary #{meta[:boundary]}"
      assert %i[refused restricted].include?(meta[:production]),
             "capability #{name} has invalid production #{meta[:production]}"
    end
  end

  def test_every_capability_is_declared_once_and_the_groups_cover_the_graph
    graph = Master::CapabilityGraph
    groups = %i[read_capabilities write_capabilities inspect_capabilities external_capabilities
                off_host_capabilities native_capabilities shared_capabilities]
    declared = groups.flat_map { |group| graph.public_send(group).keys }
    duplicates = declared.tally.select { |_name, count| count > 1 }.keys

    assert_empty duplicates, "merge would hide a capability declared twice"
    assert_equal declared.sort, graph.capabilities.keys.sort, "the graph is the union of its groups"
    assert graph.capabilities.frozen?, "the merged graph cannot be edited in place"
  end

  def test_owned_by_returns_matching_capabilities
    fix_caps = Master::CapabilityGraph.owned_by("Master::Fix")
    assert fix_caps.size.positive?
    assert fix_caps.key?("edit")
    assert fix_caps.key?("remove")
  end

  def test_at_boundary_returns_matching_capabilities
    local = Master::CapabilityGraph.at_boundary(:local)
    assert local.size.positive?
    assert local.key?("read")
    refute local.key?("browser") # shared, not local

    shared = Master::CapabilityGraph.at_boundary(:shared)
    assert shared.key?("browser")
    assert shared.key?("council")
  end

  def test_refused_on_production
    assert Master::CapabilityGraph.refused_on_production?("read")
    assert Master::CapabilityGraph.refused_on_production?("fix")
    assert Master::CapabilityGraph.refused_on_production?("browser")
    refute Master::CapabilityGraph.refused_on_production?("deploy")
    refute Master::CapabilityGraph.refused_on_production?("status")
  end

  def test_summary_returns_dmesg_line
    summary = Master::CapabilityGraph.summary
    assert_includes summary, "capability0:"
    assert_includes summary, "capabilities;"
    assert_includes summary, "local:"
    assert_includes summary, "refused_on_production:"
  end
end
