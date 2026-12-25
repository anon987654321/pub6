#!/usr/bin/env ruby
# frozen_string_literal: true

# postpro: film emulation and photo grading over libvips. `--help` lists the
# flags; `--capabilities` says what this build can do.

require "logger"
require "json"
require "time"
require "fileutils"
require "digest"
# postpro lives two levels below MASTER/, so ../../lib/io resolves to
# MASTER/lib/io. Keep this anchored path rather than depending on the operator's
# working directory.
require_relative "analog_capabilities"
require "open3"
require "rbconfig"
# The pub v13/v14 creative names are compatibility methods on the same measured grade path,
# not a parallel legacy renderer. Keep this loaded before the shared dispatcher.
require_relative "legacy_effects"
require_relative "dilla_analog"
require_relative "constitution"
require_relative "depth"
include Postpro::LegacyEffects
include Postpro::DillaAnalog

require_relative "bootstrap"

require_relative "explain"

# The entrypoint and its directory, for the lib/ files that name this file;
# __FILE__ inside them is their own path.
POSTPRO_ENTRY = __FILE__
POSTPRO_DIR = __dir__

# Loaded in this order after the boot sections below: constants read the
# tables loaded before them.
POSTPRO_LIB = %w[
  stocks presets presets_more hd spectral grain
  relight effects_optical effects_process effects_video effects_print take_check
  effects_finish tonemap grade_step random_chain random_takes recipe
  pipeline sidecars fit_grain introspection audits vocab_check
  quality_analyzer correction_proposer
  cli contact_sheet launch
].freeze

# Everything --vocab-check reads as this tool's source.
POSTPRO_SOURCE_FILES = [
  POSTPRO_ENTRY,
  File.expand_path("../../dilla/lib/analog_synth.rb", POSTPRO_DIR),
  File.join(POSTPRO_DIR, "legacy_effects.rb"),
  File.join(POSTPRO_DIR, "dilla_analog.rb"),
  *(%w[early_modes] + POSTPRO_LIB).map { |name| File.join(POSTPRO_DIR, "lib", "#{name}.rb") },
  File.join(POSTPRO_DIR, "uncanny.rb"),
  File.join(POSTPRO_DIR, "motion.rb"),
  File.join(POSTPRO_DIR, "motion_process.rb"),
].freeze

BOOTSTRAP = PostproBootstrap.run

# Still-image batches accept jpg/jpeg/png/webp. The optional --video path below
# is a separate, bounded MP4 workflow: one Ruby process grades raw frames in
# process, and refuses variable-rate inputs, unbounded work or failed muxing.
# The original per-frame subprocess experiment was removed after an hour per
# minute of 1080p and timed-out tests; see ARCHAEOLOGY.md for the evidence.
POSTPRO_USAGE = <<~TXT
  usage: postpro.rb [flags]
  usage: postpro.rb IMAGE... | DIR...

  No flags: choose what to grade.
  Images: ten light analog takes and a contact sheet beside each source.

  grade:
    --video FILE --output FILE.mp4 [--preset NAME] [--grain-hold]
      Grade constant-rate video in one Ruby process.
    --input FILE --output FILE --preset NAME: grade one image.
    --latest [DIR]: add the newest photo (default: Downloads).
    --recipe FILE IMAGE... | --latest: grade each image once from a JSON recipe.
    --random [--count N] [--rough]: five to ten analog variations per image.
    --heavy: anchor each take to a named look, from subtle to bleeding edge.
      At most ten steps per take. Also POSTPRO_HEAVY=1.
    --watch [DIR] [--preset NAME]: grade new photos as they arrive.
    --auto: grade default globs without prompting.
    --from-replicate: grade Replicate's latest output.
    --stabilize: balance the source within bounds before grading.

  review:
    --reference FILE: add a quality report against a reference.
    --compare: compare the source and one-shot grade side by side.
    --rescue FILE [--output FILE]: diagnose and repair a photograph.
    --measure FILE [--against AFTER]: measure texture, palette and grade changes.
    --quality FILE: sample exposure, clipping, tone and colour.
    --set DIR: compare repeated frames and exposure across the set.
    --stock-sheet FILE [--preset NAME] [--output FILE]: tile every film stock.
    --gallery [DIR]: create an index.html contact page of the renders.

  catalogue:
    --vocab-check: check table consistency.
    --capabilities: show supported operations.
    --list-presets | --list-stocks | --list-lenses
    --describe-preset NAME | --css-filter NAME | --fit-grain SCAN
    --export-lut NAME [--output FILE] [--size N]

  unavailable:
    --style-contract NAME: unavailable: style registry not ported.
    --map: unavailable: source map not ported.

  Configuration: built-in tables unless POSTPRO_CONFIG or master.json beside
  this file supplies more.
