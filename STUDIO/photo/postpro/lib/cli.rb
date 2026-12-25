# frozen_string_literal: true

def run_one_shot
  input_path = argv_flag("--input")
  output_path = argv_flag("--output")
  preset_name = argv_flag("--preset").to_sym

  unless File.exist?(input_path)
    $cli_logger.error "Input not found: #{input_path}"
    exit 1
  end
  unless PRESETS.key?(preset_name)
    $cli_logger.error "Unknown preset: #{preset_name}. Valid: #{PRESETS.keys.join(", ")}"
    exit 1
  end

  grade_one_shot(input_path, output_path, preset_name)
end

# Grade one frame through one named preset and write it. Returns the paths and
# the sidecar so the CLI can print them and the API can return them as JSON;
# the two callers share this body rather than a second grade path.
def grade_one_shot(input_path, output_path, preset_name)
  tiff16, output_path = one_shot_output_path(output_path)
  verify_one_shot_outputs!(input_path, output_path)

  image, processed = render_one_shot(input_path, preset_name)

  output_path = write_one_shot_render(output_path, tiff16, processed)
  write_comparison(image, processed, output_path)
  sidecar = write_grade_sidecar(input_path, output_path, preset_name, image, processed)
  sidecar[:quality][:warnings].each { |warning| $cli_logger.info "warn #{warning}" }
  $cli_logger.info "ok preset=#{preset_name} out=#{output_path}"
  { "input" => input_path, "output" => output_path, "preset" => preset_name.to_s,
    "sidecar" => "#{output_path}.json" }
end

def one_shot_output_path(output_path)
  tiff16 = ARGV.include?("--tiff16") || output_path.to_s.end_with?(".tif", ".tiff")
  output_path = output_path.sub(/\.(jpg|jpeg|png|webp)$/i, ".tif") if tiff16
  [tiff16, output_path]
end

def verify_one_shot_outputs!(input_path, output_path)
  Postpro::Constitution.verify_distinct_source!(input_path:, output_path:)
  Postpro::Constitution.verify_unused_output!(output_path)
  if ARGV.include?("--compare")
    comparison_path = output_path.sub(/(\.[^.]+)\z/, "-comparison\\1")
    Postpro::Constitution.verify_unused_output!(comparison_path)
  end
end

def render_one_shot(input_path, preset_name)
  image = load_image(input_path)
  unless image
    $cli_logger.error "Failed to load: #{input_path}"
    exit 1
  end
  # Every render path starts from the camera-corrected negative. Generated
  # images without EXIF pass through unchanged; photographed sources do not
  # depend on which entry point happened to grade them.
  image = camera_corrected(image, input_path)

  processed = preset(image, preset_name)
  # Operator, 2026-08-12: the four entry points now grain identically. This one
  # and run_watch did not, so the same --preset gave a different negative
  # depending on whether it arrived through a batch or through replicate's
  # --postpro handoff -- and the handoff is the path that produces the finals.
  processed = apply_finishing_grain(anchor_tones(processed), preset_name)
  processed = rgb_bands(processed)
  [image, processed]
end

def write_one_shot_render(output_path, tiff16, processed)
  quality = CONFIG["jpeg_quality"] || 95
  # process_file honours --tiff16 and this ignored it, so the one-shot mode
  # -- the mode replicate's --postpro handoff uses, and the only one with an
  # explicit output path -- quietly wrote 8-bit JPEG when asked for 16-bit TIFF.
  # A grading tool silently halving its bit depth is the kind of thing you find
  # much later, in the file.
  if tiff16
    output_path = output_path.sub(/\.(jpg|jpeg|png|webp)$/i, ".tif")
    processed.cast("ushort").write_to_file(output_path)
  else
    processed.write_to_file(output_path, Q: quality)
  end
  output_path
end

def watch_mode?
  ARGV.include?("--watch")
end

