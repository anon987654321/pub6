# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "securerandom"
require "time"
require "tmpdir"
require "vips"

require_relative "../repligen/subprocess"
require_relative "judge"

begin
  require_relative "../postpro/depth"
rescue LoadError => e
  warn "apparatus: depth binding unavailable (#{e.message}); the warp falls back to postpro's own cues"
end

module Studio
  module Visual
    # Operations no camera performs, run on a subject's filmed clips with
    # ffmpeg and vips alone.
    #
    # Every break in moving-image history came from misusing the apparatus
    # rather than improving it: Muybridge's tripwire rows, Marey's single plate,
    # the slit-scan in 2001, Rybczynski's thirty-six loops in one room. A
    # generative model learns from human footage and interpolates inside it, so
    # it cannot supply the break. It can only work on what these pieces hand it.
    #
    # Each piece isolates one such break, and each is cheap enough to throw
    # away:
    #
    #   slit_scan     one frame reads its columns from sixty different moments,
    #                 so a body becomes a ribbon of its own time.
    #   motion_draw   every frame is the running average of all frames before
    #                 it: an exposure that never closes.
    #   envelope_cut  segment lengths follow the energy of the bed rather than a
    #                 beat grid, so the cut lands where the sound does.
    class Apparatus
      WIDTH = 1080
      HEIGHT = 1920
      FPS = 24
      SECONDS = 10
      # Frames of time the shear spans across the width, and the column strip
      # copied per step. A wider strip is faster and coarser.
      SHEAR = 60
      STRIP = 6
      # How sharply the shear accelerates across the width. A linear shear
      # crawls at the edges and bands; a curve spends its time where the eye
      # reads motion. 1.0 would be the old straight ramp.
      CURVE = 1.7
      # The shear assembles at half the delivery size; the encode upscales.
      # Quarter size stepped 18 px of time per column, which is what banded.
      ASSEMBLY = 0.5
      AUDIO = File.expand_path("../dilla/dilla.wav", __dir__)
      # The same house print the stills get, as Postpro's exported LUT plus
      # temporal grain in the encode pass. The full per-frame chain costs about
      # six seconds a frame at delivery size, so a ten-second piece would take
      # twenty-five minutes; the LUT is that chain in one pass.
      PRINT = "lut3d=file=#{File.expand_path("house.cube", __dir__)}:interp=tetrahedral," \
              "noise=alls=3:allf=t+u,eq=contrast=1.04:saturation=1.05"
      # How far the depth warp pushes in, as a fraction of frame width, and how
      # many poses a chronophotograph holds.
      PUSH = 0.30
      POSES = 12

      def initialize(subject:, directory: nil, audio: AUDIO, seconds: SECONDS, shear: SHEAR, resume: false)
        @subject = subject.to_s
        raise ArgumentError, "subject must be a simple directory name" unless @subject.match?(/\A[a-zA-Z0-9_-]+\z/)

        @directory = directory || __dir__
        @audio = audio
        @seconds = seconds
        @shear = shear
        @resume = resume ? true : false
      end

      def run
        unless File.file?(@audio)
          raise ArgumentError, "audio not found: #{@audio}; build STUDIO/dilla/dilla.wav first"
        end

        clips = source_clips
        raise "no filmed clips for #{@subject} in #{@directory}" if clips.empty?

        pieces = {
          "slit_scan" => slit_scan(clips.first),
          "dual_slit" => dual_slit(clips.first, clips.last),
          "motion_draw" => motion_draw(clips.first),
          "chronophoto" => chronophoto(clips.first),
          "envelope_cut" => envelope_cut(clips),
        }
        still = latest_still
        pieces["depth_warp"] = depth_warp(still) if still
        pieces
      end

      # The newest developed still for this subject that the ledger did not
      # reject. A rejected capture is not a source.
      def latest_still
        ledger = File.join(@directory, @subject, "ledger.jsonl")
        Dir.glob(File.join(@directory, "postpro_*#{@subject}*.png"))
           .sort_by { |path| File.mtime(path) }
           .reverse
           .find { |path| !Studio::Lora::Judge.rejected?(path, ledger:) }
      end

      # The newest four takes, in the order they were filmed. Older takes stay
      # on disk for comparison and must not enter a new piece.
      def source_clips
        Dir.glob(File.join(@directory, "#{@subject}_film_*.mp4"))
           .sort_by { |path| File.mtime(path) }
           .last(4)
      end

      # A moving slit: output frame t takes column x from frame t plus the
      # offset that column implies. Frames come back through vips, because the
      # operation is per-column and ffmpeg has no expression that reaches
      # across frames by column.
      def slit_scan(clip, out: output_path("slit_scan"))
        publish_piece("slit_scan", out, sources: [clip, house_lut_path]) do |staged|
          render_slit_scan(clip, out: staged)
        end
      end

      def render_slit_scan(clip, out:)
        Dir.mktmpdir("slit") do |tmp|
          small = [(WIDTH * ASSEMBLY).round, (HEIGHT * ASSEMBLY).round]
          frames = extract_frames(clip, tmp, small)
          raise "no frames decoded from #{clip}" if frames.empty?

          shots = File.join(tmp, "out")
          FileUtils.mkdir_p(shots)
          width, height = small
          steps = (width.to_f / STRIP).ceil

          frames.each_with_index do |frame, index|
            image = vips_image(frame)
            (0...steps).each do |step|
              x = step * STRIP
              take = [STRIP, width - x].min
              source = frames[(index + shear_offset(step, steps)) % frames.length]
              image = image.insert(vips_image(source).crop(x, 0, take, height), x, 0)
            end
            image.write_to_file(File.join(shots, format("o_%05d.png", index)))
          end

          encode(File.join(shots, "o_%05d.png"), out, upscale: true)
        end
        finish("slit_scan", out, "shear" => @shear, "curve" => CURVE,
                                   "assembly" => ASSEMBLY, "strip" => STRIP, "clip" => clip)
      end

      # A camera that never existed. One still plus a depth plane yields
      # parallax as the lens pushes in: near pixels move further than far ones,
      # which a still cannot do and a flat zoom cannot fake.
      def depth_warp(still, out: output_path("depth_warp"))
        publish_piece("depth_warp", out, sources: [still, house_lut_path]) do |staged|
          render_depth_warp(still, out: staged)
        end
      end

      def render_depth_warp(still, out:)
        image = Vips::Image.new_from_file(still, access: :random)
        base = fitted(image)
        plane, depth_source = depth_plane(base)
        coords = Vips::Image.xyz(base.width, base.height)
        x = coords[0].cast("float")
        y = coords[1].cast("float")
        centre_x = base.width / 2.0
        centre_y = base.height / 2.0
        frames = (@seconds * FPS).round

        Dir.mktmpdir("warp") do |tmp|
          shots = Dir.mktmpdir("frames", tmp)
          frames.times do |index|
            phase = index.to_f / frames
            push = 0.02 + (PUSH * phase**2)
            sway = 0.015 * Math.sin(phase * 2 * Math::PI)
            dx = ((x - centre_x) * push * plane) + (plane * (sway * base.width))
            dy = (y - centre_y) * push * plane * 0.35
            index_image = Vips::Image.bandjoin([x + dx, y + dy]).cast("float")
            base.mapim(index_image).write_to_file(File.join(shots, format("o_%05d.png", index)))
          end
          encode(File.join(shots, "o_%05d.png"), out)
        end
        finish("depth_warp", out, "still" => still, "push" => PUSH, "depth" => depth_source)
      end

      # Two takes, one surface. Columns left of a sweeping edge read from the
      # first clip, columns right read from the second, and both are sheared
      # through time. Neither take survives as itself.
      def dual_slit(first, second, out: output_path("dual_slit"))
        publish_piece("dual_slit", out, sources: [first, second, house_lut_path]) do |staged|
          render_dual_slit(first, second, out: staged)
        end
      end

      def render_dual_slit(first, second, out:)
        size = [(WIDTH * ASSEMBLY).round, (HEIGHT * ASSEMBLY).round]
        width, height = size
        steps = (width.to_f / STRIP).ceil

        Dir.mktmpdir("dual") do |tmp|
          left = extract_frames(first, tmp, size)
          right = extract_frames(second, tmp, size)
          frames = [left.length, right.length].min
          raise "no frames decoded for the dual slit" if frames.zero?

          shots = File.join(tmp, "out")
          FileUtils.mkdir_p(shots)
          frames.times do |index|
            dual_slit_shot(index, left, right, steps:).write_to_file(File.join(shots, format("o_%05d.png", index)))
          end
          encode(File.join(shots, "o_%05d.png"), out, upscale: true)
        end
        finish("dual_slit", out, "first" => first, "second" => second, "shear" => @shear,
                                   "curve" => CURVE, "assembly" => ASSEMBLY)
      end

      # One output frame of the dual slit: each column strip is sheared through
      # time and taken from the take its side of the sweeping edge selects.
      def dual_slit_shot(index, left, right, steps:)
        frames = [left.length, right.length].min
        width, height = [(WIDTH * ASSEMBLY).round, (HEIGHT * ASSEMBLY).round]
        edge = 0.15 + (0.70 * index / frames)
        image = vips_image(left[index])
        steps.times do |step|
          x = step * STRIP
          take = [STRIP, width - x].min
          source = (x.to_f / width) < edge ? left : right
          frame = vips_image(source[(index + shear_offset(step, steps)) % frames])
          image = image.insert(frame.crop(x, 0, take, height), x, 0)
        end
        image
      end

      # Marey's plate: one surface, many moments. Each sampled pose is stacked
      # only where the subject moved, so the body repeats and the room stays
      # still. A single frame that holds twelve seconds.
      def chronophoto(clip, out: output_path("chronophoto", ext: "png"), poses: POSES)
        publish_piece("chronophoto", out, sources: [clip], parameters: { "poses" => poses }) do |staged|
          render_chronophoto(clip, out: staged, poses:)
        end
      end

      def render_chronophoto(clip, out:, poses:)
        Dir.mktmpdir("chrono") do |tmp|
          frames = extract_frames(clip, tmp, [(WIDTH * ASSEMBLY).round, (HEIGHT * ASSEMBLY).round])
          raise "no frames decoded from #{clip}" if frames.empty?

          picks = (0...poses).map { |i| frames[(i * frames.length / poses).floor] }
          base = vips_image(picks.first)
          plate = base
          picks.drop(1).each do |path|
            frame = vips_image(path)
            moved = (frame - base).abs.colourspace("b-w").linear(1.0 / 24.0, 0.0)
            mask = (moved > 0.06).ifthenelse(1.0, 0.0).gaussblur(0.8)
            seen = frame * mask.bandjoin([mask, mask])
            plate = (plate > seen).ifthenelse(plate, seen)
          end
          plate.resize(WIDTH.to_f / plate.width).write_to_file(out)
        end
        finish("chronophoto", out, "clip" => clip, "poses" => poses)
      end

      # Exposure that never closes. `tblend=average` keeps the running mean, so
      # anything that moves leaves a trace and anything still stays solid.
      def motion_draw(clip, out: output_path("motion_draw"))
        publish_piece("motion_draw", out, sources: [clip]) do |staged|
          render_motion_draw(clip, out: staged)
        end
      end

      def render_motion_draw(clip, out:)
        argv = [
          "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
          "-i", clip, "-t", @seconds.to_s,
          "-vf", "scale=#{WIDTH}:#{HEIGHT}:force_original_aspect_ratio=increase," \
                 "crop=#{WIDTH}:#{HEIGHT},fps=#{FPS},tblend=all_mode=average," \
                 "eq=contrast=1.08:saturation=0.8:gamma=1.02,vignette=PI/5",
          "-an", "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p", out
        ]
        shell(argv)
        finish("motion_draw", out, "exposure" => "running average", "clip" => clip, "argv" => argv)
      end

      # Segment lengths from the bed's own energy. Each boundary sits on a rise,
      # so the picture changes when the music does rather than on a count. The
      # last boundary stops at the material available, because a clip cannot
      # give more seconds than it has.
      def envelope_cut(clips, out: output_path("envelope_cut"))
        publish_piece("envelope_cut", out, sources: [*clips, @audio]) do |staged|
          render_envelope_cut(clips, out: staged)
        end
      end

      def render_envelope_cut(clips, out:)
        levels = envelope
        bounds = boundaries(levels, segments: clips.length, ceiling: @seconds)
        lengths = bounds.each_cons(2).map { |a, b| (b - a).round(2) }
        raise "the bed is too short for #{clips.length} segments" if lengths.empty?

        Dir.mktmpdir("cut") do |tmp|
          segments = clips.first(lengths.length).each_with_index.map do |clip, index|
            envelope_segment(tmp, clip, lengths[index], index)
          end
          mix_envelope_segments(segments, lengths, out)
          finish("envelope_cut", out, "boundaries" => bounds, "lengths" => lengths,
                                     "segments" => segments.length, "audio" => @audio)
        end
      end

      # One bed-aligned take, cut to its segment length at the delivery frame.
      def envelope_segment(tmp, clip, seconds, index)
        path = File.join(tmp, format("seg_%02d.mp4", index))
        shell([
          "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
          "-i", clip, "-t", seconds.to_s,
          "-vf", "scale=#{WIDTH}:#{HEIGHT}:force_original_aspect_ratio=increase," \
                 "crop=#{WIDTH}:#{HEIGHT},fps=#{FPS},setsar=1",
          "-an", "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p", path
        ])
        path
      end

      # Concatenate the takes and lay the dilla bed underneath, loudness-normalised.
      def mix_envelope_segments(segments, lengths, out)
        total = lengths.sum
        inputs = segments.flat_map { |path| ["-i", path] }
        concat = segments.each_index.map { |i| "[#{i}:v]" }.join + "concat=n=#{segments.length}:v=1:a=0[v]"
        shell([
          "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
          *inputs, "-i", @audio,
          "-filter_complex", concat,
          "-map", "[v]", "-map", "#{segments.length}:a",
          "-t", total.to_s, "-af", "loudnorm=I=-16:TP=-1.5:LRA=11,afade=t=out:st=#{total - 1}:d=1",
          "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p",
          "-c:a", "aac", "-b:a", "192k", "-shortest", out
        ])
      end

      # Root-mean-square energy of the bed per quarter second, mono at 8 kHz.
      def envelope(rate: 8000, window: 0.25)
        pcm, _stderr, status = Studio::Subprocess.capture3(
          Studio::Subprocess.environment,
          "ffmpeg", "-nostdin", "-loglevel", "error",
          "-i", @audio, "-ac", "1", "-ar", rate.to_s, "-f", "s16le", "-",
          timeout: 300
        )
        raise "could not read #{@audio}" unless status.success?

        samples = pcm.unpack("s<*")
        size = (rate * window).round
        samples.each_slice(size).map do |slice|
          Math.sqrt(slice.sum { |value| value.to_f**2 } / slice.length)
        end
      end

      # Boundaries on the rises, each gap between a floor and the length of one
      # clip. The floor keeps a segment readable; the ceiling keeps it honest,
      # because a clip cannot give more seconds than it holds.
      def boundaries(levels, rise: 1.35, gap: 4.0, minimum: 3.0, segments: 4, ceiling: 10.0)
        # A floor longer than the ceiling would make every gap unsatisfiable.
        minimum = [minimum, ceiling / 2.0].min
        window = [levels.length * 0.25, segments * ceiling].min
        last = (window / 0.25).floor
        rises = levels.each_cons(2).each_with_index.select { |(a, b), _| b / [a, 1.0].max >= rise }
                      .map { |_, index| index + 1 }
                      .select { |index| index < last }

        picked = []
        rises.each do |index|
          next if picked.any? { |at| (at - index).abs * 0.25 < gap }

          picked << index
        end
        picks = picked.sort.first(segments - 1)
        picks = (1...segments).map { |i| (last * i / segments) } if picks.length < segments - 1

        bounds = [0.0]
        picks.each do |index|
          at = (index * 0.25).round(2)
          at = [at, bounds.last + minimum].max
          at = [at, bounds.last + ceiling].min
          bounds << at.round(2)
        end
        bounds << [window, bounds.last + ceiling].min
        bounds.pop if bounds.length > 2 && (bounds.last - bounds[-2]) < minimum
        bounds
      end

      def extract_frames(clip, tmp, size)
        # The frames must outlive the block, so this directory is removed with
        # the parent temp tree rather than on return.
        dir = Dir.mktmpdir("frames", tmp)
        shell([
          "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
          "-i", clip, "-t", @seconds.to_s, "-vf", "scale=#{size[0]}:#{size[1]},fps=#{FPS}",
          File.join(dir, "f_%05d.png")
        ])
        Dir.glob(File.join(dir, "f_*.png")).sort
      end

      def encode(pattern, out, upscale: false)
        filter = [upscale ? "scale=#{WIDTH}:#{HEIGHT}:flags=lanczos" : nil, PRINT].compact.join(",")
        shell([
          "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
          "-framerate", FPS.to_s, "-i", pattern, "-vf", filter,
          "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p", out
        ])
      end

      # Depth 0-1 with near bright, at the delivery size, from the local
      # estimator or a radial cue when the model is absent.
      def depth_plane(image)
        plane = Postpro::Depth.near(image) if defined?(Postpro::Depth)
        return [radial_plane(image), "radial"] unless plane

        plane = plane.resize(WIDTH.to_f / plane.width) if plane.width < WIDTH
        # The estimator returns 0..1 floats, not 0..255 samples. Normalising by
        # its own range keeps the warp correct whichever scale it hands back.
        low = plane.min
        span = plane.max - low
        span = 1.0 if span.abs < 1e-6
        [plane.linear(1.0 / span, -low / span).copy(interpretation: :"b-w"), "estimator"]
      end

      # Without the estimator, a centred ramp is still a real parallax cue: the
      # subject pushes forward and the edges trail. It is a proxy, and the
      # sidecar says so.
      def radial_plane(image)
        coords = Vips::Image.xyz(image.width, image.height)
        cx = image.width / 2.0
        cy = image.height / 2.0
        dx = (coords[0] - cx) / cx
        dy = (coords[1] - cy) / cy
        # Squared radius is monotonic and avoids a sqrt op this libvips
        # build does not carry; the falloff shape is not load-bearing.
        radius = (dx * dx) + (dy * dy)
        radius.linear(-0.5, 1.0).copy(interpretation: :"b-w")
      end

      # Time offset for a column, accelerating across the width.
      def shear_offset(step, steps)
        ((step.to_f / [steps - 1, 1].max)**CURVE * @shear).round
      end

      # Scale and crop to the delivery frame without letterboxing.
      def fitted(image)
        scale = [WIDTH.to_f / image.width, HEIGHT.to_f / image.height].max
        scaled = image.resize(scale)
        scaled.crop((scaled.width - WIDTH) / 2, (scaled.height - HEIGHT) / 2, WIDTH, HEIGHT)
      end

      def vips_image(path)
        Vips::Image.new_from_file(path, access: :sequential)
      end

      def output_path(name, ext: "mp4")
        path = File.join(@directory, "#{@subject}_#{name}.#{ext}")
        return path unless path_present?(path) || path_present?("#{path}.json")
        return path if kept?(path)

        raise "refusing to overwrite #{path}"
      end

      private :render_slit_scan, :render_depth_warp, :render_dual_slit, :render_chronophoto, :render_motion_draw, :render_envelope_cut

      def house_lut_path
        File.expand_path("house.cube", __dir__)
      end

      def path_present?(path)
        File.exist?(path) || File.symlink?(path)
      end

      def regular_file?(path)
        !File.symlink?(path) && File.file?(path) && File.size(path).positive?
      end

      def file_identity(path)
        { "path" => File.expand_path(path), "sha256" => Digest::SHA256.file(path).hexdigest }
      end

      def piece_identity(kind, sources, parameters)
        {
          "kind" => kind, "subject" => @subject, "seconds" => @seconds, "shear" => @shear,
          "parameters" => parameters, "sources" => sources.map { |path| file_identity(path) },
          "renderer_sha256" => Digest::SHA256.file(__FILE__).hexdigest
        }
      end

      # Legacy receipts lack a digest and cannot prove completion. Never
      # silently replace or adopt their outputs, even in resume mode.
      def kept?(path, identity: nil)
        receipt = "#{path}.json"
        return false unless @resume && regular_file?(path) && regular_file?(receipt)

        data = JSON.parse(File.read(receipt))
        return false unless data.is_a?(Hash) && data["publication_version"] == 2
        return false unless data["output"] == path.to_s && data["subject"] == @subject
        return false unless data["identity"].is_a?(Hash) && (!identity || data["identity"] == identity)

        data["output_sha256"] == Digest::SHA256.file(path).hexdigest
      rescue JSON::ParserError, SystemCallError, ArgumentError
        false
      end

      def publish_piece(kind, out, sources:, parameters: {})
        stage = "admission"
        identity = piece_identity(kind, sources, parameters)
        return out if kept?(out, identity:)

        if path_present?(out) || path_present?("#{out}.json")
          raise "refusing to overwrite #{out}: missing, mismatched or invalid receipt"
        end

        stage = "staging"
        Dir.mktmpdir(".apparatus-", File.dirname(out)) do |tmp|
          staged = File.join(tmp, File.basename(out))
          stage = "render"
          yield staged
          stage = "validation"
          validate_media!(staged)
          raise "apparatus inputs changed during rendering" unless identity == piece_identity(kind, sources, parameters)

          stage = "seal"
          seal_piece(staged, out, identity)
          stage = "publication"
          link_piece(staged, out)
        end
        out
      rescue StandardError => error
        record_failure(kind, out, stage, error)
        raise
      end

      # Keep failure receipts independent of successful media receipts. Publish
      # exclusively from a private staging directory; never mask the original
      # error if the destination is unwritable. Do not store raw child output.
      def record_failure(kind, out, stage, error)
        directory = File.dirname(out)
        name = ".#{File.basename(out)}.failure-#{SecureRandom.uuid}.json"
        data = {
          "kind" => kind, "status" => "FAIL", "stage" => stage,
          "error_class" => error.class.name, "created_at" => Time.now.utc.iso8601
        }
        Dir.mktmpdir(".apparatus-receipt-", directory) do |tmp|
          receipt = File.join(tmp, name)
          File.open(receipt, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
            file.write(JSON.pretty_generate(data))
            file.flush
            file.fsync
          end
          File.link(receipt, File.join(directory, name))
        end
      rescue StandardError => receipt_error
        warn "apparatus: failure receipt unavailable (#{receipt_error.class})"
      end

      def validate_media!(path)
        raise "apparatus produced no media" unless regular_file?(path)

        stdout, stderr, status = Studio::Subprocess.capture3(
          "ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height",
          "-of", "json", path, timeout: 60
        )
        raise "apparatus media probe failed: #{stderr.strip}" unless status.success?

        streams = JSON.parse(stdout).fetch("streams", [])
        unless streams.any? { |stream| stream.values_at("width", "height") == [WIDTH, HEIGHT] }
          raise "apparatus media has no delivery-size visual stream"
        end

        decode_media!(path)
      end

      # A container header is not proof that its frames decode. Read every
      # selected visual and audio packet; require a completed, nonempty decode.
      def decode_media!(path)
        progress, stderr, status = Studio::Subprocess.capture3(
          "ffmpeg", "-nostdin", "-v", "error", "-xerror", "-err_detect", "explode",
          "-i", path, "-map", "0:v:0", "-map", "0:a?", "-progress", "pipe:1",
          "-nostats", "-f", "null", "-", timeout: 300
        )
        frames = progress.scan(/^frame=\s*(\d+)\s*$/).last&.first.to_i
        unless status.success? && frames.positive? && progress.lines.any? { |line| line.strip == "progress=end" }
          raise "apparatus media decode failed: #{stderr.lines.last.to_s.strip}"
        end
      end

      def seal_piece(staged, out, identity)
        receipt = "#{staged}.json"
        raise "apparatus produced no receipt" unless regular_file?(receipt)

        data = JSON.parse(File.read(receipt))
        data.merge!("publication_version" => 2, "validation" => "full_decode",
                    "output" => out.to_s, "identity" => identity,
                    "output_sha256" => Digest::SHA256.file(staged).hexdigest)
        File.write(receipt, JSON.pretty_generate(data))
        File.chmod(0o600, staged)
        File.chmod(0o600, receipt)
      end

      # The staging directory is private and on the destination filesystem.
      # Hard-link publication is exclusive, including for dangling symlinks.
      # If the second link fails, retain the unreceipted media and refuse resume.
      def link_piece(staged, out)
        File.link(staged, out)
        File.link("#{staged}.json", "#{out}.json")
      rescue Errno::EEXIST
        raise "refusing to overwrite #{out} or its receipt"
      end

      private :house_lut_path, :path_present?, :regular_file?, :file_identity, :piece_identity,
              :kept?, :publish_piece, :record_failure, :validate_media!, :decode_media!, :seal_piece, :link_piece

      # The sidecar is the provenance: what was done, to what, with which
      # numbers, so a piece reproduces from its own record.
      def finish(kind, out, record)
        raise "ffmpeg wrote no #{out}" unless File.file?(out)

        File.chmod(0o600, out)
        sidecar = "#{out}.json"
        File.write(sidecar, JSON.pretty_generate(
                              "kind" => kind, "subject" => @subject, "output" => out,
                              "size" => [WIDTH, HEIGHT], "fps" => FPS, "seconds" => @seconds,
                              "created_at" => Time.now.utc.iso8601, "print" => "house_lut", **record
                            ))
        File.chmod(0o600, sidecar)
        out
      end

      def shell(argv, timeout: 900)
        _stdout, stderr, status = Studio::Subprocess.capture3(
          Studio::Subprocess.environment, *argv, timeout:
        )
        return status if status.success?

        detail = stderr.to_s.lines.last.to_s.strip
        raise "command failed: #{argv.first(4).join(" ")}#{detail.empty? ? "" : ": #{detail}"}"
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  args = ARGV.dup
  resume = args.delete("--resume") ? true : false
  subject = args.first || "ragnhild"
  puts JSON.pretty_generate(Studio::Visual::Apparatus.new(subject:, resume:).run)
end
