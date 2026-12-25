#!/usr/bin/env ruby
# frozen_string_literal: true

# promo — turn a set of portrait stills into one vertical motion-graphics clip
# with a soundtrack. This is the assembly step the selfie pipeline hands to:
# generate stills, then cut them into the piece the subject actually watches.
#
# The motion is a slow push (Ken Burns) on each still, a crossfade between
# stills, one film look over the whole piece and the dilla render underneath.
# It composes ffmpeg directly rather than going through Postpro's per-frame
# in-process grade, which is the right tool for a shot clip but measured over
# three minutes for a four-second 1080p clip.
#
#   ruby STUDIO/repligen/promo.rb --subject merethe --audio dilla.wav --out merethe.mp4
#   ruby STUDIO/repligen/promo.rb --still a.jpg --still b.jpg --preset dilla_heavy --out cut.mp4
#   ruby STUDIO/repligen/promo.rb api '{"action":"plan","stills":["a.jpg"]}'
#
# A render writes <name>.mp4 plus a .promo.json sidecar naming every input, the
# look, the timings and the ffmpeg argv, so the cut reproduces from its inputs.

require "json"
require "optparse"
require "fileutils"
require "open3"
require "rbconfig"
require "time"
require "yaml"
require_relative "api"
require_relative "output_paths"
require_relative "subprocess"