# One frame through one preset on every stock, tiled in STOCKS order with each
# stock's name under its tile.
#
# The eye compares neighbours without moving between windows, and the
# difference between two emulsions is only visible side by side. Graded at
# STOCK_SHEET_CELL rather than at full size: fourteen full grades of a large
# frame take minutes, and grain is sized by image width, so a tile carries the
# grain a print of that size would.
STOCK_SHEET_CELL = 512
STOCK_SHEET_GAP = 12
STOCK_SHEET_LABEL = 22

def stock_sheet_label(stock, cell:)
  label = Vips::Image.text(stock.to_s, dpi: 62)
  label_height = STOCK_SHEET_LABEL - 4
  scale = [cell.to_f / label.width, label_height.to_f / label.height, 1.0].min
  label = label.resize(scale) if scale < 1.0
  label.ifthenelse([210, 210, 210], [18, 18, 18], blend: true)
end

def stock_sheet(image, preset_name, cell: STOCK_SHEET_CELL)
  small = rgb_bands(image.thumbnail_image(cell, height: cell, size: :down))
  stocks = STOCKS.keys
  tiles = stocks.map do |stock|
    graded = rgb_bands(apply_finishing_grain(preset(small, preset_name, stock:), preset_name))
    tag = stock_sheet_label(stock, cell:)
    tile = (Vips::Image.black(cell, cell + STOCK_SHEET_LABEL) + 18).cast(:uchar).bandjoin([18, 18])
    label_x = (cell - tag.width) / 2
    label_y = cell + 4 + ((STOCK_SHEET_LABEL - 4 - tag.height) / 2)
    tile.insert(graded.cast(:uchar), (cell - graded.width) / 2, (cell - graded.height) / 2)
        .insert(tag, label_x, label_y)
  end
  columns = Math.sqrt(stocks.length).ceil
  [Vips::Image.arrayjoin(tiles, across: columns, shim: STOCK_SHEET_GAP, background: [18, 18, 18]), stocks]
end

def run_stock_sheet
  input_path = argv_flag("--stock-sheet")
  preset_name = (argv_flag("--preset") || "house").to_sym
  abort "postpro: --stock-sheet needs a readable file" unless input_path && File.file?(input_path)
  abort "postpro: unknown preset #{preset_name}" unless PRESETS.key?(preset_name)

  ext = File.extname(input_path)
  requested_output = argv_flag("--output")
  output = requested_output
  if output.to_s.empty?
    safe_stem = File.basename(input_path, ext).gsub(/[^0-9A-Za-z_-]+/, "_")
    output = File.join(Postpro::Constitution.output_dir_for(input_path), "postpro_#{safe_stem}_stocks_#{preset_name}.jpg")
    output = Postpro::Constitution.available_output_path(output)
    Postpro::Constitution.verify_output!(input_path:, output_path: output)
  else
    Postpro::Constitution.verify_distinct_source!(input_path:, output_path: output)
    Postpro::Constitution.verify_unused_output!(output)
  end
  image = load_image(input_path)
  abort "postpro: could not load #{input_path}" unless image

  sheet, stocks = stock_sheet(camera_corrected(image, input_path), preset_name)
  sheet.write_to_file(output, Q: CONFIG["jpeg_quality"] || 95)
  $cli_logger.info "ok stock sheet preset=#{preset_name} stocks=#{stocks.length} out=#{output}"
end

def random_mode?
  ARGV.include?("--random")
end

# A bare path names the subject: `postpro.rb photo.png` grades that one
# photograph, `postpro.rb ~/Pictures` a few random picks from the folder. Flag
# values are not paths (`--count 3` is not a file called 3), so every
# value-taking flag's token is set aside before the hunt.
VALUE_FLAGS = %w[
  --input --output --preset --reference --count -n --watch --describe-preset
  --css-filter --export-lut --size --stock-sheet --random --rescue --measure
  --against --set --fit-grain --quality --style-contract --recipe
].freeze

# A render is never a subject again: a run over a folder must not grade its own
# earlier output.
RENDER_NAME = /processed|masterpiece|postpro|_v\d+_/

