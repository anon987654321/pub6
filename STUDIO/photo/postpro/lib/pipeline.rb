# frozen_string_literal: true

require "digest"
require "json"
require "tempfile"
# Grades `file` `variations` times through a preset or a random recipe and
# returns how many variations were written. `take` is the RandomTake a random
# run is drawing, or nil for every other caller.
def process_file(file, variations, preset_name = nil, recipe_data = nil, take: nil)
  image = load_image(file)
  return 0 unless image

  selective = preset_name.nil? && local_only_recipe?(recipe_data)
  $postpro_stabilization_report = nil if selective
  source = selective ? image : camera_corrected(image, file)
  request = GradeRequest.new(file:, image: source, preset_name:, recipe: recipe_data, take:)
  written, failed = write_variations(request, variations)
  refuse_failed_family!(file, variations, failed) if written.zero? && failed.positive?
  written
end

# The body's own colour response, before anything else touches the picture.
#
# Camera profiles are matched by exact EXIF make/model, but a 3x3 matrix is
# not self-describing. DNG ColorMatrix1, for example, maps XYZ to camera-native
# values; it is not a generic transform for an already rendered sRGB JPEG.
# The VSCO-DCP catalogue does not record a verified input/output space or
# direction, so its entries are retained for provenance and fail closed.
# A future entry is applicable only with an explicit, tested
# linear_srgb_to_linear_srgb matrix contract. The application below performs
# that transform in linear light rather than multiplying gamma-encoded values.
def camera_corrected(image, file)
  $postpro_stabilization_report = nil
  corrected = profile_corrected(image, file)

  # Opt-in technical balancing happens before the style chain. It uses the
  # already-bounded source-balancing path; proposals are recorded for review
  # but are not falsely described as the exact parameters applied.
  corrected = stabilize_correction(corrected) if ARGV.include?("--stabilize")

  corrected
end

def profile_corrected(image, file)
  corrected = image
  unless CONFIG.fetch("apply_camera_profile_first", true) == false
    profile = get_camera_profile(image)
    if profile && camera_profile_applicable?(profile)
      corrected = apply_camera_profile(image, profile)
      PostproBootstrap.dmesg "camera_profile src=#{File.basename(file)}"
    end
  end
  corrected
end

def stabilize_correction(corrected)
  begin
    before = Postpro::QualityAnalyzer.report_image(corrected)
    proposals = Postpro::CorrectionProposer.propose(before)
    stabilized = balance_source(corrected)
    after = Postpro::QualityAnalyzer.report_image(stabilized)
    $postpro_stabilization_report = {
      method: "balance_source",
      before:,
      after:,
      proposals:,
      proposals_applied_verbatim: false,
      note: "bounded source balancing ran before styling; proposal values are advisory",
    }
    PostproBootstrap.dmesg format(
      "stabilize mean_luma=%.3f->%.3f clipped_high=%.2f%%->%.2f%%",
      before.dig(:exposure, :mean_luminance), after.dig(:exposure, :mean_luminance),
      before.dig(:exposure, :clipped_highlights_pct), after.dig(:exposure, :clipped_highlights_pct)
    )
    corrected = stabilized
  rescue StandardError => e
    PostproBootstrap.dmesg "WARN stabilize unavailable; original technical balance retained: #{e.message}"
  end
  corrected
end

# Every variation is attempted; one that raises costs only itself. Returns the
# number written and the number that failed.
def write_variations(request, variations)
  failed = 0
  written = variations.times.count do |index|
    write_variation(request, index)
  rescue StandardError => e
    failed += 1
    report_failed_variation(index + 1, e)
    false
  end
  [written, failed]
end

