#!/usr/bin/env ruby
# frozen_string_literal: true

# The standing recipe for a likeness series (README, "Likeness series"):
# craft-engine sittings rendered by a reference engine, animated into short
# clips, with single frames taken from the clips. Raw captures are kept; no
# heavy grade is applied. Consent is checked before anything is sent out.
#
#   ruby STUDIO/selfie/likeness_series.rb stills NAME [FIRST..LAST] [--brief shoots|warp|best]
#   ruby STUDIO/selfie/likeness_series.rb clips  NAME 3_1 6_2 ...
#   ruby STUDIO/selfie/likeness_series.rb frames NAME

require "base64"
require "fileutils"
require "json"
require "net/http"
require "uri"
require_relative "consent"
require_relative "face_embed"
require_relative "lora"
require_relative "../repligen/client"

module Studio
  module Lora
    module LikenessSeries
      STILL_MODEL = "black-forest-labs/flux-3.1-image"
      CLIP_MODEL = "wan-video/wan-2.7-i2v"
      WAVE = 6
      DIRECTIONS = %w[presence gesture counterpoint editorial natural cinematic snapshot varied].freeze
      REFERENCES = %w[01 15 02 33 14].freeze
      LEAD = "Photograph of the woman in the reference photographs: her exact face structure, eyes, nose, " \
             "mouth and hair preserved. Slender build, natural proportions. Clear, even, rested skin with only " \
             "faint fine lines, light natural makeup, bright clean eyes. "
      # The authored sitting archive (config/guides.yml, historical_sittings): fifty
      # portrait sittings that flatter on purpose (shoots), twenty-four press
      # sittings that do not (warp), and the short list (best). Each is a fresh
      # render; nothing is derived from another frame.
      BRIEFS = %w[shoots warp best].freeze
      # The press brief obscures and darkens on purpose, so its lead keeps the face
      # and names no skin clause that would fight the sitting.
      LEAD_IDENTITY = "Photograph of the woman in the reference photographs: her exact face structure, eyes, " \
                      "nose, mouth and hair preserved. "
      MOTION = "She settles, breathes, and a small natural smile arrives; a slow blink and a slight turn of " \
               "the head. Handheld, subtle, daylight unchanged."

      module_function

      # One craft-engine sitting becomes one prompt: the identity lead, then the
      # sitting, which already carries the subject's own skin clause.
      def prompt(sitting_scene, lead: LEAD)
        lead + sitting_scene.to_s
      end

      def sittings(range, subject:, brief: nil)
        return archive_sittings(range, brief) if brief

        range.map do |number|
          direction = DIRECTIONS[(number - 1) % DIRECTIONS.size]
          recipe = Selfie.recipe(number, subject: subject, direction: direction)
          { "number" => number, "direction" => direction, "prompt" => prompt(recipe.fetch("scene")) }
        end
      end

      def archive_sittings(range, brief)
        raise ArgumentError, "brief must be one of #{BRIEFS.join(", ")}" unless BRIEFS.include?(brief)

        lead = brief == "warp" ? LEAD_IDENTITY : LEAD
        range.map do |number|
          recipe = Selfie.historical_recipe(number, direction: brief)
          { "number" => number, "direction" => brief, "title" => recipe.fetch("historical_title"),
            "prompt" => prompt(recipe.fetch("scene"), lead: lead) }
        end
      end

      # Local ffmpeg and ffprobe time out when dozens of renders decode at once.
      def waves(jobs, size: WAVE)
        jobs.each_slice(size).to_a
      end

      def clip_frames(clip, directory, fps: 2)
        FileUtils.mkdir_p(directory)
        stem = File.basename(clip, ".mp4")
        system("ffmpeg", "-y", "-loglevel", "error", "-i", clip, "-vf", "fps=#{fps}",
               File.join(directory, "#{stem}_%02d.png")) or raise "ffmpeg failed on #{clip}"
        Dir.glob(File.join(directory, "#{stem}_*.png")).sort
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  verb, name, *rest = ARGV
  abort "usage: likeness_series.rb stills|clips|frames NAME [ARGS]" unless %w[stills clips frames].include?(verb) && name

  root = File.join(__dir__, "lora", name)
  Studio::Lora::Consent.require!(subject: name, subject_directory: root, action: :generation)
  series = File.join(root, "out", "series")
  FileUtils.mkdir_p(series, mode: 0o700)
  token = Studio::ReplicateClient.load_token
  references = Studio::Lora::LikenessSeries::REFERENCES.map { File.join(root, "references", "#{name}_ref_#{_1}.jpg") }
  abort "references missing" unless references.all? { File.file?(_1) }
  data = ->(path, type) { "data:#{type};base64,#{Base64.strict_encode64(File.binread(path))}" }

  call = lambda do |model, input|
    uri = URI("https://api.replicate.com/v1/models/#{model}/predictions")
    request = Net::HTTP::Post.new(uri, "Authorization" => "Bearer #{token}", "Content-Type" => "application/json",
                                       "Prefer" => "wait=60")
    request.body = JSON.generate("input" => input)
    prediction = JSON.parse(Net::HTTP.start(uri.host, uri.port, use_ssl: true, read_timeout: 180) { _1.request(request) }.body)
    120.times do
      break if %w[succeeded failed canceled].include?(prediction["status"])

      sleep 4
      poll = URI("https://api.replicate.com/v1/predictions/#{prediction["id"]}")
      prediction = JSON.parse(Net::HTTP.get(poll, "Authorization" => "Bearer #{token}"))
    end
    abort "#{model}: #{prediction["status"]} #{prediction["error"]}" unless prediction["status"] == "succeeded"
    Net::HTTP.get(URI(Array(prediction["output"]).flatten.first.to_s))
  end

  case verb
  when "stills"
    flag = rest.index("--brief")
    brief = flag && rest.slice!(flag, 2).last
    first, last = (rest.first || "1..16").split("..").map(&:to_i)
    Studio::Lora::LikenessSeries.sittings(first..last, subject: name, brief: brief).each_slice(Studio::Lora::LikenessSeries::WAVE) do |wave|
      wave.map do |sitting|
        Thread.new do
          bytes = call.call(Studio::Lora::LikenessSeries::STILL_MODEL,
                            "prompt" => sitting["prompt"], "images" => references.map { data.call(_1, "image/jpeg") },
                            "aspect_ratio" => "3:4", "output_format" => "png")
          File.binwrite(File.join(series, "#{sitting["number"]}.png"), bytes)
          puts "stills0: #{sitting["number"]} #{sitting["direction"]} written"
        end
      end.each(&:join)
    end
  when "clips"
    rest.each do |take|
      bytes = call.call(Studio::Lora::LikenessSeries::CLIP_MODEL,
                        "first_frame" => data.call(File.join(series, "#{take}.png"), "image/png"),
                        "prompt" => Studio::Lora::LikenessSeries::MOTION, "duration" => 5, "resolution" => "720p",
                        "enable_prompt_expansion" => false)
      File.binwrite(File.join(series, "#{take}.mp4"), bytes)
      puts "clips0: #{take} written"
    end
  when "frames"
    Dir.glob(File.join(series, "*.mp4")).sort.each do |clip|
      frames = Studio::Lora::LikenessSeries.clip_frames(clip, File.join(series, "frames"))
      puts "frames0: #{File.basename(clip)} #{frames.size} frames"
    end
  end
end