# Every bare path on the line is a subject, so `postpro.rb a.jpg b.jpg c.jpg`
# grades all three; it used to grade the first and drop the rest in silence.
# `uplift` is a mode word for --random, not a path. `--latest` adds the newest
# photograph in its folder.
def positional_subjects
  flag_values = VALUE_FLAGS.filter_map { |flag| argv_flag(flag) }
  flag_values << latest_dir if ARGV.include?("--latest")
  bare = ARGV.reject { |token| token.start_with?("-") || flag_values.include?(token) || token == "uplift" }
  ARGV.include?("--latest") ? bare + [latest_image] : bare
end

# --latest takes an optional folder; without one it reads the downloads folder.
def latest_dir
  named = argv_flag("--latest")
  named && File.directory?(named) ? named : downloads_dir
end

def latest_image
  newest = Dir.glob(File.join(latest_dir, "*.{jpg,jpeg,JPG,JPEG,png,PNG,webp,WEBP}"))
              .reject { |file| File.basename(file).match?(RENDER_NAME) }
              .max_by { |file| File.mtime(file) }
  return newest if newest

  $cli_logger.error "No photographs in #{latest_dir}"
  exit 1
end

# --recipe FILE IMAGE...: one headless grade per image through a JSON recipe,
# the path the interactive "Custom JSON Recipe" choice takes.
def run_recipe_subjects(subjects)
  recipe_data = load_recipe_file(argv_flag("--recipe"))
  refuse_bad_subjects!(subjects)
  folder = subjects.find { |subject| !File.file?(subject) }
  if subjects.empty? || folder
    $cli_logger.error(folder ? "--recipe grades images, not folders: #{folder}" : "--recipe needs an image or --latest")
    exit 2
  end

  subjects.each { |file| process_file(file, 1, nil, recipe_data) }
rescue ArgumentError, JSON::ParserError => e
  $cli_logger.error "recipe: #{e.message}"
  exit 2
end

# --random names its subjects either as its own value (`--random photo.jpg`) or
# as bare paths anywhere else on the line. Without this, `--random --count 10
# photo.jpg` ignored the photograph and graded whatever sat in ~/Downloads.
def random_subjects
  named = argv_flag("--random")
  named = nil if named.nil? || named.start_with?("-") || named == "uplift" || !File.exist?(named)
  ([named] + positional_subjects).compact.uniq
end

# A batch is refused whole, before anything renders, when one of its paths is
# neither an image nor a folder: a typo at the end of the line must not cost
# the renders at the start of it a half-finished run.
def refuse_bad_subjects!(subjects)
  subjects.each do |subject|
    problem = subject_problem(subject)
    next unless problem

    $cli_logger.error "#{problem}: #{subject}"
    exit 1
  end
end

def subject_problem(subject)
  return "No such file or directory" unless File.exist?(subject)

  "Not an image" if File.file?(subject) && !subject.match?(/\.(jpe?g|png|webp)\z/i)
end

def run_random_subjects(subjects)
  return run_random if subjects.empty?

  refuse_bad_subjects!(subjects)
  subjects.each { |subject| run_random(subject) }
end

# Resolve the best available downloads directory on Android/Termux or desktop.
def downloads_dir
  candidates = [
    argv_flag("--random"),
    File.expand_path("~/storage/downloads"),
    "/sdcard/Download",
    File.expand_path("~/Downloads"),
    Dir.pwd,
  ]
  candidates.compact.find { |d| File.directory?(d) }
end

# --random [DIR] [uplift] [--count N], or a bare positional IMAGE | DIR
#
# Five to ten pictures per photograph (five in heavy mode, or exactly --count),
# each through its own chain, numbered in the order they were drawn and written
# beside the photograph they came from.
#
# The default used to be a pair of stacked presets applied to every image in
# the folder, which for a folder of two hundred is a long afternoon and two
# hundred near neighbours. A run is now a handful of genuinely different
# attempts, which is what random is for. `uplift` still stacks presets.
def run_random(subject = nil)
  dir = subject || downloads_dir

  files = random_file_pool(subject, dir)

  if files.empty?
    $cli_logger.error "No images in #{dir}"
    return
  end

  return run_uplift(dir, files) if ARGV.include?("uplift")

  rng, override, variations = prepare_random_run
  PostproBootstrap.dmesg "random subject=#{subject || dir} pool=#{files.count} " \
                         "variations=#{variations} seed=#{$postpro_seed}"

  # A family of RANDOM_TAKES materially different attempts per image; --count
  # sets any other number. Heavy mode deals the lanes round-robin, so one run
  # always spans subtle analog to bleeding edge, and at ten it does so twice.
  files.each_with_index do |file, file_index|
    random_file_family(file, file_index, files, rng, override)
  end
