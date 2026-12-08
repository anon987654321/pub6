# frozen_string_literal: true

require "net/http"
require_relative "../../../OPENBSD/lib/deploy_inventory"
require_relative "../../../OPENBSD/lib/check_result"
require_relative "../../lib/master/production_host"

module Deploy
  class CrawlProbe
    ROOT = File.expand_path("../../..", __dir__)

    def self.run(root: ROOT)
      inventory = Inventory.new(root:)
      manifest = YAML.safe_load_file(File.join(root, "RAILS", "crawl_manifest.yml")).fetch("apps")
      result = CheckResult.new
      deployed = inventory.master_apps.to_h { |app| [app.name, [app.port, app.domain]] }
      apps = inventory.apps.to_h { |app| [app.name, [app.port, app.domain]] }
      result.fail("deploy inventory disagrees with RAILS/apps.yml") unless apps == deployed
      result.fail("crawl manifest does not cover deployed apps") unless manifest.keys.sort == apps.keys.sort
      manifest.each do |name, spec|
        port, domain = apps[name]
        if port != spec.fetch("port") || !port
          result.fail("#{name}: crawl port disagrees with RAILS/apps.yml")
          next
        end
        probe(name, port, domain, spec.fetch("paths"), result)
      end
      result
    end

    def self.probe(name, port, domain, paths, result)
      return result.fail("#{name}: no crawl paths") if paths.empty?

      client = Net::HTTP.new("127.0.0.1", port, nil)
      client.open_timeout = 2
      client.read_timeout = 5
      client.start do |http|
        paths.each do |spec|
          path = spec.fetch("path")
          response = http.get(path, "Host" => domain)
          result.checked!
          expected = Array(spec.fetch("expect_status"))
          result.fail("#{name} #{path}: HTTP #{response.code}, expected #{expected.join('/')}") unless expected.include?(response.code.to_i)
          body = spec["expect_body"]
          result.fail("#{name} #{path}: missing expected body") if body && !response.body.to_s.include?(body)
        end
      end
    rescue Errno::ECONNREFUSED
      result.incomplete!("#{name}: loopback port #{port} closed")
    rescue IOError, SystemCallError, Timeout::Error, Net::HTTPBadResponse => e
      result.errored!("#{name}: #{e.class}: #{e.message}")
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "crawl: REFUSED on production host" if Master::ProductionHost.detected?
  abort "usage: ruby MASTER/tools/rails/crawl_probe.rb" unless ARGV.empty?
  result = Deploy::CrawlProbe.run
  exit({ passed: 0, inconclusive: 3, failed: 1, errored: 1 }.fetch(result.render("crawl: clean")))
end