# One variation: grade, finish, name, write, record. Returns the path written,
# or nil when there was nothing to grade.
def write_variation(request, index)
  Postpro::Constitution.verify_chain!(chain: request.recipe, stage_rank: random_stage_rank) if request.recipe
  processed = graded_variation(request)
  return unless processed

  output = variation_output_path(request, index)
  quality = CONFIG["jpeg_quality"] || 95
  write_graded_image(processed, output, quality)
  write_variation_sidecar(request, output, processed)
  PostproBootstrap.dmesg "write out=#{File.basename(output)} q=#{quality}"
  output
end

# The grade itself, then the finish every variation shares: the tone anchor,
# the survival check a random take must pass, the last grain, and three bands.
# Grain lands last, on the exposure the take will be seen at: lifting the shadows
# after it amplified the grain there, threefold in a dark face.
def graded_variation(request)
  return preset_variation(request) if request.preset_name
  return unless request.recipe
  return request.image if request.recipe == []
  return recipe(request.image, request.recipe) if local_only_recipe?(request.recipe)

  balanced = balance_source(request.image)
  grains, body = request.recipe.partition { |step| step.first.to_s == RANDOM_ALWAYS }
  processed = settle_exposure(anchor_tones(recipe(balanced, body)), balanced:, request:)
  check_take_survives!(processed, request.image, request.take&.look)
  rgb_bands(finish_with_grain(processed, grains))
end

# A pure local correction must not change the rest of the frame.
def local_only_recipe?(steps)
  steps == [] || (steps && !steps.empty? && steps.all? { |fx, _| fx == "local_dodge_burn" })
end

# Day for night darkens on purpose: holding its exposure to the source's undid
# the one thing the look is for.
EXPOSURE_LOOKS = %w[day_for_night].freeze

def exposure_is_the_look?(request)
  return true if EXPOSURE_LOOKS.include?(request.take&.look.to_s)

  request.recipe.any? { |step| EXPOSURE_LOOKS.include?(step.first.to_s) }
end

def settle_exposure(processed, balanced:, request:)
  exposure_is_the_look?(request) ? processed : hold_exposure(processed, balanced)
end

# Grain should be felt rather than seen: a random take's grain runs at no more
# than RANDOM_GRAIN_CAP, where a look's own figure (0.9 for most) or a loud lane
# (up to 0.88) printed it as noise.
RANDOM_GRAIN_CAP = 0.45

def finish_with_grain(processed, grains)
  # A recipe that names no grain is an explicit photographic decision.
  return processed if grains.empty?

  recipe(processed, grains.map { |fx, params| [fx, capped_grain(params)] })
end

def capped_grain(params)
  return [params.to_f, RANDOM_GRAIN_CAP].min unless params.is_a?(Hash)

  params.merge("intensity" => [params.fetch("intensity", 1.0).to_f, RANDOM_GRAIN_CAP].min)
end

def preset_variation(request)
  processed = anchor_tones(preset(request.image, request.preset_name))
  rgb_bands(apply_finishing_grain(processed, request.preset_name, grained: nil))
end

# Balance before the look, as a colourist does: a look graded onto a frame that
# is off in white balance or exposure carries the error into every take. Only
# part of the way to neutral and to mid grey, and never further than
# BALANCE_MAX_CAST or BALANCE_MAX_EV, because a warm or a low-key frame may be
# that way on purpose.
BALANCE_SHARE = 0.5
BALANCE_MAX_CAST = 8.0
BALANCE_MAX_EV = 0.75
BALANCE_NEUTRAL_CHROMA = 10.0
MID_GREY = 0.18

def balance_source(image)
  expose_toward_grey(neutralise(rgb_bands(image).cast(:uchar).copy(interpretation: :srgb)))
rescue StandardError => e
  $logger.error "balance_source: #{e.message}"
  image
end

