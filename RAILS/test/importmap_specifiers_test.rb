# frozen_string_literal: true

require "minitest/autorun"

# The browser cannot resolve a bare import the importmap does not pin, and a
# controller that has one never loads. amber's video room imported
# @rails/actioncable, which nothing pinned, and nothing said so.
class ImportmapSpecifiersTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  BARE = /^\s*(?:import|export)\s+(?:[\w$*{},\s]+?\sfrom\s+)?["']([^."'\/\s][^"'\s]*)["']|\bimport\(\s*["']([^."'\/\s][^"'\s]*)["']/

  %w[amber brgen bsdports].each do |app|
    define_method("test_every_bare_import_in_#{app}_is_pinned") do
      maps = File.read("#{ROOT}/__shared/config/importmap_baseline.rb") + File.read("#{ROOT}/#{app}/config/importmap.rb")
      pins = maps.scan(/\bpin\(?\s*["']([^"']+)["']/).flatten
      pins += maps[/%w\[(.*?)\]\.each \{ \|name\| sc_pin/m, 1].to_s.split.map { |name| "@stimulus-components/#{name}" }
      prefixes = maps.scan(/under:\s*["']([^"']+)["']/).flatten

      missing = Dir["#{ROOT}/#{app}/{app,engines/**/app}/javascript/**/*.js"].flat_map do |file|
        File.read(file).scan(BARE).map(&:compact).flatten
            .reject { |name| pins.include?(name) || prefixes.any? { |prefix| name == prefix || name.start_with?("#{prefix}/") } || name.match?(/\Ahttps?:/) }
            .map { |name| "#{file.delete_prefix("#{ROOT}/")}: #{name}" }
      end

      assert_empty missing.uniq
    end
  end
end