module Studio
  module Promo
    IMAGE_EXTENSIONS = %w[jpg jpeg png webp].freeze
    DEFAULT_SIZE = [1080, 1920].freeze
    DEFAULT_FPS = 30
    DEFAULT_STILL_SECONDS = 4.5
    DEFAULT_CROSSFADE = 1.0
    DEFAULT_CLIP_SECONDS = 12.0
    LOUDNESS_TARGET = -14.0

    # The video-grade catalogue is the one authority for looks shared by
    # Promo, Postpro and Dilla. A missing or malformed catalogue is a defect,
    # not a reason to silently render with a second, stale table.
    module_function

    def parse_video_presets(text)
      document = YAML.safe_load(
        text, permitted_classes: [], permitted_symbols: [], aliases: false
      )
      raise ArgumentError, "video grade catalogue must be a mapping" unless document.is_a?(Hash)
      raise ArgumentError, "unsupported video grade schema" unless document["schema"] == "postpro.video.v1"

      presets = document["presets"]
      raise ArgumentError, "video grade catalogue needs a presets mapping" unless presets.is_a?(Hash) && !presets.empty?

      presets.each_with_object({}) do |(name, spec), result|
        unless name.is_a?(String) && name.match?(/\A[a-z0-9_]+\z/) && spec.is_a?(Hash)
          raise ArgumentError, "invalid video preset entry: #{name.inspect}"
        end

        result[name] = validated_video_filters(name, spec).freeze
      end.freeze
    rescue Psych::Exception => error
      raise ArgumentError, "video grade catalogue is invalid: #{error.message}"
    end

    def validated_video_filters(name, spec)
      filters = spec["filters"]
      unless filters.is_a?(Array) && filters.all? { |filter| filter.is_a?(String) && !filter.strip.empty? }
        raise ArgumentError, "video preset #{name.inspect} needs a list of non-empty filter strings"
      end

      # A preset may name a .cube in the repository. Resolving it here keeps
      # the path out of the filter string, where a relative path would depend
      # on the caller's working directory.
      lut = spec["lut"]
      if lut
        raise ArgumentError, "video preset #{name.inspect} names an unreadable LUT" unless lut.is_a?(String)

        path = File.expand_path(lut, File.expand_path("../..", __dir__))
        raise ArgumentError, "video preset #{name.inspect} LUT is missing: #{path}" unless File.file?(path)

        # This build of ffmpeg names the option `file`; newer ones rename it
        # `filename`, and the older name is accepted by neither.
        filters += ["lut3d=file=#{path}:interp=tetrahedral"]
      end
      filters
    end

    # Preserve the public constant for existing callers, but derive it from
    # the canonical YAML once. The constant is an alias, never a second table.
    LOOKS = parse_video_presets(
      File.read(File.join(__dir__, "..", "photo", "postpro", "video.yml"), encoding: "UTF-8")
    )

    # Looks whose grade is Postpro's per-frame chain, not a filter string. The
    # catalogue names the Postpro preset and leaves `filters` empty so the look
    # is applied once, not twice.
    def parse_postpro_presets(text)
      document = YAML.safe_load(
        text, permitted_classes: [], permitted_symbols: [], aliases: false
      )
      presets = document.is_a?(Hash) ? document["presets"] : nil
      return {}.freeze unless presets.is_a?(Hash)

      presets.each_with_object({}) do |(name, spec), result|
        next unless spec.is_a?(Hash) && spec.key?("postpro")

        value = spec["postpro"]
        unless value.is_a?(String) && value.match?(/\A[a-z0-9_]+\z/)
          raise ArgumentError, "video preset #{name.inspect} names an invalid postpro preset"
        end
        unless Array(spec["filters"]).empty?
          raise ArgumentError, "video preset #{name.inspect} cannot combine postpro with ffmpeg filters"
        end

        result[name] = value
      end.freeze
    rescue Psych::Exception => error
      raise ArgumentError, "video grade catalogue is invalid: #{error.message}"
    end

    # Measured on a 32-frame 1080x1920 cut: 5.74 s of CPU per frame, 200 s wall.
    # A 37-second promo is 1110 frames, so the per-frame chain is a two-hour
    # render; the exported LUT is the same chain in one ffmpeg pass.
    POSTPRO_SECONDS_PER_FRAME = 6.0
    MAX_POSTPRO_FRAMES = Integer(ENV.fetch("STUDIO_PROMO_POSTPRO_MAX_FRAMES", "240"))

    POSTPRO_LOOKS = parse_postpro_presets(
      File.read(File.join(__dir__, "..", "photo", "postpro", "video.yml"), encoding: "UTF-8")
    )

    def postpro_for(name)
      POSTPRO_LOOKS[name.to_s]
    end

    def looks
      LOOKS
    end

    # The ffmpeg argument vector for one cut. Pure: no filesystem writes, so a
    # test can assert the whole graph without rendering.
    def build_args(stills: [], clips: [], audio:, out:, size: DEFAULT_SIZE, fps: DEFAULT_FPS,
                   still_seconds: DEFAULT_STILL_SECONDS, clip_seconds: DEFAULT_CLIP_SECONDS,
                   crossfade: DEFAULT_CROSSFADE, look: "dilla_heavy")
      segments = segments_for(stills:, clips:, still_seconds:, clip_seconds:)
      raise ArgumentError, "promo needs at least one still or clip" if segments.empty?
      raise ArgumentError, "promo needs an audio track" if audio.to_s.empty?

      width, height = size
      filters, current = video_filters(segments, width, height, fps, crossfade, look)
      audio_index = segments.length
      filters << "[#{audio_index}:a]loudnorm=I=#{format_num(LOUDNESS_TARGET)}:TP=-1.5:LRA=11[aout]"
      inputs = clip_inputs(segments, fps)

      [
        "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
        *inputs,
        "-i", audio,
        "-filter_complex", filters.join(";"),
        "-map", "[#{current}]", "-map", "[aout]",
        "-c:v", "libx264", "-preset", "medium", "-crf", "18",
        "-pix_fmt", "yuv420p", "-r", fps.to_s,
        "-c:a", "aac", "-b:a", "192k",
        "-movflags", "+faststart", "-shortest",
        out,
      ]
    end

    # Per-segment video chains joined by crossfades; returns the filters and
    # the label the final map must reference.
    def video_filters(segments, width, height, fps, crossfade, look)
      filters = []
      labels = []

      segments.each_with_index do |segment, index|
        chain = if segment.fetch(:kind) == "clip"
                  clip_chain(segment, width, height, fps)
                else
                  still_chain(segment, index, width, height, fps)
                end
        chain.concat(Array(look_filters(look)))
        filters << "[#{index}:v]#{chain.join(',')}[v#{index}]"
        labels << "v#{index}"
      end

      current = labels.first
      offsets = crossfade_offsets(segments, crossfade)
      labels.drop(1).each_with_index do |label, index|
        out_label = "x#{index}"
        filters << "[#{current}][#{label}]xfade=transition=fade" \
                   ":duration=#{format_num(crossfade)}:offset=#{format_num(offsets[index])}[#{out_label}]"
        current = out_label
      end
      [filters, current]
    end

    def clip_inputs(segments, fps)
      segments.flat_map do |segment|
        if segment.fetch(:kind) == "clip"
          # A clip is already motion: no loop, no still duration, just a trim to
          # the length the cut was planned around.
          ["-i", segment.fetch(:path)]
        else
          ["-loop", "1", "-framerate", fps.to_s, "-t", format_num(segment.fetch(:seconds)),
           "-i", segment.fetch(:path)]
        end
      end
    end

    # Clips lead and stills fill: motion carries the piece, a portrait holds it.
    def segments_for(stills: [], clips: [], still_seconds: DEFAULT_STILL_SECONDS,
                     clip_seconds: DEFAULT_CLIP_SECONDS)
      Array(clips).map { |path| { kind: "clip", path: path.to_s, seconds: Float(clip_seconds) } } +
        Array(stills).map { |path| { kind: "still", path: path.to_s, seconds: Float(still_seconds) } }
    end

    def still_chain(segment, index, width, height, fps)
      zoom = if index.even?
               "min(zoom+0.0006,1.14)"
             else
               "if(lte(zoom,1.0),1.14,max(1.001,zoom-0.0006))"
             end
      [
        "scale=#{width * 2}:#{height * 2}:force_original_aspect_ratio=increase",
        "crop=#{width * 2}:#{height * 2}",
        "zoompan=z='#{zoom}':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)'" \
        ":d=1:s=#{width}x#{height}:fps=#{fps}",
        "setsar=1",
      ]
    end

    # Fit a clip to the piece without distorting it, and hold it to the planned
    # length so the crossfade offsets stay exact.
    def clip_chain(segment, width, height, fps)
      [
        "trim=duration=#{format_num(segment.fetch(:seconds))}",
        "setpts=PTS-STARTPTS",
        "scale=#{width}:#{height}:force_original_aspect_ratio=increase",
        "crop=#{width}:#{height}",
        "fps=#{fps}",
        "setsar=1",
      ]
    end

    def look_filters(name)
      looks.fetch(name.to_s) do
        raise ArgumentError, "unknown look #{name.inspect}; known: #{looks.keys.sort.join(', ')}"
      end
    end

    # How long the piece runs before audio trims it, so a caller can match the
    # segment count to the track.
    def total_seconds(still_count, still_seconds: DEFAULT_STILL_SECONDS, crossfade: DEFAULT_CROSSFADE)
      return 0.0 if still_count <= 0

      (still_count * still_seconds) - ((still_count - 1) * crossfade)
    end

    def piece_seconds(segments, crossfade: DEFAULT_CROSSFADE)
      durations = Array(segments).map { |segment| segment.is_a?(Hash) ? Float(segment.fetch(:seconds)) : Float(segment) }
      return 0.0 if durations.empty?

      durations.sum - ((durations.length - 1) * crossfade)
    end

    # Each segment runs its own length, and a crossfade overlaps `crossfade` of
    # the previous one, so the k-th transition starts at the running total minus
    # k overlaps. Accepts segment hashes or a plain count of equal stills.
    def crossfade_offsets(segments, still_seconds = nil, crossfade = DEFAULT_CROSSFADE)
      if segments.is_a?(Array)
        crossfade = still_seconds.nil? ? DEFAULT_CROSSFADE : Float(still_seconds)
        durations = segments.map { |segment| segment.is_a?(Hash) ? Float(segment.fetch(:seconds)) : Float(segment) }
      else
        durations = Array.new(Integer(segments), Float(still_seconds || DEFAULT_STILL_SECONDS))
        crossfade = Float(crossfade)
      end
      return [] if durations.length < 2

      running = 0.0
      durations[0...-1].map do |seconds|
        running += seconds - crossfade
        running
      end
    end

    def format_num(value)
      number = value.to_f
      number == number.to_i ? number.to_i.to_s : format("%.3f", number).sub(/0+\z/, "").sub(/\.\z/, "")
    end

    def stills_for_subject(subject, root: nil)
      base = File.expand_path(root || File.join(__dir__, "..", "photo", "selfie", "lora"))
      directory = File.join(base, subject.to_s)
      raise ArgumentError, "no subject directory for #{subject.inspect}" unless File.directory?(directory)

      Dir.glob(File.join(directory, "#{subject}_selfie_*")).sort.select do |path|
        IMAGE_EXTENSIONS.include?(File.extname(path).delete(".").downcase) && File.file?(path)
      end
    end

    def clips_for_subject(subject, root: nil)
      base = File.expand_path(root || File.join(__dir__, "..", "photo", "selfie", "lora"))
      directory = File.join(base, subject.to_s)
      raise ArgumentError, "no subject directory for #{subject.inspect}" unless File.directory?(directory)

      Dir.glob(File.join(directory, "#{subject}_film_*.mp4")).sort.select { |path| File.file?(path) }
    end

    # What the cut should be made of, chosen without asking. Motion first: if
    # the subject has clips, they carry the piece. Otherwise the stills do.
    def segments_for_subject(subject, root: nil, still_seconds: DEFAULT_STILL_SECONDS,
                             clip_seconds: DEFAULT_CLIP_SECONDS)
      clips = clips_for_subject(subject, root:)
      return segments_for(clips:, clip_seconds:) unless clips.empty?

      segments_for(stills: stills_for_subject(subject, root:), still_seconds:)
    end

    def ffmpeg?
      @ffmpeg_checked ||= begin
        _, _, status = Studio::Subprocess.capture3("ffmpeg", "-version", timeout: 30)
        status.success?
      rescue Errno::ENOENT
        false
      end
    end

    def render(stills: [], clips: [], audio:, out:, look: "dilla_heavy", size: DEFAULT_SIZE,
               fps: DEFAULT_FPS, still_seconds: DEFAULT_STILL_SECONDS,
               clip_seconds: DEFAULT_CLIP_SECONDS, crossfade: DEFAULT_CROSSFADE, postpro: nil)
      raise "ffmpeg is not on PATH" unless ffmpeg?
      raise ArgumentError, "audio not found: #{audio}" unless File.file?(audio)

      segments = segments_for(stills:, clips:, still_seconds:, clip_seconds:)
      missing = segments.map { |segment| segment.fetch(:path) }.reject { |path| File.file?(path) }
      raise ArgumentError, "segment not found: #{missing.first}" unless missing.empty?

      postpro_preset = (postpro || postpro_for(look))&.to_s
      admit_postpro_frames!(postpro_preset, segments, fps)
      final = File.expand_path(out)
      cut = postpro_preset ? final.sub(/\.mp4\z/, ".ungraded.mp4") : final
      FileUtils.mkdir_p(File.dirname(final))
      args = build_args(stills:, clips:, audio:, out: cut, size:, fps:, still_seconds:,
                        clip_seconds:, crossfade:, look:)
      _, err, status = Studio::Subprocess.capture3(*args, timeout: 1800)
      raise "ffmpeg failed to write #{cut}: #{err.lines.last.to_s.strip}" unless status.success? && File.file?(cut)

      if postpro_preset
        grade_cut(cut, final, preset: postpro_preset)
        File.unlink(cut)
      end

      write_sidecar(final, segments:, audio:, look:, size:, fps:, still_seconds:, clip_seconds:,
                    crossfade:, args:, postpro: postpro_preset)
      final
    end

    def admit_postpro_frames!(postpro_preset, segments, fps)
      return unless postpro_preset

      expected = (segments.sum { |segment| segment.fetch(:seconds) } * fps).round
      return if expected <= MAX_POSTPRO_FRAMES

      raise ArgumentError,
            "postpro grades #{expected} frames; the full chain costs about " \
            "#{POSTPRO_SECONDS_PER_FRAME}s per 1080x1920 frame, so the cut is " \
            "over the #{MAX_POSTPRO_FRAMES}-frame ceiling. Use a LUT look " \
            "(dilla_print) for long pieces, or raise the ceiling deliberately."
    end

    # The same per-frame chain a still gets, applied to the finished cut. The
    # catalogue's look filters are empty for such a preset, so the print look is
    # applied exactly once, here.
    def grade_cut(source, out, preset:)
      script = File.expand_path("../photo/postpro/postpro.rb", __dir__)
      raise "postpro is missing: #{script}" unless File.file?(script)

      frames = video_frames(source)
      environment = Studio::Subprocess.environment.merge(
        "POSTPRO_VIDEO_MAX_FRAMES" => [[frames, 1].max, 10_000].min.to_s,
        "POSTPRO_VIDEO_MAX_SECONDS" => [[frames + 180, 5].max, 3_600].min.to_s
      )
      _, err, status = Studio::Subprocess.capture3(RbConfig.ruby, script,
                                                   "--video", source, "--output", out, "--preset", preset,
                                                   timeout: 3600, env: environment)
      raise "postpro failed to grade #{source}: #{err.lines.last.to_s.strip}" unless status.success? && File.file?(out)

      out
    end

    def video_frames(path)
      output, _, status = Studio::Subprocess.capture3(
        "ffprobe", "-v", "error", "-select_streams", "v:0",
        "-show_entries", "stream=nb_frames,r_frame_rate:format=duration",
        "-of", "json", path, timeout: 60
      )
      raise "ffprobe could not read #{path}" unless status.success?

      document = JSON.parse(output)
      stream = Array(document["streams"]).first || {}
      frames = stream["nb_frames"].to_s
      return frames.to_i if frames.match?(/\A\d+\z/)

      rate = stream["r_frame_rate"].to_s
      fps = if rate.include?("/")
              numerator, denominator = rate.split("/").map(&:to_f)
              denominator.to_f.zero? ? 0.0 : numerator / denominator
            else
              rate.to_f
            end
      (fps * document.dig("format", "duration").to_f).round
    rescue JSON::ParserError => error
      raise "ffprobe returned invalid JSON for #{path}: #{error.message}"
    end

    def write_sidecar(out, segments:, audio:, look:, size:, fps:, still_seconds:, clip_seconds:,
                      crossfade:, args:, postpro: nil)
      path = out.sub(/\.mp4\z/, "") + ".promo.json"
      stills = segments.select { |segment| segment.fetch(:kind) == "still" }.map { |segment| segment.fetch(:path) }
      clips = segments.select { |segment| segment.fetch(:kind) == "clip" }.map { |segment| segment.fetch(:path) }
      report = {
        "engine" => "promo",
        "created_at" => Time.now.utc.iso8601,
        "look" => look,
        "postpro" => postpro,
        "size" => size,
        "fps" => fps,
        "still_seconds" => still_seconds,
        "clip_seconds" => clip_seconds,
        "crossfade_seconds" => crossfade,
        "still_count" => stills.length,
        "clip_count" => clips.length,
        "duration_seconds" => piece_seconds(segments, crossfade:),
        "segments" => segments.map { |segment| { "kind" => segment.fetch(:kind), "path" => segment.fetch(:path), "seconds" => segment.fetch(:seconds) } },
        "stills" => stills,
        "clips" => clips,
        "audio" => audio,
        "output" => out,
        "ffmpeg_argv" => args,
      }
      File.write(path, JSON.pretty_generate(report) + "\n")
      path
    end

    module CLI
      module_function

      def run(argv)
        return Studio::Api.respond(api_actions, argv:) if Studio::Api.requested?(argv)

        options = default_cli_options
        build_option_parser(options).parse!(argv)

        if options[:list_looks]
          puts Studio::Promo.looks.keys.sort
          exit 0
        end

        begin
          adopt_subject_segments(options)
        rescue ArgumentError => e
          abort "promo: #{e.message}"
        end
        abort_unless_renderable!(options)

        report_render(options)
      end

      def default_cli_options
        { stills: [], clips: [], size: DEFAULT_SIZE, fps: DEFAULT_FPS,
          still_seconds: DEFAULT_STILL_SECONDS, clip_seconds: DEFAULT_CLIP_SECONDS,
          crossfade: DEFAULT_CROSSFADE, look: "dilla_heavy" }
      end

      def build_option_parser(options)
        OptionParser.new do |opts|
          opts.banner = "usage: ruby STUDIO/repligen/promo.rb --still FILE... --audio TRACK --out FILE.mp4"
          opts.on("--still FILE", "a still to include (repeatable)") { |value| options[:stills] << value }
          opts.on("--clip FILE", "a clip to include (repeatable)") { |value| options[:clips] << value }
          opts.on("--subject NAME", "take the subject's clips, or failing those their stills, under STUDIO/photo/selfie") { |value| options[:subject] = value }
          opts.on("--audio FILE", "soundtrack (dilla.wav and friends)") { |value| options[:audio] = value }
          opts.on("--out FILE", "write the MP4 here") { |value| options[:out] = value }
          opts.on("--look NAME", "film look from video.yml (default dilla_heavy)") { |value| options[:look] = value }
          opts.on("--seconds N", Float, "seconds per still (default #{DEFAULT_STILL_SECONDS})") { |value| options[:still_seconds] = value }
          opts.on("--clip-seconds N", Float, "seconds taken from each clip (default #{DEFAULT_CLIP_SECONDS})") { |value| options[:clip_seconds] = value }
          opts.on("--crossfade N", Float, "crossfade seconds (default #{DEFAULT_CROSSFADE})") { |value| options[:crossfade] = value }
          opts.on("--size WxH", "frame size (default #{DEFAULT_SIZE.join('x')})") do |value|
            width, height = value.split("x").map(&:to_i)
            options[:size] = [width, height]
          end
          opts.on("--fps N", Integer, "frames per second (default #{DEFAULT_FPS})") { |value| options[:fps] = value }
          opts.on("--looks", "list the available looks and exit") { options[:list_looks] = true }
          opts.on("-h", "--help") { puts opts; exit 0 }
        end
      end

      def adopt_subject_segments(options)
        return unless options[:subject] && options[:stills].empty? && options[:clips].empty?

        chosen = Studio::Promo.segments_for_subject(options[:subject])
        options[:clips] = chosen.select { |segment| segment.fetch(:kind) == "clip" }.map { |segment| segment.fetch(:path) }
        options[:stills] = chosen.select { |segment| segment.fetch(:kind) == "still" }.map { |segment| segment.fetch(:path) }
      end

      def abort_unless_renderable!(options)
        abort "promo: no stills or clips (use --still, --clip or --subject)" if options[:stills].empty? && options[:clips].empty?
        abort "promo: --audio is required" unless options[:audio]
        abort "promo: --out is required" unless options[:out]
      end

      def report_render(options)
        out = Studio::Promo.render(**options.reject { |key, _| key == :list_looks || key == :subject })
        segments = Studio::Promo.segments_for(stills: options[:stills], clips: options[:clips],
                                              still_seconds: options[:still_seconds],
                                              clip_seconds: options[:clip_seconds])
        puts "promo: #{out} (#{format('%.1f', Studio::Promo.piece_seconds(segments, crossfade: options[:crossfade]))}s, " \
             "#{options[:clips].length} clips, #{options[:stills].length} stills)"
      end

      def api_actions
        {
          "looks" => ->(_request) { Studio::Promo.looks.keys.sort },
          "plan" => ->(request) { plan(request) },
        }
      end

      def plan(request)
        stills = Array(request["stills"]).map(&:to_s)
        clips = Array(request["clips"]).map(&:to_s)
        if stills.empty? && clips.empty? && request["subject"]
          chosen = Studio::Promo.segments_for_subject(request["subject"])
          clips = chosen.select { |segment| segment.fetch(:kind) == "clip" }.map { |segment| segment.fetch(:path) }
          stills = chosen.select { |segment| segment.fetch(:kind) == "still" }.map { |segment| segment.fetch(:path) }
        end
        segments = Studio::Promo.segments_for(stills:, clips:)
        {
          "look" => request.fetch("look", "dilla_heavy"),
          "clip_count" => clips.length,
          "clips" => clips,
          "still_count" => stills.length,
          "stills" => stills,
          "duration_seconds" => Studio::Promo.piece_seconds(segments),
          "looks" => Studio::Promo.looks.keys.sort,
        }
      end
    end
  end
end

Studio::Promo::CLI.run(ARGV) if $PROGRAM_NAME == __FILE__