# Gray world on what is nearly grey already: the mean a* and b* of the
# near-neutral pixels is the cast, and half of it comes out.
def neutralise(image)
  lightness, red_green, yellow_blue = image.colourspace(:lab).bandsplit
  chroma = ((red_green * red_green) + (yellow_blue * yellow_blue))**0.5
  neutral = (chroma < BALANCE_NEUTRAL_CHROMA) & (lightness > 20) & (lightness < 90)
  shifts = [red_green, yellow_blue].map { |band| masked_mean(band, neutral, 0.05) }
  return image if shifts.any?(&:nil?)

  a_shift, b_shift = shifts.map { |mean| (-mean * BALANCE_SHARE).clamp(-BALANCE_MAX_CAST, BALANCE_MAX_CAST) }
  lightness.bandjoin([red_green + a_shift, yellow_blue + b_shift]).copy(interpretation: :lab)
           .colourspace(:srgb).cast(:uchar)
end

# Part of the way toward a mid-grey median, in linear light, with a shoulder so
# a lifted highlight rolls instead of clipping.
def expose_toward_grey(image)
  median = HD.srgb_to_linear(image.colourspace("b-w").extract_band(0).percent(50) / 255.0)
  return image if median <= 1e-4

  ev = (Math.log2(MID_GREY / median) * BALANCE_SHARE).clamp(-BALANCE_MAX_EV, BALANCE_MAX_EV)
  return image if ev.abs < 0.05

  exposed = push_shoulder(image.colourspace("scrgb") * (2.0**ev))
  safe_cast(clamp01(exposed).colourspace("srgb"))
end

# A look moves palette and contrast; it should not move exposure. Measured on
# nine photographs, takes drifted darker than their source, faces first. This
# bends the graded luminance so its median returns to the reference's, with
# black and white held (a power curve on 0..1) and every channel scaled by the
# same ratio, so hue holds.
EXPOSURE_HOLD_RANGE = (0.6..1.6)

def hold_exposure(graded, reference)
  target = luma_median(reference)
  current = luma_median(graded)
  return graded if target <= 0.01 || current <= 0.01 || current >= 0.99 || (target - current).abs < 0.01

  gamma = (Math.log(target) / Math.log(current)).clamp(EXPOSURE_HOLD_RANGE.first, EXPOSURE_HOLD_RANGE.last)
  luma = clamp01(graded.colourspace("b-w").extract_band(0).cast(:float) / 255.0)
  lifted = (luma > 1e-4).ifthenelse(luma, 1e-4)
  ratio = (lifted**gamma) / lifted
  safe_cast(clamp01(graded.cast(:float) / 255.0 * ratio.bandjoin([ratio, ratio])) * 255.0)
end

def luma_median(image) = rgb_bands(image).colourspace("b-w").extract_band(0).cast(:uchar).percent(50) / 255.0

# Built from dirname + basename, not String#sub on the extension: sub matches
# the first occurrence anywhere in the path, so a directory component
# containing the extension (shoots/2024.jpg/frame.jpg) was rewritten and the
# write went to a path that does not exist.
def variation_output_path(request, index)
  file = request.file
  ext = File.extname(file)
  safe_stem = File.basename(file, ext).gsub(/[^0-9A-Za-z_-]+/, "_")
  output_ext = ARGV.include?("--tiff16") ? ".tif" : ext
  name = "postpro_#{safe_stem}_#{variation_suffix(request)}_v#{index + 1}#{output_ext}"
  output = Postpro::Constitution.available_output_path(File.join(Postpro::Constitution.output_dir_for(file), name))
  Postpro::Constitution.verify_output!(input_path: file, output_path: output)
  output
end

def variation_suffix(request)
  return request.preset_name.to_s if request.preset_name
  return "control" if request.recipe == []

  request.recipe ? random_take_label(request.recipe, request.take) : "processed"
end

def write_graded_image(processed, output, quality)
  if ARGV.include?("--tiff16") || output.end_with?(".tif", ".tiff")
    processed.cast("ushort").write_to_file(output)
  else
    processed.write_to_file(output, Q: quality)
  end
end

