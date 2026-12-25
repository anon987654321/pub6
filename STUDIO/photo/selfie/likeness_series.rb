#!/usr/bin/env ruby
# frozen_string_literal: true

# The standing recipe for a likeness series (README, "Likeness series"):
# craft-engine sittings rendered by a reference engine, animated into short
# clips, with single frames taken from the clips. Raw captures are kept; no
# heavy grade is applied. Consent is checked before anything is sent out.
#
#   ruby STUDIO/photo/selfie/likeness_series.rb stills NAME [FIRST..LAST] [--brief shoots|warp|best]
#   ruby STUDIO/photo/selfie/likeness_series.rb clips  NAME 3_1 6_2 ...
#   ruby STUDIO/photo/selfie/likeness_series.rb frames NAME

require "base64"
require "fileutils"
require "json"
require "net/http"
require "uri"
require_relative "consent"
require_relative "face_embed"
require_relative "lora"
require_relative "../../repligen/client"

module Studio
  module Lora
    module LikenessSeries
      # Flux 3.1 is the default: the operator judged it the better picture on eight shared
      # scenes, though Seedream 4 scored higher on ArcFace in seven of them (best 0.72).
      # The face score screens; it does not decide. Kling 2.5 turbo held her face best
      # across a five-second clip (0.55 to 0.61 against the references; Veo 3.1 fell
      # to 0.34, Seedance 1 pro dropped 0.3 after the first frame).
      STILL_MODELS = {
        "seedream" => { model: "bytedance/seedream-4", images: "image_input", extra: { "aspect_ratio" => "3:4" } },
        "flux" => { model: "black-forest-labs/flux-3.1-image", images: "images",
                    extra: { "aspect_ratio" => "3:4", "resolution" => "4MP", "output_format" => "png" } }
      }.freeze
      DEFAULT_STILL = "flux"
      CLIP_MODEL = "kwaivgi/kling-v2.5-turbo-pro"
      WAVE = 6
      DIRECTIONS = %w[presence gesture counterpoint editorial natural cinematic snapshot varied].freeze
      REFERENCES = %w[01 15 02 33 14].freeze