end

def random_file_pool(subject, dir)
  if subject && File.file?(subject)
    [subject]
  else
    Dir.glob(File.join(dir, "**", "*.{jpg,jpeg,JPG,JPEG,png,PNG,webp,WEBP}"))
       .reject { |f| File.basename(f).match?(RENDER_NAME) }
  end
end

# A fresh seed per run unless one was asked for, because the point of a random
# run is that the next one differs. It is printed and written into every
# sidecar, so POSTPRO_SEED=<that> renders the same variation family again.
def prepare_random_run
  $postpro_seed = Random.new_seed % 2_147_483_647 unless ENV.key?("POSTPRO_SEED")
  rng = Random.new(postpro_seed)
  override = (argv_flag("--count") || argv_flag("-n"))&.to_i
  variations = override || RANDOM_TAKES
  [rng, override, variations]
end

def random_file_family(file, file_index, files, rng, override)
  count = (override || RANDOM_TAKES).clamp(1, 24)

  Postpro::Constitution.verify_batch!(variation_count: count, explicit_count: !override.nil?)
  drawn = []
  looks = []
  count.times do |index|
    number = index + 1
    begin
      random_take_attempt(index, count, file, file_index, files, rng, drawn, looks)
    rescue StandardError => e
      # One refused chain costs one take, not the rest of the family.
      failure = "take #{number} failed: #{e.message}"
      $logger.error "random #{File.basename(file)} #{failure}"
      $cli_logger.error failure
    end
  end

  write_contact_sheet(file) if contact_sheet?
rescue StandardError => e
  $logger.error "random #{File.basename(file)}: #{e.message}"
end

def random_take_attempt(index, count, file, file_index, files, rng, drawn, looks)
  lane = heavy_mode? ? HEAVY_LANE_DEAL[index % HEAVY_LANE_DEAL.size] : nil

  attempts = 0
  refused = []
  begin
    look = heavy_mode? ? next_heavy_look(rng, looks + refused) : nil
    chain = look ? look_led_chain(rng, look:, avoid: drawn, lane:) : random_chain(rng, avoid: drawn, lane:)
    Postpro::Constitution.verify_chain!(chain:, stage_rank: random_stage_rank)
    drew = "#{File.basename(file)} - #{look} #{random_chain_name(chain)}"
    $cli_logger.info "#{file_index + 1}/#{files.count} #{index + 1}/#{count}: #{drew}"

    take = RandomTake.new(number: index + 1, look:, lane: lane || random_chain_lane(chain))
    process_file(file, 1, nil, chain, take:)
    drawn << chain
    looks << look if look
  rescue RuntimeError => e
    # A take that destroyed the picture is drawn again, on another look.
    raise unless e.message.start_with?("all ") && (attempts += 1) < 4

    refused << look
    retry
  end
end

# The older behaviour, kept because stacking two presets is a different and
# still useful thing: it asks what the house grade does twice, where a random
# chain asks what the emulsion can do at all.
def run_uplift(dir, files)
  presets = PRESETS.keys.shuffle
  count = (argv_flag("--count") || argv_flag("-n") || 4).to_i.clamp(1, 6)
  PostproBootstrap.dmesg "uplift dir=#{dir} files=#{files.count}"
  files.each_with_index do |file, index|
    $cli_logger.info "#{index + 1}/#{files.count}: #{File.basename(file)}"
    uplift_takes(file, index, presets, count)
    GC.start if (index % 5).zero?
  rescue StandardError => e
    $cli_logger.error "Error #{File.basename(file)}: #{e.message}"
  end