# A random chain cannot be looked up again at all, so its recipe goes out
# beside the picture or it is gone. A preset can, but its tables change, so the
# grade's version and what it did to the picture go out too.
def write_variation_sidecar(request, output, processed)
  if request.recipe
    write_chain_sidecar(
      request.file, output, request.recipe, take: request.take,
      original: request.image, processed:
    )
  else
    write_grade_sidecar(request.file, output, request.preset_name, request.image, processed)
  end
end

def report_failed_variation(number, error)
  message = error.message
  $logger.error "Variation #{number} failed: #{message} at #{error.backtrace&.first(4)&.join(' <- ')}"
  $cli_logger.error "Variation #{number} failed: #{message}"
end

# run_random reads the "all " at the front of this message as a take that
# destroyed the picture, and draws that take again on another look.
def refuse_failed_family!(file, variations, failed)
  raise "all #{failed}/#{variations} variations failed for #{File.basename(file)}; no output was written"
end

require "tempfile"

def load_recipe_file(file)
  raise ArgumentError, "recipe file not found: #{file}" unless file && File.file?(file)

  recipe_data = JSON.parse(File.read(file))
  raise ArgumentError, "recipe must be an array or an effect map" unless recipe_data.is_a?(Array) || recipe_data.is_a?(Hash)

  recipe_data
end

# Main Workflow
def get_input
  $cli_logger.info "postpro.rb v18.0.0 full-analog#{REPLICATE_PRESENT ? " replicate=active" : ""}"

  check_replicate if REPLICATE_PRESENT

  if PROMPT
    prompt_workflow_choice
  else
    # Fallback mode without tty-prompt
    patterns = ["**/*.{jpg,jpeg,png,webp}"]
    variations = CONFIG["variations"] || 7
    preset_name = CONFIG["default_preset"] || "house"
    [patterns, variations, { type: :preset, preset: preset_name }]
  end
end

def prompt_workflow_choice
  workflow = PROMPT.select("Choose workflow:", [
    "Masterpiece Presets (Recommended)",
    "Random Effects (Experimental)",
    "Custom JSON Recipe",
  ])

  patterns = PROMPT.ask("File patterns:", default: "**/*.{jpg,jpeg,png,webp}").strip.split(",").map(&:strip)
  variations = PROMPT.ask("Variations per image:", convert: :int, default: CONFIG["variations"] || 7) { |q| q.in("5-10") }

  case workflow
  when "Masterpiece Presets (Recommended)"
    preset_name = PROMPT.select("Choose preset:", PRESETS.keys)
    [patterns, variations, { type: :preset, preset: preset_name }]

  when "Random Effects (Experimental)"
    mode = PROMPT.select("Mode:", %w[Professional Experimental])
    fx_count = PROMPT.ask("Effects per variation:", convert: :int, default: 4) { |q| q.in("2-8") }
    [patterns, variations, { type: :random, mode: mode.downcase, fx: fx_count }]

  when "Custom JSON Recipe"
    recipe_data = load_recipe_file(PROMPT.ask("Recipe file path:").strip)
    [patterns, variations, { type: :recipe, recipe: recipe_data }]
  end
end

def auto_mode
  PostproBootstrap.dmesg "auto mode enabled"
  patterns = ["**/*.{jpg,jpeg,png,webp}"]
  variations = CONFIG["variations"] || 7
  preset_name = CONFIG["default_preset"] || "house"

  [patterns, variations, { type: :preset, preset: preset_name }]
end