TXT
if (ARGV & %w[-h --help]).any?
  puts POSTPRO_USAGE
  exit 0
end

# Loaded here, above its first caller: a require below a top-level use is not
# yet applied when that line runs.
require_relative "lib/argv_flag"

# A lone --preset falls through to the interactive chooser and can look like a
# hung non-interactive job. Named one-shot grades are only valid with input and
# output paths; watch and stock-sheet have their own documented preset routes.
one_shot_flags = %w[--input --output --preset]
one_shot_requested = one_shot_flags.any? { |flag| ARGV.include?(flag) }
complete_one_shot = one_shot_flags.all? do |flag|
  value = argv_flag(flag)
  value && !value.start_with?("--")
end
dedicated_mode = (%w[--watch --stock-sheet --rescue --export-lut --video --quality] & ARGV).any?
# --count names a take per variation, which only the subject modes write.
# Accepting it beside --input/--output would grade once and drop the rest.
count_flag = argv_flag("--count") || argv_flag("-n")
if complete_one_shot && !dedicated_mode && count_flag
  PostproBootstrap.dmesg(
    "ERROR --count #{count_flag} needs a subject path, where each variation gets its own take; " \
    "one-shot --input/--output writes exactly one grade"
  )
  exit 2
end
if one_shot_requested && !complete_one_shot && !dedicated_mode
  message = [
    "ERROR one-shot mode requires --input FILE, --output FILE and --preset NAME",
    "(or use --watch/--stock-sheet/--rescue/--export-lut)",
  ].join(" ")
  PostproBootstrap.dmesg(message)
  exit 2
end

# Light is the default; --heavy opts one invocation into the named-look takes,
# even when POSTPRO_HEAVY=0 is inherited from the environment.
ENV["POSTPRO_HEAVY"] = "1" if ARGV.include?("--heavy")
# --all-effects asks for the maximal emulation stack: every effect the recipe
# vocabulary allows, in physical stage order, one grain pass last. It implies
# the named-look routing (each take still anchors on a look) and is never a
# default.
ENV["POSTPRO_HEAVY"] = "1" if ARGV.include?("--all-effects")
ENV["POSTPRO_ALL_EFFECTS"] = "1" if ARGV.include?("--all-effects")

# --rescue, --set and --measure: each runs and exits straight after boot.
require_relative "lib/early_modes"

# Anchored to the tool, not to the shell's working directory — the same CWD
# defect this file already fixes for master.json and replicate.rb. A bare
# relative path meant even a read-only --vocab-check created a log wherever the
# operator happened to be standing.
#
# The Rails apps run this as their own user from dev's checkout on vm23, where
# this directory is not theirs to write, so the log falls back to stderr there
# rather than aborting the grade before it starts.
postpro_log = File.join(__dir__, "postpro.log")
postpro_log = $stderr unless File.writable?(File.exist?(postpro_log) ? postpro_log : __dir__)
$logger = Logger.new(postpro_log, "daily", level: Logger::DEBUG)
$cli_logger = Object.new.tap do |obj|
  def obj.info(msg)
    PostproBootstrap.dmesg(msg)
  end
  # warn was missing while two call sites used it, so a bad recipe key hit
  # private Kernel#warn, raised NoMethodError, and process_file's rescue turned
  # it into "Variation 1 failed" — naming neither the recipe nor the key, and
  # producing no output files for one typo.
  def obj.warn(msg)
    PostproBootstrap.dmesg("warn #{msg}")
  end
  def obj.error(msg)
    PostproBootstrap.dmesg("error #{msg}")
  end