end

def uplift_takes(file, index, presets, count)
  count.times do |i|
    uplift_take(file, i, index, presets)
  end
end

def uplift_take(file, i, index, presets)
  base = presets[(index + i) % presets.size]
  layer = (presets - [base]).sample
  image = load_image(file)
  return unless image
  image = camera_corrected(image, file)

  processed = rgb_bands(apply_finishing_grain(preset_chain(image, [base, layer]), base))
  ext = File.extname(file)
  safe_stem = File.basename(file, ext).gsub(/[^0-9A-Za-z_-]+/, "_")
  output = File.join(Postpro::Constitution.output_dir_for(file),
                     "postpro_#{safe_stem}_#{base}+#{layer}_v#{i + 1}#{ext}")
  output = Postpro::Constitution.available_output_path(output)
  Postpro::Constitution.verify_output!(input_path: file, output_path: output)
  processed.write_to_file(output, Q: CONFIG["jpeg_quality"] || 95)
  write_grade_sidecar(file, output, [base, layer], image, processed)
  PostproBootstrap.dmesg "write chain=#{base}+#{layer} out=#{File.basename(output)}"
end

def run_watch
  dir = argv_flag("--watch") || "/sdcard/DCIM/Camera"
  preset_name = (argv_flag("--preset") || "cinematic").to_sym
  check_watch_preset(preset_name)
  watch_glob = watch_glob_for(dir)
  seen = watch_glob.call.map { |f| [f, File.mtime(f)] }.to_h
  PostproBootstrap.dmesg "watch dir=#{dir} preset=#{preset_name} known=#{seen.size}"
  loop do
    sleep 2
    watch_glob.call.each do |path|
      watch_new_file(path, seen, preset_name)
    end
  end
end

def check_watch_preset(preset_name)
  unless PRESETS.key?(preset_name)
    $cli_logger.error "Unknown preset: #{preset_name}"
    exit 1
  end
end

def watch_glob_for(dir)
  # The output name matches the input glob, and run_watch carried none of the
  # reject guard the other two batch paths use, so every graded file was seen
  # as new and graded again: one seed image produced fourteen nested
  # generations in thirty seconds, on a directory that is a phone camera roll.
  already_graded = Regexp.union(PRESETS.keys.map(&:to_s) + %w[processed masterpiece postpro])
  lambda do
    Dir.glob(File.join(dir, "IMG_*.{jpg,jpeg,JPG,JPEG}"))
       .reject { |f| File.basename(f).match?(already_graded) || File.basename(f).match?(/_v\d+_/) }
  end
end

def watch_new_file(path, seen, preset_name)
  mtime = File.mtime(path)
  return if seen[path] == mtime

  seen[path] = mtime
  return if File.size(path) < 50_000

  out = watch_output_path(path, preset_name)
  begin
    grade_watched(path, out, preset_name)
    $cli_logger.info "ok preset=#{preset_name} out=#{out}"
  rescue StandardError => e
    $cli_logger.error "watch error: #{e.message}"
  end
end

def watch_output_path(path, preset_name)
  ext = File.extname(path)
  base = File.basename(path, ext).gsub(/[^0-9A-Za-z_-]+/, "_")
  out = File.join(Postpro::Constitution.output_dir_for(path), "postpro_#{base}_#{preset_name}#{ext}")
  out = Postpro::Constitution.available_output_path(out)
  Postpro::Constitution.verify_output!(input_path: path, output_path: out)
  PostproBootstrap.dmesg "new path=#{File.basename(path)} -> #{File.basename(out)}"
  out
end

# One photograph off the camera roll, graded and recorded. Out of the watch loop
# so a single arrival can be graded without a loop that never returns.
def grade_watched(path, out, preset_name)
  image = load_image(path)
  return unless image

  image = camera_corrected(image, path)
  processed = rgb_bands(apply_finishing_grain(anchor_tones(preset(image, preset_name)), preset_name))
  processed.write_to_file(out, Q: CONFIG["jpeg_quality"] || 95)
  write_grade_sidecar(path, out, preset_name, image, processed)
