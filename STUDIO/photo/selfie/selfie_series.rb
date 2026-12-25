# frozen_string_literal: true

require "json"
require "fileutils"
require "time"
require "securerandom"
require "digest"
require_relative "idea_picture"
require_relative "../../repligen/motion"
require_relative "../../repligen/promo"
require_relative "judge"
require_relative "quality"
require_relative "lora"

module Studio
  module Visual
    # A bounded, still-only identity portrait series. The subject's reference
    # photographs and the catalogue's default reference engine are used when
    # available; the pinned LoRA is the fallback. Final graded photographs are
    # written directly to STUDIO/photo/selfie/ with a subject/index prefix. No render
    # directory is created per person.
    class SelfieSeries
      PROMO_CLIPS = 4
      MOTION_PROMPT = "slow push in on the face, one shallow breath, eyes to the lens, " \
                      "no camera shake, no morphing, film grain"
      LIMIT = 24

      # Subject-specific sittings live in selfie/lora.rb with the rest of the craft.
      # Each prompt carries its own environment, moment, lens and light.
      SCENES = Studio::Lora::Selfie::SCENES
      # Operator-accepted 2026-12-24: five clean frontal references on this engine
      # read most like the subject. It replaces the catalogue default for series.
      LIKENESS_ENGINE = "black-forest-labs/flux-3.1-image"

      def initialize(subject:, client: nil, directory: nil, scenes: nil, ledger_path: nil, engine: nil,
                     inference_profile: nil, subjects_root: nil, direction: "varied",
                     discard_raw: false, chain_presets: Studio::Lora::Craft::HOUSE_CHAIN,
                     chain: Studio::Lora::Craft::STILL_CHAIN)
        @subject = subject.to_s
        raise ArgumentError, "subject must be a simple directory name" unless @subject.match?(/\A[a-zA-Z0-9_-]+\z/)
        @direction = direction.to_s
        unless @direction == "varied" || Studio::Lora::Selfie::DIRECTIONS.key?(@direction) || %w[shoots warp best scenarios selfies film_still].include?(@direction)
          raise ArgumentError, "unknown photographic direction"
        end
        @scenes = scenes.nil? ? nil : Array(scenes)
        raise ArgumentError, "selfie series needs at least one scene" if @scenes&.empty?
        @discard_raw = discard_raw ? true : false
        @chain_presets = Array(chain_presets).map(&:to_s)
        @chain = chain

        @directory = File.expand_path(directory || IdeaPicture::SUBJECTS)
        @subjects_root = File.expand_path(subjects_root || IdeaPicture::SUBJECTS)
        @reference_files = IdeaPicture.reference_files(File.join(@subjects_root, @subject))
        selected_engine = engine
        if selected_engine.nil? && inference_profile.nil? && @reference_files.any?
          selected_engine = LIKENESS_ENGINE
        end
        @series = IdeaPicture.new(
          subject: @subject, directory: @directory, subjects_root: @subjects_root, client:,
          engine: selected_engine, lora_only: selected_engine.nil?, inference_profile:
        )
        @ledger_path = ledger_path || File.join(@subjects_root, @subject, "ledger.jsonl")
      end

      def preflight! = @series.validate_model!

      # replace: is a compatibility keyword only. All previous portraits,
      # graded renders and sidecars are retained, regardless of its value.
      def run(count: 4, replace: false)
        total = validate_count(count)
        preflight!
        reference = review_reference
        rendered = []
        series_id = SecureRandom.hex(8)
        record("series_start", series_id:, count: total, inference_profile: @series.inference_profile,
               engine: @series.engine, reference_photographs: @reference_files.length, direction: @direction)
        render_sittings!(total, replace:, series_id:, reference:, into: rendered)
        rendered
      end

      # How many paid attempts this sitting already has. A retry of a rejected
      # sitting salts its seed so the same prompt cannot buy the same frame.
      def attempts_for(sitting)
        return 0 unless File.file?(@ledger_path)

        private_rows(@ledger_path).count do |entry|
          %w[render render_attempt].include?(entry["kind"]) && entry["index"] == sitting - 1
        end
      end

      # A sitting already developed is that sitting. Rerunning a series must not
      # buy the same frame twice, so a run fills in the sittings the subject
      # does not have yet and leaves the rest alone.
      def recipe_fingerprint(recipe)
        references = @reference_files.map { |path| Digest::SHA256.file(path).hexdigest }
        Digest::SHA256.hexdigest(JSON.generate([
          recipe, @series.engine, @series.inference_profile, references,
          @chain, @chain_presets, Digest::SHA256.file(File.join(__dir__, "lora.rb")).hexdigest,
          Digest::SHA256.file(File.join(__dir__, "idea_picture.rb")).hexdigest
        ]))
      end

      def developed_sitting(sitting, fingerprint: nil)
        return nil unless fingerprint

        private_rows(@ledger_path).reverse_each do |row|
          next unless row["kind"] == "render" && row["index"] == sitting - 1
          next unless row["subject"] == @subject && row["recipe_fingerprint"] == fingerprint
          next if row.dig("quality", "delivery") == "REJECTED_CANDIDATE"

          path = File.expand_path(row.fetch("path"))
          next unless File.dirname(path) == @directory && File.file?(path) && !File.symlink?(path)
          next unless row["grade_sha256"] == Digest::SHA256.file(path).hexdigest
          next if private_rows(preference_path).reverse.find { |entry| entry["sha256"] == row["grade_sha256"] }&.fetch("decision") == "reject"

          return path
        end
        nil
      end

      # Motion for the promo. One image-to-video call per clip, each starting on
      # the previous clip's final frame, so the piece cuts together instead of
      # restarting three times.
      def film_piece(clips: 3, seconds: 12, still: nil)
        total = Integer(clips)
        raise ArgumentError, "clips must be between 1 and #{PROMO_CLIPS}" unless total.between?(1, PROMO_CLIPS)

        length = Integer(seconds)
        raise ArgumentError, "seconds must be between 1 and 10" unless length.between?(1, 10)

        source = still || latest_still
        raise ArgumentError, "no developed still for #{@subject}" unless source

        piece = []
        total.times do |index|
          frame = nil
          start = source
          unless index.zero?
            frame = File.join(@directory, "#{@subject}_frame_#{format("%02d", index)}.jpg")
            start = Studio::ReplicateClient::Motion.last_frame(piece.last, out: frame)
          end
          motion = index.zero? ? motion_for_still(source) : MOTION_PROMPT
          clip = @series.animate(start, motion, duration: length).fetch("clip")
          piece << clip
          record("film", clip: File.basename(clip), index: index, seconds: length,
                 continuous_from: index.zero? ? nil : File.basename(piece[index - 1]))
        ensure
          File.unlink(frame) if frame && File.exist?(frame)
        end
        piece
      end

      # The piece the subject watches: motion first, the dilla bed underneath.
      def promo(audio:, out:, clips: 3, seconds: 12, still: nil, look: "dilla_heavy")
        piece = film_piece(clips:, seconds:, still:)
        Studio::Promo.render(clips: piece, audio:, out:, look:, clip_seconds: seconds)
      end

      # The delivered frame is the local grade's output; a raw render is only a
      # fallback for a series that has not been developed yet. A still the
      # ledger rejected is never delivered: the capture is the defect, so a
      # film or a warp built on it would inherit the defect.
      def latest_still
        developed = Dir.glob(File.join(@directory, "postpro_*#{@subject}_selfie_*_v1.png")).sort.reverse
        accepted = developed.find { |path| !Studio::Lora::Judge.rejected?(path, ledger: @ledger_path) }
        return accepted if accepted
        return nil unless developed.empty?

        Dir.glob(File.join(@directory, "#{@subject}_selfie_*.{jpg,jpeg,png}")).max
      end

      # A restored sitting and a compiled shot both arrive with the full prompt
      # already written. Sending them through the craft compiler appends a
      # second set of rules and hands the result to a prompt optimizer, which is
      # what flattened the restored sittings into generic portraits.
      def compiled_recipe?(recipe)
        recipe.key?("historical_source") || recipe.key?("shot")
      end

      def review_candidate(series_id:, index:, sha256:, decision:)
        raise ArgumentError, "decision must be approve or reject" unless %w[approve reject].include?(decision)
        raise ArgumentError, "invalid series id" unless series_id.to_s.match?(/\A[0-9a-f]{16}\z/)
        raise ArgumentError, "invalid candidate hash" unless sha256.to_s.match?(/\A[0-9a-f]{64}\z/)
        row = private_rows(@ledger_path).reverse.find do |entry|
          entry["kind"] == "render" && entry["subject"] == @subject &&
            entry["series_id"] == series_id && entry["index"] == Integer(index)
        end
        raise ArgumentError, "candidate not recorded" unless row && row["grade_sha256"] == sha256
        path = File.expand_path(row.fetch("path"))
        raise ArgumentError, "candidate outside render directory" unless File.dirname(path) == @directory
        private_file!(path)
        raise ArgumentError, "candidate changed after rendering" unless Digest::SHA256.file(path).hexdigest == sha256
        if decision == "approve" && row.dig("likeness", "state") == "FAIL"
          raise ArgumentError, "cannot approve a failed likeness as a finished portrait"
        end

        event = { "at" => Time.now.utc.iso8601, "series_id" => series_id,
                  "index" => Integer(index), "sha256" => sha256, "decision" => decision,
                  "preset" => row.dig("recipe", "preset"), "direction" => row.dig("recipe", "direction") || "varied" }
        append_preference(event)
        event
      end

      def preferences
        latest = private_rows(preference_path).to_h { |row| [[row["series_id"], row["index"]], row] }.values
        { "reviewed" => latest.size,
          "approved_presets" => latest.select { |row| row["decision"] == "approve" }.map { |row| row["preset"] }.compact.tally,
          "approved_directions" => latest.select { |row| row["decision"] == "approve" }.map { |row| row["direction"] }.compact.tally,
          "rejected_presets" => latest.select { |row| row["decision"] == "reject" }.map { |row| row["preset"] }.compact.tally }
      end

      # The raw evidence SC-16's adaptive direction reads: the explicit
      # preference events plus this subject's recorded render rows. Read
      # only; nothing here renders or spends.
      def adaptive_evidence
        { "preferences" => private_rows(preference_path),
          "renders" => private_rows(@ledger_path).select { |row| %w[render render_attempt].include?(row["kind"]) } }
      end

      private

      # Review is separately authorized; generation inputs are not independent
      # evaluation evidence. Without a private holdout, no face scoring runs.
      def motion_for_still(path)
        row = Studio::Lora::Judge.delivery_row(path, ledger: @ledger_path)
        row&.dig("recipe", "motion") || MOTION_PROMPT
      end

      def review_reference
        directory = File.join(@subjects_root, @subject)
        Studio::Lora::Consent.require!(subject: @subject, subject_directory: directory,
                                      action: :likeness_review, required_sources: ["evaluation_photographs"])
        Studio::Lora::Quality.evaluation_files(subject: @subject, root: @subjects_root).first
      rescue Studio::Lora::Consent::Error, Studio::Lora::Quality::Error, SystemCallError
        nil
      end

      def validate_count(count)
        total = Integer(count)
        raise ArgumentError, "count must be between 1 and #{LIMIT}" unless total.between?(1, LIMIT)

        total
      end

      def render_sittings!(total, replace:, series_id:, reference:, into:)
        total.times do |index|
          sitting = index + 1
          recipe = sitting_recipe(sitting)
          fingerprint = recipe_fingerprint(recipe)
          kept = replace ? nil : developed_sitting(sitting, fingerprint:)
          if kept
            record("sitting_kept", series_id:, index:, sitting:, path: kept)
            into << kept
            next
          end

          attempt_sitting(index, recipe, fingerprint, reference, series_id, into)
        end
      end

      def sitting_recipe(sitting)
        if @scenes
          { "scene" => @scenes[(sitting - 1) % @scenes.size], "preset" => "house", "sitting" => sitting }
        else
          Studio::Lora::Selfie.recipe(sitting, subject: @subject, direction: @direction)
        end
      end

      def attempt_sitting(index, recipe, fingerprint, reference, series_id, rendered)
        sitting = index + 1
        scene = recipe.fetch("scene")
        grade_seed = Studio::Lora::Selfie.grade_seed(sitting, @subject)
        inference_seed = Studio::Lora::Selfie.inference_seed(@subject, sitting,
                                                             salt: attempts_for(sitting))
        result = nil
        begin
          result = write_sitting_render(sitting, scene, recipe, grade_seed:, inference_seed:)
          path = result.fetch("still")
          likeness = Studio::Lora::Judge.likeness(reference: reference, candidate: path)
          quality = Studio::Lora::Judge.assess(candidate: path, original: result.dig("capture", "original"), likeness:)
          record_sitting_success(series_id:, index:, scene:, recipe:, fingerprint:, grade_seed:,
                                 inference_seed:, result:, path:, likeness:, quality:)
          rendered << path unless quality["delivery"] == "REJECTED_CANDIDATE"
        rescue Studio::Lora::Consent::Error => error
          # A consent refusal is a policy decision, not a lost take. Record it
          # and stop the sitting loop rather than retrying a subject whose
          # authorization is not in place.
          record_render_attempt(series_id:, index:, scene:, error:)
          raise
        rescue StandardError => error
          record_render_attempt(series_id:, index:, scene:, error:)
        ensure
          # The original is read for the grade delta first; an operator who
          # asked for developed frames only still gets the raw discarded when
          # the assessment itself fails.
          @series.discard_raw_renders(result) if @discard_raw && result
        end
      end

      def record_sitting_success(series_id:, index:, scene:, recipe:, fingerprint:, grade_seed:,
                                 inference_seed:, result:, path:, likeness:, quality:)
        record("render", series_id:, index: index, scene: scene, path: path, likeness: likeness,
               recipe: recipe, recipe_fingerprint: fingerprint, grade_seed: grade_seed, inference_seed: inference_seed,
               review: "NOT_REVIEWED",
               quality: quality, refinement: Studio::Lora::Judge.refinement(quality),
               grade_sha256: result.dig("capture", "grade_sha256"))
      end

      def record_render_attempt(series_id:, index:, scene:, error:)
        record("render_attempt", series_id:, index: index, scene: scene,
               error: "#{error.class}: #{error.message[0, 200]}")
      end

      def write_sitting_render(sitting, scene, recipe, grade_seed:, inference_seed:)
        stem = "#{@subject}_selfie_#{format("%02d", sitting)}"
        @series.write(scene, film: false, output_stem: stem, grade_seed:,
                      preset: recipe.fetch("preset"), compiled: compiled_recipe?(recipe),
                      chain_presets: @chain_presets, chain: @chain,
                      seed: inference_seed)
      end

      def preference_path
        File.join(@subjects_root, @subject, ".cache", "photographic_preferences.jsonl")
      end

      def private_file!(path)
        stat = File.lstat(path)
        unless stat.file? && !stat.symlink? && stat.uid == Process.uid && stat.nlink == 1 && (stat.mode & 0o077).zero?
          raise ArgumentError, "photographic record must be private and singly linked"
        end
      end

      def private_rows(path)
        return [] unless File.exist?(path) || File.symlink?(path)
        [@subjects_root, File.join(@subjects_root, @subject), File.dirname(path)].each do |parent|
          raise ArgumentError, "refusing symlinked photographic record" if File.symlink?(parent)
        end
        private_file!(path)
        File.open(path, File::RDONLY | File::NOFOLLOW) do |file|
          stat = file.stat
          unless stat.file? && stat.uid == Process.uid && stat.nlink == 1 && (stat.mode & 0o077).zero?
            raise ArgumentError, "photographic record must be private and singly linked"
          end
          raise ArgumentError, "photographic ledger is too large" if stat.size > 16 * 1024 * 1024
          file.flock(File::LOCK_SH)
          file.each_line.map { |line| JSON.parse(line) }
        end
      end

      def append_preference(event)
        path = preference_path
        directory = File.dirname(path)
        subject_directory = File.dirname(directory)
        [@subjects_root, subject_directory, directory].each do |parent|
          raise ArgumentError, "refusing symlinked preference path" if File.symlink?(parent)
        end
        raise ArgumentError, "subject directory is missing" unless File.directory?(subject_directory)
        FileUtils.mkdir_p(directory, mode: 0o700)
        stat = File.lstat(directory)
        raise ArgumentError, "preference directory must be private" unless stat.directory? && stat.uid == Process.uid && (stat.mode & 0o077).zero?
        private_file!(path) if File.exist?(path) || File.symlink?(path)
        File.open(path, File::WRONLY | File::APPEND | File::CREAT | File::NOFOLLOW, 0o600) do |file|
          file.flock(File::LOCK_EX)
          file.puts JSON.generate(event)
        end
      end

      def record(kind, **fields)
        directory = File.dirname(@ledger_path)
        raise "refusing symlinked subject ledger directory: #{directory}" if File.symlink?(directory)
        FileUtils.mkdir_p(directory, mode: 0o700)
        File.chmod(0o700, directory)
        raise "refusing symlinked subject ledger: #{@ledger_path}" if File.symlink?(@ledger_path)
        if File.exist?(@ledger_path)
          stat = File.lstat(@ledger_path)
          raise "subject ledger is not a regular file" unless stat.file? && !stat.symlink?
          raise "subject ledger must be singly-linked" unless stat.nlink == 1
          raise "subject ledger is not owned by the current user" unless stat.uid == Process.uid
        end
        File.open(@ledger_path, "a", 0o600) do |file|
          file.puts JSON.generate({ "at" => Time.now.utc.iso8601, "kind" => kind, "subject" => @subject, **fields })
        end
        File.chmod(0o600, @ledger_path)
      end
    end
  end