def postpro_quality_report(original, processed, reference_path = nil)
  before = rgb_bands(original).cast("float")
  after = rgb_bands(processed).cast("float")
  report = {
    dimensions: [processed.width, processed.height],
    mean_rgb_before: before.bandsplit.map { |band| band.avg.round(3) },
    mean_rgb_after: after.bandsplit.map { |band| band.avg.round(3) },
    clipped_highlights_percent: (((after >= 254).avg / 255.0) * 100).round(4),
    crushed_blacks_percent: (((after <= 1).avg / 255.0) * 100).round(4),
    warnings: [],
  }
  report[:warnings] << "highlight clipping exceeds 0.5%" if report[:clipped_highlights_percent] > 0.5
  report[:warnings] << "black clipping exceeds 0.5%" if report[:crushed_blacks_percent] > 0.5
  if reference_path && File.file?(reference_path)
    reference = rgb_bands(load_image(reference_path)).resize(processed.width.to_f / load_image(reference_path).width,
                                                              vscale: processed.height.to_f / load_image(reference_path).height)
    report[:reference_mean_absolute_error] = (after - reference.cast("float")).abs.avg.round(4)
  end
  report
rescue StandardError => e
  { warnings: ["quality analysis unavailable: #{e.message}"] }
end

# A sidecar another tool wrote keeps its fields and gains this one's under
# "postpro". replicate grades in place and hands over the path whose .json
# already holds the prompt, model and seed; replacing that file left the graded
# picture with a record of its grade and none of how it was made. A sidecar
# postpro wrote itself may be replaced. An unreadable receipt is evidence,
# not permission to discard the original provenance.
def write_sidecar(output_path, data)
  path = "#{output_path}.json"
  existing = read_grade_sidecar(path)
  foreign = existing && !existing["schema"].to_s.start_with?("postpro.")
  bytes = JSON.pretty_generate(foreign ? existing.merge("postpro" => data) : data) + "\n"
  Tempfile.create([".postpro-", ".json"], File.dirname(path), mode: 0o600) do |file|
    file.write(bytes)
    file.flush
    file.fsync
    file.close
    File.rename(file.path, path)
  end
  data
end

def read_grade_sidecar(path)
  return unless File.exist?(path) || File.symlink?(path)

  File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
    raise ArgumentError, "unsafe grade sidecar: #{path}" unless file.stat.file? && file.stat.nlink == 1

    record = JSON.parse(file.read)
    raise ArgumentError, "grade sidecar must be an object: #{path}" unless record.is_a?(Hash)

    record
  end
end

# Which grade made a frame, as the hash of the code that graded it.
#
# The house look changes: a stock's curve is re-fitted, a step leaves `house`.
# A version somebody has to remember to bump is stale the first time they
# forget, and the recipe alone names effects whose arithmetic lives in this
# file. The digest of postpro.rb and its lib/ cannot drift from the grade, so a
# frame whose sidecar carries it can be re-graded identically by checking out
# the commit whose files hash to it.
# Which grade made a frame, as the hash of the code that graded it. The paths
# derive from this file, so the sidecar code loads without the entrypoint.
def grade_version
  @grade_version ||= begin
    root = File.expand_path("..", __dir__)
    files = [File.join(root, "postpro.rb"), File.expand_path("../../../dilla/lib/analog_synth.rb", __dir__),
             *Dir[File.join(root, "*.rb"), File.join(__dir__, "*.rb")].sort].uniq
    Digest::SHA256.hexdigest(files.map { |path| File.binread(path) }.join)[0, 12].freeze
  end
end

# The four uncanny numbers on the picture that went in and the one that came
# out, so a sidecar says which way the grade moved texture and clipping without
# anyone re-reading two files.
def uncanny_readings(original, processed)
  { before: Postpro::Uncanny.read_image(rgb_bands(original)).to_h,
    after: Postpro::Uncanny.read_image(rgb_bands(processed)).to_h }
rescue StandardError => e
  { unavailable: e.message }
end