end

def run_quality_analysis
  input_path = argv_flag("--quality")
  unless input_path && File.file?(input_path) && File.readable?(input_path)
    $cli_logger.error "quality: --quality needs a readable image file"
    exit 2
  end

  image = load_image(input_path)
  unless image
    $cli_logger.error "quality: could not decode #{input_path}"
    exit 2
  end

  report = Postpro::QualityAnalyzer.report_image(image)
  puts JSON.pretty_generate(report)
end

def validate_postpro_style_contract
  return unless argv_flag("--style-contract")

  $cli_logger.error "style contract refused: the registry is not part of this build"
  exit 2
end

def auto_launch
  validate_postpro_style_contract
  return run_quality_analysis if ARGV.include?("--quality")
  return run_introspect if introspect_mode?
  return run_stock_sheet if ARGV.include?("--stock-sheet")
  return run_watch if watch_mode?
  return run_one_shot if one_shot_mode?
  return run_recipe_subjects(positional_subjects) if argv_flag("--recipe")
  return run_random_subjects(random_subjects) if random_mode?

  # A bare path is a subject, not a typo the menu swallows: an image gets the
  # chains --random would draw for it, a directory a few picks from it, and
  # several paths get one family each. A path that is neither file nor
  # directory is named and refused, because a menu opened on a typo reads as a
  # hang.
  subjects = positional_subjects

  return run_random_subjects(subjects) if subjects.any?
  input = choose_auto_input

  return unless input

  patterns, variations, config = input

  files = auto_mode_files(patterns)

  if files.empty?
    $cli_logger.error "No files matched patterns!"
    return
  end

  $cli_logger.info "Processing #{files.count} files..."
  _, total_variations = process_batch(files, variations, config)

  $cli_logger.info "Tip: Run 'ruby replicate.rb' to generate more content!" if REPLICATE_PRESENT && total_variations > 0

end

def choose_auto_input
  if ARGV.include?("--auto") || (!$stdin.tty? && ARGV.include?("--from-replicate"))
    auto_mode
  elsif ARGV.include?("--from-replicate") && REPLICATE_PRESENT
    check_replicate
    nil
  else
    get_input
  end
end

def auto_mode_files(patterns)
  patterns.flat_map { |pattern| Dir.glob(pattern) }
          .reject { |f| File.basename(f).match?(/processed|masterpiece/) }
end

def process_batch(files, variations, config)
  total_processed = 0
  total_variations = 0
  start_time = Time.now

  files.each_with_index do |file, i|
    begin
      $cli_logger.info "#{i + 1}/#{files.count}: #{File.basename(file)}"

      count = count_variations(file, variations, config)

      total_processed += 1 if count > 0
      total_variations += count
      GC.start if (i % 10).zero?

    rescue StandardError => e
      $logger.error "Failed #{file}: #{e.message}"
      $cli_logger.error "Error: #{File.basename(file)}"
    end
  end

  duration = (Time.now - start_time).round(2)
  $cli_logger.info "Complete! #{total_processed} files -> #{total_variations} masterpieces (#{duration}s)"

  [total_processed, total_variations]
end

def count_variations(file, variations, config)
  case config[:type]
  when :preset
    process_file(file, variations, config[:preset])
  when :random
    process_file(file, variations, nil, random_chain)
  when :recipe
    process_file(file, variations, nil, config[:recipe])
  else
    0
  end
end

require "cgi"

# The contact sheet is on by default: a family of ten is judged side by side,
# not by opening ten files. POSTPRO_CONTACT=0 leaves it out.
def contact_sheet? = ENV.fetch("POSTPRO_CONTACT", "1") != "0"

# The takes of a source's current family, in draw order, read back from their
# sidecars rather than remembered, so the sheet shows what is on disk.
def family_takes(file)
  input = File.expand_path(file)
  sidecars = Dir.glob(File.join(Postpro::Constitution.output_dir_for(input), "postpro_*.json"))
  sidecars.filter_map { |sidecar| family_take(sidecar, input) }.sort_by { |entry| [entry[:take], entry[:path]] }