SET = " Real light with open fill so there is no shadow under the eyes, catchlights in both eyes that agree with the light, " \
      "her face sharp, photographed from two to three metres with her gaze held on the lens, absorbed in what is " \
      "happening and not posing, natural asymmetry and relaxed posture, fine film grain."
      LEAD = "Photograph of the woman shown in images 1 to 5: her exact face structure, eyes, nose, " \
             "mouth and hair preserved. Softly curvy, fuller figure with natural proportions. Clear, even, rested skin with only " \
             "faint fine lines, light natural makeup, bright clean eyes. "
      # The authored sitting archive (STUDIO/photo/constitution.yml, historical_sittings): fifty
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

      # The model and input for one still: the references go under the key that model reads.
      def still_request(prompt, images, choice: DEFAULT_STILL)
        spec = STILL_MODELS.fetch(choice) { raise ArgumentError, "unknown still model #{choice.inspect}" }
        [spec[:model], { "prompt" => prompt, spec[:images] => images }.merge(spec[:extra])]
      end

      # The expression is a named warm moment from constitution.yml (layers.expression.warm_moments), chosen
      # by shoot and take so the series does not repeat one held smile.
      def moment(name, take)
        moments = Guides.layers.fetch("expression").fetch("warm_moments")
        moments[(assemblies.index(name).to_i * 2 + take.to_i) % moments.size].tr("_", " ")
      end

      # One assembled shoot becomes one prompt, in the order Flux reads best (BFL's
      # FLUX.2 guide: subject, action, style, context, and what comes first weighs
      # most): the identity lead, the action, the look (house, wardrobe, hair and
      # makeup, camera), the context (set, light), then the expression the series
      # always asks for. Positive wording only: Flux has no negative prompts.
      def assembly_prompt(name, lead: LEAD, set: SET, take: 1)
        a = Guides.assemblies.fetch(name) { raise ArgumentError, "unknown assembly #{name.inspect}" }
        up = ->(text) { text.sub(/\A./, &:upcase) } # not String#capitalize, which would lowercase Hasselblad
        shoot = "#{up.(a.fetch("direction"))}. #{up.(a.fetch("house"))} shoot: #{a.fetch("wardrobe")}; " \
                "#{a.fetch("hair_makeup")}. #{up.(a.fetch("camera"))}. Set: #{a.fetch("set")}. " \
                "Light: #{a.fetch("light")}. The frame holds only her and the set; the gear and the crew stand outside it."
        lead + shoot + " Her expression: #{moment(name, take)}, warm, specific and not posed." + set
      end

      def assemblies = Guides.assemblies.keys

      # One cut from several clips: each runs its seconds, with half-second cross-fades,
      # a fade in and a fade out. Returns the ffmpeg filter graph and the total length.
      XFADE = 0.5

      def cut_filter(lengths, xfade: XFADE)
        offset = 0.0
        chain = "[0]"
        graph = lengths.each_cons(2).with_index.map do |(length, _), i|
          offset += length - xfade
          "#{chain}[#{i + 1}]xfade=transition=fade:duration=#{xfade}:offset=#{offset.round(2)}[x#{i}]".tap { chain = "[x#{i}]" }
        end
        total = lengths.sum - xfade * (lengths.size - 1)
        graph << "#{chain}fade=t=in:st=0:d=0.6,fade=t=out:st=#{(total - 0.8).round(2)}:d=0.8,format=yuv420p[v]"
        [graph.join(";"), total]
      end

      # A shoot's clip continues what its still shows: the direction is the motion, and
      # the expression stays as it is. The generic MOTION asks a smile to arrive, which
      # calms a laugh already on her face (the clips went stern within two seconds).
      # Takes of a shoot are named for it (fashion_cafe_t2); other takes use MOTION.
      def motion_for(take)
        a = Guides.assemblies[take.to_s.sub(/_t\d+\z/, "")]
        return MOTION unless a
        "She carries on: #{a.fetch("direction")}. " \
        "Her expression and her face stay exactly as in the first frame. Handheld, subtle, the light unchanged."
      end

      # The clip input: Kling reads the first frame as start_image.
      def clip_input(first_frame, prompt: MOTION)
        { "start_image" => first_frame, "prompt" => prompt, "duration" => 5 }
      end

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
  abort "usage: likeness_series.rb stills|clips|frames|video NAME [ARGS]" unless %w[stills clips frames video].include?(verb) && name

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
    flag = rest.index("--model")
    choice = flag ? rest.slice!(flag, 2).last : Studio::Lora::LikenessSeries::DEFAULT_STILL
    first, last = (rest.first || "1..16").split("..").map(&:to_i)
    flag = rest.index("--assembly")
    assembly = flag && rest.slice!(flag, 2).last
    shoots = if assembly
               names = assembly == "all" ? Studio::Lora::LikenessSeries.assemblies : [assembly]
               names.flat_map { |n| [1, 2].map { |take| { "number" => "#{n}_t#{take}", "direction" => n, "prompt" => Studio::Lora::LikenessSeries.assembly_prompt(n, take: take) } } }
             else
               Studio::Lora::LikenessSeries.sittings(first..last, subject: name, brief: brief)
             end
    shoots.each_slice(Studio::Lora::LikenessSeries::WAVE) do |wave|
      wave.map do |sitting|
        Thread.new do
          bytes = call.call(*Studio::Lora::LikenessSeries.still_request(
            sitting["prompt"], references.map { data.call(_1, "image/jpeg") }, choice: choice))
          File.binwrite(File.join(series, "#{sitting["number"]}.png"), bytes)
          puts "stills0: #{sitting["number"]} #{sitting["direction"]} written"
        end
      end.each(&:join)
    end
  when "clips"
    rest.each do |take|
      bytes = call.call(Studio::Lora::LikenessSeries::CLIP_MODEL,
                        Studio::Lora::LikenessSeries.clip_input(data.call(File.join(series, "#{take}.png"), "image/png"),
                                                                prompt: Studio::Lora::LikenessSeries.motion_for(take)))
      File.binwrite(File.join(series, "#{take}.mp4"), bytes)
      puts "clips0: #{take} written"
    end
  when "video"
    # video NAME TAKE:SECONDS ... [--beat WAV]: trim and size each clip, grade it lightly with
    # postpro (portrait preset, held grain), cross-fade the lot and lay the beat under it.
    flag = rest.index("--beat")
    beat = flag && rest.slice!(flag, 2).last
    shots = rest.map { |arg| take, seconds = arg.split(":"); [take, (seconds || 5).to_f] }
    abort "video needs TAKE:SECONDS clips" if shots.size < 2
    work = File.join(series, "video")
    FileUtils.mkdir_p(work, mode: 0o700)
    postpro = File.expand_path("../postpro/postpro.rb", __dir__)
    shots.each do |take, seconds|
      sized = File.join(work, "in_#{take}.mp4")
      graded = File.join(work, "g_#{take}.mp4")
      system("ffmpeg", "-y", "-loglevel", "error", "-i", File.join(series, "#{take}.mp4"), "-t", seconds.to_s,
             "-vf", "scale=768:1024:flags=lanczos,fps=24", "-an", "-c:v", "libx264", "-crf", "14", sized) or abort("prep #{take}")
      system("ruby", "-W0", postpro, "--video", sized, "--output", graded, "--preset", "portrait", "--grain-hold",
             in: File::NULL, out: File.join(work, "postpro_#{take}.log"), err: [:child, :out]) or abort("grade #{take}, see postpro_#{take}.log")
      puts "video0: #{take} graded"
    end
    graph, total = Studio::Lora::LikenessSeries.cut_filter(shots.map(&:last))
    cut = File.join(work, "cut.mp4")
    system("ffmpeg", "-y", "-loglevel", "error", *shots.flat_map { |take, _| ["-i", File.join(work, "g_#{take}.mp4")] },
           "-filter_complex", graph, "-map", "[v]", "-r", "24", "-c:v", "libx264", "-crf", "16", cut) or abort("cut failed")
    final = cut
    if beat
      final = File.join(work, "cut_beat.mp4")
      system("ffmpeg", "-y", "-loglevel", "error", "-i", cut, "-i", beat, "-filter_complex",
             "[1:a]atrim=0:#{total.ceil},afade=t=in:st=0:d=0.8,afade=t=out:st=#{(total - 1.8).round(2)}:d=1.8,volume=0.9[a]",
             "-map", "0:v", "-map", "[a]", "-c:v", "copy", "-c:a", "aac", "-b:a", "192k", "-shortest", final) or abort("mux failed")
    end
    puts "video0: #{final} (#{total.round(1)} s)"
  when "frames"
    Dir.glob(File.join(series, "*.mp4")).sort.each do |clip|
      frames = Studio::Lora::LikenessSeries.clip_frames(clip, File.join(series, "frames"))
      puts "frames0: #{File.basename(clip)} #{frames.size} frames"
    end
  end
end