# `presets` is one name, or the two uplift stacks, in the order they ran.
def write_grade_sidecar(input_path, output_path, presets, original, processed)
  names = Array(presets).map(&:to_sym)
  report = postpro_quality_report(original, processed, argv_flag("--reference"))
  data = {
    schema: "postpro.grade.v2",
    generated_at: Time.now.utc.iso8601,
    input: File.expand_path(input_path),
    output: File.expand_path(output_path),
    preset: names.join("+"),
    recipe: names.map { |name| PRESETS.fetch(name) },
    grade_version: grade_version,
    seed: $postpro_seed,
    input_sha256: (Digest::SHA256.file(input_path).hexdigest if File.file?(input_path)),
    output_sha256: Digest::SHA256.file(output_path).hexdigest,
    quality: report,
    quality_analysis: {
      before: Postpro::QualityAnalyzer.report_image(original),
      after: Postpro::QualityAnalyzer.report_image(processed),
      interpretation: "sampled pixel diagnostics only; does not score composition, focus or intent",
    },
    uncanny: uncanny_readings(original, processed),
    capabilities: Studio::AnalogCapabilities.for(:postpro).map { |entry| entry[:id] },
  }
  data[:stabilization] = $postpro_stabilization_report if $postpro_stabilization_report
  data[:style_contract] = $postpro_style_contract if $postpro_style_contract
  write_sidecar(output_path, data)
end

def write_chain_sidecar(input_path, output_path, chain, take: nil, original: nil, processed: nil)
  data = chain_sidecar_data(input_path, output_path, chain, take)
  if take
    data[:take_id] = Postpro::Constitution.take_identity(
      input_sha256: data[:input_sha256], seed: $postpro_seed, take:, chain:, grade_version: grade_version
    )
  end
  append_chain_quality(data, original, processed) if original && processed
  write_sidecar(output_path, data)
rescue StandardError => e
  $logger.error "chain sidecar: #{e.message}"
end

def chain_sidecar_data(input_path, output_path, chain, take)
  {
    schema: "postpro.chain.v1",
    generated_at: Time.now.utc.iso8601,
    input: File.expand_path(input_path),
    output: File.expand_path(output_path),
    input_sha256: (Digest::SHA256.file(input_path).hexdigest if File.file?(input_path)),
    output_sha256: (Digest::SHA256.file(output_path).hexdigest if File.file?(output_path)),
    grade_version: grade_version,
    seed: $postpro_seed,
    take: take&.number,
    look: take&.look&.to_s,
    lane: chain == [] ? "control" : (take&.lane || random_chain_lane(chain)).to_s,
    chain: chain.map { |fx, params| { fx => params } },
  }
end

def append_chain_quality(data, original, processed)
  data[:quality] = postpro_quality_report(original, processed, argv_flag("--reference"))
  data[:quality_analysis] = {
    before: Postpro::QualityAnalyzer.report_image(original),
    after: Postpro::QualityAnalyzer.report_image(processed),
    interpretation: "sampled pixel diagnostics only; does not score composition, focus or intent",
  }
  data[:stabilization] = $postpro_stabilization_report if $postpro_stabilization_report
  data[:style_contract] = $postpro_style_contract if $postpro_style_contract
  data[:uncanny] = uncanny_readings(original, processed)
end

def write_comparison(original, processed, output_path)
  return unless ARGV.include?("--compare")

  height = [original.height, processed.height].min
  left = original.thumbnail_image(height, height:, size: :down)
  right = processed.thumbnail_image(height, height:, size: :down)
  comparison = Vips::Image.arrayjoin([rgb_bands(left), rgb_bands(right)], across: 2, shim: 8,
                                                                       background: [24, 24, 24])
  path = output_path.sub(/(\.[^.]+)\z/, "-comparison\\1")
  comparison.write_to_file(path, Q: CONFIG["jpeg_quality"] || 95)
  path
end

# One-shot mode for programmatic use:
#   ruby postpro.rb --input in.jpg --output out.jpg --preset portrait
def one_shot_mode?
  argv_flag("--input") && argv_flag("--output") && argv_flag("--preset")
end

def introspect_mode?
  (ARGV & %w[--vocab-check --capabilities --list-presets --list-stocks --list-lenses --describe-preset --css-filter --export-lut --fit-grain --gallery --map]).any?
end