end

require "json"

require_relative "selfie_series"
require_relative "../../repligen/promo"

module Studio
  module Visual
    # The promo run for one subject, end to end: a developed still if the
    # subject has none, clips that continue from one another, and the cut with
    # the dilla bed. House defaults throughout, so the operator names the
    # subject and nothing else.
    class PromoPiece
      # Four ten-second clips is the longest piece the film renderer allows and
      # the shortest that clears thirty seconds after the crossfades.
      CLIPS = 4
      SECONDS = 10
      # dilla_print is Postpro's exported house LUT applied in one ffmpeg pass.
      # The per-frame chain costs about six seconds a frame at delivery size, so
      # a thirty-seven-second piece would take two hours; Promo refuses a cut
      # over its postpro ceiling for that reason.
      LOOK = "dilla_print"
      AUDIO = File.expand_path("../../dilla/dilla.wav", __dir__)

      def initialize(subject:, audio: AUDIO, series: nil)
        @subject = subject.to_s
        @audio = audio
        @series = series || Studio::Visual::SelfieSeries.new(subject: @subject)
      end

      def run(clips: CLIPS, seconds: SECONDS, look: LOOK)
        unless File.file?(@audio)
          raise ArgumentError, "audio not found: #{@audio}; build STUDIO/dilla/dilla.wav first"
        end

        still = @series.latest_still || Array(@series.run(count: 1)).first
        raise "no developed still for #{@subject}" unless still

        piece = filmed(still:, clips:, seconds:) || film(still:, clips:, seconds:)
        out = File.join(File.dirname(still), "#{@subject}_promo.mp4")
        Studio::Promo.render(clips: piece, audio: @audio, out:, look:, clip_seconds: seconds)
      end

      # Motion is the expensive half of the piece. Clips already filmed from
      # this still at this length are reused, so a failed cut costs nothing to
      # retry.
      def filmed(still:, clips:, seconds:)
        path = manifest_path(still)
        return nil unless File.file?(path)

        recorded = JSON.parse(File.read(path))
        return nil unless recorded["still"] == still && recorded["seconds"] == seconds

        kept = Array(recorded["clips"])
        return nil unless kept.size == clips && kept.all? { |clip| File.file?(clip) }

        kept
      rescue JSON::ParserError
        nil
      end

      def film(still:, clips:, seconds:)
        piece = @series.film_piece(clips:, seconds:, still:)
        path = manifest_path(still)
        File.write(path, JSON.pretty_generate("still" => still, "seconds" => seconds, "clips" => piece))
        File.chmod(0o600, path)
        piece
      end

      def manifest_path(still) = File.join(File.dirname(still), "#{@subject}_promo_clips.json")
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby STUDIO/photo/selfie/promo_piece.rb SUBJECT [AUDIO]" if ARGV.empty?

  subject, audio = ARGV
  options = audio ? { subject:, audio: } : { subject: }
  puts Studio::Visual::PromoPiece.new(**options).run
end
