# frozen_string_literal: true

require "fileutils"
require "tmpdir"
require_relative "helper"
require_relative "../lib/master/deploy_inventory"

# RAILS owns the application inventory and MASTER consumes it for release
# planning, so the reader must name a broken entry instead of guessing.
class TestDeployInventory < Minitest::Test
  APPS = <<~YAML
    apps:
      master:
        domain: master.example
        port: 7000
        deploy_script: MASTER/deploy.sh
        deploy_root: master
        deploy_order: 90
      shop:
        domain: shop.example
        port: 7001
        deploy_script: RAILS/shop/deploy.sh
        deploy_root: sites/shop
      demo:
        domain: demo.example
        deployed: false
      tool:
        domain: tool.example
        port: 7002
        deploy_script: widget/tool/deploy.sh
        deploy_root: widgets/tool
  YAML

  def setup
    @root = Dir.mktmpdir("master-inventory-")
    FileUtils.mkdir_p(File.join(@root, "RAILS"))
    File.write(File.join(@root, "RAILS", "apps.yml"), APPS)
  end

  def teardown = FileUtils.rm_r(@root)

  def inventory = Deploy::Inventory.new(root: @root)

  def test_an_undeployed_app_stays_out_of_the_release_inventory
    names = inventory.apps.map(&:name)

    assert_equal %w[master shop tool], names
    assert_equal %w[master sites widgets], inventory.group_names
  end

  def test_a_target_resolves_to_one_kind_only
    subject = inventory

    assert_equal :all, subject.target_kind("all")
    assert_equal :app, subject.target_kind("SHOP")
    assert_equal :group, subject.target_kind("sites")
    assert_equal :unknown, subject.target_kind("demo")
    assert_equal :unknown, subject.target_kind("nowhere")
  end

  def test_degraded_order_puts_master_last_and_respects_declared_order
    subject = inventory

    assert_equal %w[master shop tool], subject.ordered_apps.map(&:name)
    assert_equal %w[shop tool master], subject.ordered_apps(degraded: true).map(&:name)
    assert_equal %w[shop], subject.ordered_apps(group: "sites").map(&:name)
  end

  def test_a_missing_required_key_names_the_app_and_the_key
    File.write(File.join(@root, "RAILS", "apps.yml"), <<~YAML)
      apps:
        broken:
          domain: broken.example
          deploy_script: RAILS/broken/deploy.sh
          deploy_root: sites/broken
    YAML

    error = assert_raises(KeyError) { inventory.apps }

    assert_includes error.message, '"broken"'
    assert_includes error.message, "port"
  end
end
