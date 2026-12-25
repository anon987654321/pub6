#!/usr/bin/env ruby
# frozen_string_literal: true

# Renders Amber's demo garments on Replicate, grades them with postpro and files
# a small cut-out of each with the app.
#
#   ruby STUDIO/photo/selfie/demo_wardrobe.rb            # what is missing and what it costs
#   ruby STUDIO/photo/selfie/demo_wardrobe.rb --render   # render only what is missing
#   ruby STUDIO/photo/selfie/demo_wardrobe.rb --grade    # grade and file again, free
#
# A raw frame already on disk is never paid for twice: delete it to render again.

require "fileutils"
require "tmpdir"
require "vips"
require "yaml"
require_relative "../../repligen/client"
require_relative "../../repligen/subprocess"

module Studio
  # One picture per garment, described in demo_wardrobe.yml.
  class DemoWardrobe
    ROOT = File.expand_path("../../..", __dir__)
    POSTPRO = File.join(ROOT, "STUDIO/photo/postpro/postpro.rb")
    RAW = File.expand_path("~/.local/share/studio/demo_wardrobe")
    # The seams and weave survive it; grain heavier than this reads as dirt on
    # a white page.
    PRESET = "portrait"
    GRADE_SHARE = 0.45
    HEIGHT = 720
    # Paper under the cut-out while it is graded, so the curve sees a photograph
    # and not a black hole around the garment.
    PAPER = [ 238, 238, 238 ].freeze

    def initialize(spec = YAML.safe_load_file(File.join(__dir__, "config", "demo_wardrobe.yml")))
      @spec = spec
    end

    def garments = @spec.fetch("garments")
    def raw(name) = File.join(RAW, "#{name}.png")
    def missing = garments.keys.reject { |name| File.file?(raw(name)) }
    def cost = missing.size * @spec.fetch("usd_per_image")

    def prompt(name)
      view, garment = garments.fetch(name)
      format(@spec.fetch("frame"), garment:, view: @spec.fetch("views").fetch(view))
    end

    def render
      raise ArgumentError, format("$%.2f is over the budget in demo_wardrobe.yml", cost) if cost > @spec.fetch("budget_usd")

      FileUtils.mkdir_p(RAW, mode: 0o700)
      client = ReplicateClient.new
      missing.each_slice(4) { |names| names.map { |name| Thread.new { render_one(client, name) } }.each(&:join) }
    end

    def grade
      target = File.join(ROOT, @spec.fetch("destination"))
      FileUtils.mkdir_p(target)
      (garments.keys - missing).each do |name|
        file(name, File.join(target, "#{name}.webp"))
        puts "filed #{name}"
      end
    end

    private

    def render_one(client, name)
      output = client.predict(@spec.fetch("model"), @spec.fetch("inputs").merge("prompt" => prompt(name)))
      client.download_url(Array(output).first, raw(name), max_bytes: 40 * 1024**2)
      puts "rendered #{name}"
    rescue StandardError => error
      warn "#{name}: #{error.class}: #{error.message[0, 200]}"
    end

    def file(name, path)
      image = trimmed(Vips::Image.new_from_file(raw(name)).colourspace(:srgb))
      image = image.thumbnail_image(HEIGHT, height: HEIGHT)
      alpha = image.extract_band(3)
      colour = image.flatten(background: PAPER)
      graded = graded(colour)
      mixed = (colour * (1 - GRADE_SHARE)) + (graded * GRADE_SHARE)
      mixed.cast(:uchar).bandjoin(alpha).copy(interpretation: :srgb).webpsave(path, Q: 84, strip: true)
    end

    def graded(colour)
      Dir.mktmpdir do |directory|
        source = File.join(directory, "in.png")
        output = File.join(directory, "out.png")
        colour.pngsave(source)
        _out, err, status = Studio::Subprocess.capture3(RbConfig.ruby, POSTPRO, "--input", source,
                                                        "--output", output, "--preset", PRESET, timeout: 300)
        raise "postpro did not grade the frame: #{err.lines.last.to_s.strip}" unless status.success? && File.file?(output)

        return Vips::Image.new_from_file(output, access: :random).extract_band(0, n: 3).copy_memory
      end
    end

    def trimmed(image)
      left, top, width, height = image.extract_band(3).find_trim(threshold: 8, background: [ 0 ])
      raise "the frame is empty or has no cut-out" if width.zero? || image.extract_band(3).avg > 250

      image.extract_area(left, top, width, height)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  wardrobe = Studio::DemoWardrobe.new
  if ARGV.include?("--render")
    wardrobe.render
    wardrobe.grade
  elsif ARGV.include?("--grade")
    wardrobe.grade
  else
    puts format("%d of %d garments to render, about $%.2f", wardrobe.missing.size, wardrobe.garments.size, wardrobe.cost)
    puts wardrobe.missing
  end
end