end

# One sidecar read as a take of `input`, or nil when it belongs to another
# source, is not a chain, has lost its picture, or cannot be read.
def family_take(sidecar, input)
  data = JSON.parse(File.read(sidecar, encoding: "UTF-8"))
  media = sidecar.delete_suffix(".json")
  return unless data["schema"] == "postpro.chain.v1" && data["input"] == input && File.file?(media)

  { take: data["take"].to_i, look: (data["look"] || data["lane"]).to_s, path: media }
rescue JSON::ParserError, SystemCallError => e
  $logger.debug "contact sheet skips #{File.basename(sidecar)}: #{e.message}"
  nil
end

CONTACT_TILE = [480, 720].freeze
CONTACT_ACROSS = 5
CONTACT_BACKGROUND = [17, 17, 17].freeze
CONTACT_GAP = 8
CONTACT_PADDING = 12

# One picture of the whole family: every take tiled in draw order with its
# number and look beneath it, written beside the source like every render and
# carrying a sidecar. Previous sheets and takes remain intact.
def write_contact_sheet(file)
  takes = family_takes(file)
  return if takes.size < 2

  output = contact_sheet_path(file)
  contact_sheet_image(takes).write_to_file(output, Q: 90)
  write_contact_sidecar(file, output:, takes:)
  $cli_logger.info "contact sheet: #{takes.size} takes in #{File.basename(output)}"

  output
rescue StandardError => e
  # The takes are the work; a sheet that cannot be drawn costs only itself.
  $logger.error "contact sheet #{File.basename(file)}: #{e.message}"
  $cli_logger.error "contact sheet failed: #{e.message}"
  nil
end

def contact_sheet_path(file)
  safe_stem = File.basename(file, File.extname(file)).gsub(/[^0-9A-Za-z_-]+/, "_")
  output = File.join(Postpro::Constitution.output_dir_for(file), "postpro_#{safe_stem}_contact.jpg")
  output = Postpro::Constitution.available_output_path(output)
  Postpro::Constitution.verify_output!(input_path: file, output_path: output)
  output
end

def contact_sheet_image(takes)
  cells = takes.map { |entry| contact_cell(entry) }
  Vips::Image.arrayjoin(cells, across: [CONTACT_ACROSS, cells.size].min, shim: CONTACT_GAP,
                               background: CONTACT_BACKGROUND, valign: :low)
end

# A take's tile with its caption strip beneath it.
def contact_cell(entry)
  width, height = CONTACT_TILE
  image = rgb_bands(Vips::Image.thumbnail(entry[:path], width, height: height))
  tile = image.embed((width - image.width) / 2, (height - image.height) / 2, width, height,
                     extend: :background, background: CONTACT_BACKGROUND)
  caption = format("%02d: %s", entry[:take], entry[:look].tr("_", " "))
  tile.join(contact_label(caption, width), :vertical, expand: true, background: CONTACT_BACKGROUND)
end

def write_contact_sidecar(file, output:, takes:)
  listed = takes.map { |entry| { take: entry[:take], look: entry[:look], file: File.basename(entry[:path]) } }

  write_sidecar(output, {
    schema: "postpro.contact.v1",
    generated_at: Time.now.utc.iso8601,
    input: File.expand_path(file),
    output: File.expand_path(output),
    seed: $postpro_seed,
    takes: listed,
  })
end

# A caption strip as wide as its tile. libvips draws text through Pango; a build
# without it still gets a sheet, captionless, rather than no sheet.
def contact_label(caption, width)
  text = Vips::Image.text(CGI.escapeHTML(caption), dpi: 96, font: "sans 14",
                          width: width - 2 * CONTACT_PADDING, wrap: :word_char)
  mask = text.embed(CONTACT_PADDING, CONTACT_PADDING, width, text.height + 2 * CONTACT_PADDING)
  mask.ifthenelse([230, 230, 230], CONTACT_BACKGROUND, blend: true)
rescue Vips::Error
  (Vips::Image.black(width, 1) + CONTACT_BACKGROUND).cast(:uchar)
end