end

if BOOTSTRAP[:gems][:tty]
  require "tty-prompt"
  PROMPT = TTY::Prompt.new
else
  PROMPT = nil
end

if BOOTSTRAP[:gems][:vips]
  require "vips"
  # Here rather than at the top of the file: uncanny.rb opens with `require
  # "vips"`, so requiring it before the bootstrap has decided vips is present
  # would raise during load and take the whole tool down instead of degrading.
  # The grade reads it now — shadow_lift asks where the blacks already sit, and
  # preset() asks how much texture and contrast the source arrived with.
  require_relative "uncanny"
end

# Was File.exist?("replicate.rb") -- relative to the CURRENT WORKING DIRECTORY,
# which is wherever the user happened to be, and never the directory replicate
# lives in. It has been false on every invocation from anywhere, so the
# --from-replicate branch and the closing hand-off tip were both unreachable.
# replicate is a sibling of this file, and that relationship does not depend on
# where the shell was when it started.
REPLICATE_PATH = File.expand_path("../../repligen/replicate.rb", __dir__)
REPLICATE_PRESENT = File.exist?(REPLICATE_PATH)
CAMERA_PROFILES = BOOTSTRAP[:camera_profiles]
CONFIG = BOOTSTRAP[:config]
$postpro_seed = Integer(ENV.fetch("POSTPRO_SEED", "0"), exception: false) || 0

def postpro_seed(offset = 0)
  (($postpro_seed || 0) + offset).abs % 2_147_483_647
end

# A generator for one effect, derived from the run seed, so the same seed lays
# the same dust, the same weave and the same dropout twice.
def postpro_rng(offset)
  Random.new(postpro_seed(offset))
end

POSTPRO_LIB.each { |name| require_relative "lib/#{name}" }

# onnxruntime aborts the process in its native teardown at exit on macOS
# ("recursive_mutex lock failed"), after every write has finished, and a caller
# reads that abort as a failed grade. A run that loaded the depth model leaves
# by exit!, with the status it was about to return; any other run exits as usual.

# The postpro API MASTER reaches over the subprocess boundary. One JSON request
# in, one JSON response out, with the tool's own progress captured rather than
# mixed into the wire.
def postpro_api
  actions = {
    "presets" => ->(_request) { PRESETS.keys.map(&:to_s) },
    "stocks" => ->(_request) { STOCKS.keys.map(&:to_s) },
    "lenses" => ->(_request) { list_lenses.to_s.split(/[,\s]+/).reject(&:empty?) },
    "capabilities" => ->(_request) { Studio::AnalogCapabilities.report(:postpro).to_s },
    "grade" => lambda do |request|
      input = request["input"].to_s
      output = request["output"].to_s
      preset = request["preset"].to_s
      raise ArgumentError, "grade needs input, output and preset" if input.empty? || output.empty? || preset.empty?
      raise ArgumentError, "unknown preset #{preset.inspect}; known: #{PRESETS.keys.join(', ')}" unless PRESETS.key?(preset.to_sym)
      raise ArgumentError, "input not found: #{input}" unless File.exist?(input)

      grade_one_shot(input, output, preset.to_sym)
    end,
  }
  Studio::Api.respond(actions, argv: ARGV)
end

if __FILE__ == $0
  status = begin
    if ARGV.first == "api"
      require_relative "../../repligen/api"
      postpro_api
    elsif ARGV.include?("--video")
      require_relative "motion"
      postpro_video_mode
    else
      auto_launch
      0
    end
  rescue SystemExit => e
    e.status
  end
  exit(status) unless Postpro::Depth.loaded?

  $stdout.flush
  $stderr.flush
  exit!(status)
end
