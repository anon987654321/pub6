# Reads the value that follows a flag. Shared by the entrypoint and by the lib
# files that the entrypoint loads, so each can be required on its own.
def argv_flag(flag)
  idx = ARGV.index(flag)
  idx && ARGV[idx + 1]
end


def vocab_check
  source = postpro_source
  source_methods = postpro_source_methods(source)
  # The arms are split across grade_step and its grade_* helpers, so the
  # labels are collected from the whole source rather than one method body.
  implemented = postpro_case_labels(source, :fx)
  problems = []
  valid_presets, malformed_preset_problems = auditable_preset_rows(PRESETS)
  problems.concat(malformed_preset_problems)
  vocab_preset_table_problems(source, valid_presets, implemented, problems)
  vocab_stock_table_problems(problems)
  vocab_recipe_reach_problems(implemented, problems)
  vocab_reachability_problems(valid_presets, implemented, problems)
  key_readers = vocab_key_readers
  vocab_key_contract_problems(source_methods, source, valid_presets, key_readers, problems)
  notes = []
  notes.concat(vocab_matrix_drift_notes(problems))
  vocab_hd_and_speed_problems(problems)
  calls_by_method = vocab_grain_reach_problems(source_methods, problems)
  vocab_camera_reach_problems(source_methods, calls_by_method, problems)
  vocab_grain_pool_problems(valid_presets, problems, notes)
  vocab_grain_table_problems(problems, notes)
  vocab_flicker_problems(source, problems)
  vocab_environment_notes(notes)
  vocab_smoke_problems(valid_presets, problems)
  vocab_report(problems, notes, implemented)
end

def vocab_preset_table_problems(preset_source, valid_presets, implemented, problems)
  postpro_case_label_duplicates(preset_source, :fx).each do |fx|
    problems << "preset(): duplicate effect arm #{fx.inspect}; later branch is unreachable"
  end

  valid_presets.each do |name, p|
    (Array(p[:fx]) - implemented).each { |fx| problems << "#{name}: fx #{fx.inspect} has no implementation in preset()" }
    problems << "#{name}: stock #{p[:stock].inspect} is not in STOCKS" unless STOCKS.key?(p[:stock])
    if p[:print_stock] && !PRINT_STOCKS.key?(p[:print_stock])
      problems << "#{name}: print_stock #{p[:print_stock].inspect} is not in PRINT_STOCKS"
    end
    if p[:lens]
      unless p[:lens].is_a?(String) || p[:lens].is_a?(Symbol)
        problems << "#{name}: lens #{p[:lens].inspect} must be a name"
      else
        problems << "#{name}: lens #{p[:lens].inspect} is not in LENSES" unless LENSES.key?(p[:lens].to_sym)
      end
    end
    if Array(p[:fx]).include?("vintage_lens") && p[:lens].nil?
      problems << "#{name}: has a vintage_lens step but names no lens, so it gets the zeiss default"
    end
    if Array(p[:fx]).include?("orange_mask") && !C41_STOCKS.include?(p[:stock])
      problems << "#{name}: orange_mask on #{p[:stock]}, which is not a C-41 stock and has no orange mask"
    end
  end
end

# A stock reaching an effect whose per-stock table has no row for it does not
# fail; it quietly becomes a different stock.
def vocab_stock_table_problems(problems)
  { "GRAIN_CHAN_SCALE" => GRAIN_CHAN_SCALE, "FILM_BASE" => FILM_BASE,
    "PUSH_RESPONSE" => PUSH_RESPONSE, "RECIPROCITY_SHIFT" => RECIPROCITY_SHIFT }.each do |label, table|
    (STOCKS.keys - table.keys).each { |s| problems << "#{s} has no row in #{label}" }
    (table.keys - STOCKS.keys).each { |s| problems << "#{label} has a row for #{s}, which is not in STOCKS" }
  end
end

# recipe() grades every step through grade_step, so an allowed effect
# with no arm there raises instead of grading.
def vocab_recipe_reach_problems(implemented, problems)
  (RECIPE_ALLOWED - implemented).each do |m|
    problems << "RECIPE_ALLOWED lists #{m}, which has no arm in #{EFFECT_DISPATCH}(), so recipe() raises on it"
  end
end

# Reachability. An effect nothing can select is a comment with a runtime cost.
def vocab_reachability_problems(valid_presets, implemented, problems)
  used = valid_presets.values.flat_map { |p| Array(p[:fx]) }.uniq
  (implemented - used - RECIPE_ALLOWED).each { |fx| problems << "#{fx} is implemented but no preset and no recipe can reach it" }
  (STOCKS.keys - valid_presets.values.map { |p| p[:stock] }.uniq).each { |s| problems << "stock #{s} is defined but no preset uses it" }
  (LENSES.keys - valid_presets.values.filter_map { |p| (p[:lens].to_sym if p[:lens].is_a?(String) || p[:lens].is_a?(Symbol)) }.uniq).each { |l| problems << "lens #{l} is defined but no preset uses it" }
  (PRINT_STOCKS.keys - valid_presets.values.filter_map { |p| p[:print_stock] }.uniq).each { |s| problems << "print stock #{s} is defined but no preset uses it" }
end

# A preset key is only honoured if some step in the chain reads it. lens: was
# the first of these to be found, and it was not the only one -- street and
# noir each declared a push with nothing to push, and tungsten an eight-second
# exposure with nothing to fail reciprocity over. Same shape, four keys.
def vocab_key_readers
  {
    stops: %w[push_pull], age: %w[faded_print dye_fade expired_film],
    print_stock: %w[print_film], exposure_secs: %w[reciprocity_failure],
    k1: %w[lens_distortion], f_number: %w[diffraction_blur], tonemap_ev: %w[tonemap],
    temp: %w[spectral_temp color_temp], tonemap: %w[tonemap],
    lens: %w[vintage_lens], azimuth: %w[relight], shape: %w[relight],
    aspect_ratio: %w[cinemascope_bars], border_style: %w[polaroid_frame]
  }
end

# Validate the effect implementation as well as the preset's list. Otherwise
# a name can remain in the chain while its case arm silently stops reading the
# very field that made the preset configurable.
def vocab_key_contract_problems(source_methods, source, valid_presets, key_readers, problems)
  preset_source = source
  key_readers.each do |key, readers|
    readers.each do |reader|
      next if preset_effect_reads_key?(preset_source, reader, key)

      problems << "#{reader}: key reader #{key} is listed but preset() does not consume p[:#{key}]"
    end
  end

  valid_presets.each do |name, p|
    preset_unregistered_keys(p, key_readers).each do |key|
      problems << "#{name}: preset key #{key.inspect} has no declared reader contract"
    end
    key_readers.each do |key, readers|
      next unless p.key?(key)
      next unless (Array(p[:fx]) & readers).empty?
      problems << "#{name}: sets #{key}: #{p[key].inspect} but has no #{readers.join('/')} step to read it"
    end
  end
end

# A colour matrix whose rows do not sum to 1 shifts neutrals. stock_matrix
# normalises them at application time so this cannot reach a render, but a
# row that drifts far from 1 usually means a cast was written into the matrix
# that belongs in the H&D curve offsets, and that is worth knowing.
def vocab_matrix_drift_notes(problems)
  notes = []
  drifting = STOCKS.filter_map do |name, data|
    unless data.is_a?(Hash)
      problems << "#{name}: stock definition is not a table"
      next
    end

    audit = stock_matrix_audit(name, data[:matrix])
    problems << audit[:problem] if audit[:problem]
    [name, audit[:offset]] if audit[:offset] && audit[:offset] > 0.005
  end
  unless drifting.empty?
    notes << "#{drifting.length} stock matrices have rows that do not sum to 1 " \
             "(worst: #{drifting.max_by(&:last).first} at #{(drifting.map(&:last).max * 100).round(1)}%); " \
             "stock_matrix normalises them, but the cast they encode belongs in the H&D offsets"
  end
  notes
end

# Every H&D curve has to be a curve: monotonic, with the pivot inside the
# range. A non-monotonic one inverts tones somewhere in the middle.
def vocab_hd_and_speed_problems(problems)
  STOCKS.merge(PRINT_STOCKS).each do |name, d|
    unless d.is_a?(Hash)
      problems << "#{name}: stock definition is not a table"
      next
    end
    hd = d[:hd]
    next if hd.nil?
    unless hd.is_a?(Hash)
      problems << "#{name}: hd must be a channel table"
      next
    end

    hd.each do |channel, parameters|
      problems.concat(hd_curve_problems(name, channel, parameters))
    end
  end
  STOCKS.each do |name, data|
    unless data.is_a?(Hash)
      problems << "#{name}: stock definition is not a table"
      next
    end
    problems << "#{name} has no speed:, so grain cannot rate it" unless data[:speed]
  end
end

# All four output paths finish the same way, or this is two tools wearing one
# name. Until 2026-08-12 process_file and run_random ran the finishing grain
# and run_one_shot and run_watch did not, so the same --preset produced a
# different negative depending on which entry point rendered it — and the thin
# side of the split was replicate's --postpro handoff, which is the path that
# makes the finals. Operator's call: all four grain.
#
# Read out of this file rather than asserted in prose, because the split had
# already survived one round of being written down and left alone.
# Reaching the finishing pass counts, and calling it by name is only one way to
# reach it: run_random writes through process_file, and asserting on the
# spelling failed a path whose behaviour was right. A check that measures a
# spelling measures a spelling.
def vocab_grain_reach_problems(source_methods, problems)
  calls_by_method = source_methods.transform_values { |body| postpro_method_calls(body) }
  ungrained = %w[process_file run_random run_uplift run_one_shot run_watch].reject do |name|
    postpro_method_reaches?(source_methods, name, "apply_finishing_grain", calls: calls_by_method)
  end
  unless ungrained.empty?
    problems << "output paths disagree on the finishing grain: #{ungrained.join(", ")} " \
                "#{ungrained.one? ? "does" : "do"} not run apply_finishing_grain, the rest do"
  end
  calls_by_method
end

# Camera correction is the first operation on every photographed input.
# Generated files pass through because they have no EXIF body; a real camera
# source must not get a different negative because it arrived via one-shot,
# watch, uplift, or a stock comparison.
def vocab_camera_reach_problems(source_methods, calls_by_method, problems)
  camera_paths = %w[process_file run_uplift run_one_shot run_watch grade_watched run_stock_sheet].reject do |name|
    postpro_method_reaches?(source_methods, name, "camera_corrected", calls: calls_by_method)
  end
  unless camera_paths.empty?
    problems << "camera-profile correction is absent from rendering paths: #{camera_paths.join(', ')}"
  end
end

# apply_finishing_grain now stands down for a chain that grains itself, so the
# standing note about every output being grained twice became a thing to check
# rather than a thing to report.
def vocab_grain_pool_problems(valid_presets, problems, notes)
  own = valid_presets.select { |_, p| Array(p[:fx]).include?("grain") }
  begin
    probe = Vips::Image.black(8, 8).bandjoin([Vips::Image.black(8, 8)] * 2).copy(interpretation: :srgb) + 128
    problems.concat(finishing_grain_probe_problems(own.keys, probe) do |image, name|
      apply_finishing_grain(image, name)
    end)
  rescue StandardError => e
    problems << "cannot build finishing-grain bypass probe: #{e.class}: #{e.message}"
  end
  notes << "#{own.length} of #{valid_presets.length} valid presets grain in their own chain; " \
           "the rest take the finishing pass"

  # One grain pass, at the end. A lane pool that also draws grain made
  # "grainx2" chains whose passes compounded with the halation drawn before
  # them — the destroyed rather than emulated complaint this tree had to grow
  # out of — so the pools are checked the way every other table is.
  grained_lanes = RANDOM_LANES.select { |_, spec| spec.fetch(:effects).include?(RANDOM_ALWAYS) }
  unless grained_lanes.empty?
    problems << "random lanes draw grain from their pools while the always-grain is appended: " \
                "#{grained_lanes.keys.join(", ")}"
  end
end

# The grain model has its own vocabulary now, and the same rule applies to it:
# a table nothing reads and a name nothing implements both fail quietly.
def vocab_grain_table_problems(problems, notes)
  problems << "GRAIN_CRYSTAL_FIELD is #{GRAIN_CRYSTAL_FIELD}, which grain_crystals does not build" \
    unless %i[worley perlin].include?(GRAIN_CRYSTAL_FIELD)
  stale = RANDOM_WEAR - RECIPE_ALLOWED
  problems << "RANDOM_WEAR names effects no chain can call: #{stale.join(", ")}" unless stale.empty?
  STOCKS.each do |name, data|
    unless data.is_a?(Hash)
      problems << "#{name}: stock definition is not a table"
      next
    end
    problems.concat(grain_knot_problems(name, data[:grain_knots]))
  end
  quoted, grain_problems = stock_grain_levels(STOCKS, GRAIN_SIGMA_SCALE)
  problems.concat(grain_problems)
  wild = quoted.select { |_, levels| levels < 0.5 || levels > 14.0 }
  problems << "granularity outside anything a scan measures: " \
              "#{wild.map { |n, l| "#{n} at #{l.round(1)} levels" }.join(", ")}" unless wild.empty?
  unless quoted.empty?
    notes << "grain is quoted in 8-bit levels at mid-grey: " \
             "#{quoted.minmax_by { |_, l| l }.map { |n, l| "#{n} #{l.round(1)}" }.join(" to ")}"
  end
end

def vocab_flicker_problems(source, problems)
  unless source.include?('when "super8_flicker"') &&
         source.include?("exposure_ev: frame_context&.flicker_ev") &&
         source.include?("flicker_ev: flicker_walk.next_value")
    problems << "super8_flicker is missing its seeded per-frame exposure path"
  end
end

# CONFIG is empty unless a master.json sits beside this file, which is the
# normal state. Saying so is the difference between a default and a setting
# nobody can find the reader for.
def vocab_environment_notes(notes)
  camera_profiles = CAMERA_PROFILES.values.flat_map(&:values)
  camera_ready = camera_profiles.count { |profile| camera_profile_applicable?(profile) }
  if camera_ready < camera_profiles.length
    notes << "camera profile matrices: #{camera_ready}/#{camera_profiles.length} contract-ready; " \
             "entries without #{CAMERA_PROFILE_MATRIX_CONTRACT} remain catalogued and are not applied"
  end
  unless File.exist?(PostproBootstrap.master_config_path)
    notes << "no #{PostproBootstrap.master_config_path} - CONFIG is empty, so jpeg_quality, variations, " \
             "and default_preset use built-in fallbacks (preset=house); the " \
             "#{camera_ready}/#{camera_profiles.length} camera matrices meet the explicit " \
             "#{CAMERA_PROFILE_MATRIX_CONTRACT} transform contract"
  end
  camera_ready
end

# One actual pixel, through actual chains.
#
# Everything above reads tables, which is why a frozen memo cache — an error
# raised in the first or second effect of every preset that has one — sat
# here undetected while this same function printed "0 problems". A table
# checker cannot see a runtime failure, so the checker has to run something.
#
# 8x8 pixels through four presets chosen to cover the machinery the table
# checks cannot reach: HD.apply (film_curve), Spectral.adaptation_matrix
# (spectral_temp), a black-and-white chain and a print chain. Milliseconds.
def vocab_smoke_problems(valid_presets, problems)
  smoke = %i[portrait cinematic noir masterpiece].select { |name| valid_presets.key?(name) }
  begin
    probe = Vips::Image.black(8, 8).add(128).cast("uchar").bandjoin([128, 128]).copy(interpretation: :srgb)
    problems.concat(preset_smoke_problems(smoke, probe) { |image, name| preset(image, name) })
  rescue StandardError => e
    problems << "cannot build 8x8 preset probe: #{e.class}: #{e.message}"
  end
end

def vocab_report(problems, notes, implemented)
  problems.each { |line| puts "BROKEN #{line}" }
  notes.each { |line| puts "NOTE   #{line}" }
  puts "#{PRESETS.length} presets, #{STOCKS.length} stocks, #{LENSES.length} lenses, " \
       "#{implemented.length} effects, #{RECIPE_ALLOWED.length} recipe-allowed - " \
       "#{problems.length} problem(s), #{notes.length} note(s)"
  problems.length
end

def run_introspect
  if ARGV.include?("--vocab-check")
    exit(vocab_check.zero? ? 0 : 1)
  elsif ARGV.include?("--capabilities")
    puts Studio::AnalogCapabilities.report(:postpro)
  elsif ARGV.include?("--list-presets")
    puts list_presets
  elsif ARGV.include?("--list-stocks")
    puts list_stocks
  elsif ARGV.include?("--list-lenses")
    puts list_lenses
  elsif (name = argv_flag("--describe-preset"))
    puts describe_preset(name)
  elsif (scan = argv_flag("--fit-grain"))
    puts introspect_fit_grain(scan)
  elsif ARGV.include?("--map")
    warn "--map refused: source-map support is not part of this build"
    exit 2
  elsif ARGV.include?("--gallery")
    write_gallery(argv_flag("--gallery") || Dir.pwd)
  elsif (name = argv_flag("--css-filter"))
    puts css_filter(name.to_sym)
  elsif (name = argv_flag("--export-lut"))
    export_lut(name.to_sym, introspect_lut_output(name), (argv_flag("--size") || "17").to_i)
  end
end

def introspect_fit_grain(scan)
  report = fit_grain(scan)
  unless report
    $cli_logger.error "cannot read #{scan}"
    exit 2
  end
  report
end

def introspect_lut_output(name)
  requested_output = argv_flag("--output")
  out = requested_output
  if out.to_s.empty?
    safe_name = name.to_s.gsub(/[^0-9A-Za-z_-]+/, "_")
    out = File.join(Postpro::Constitution::OUTPUT_DIR, "postpro_#{safe_name}.cube")
    out = Postpro::Constitution.available_output_path(out)
    # A LUT's source is a preset, not a file, so the beside-source rule has no
    # input to compare against; the render directory is where it belongs.
    Postpro::Constitution.verify_unused_output!(out)
  else
    Postpro::Constitution.verify_distinct_source!(input_path: POSTPRO_ENTRY, output_path: out)
    Postpro::Constitution.verify_unused_output!(out)
  end
  out
end

# postpro.rb and the lib/ files it loads, in load order, as one text. The
# source audits read methods by name, and a method lives in whichever file
# holds its subject.
def postpro_source
  POSTPRO_SOURCE_FILES.map { |path| File.read(path) }.join("\n")
end

# Source audits need exact method spans. Regexes around `end` either stop inside
# nested blocks or absorb comments/constants after a method. Prism is a default
# gem on the supported Ruby line, so a missing parser is a real checker failure.
def postpro_source_methods(source)
  require "prism"
  parsed = Prism.parse(source)
  raise ArgumentError, "postpro source audit could not parse its own source" unless parsed.success?

  parsed.value.statements.body.each_with_object({}) do |node, methods|
    next unless node.is_a?(Prism::DefNode)

    methods[node.name.to_s] = source.byteslice(node.location.start_offset...node.location.end_offset)
  end
end

def postpro_method_calls(body)
  require "prism"
  parsed = Prism.parse(body)
  raise ArgumentError, "postpro method source could not be parsed" unless parsed.success?

  definition = parsed.value.statements.body.first
  return [] unless definition.is_a?(Prism::DefNode)

  names = []
  pending = [definition.body].compact
  until pending.empty?
    node = pending.pop
    next if node.is_a?(Prism::DefNode)

    names << node.name.to_s if node.is_a?(Prism::CallNode) && node.receiver.nil?
    pending.concat(node.child_nodes.compact)
  end
  names.uniq
end

def postpro_method_reaches?(methods, from, target, seen: [], calls: nil)
  method_name = from.to_s
  return false if seen.include?(method_name)
  return false unless methods.key?(method_name)

  calls ||= methods.transform_values { |body| postpro_method_calls(body) }
  callees = calls.fetch(method_name, [])
  return true if callees.include?(target.to_s)

  callees.any? do |callee|
    methods.key?(callee) &&
      postpro_method_reaches?(methods, callee, target, seen: seen + [method_name], calls:)
  end
end

def postpro_case_label_duplicates(body, predicate_name)
  return [] unless body

  require "prism"
  parsed = Prism.parse(body)
  raise ArgumentError, "postpro case inventory could not parse its method" unless parsed.success?

  duplicates = []
  pending = [parsed.value]
  until pending.empty?
    node = pending.pop
    if node.is_a?(Prism::CaseNode) &&
       node.predicate.is_a?(Prism::LocalVariableReadNode) &&
       node.predicate.name == predicate_name.to_sym
      scan_case_label_duplicates(node, duplicates)
    end
    pending.concat(node.child_nodes.compact)
  end
  duplicates.uniq
end

def scan_case_label_duplicates(node, duplicates)
  seen = {}
  node.conditions.each do |branch|
    next unless branch.is_a?(Prism::WhenNode)

    branch.conditions.each do |condition|
      next unless condition.is_a?(Prism::StringNode)

      label = condition.unescaped
      previous_branch = seen[label]
      duplicates << label if previous_branch && !previous_branch.equal?(branch)
      seen[label] ||= branch
    end
  end
end

def postpro_case_labels(body, predicate_name)
  return [] unless body

  require "prism"
  parsed = Prism.parse(body)
  raise ArgumentError, "postpro case inventory could not parse its method" unless parsed.success?

  labels = []
  pending = [parsed.value]
  until pending.empty?
    node = pending.pop
    if node.is_a?(Prism::CaseNode) &&
       node.predicate.is_a?(Prism::LocalVariableReadNode) &&
       node.predicate.name == predicate_name.to_sym
      node.conditions.each do |branch|
        next unless branch.is_a?(Prism::WhenNode)

        branch.conditions.each do |condition|
          labels << condition.unescaped if condition.is_a?(Prism::StringNode)
        end
      end
    end
    pending.concat(node.child_nodes.compact)
  end
  labels.uniq
end

# A named step is not enough: the case arm must consume the value it promises
# to read. This catches a preset field that has a matching but disconnected FX.
# A preset key must be read by executable Ruby in the matching case arm.
# Prism excludes comments and strings, which source-text matching mistakes for code.
def postpro_node_reads_p_key?(root, key)
  pending = [root].compact
  until pending.empty?
    candidate = pending.pop
    if candidate.is_a?(Prism::CallNode)
      receiver = candidate.receiver
      p_receiver = (receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == :p) ||
                   (receiver.is_a?(Prism::CallNode) && receiver.receiver.nil? && receiver.name == :p)
      if p_receiver && (candidate.name == :[] || candidate.name == :fetch)
        arguments = candidate.arguments&.arguments || []
        return true if arguments.any? do |argument|
          argument.is_a?(Prism::SymbolNode) && argument.unescaped == key.to_s
        end
      end
    end
    pending.concat(candidate.child_nodes.compact)
  end
  false
end

# The matching effect call itself must consume the key. A discarded p[:temp]
# expression elsewhere in the same when arm does not configure the rendered effect.
def preset_effect_reads_key?(preset_source, effect, key)
  return false unless preset_source

  branch = fx_dispatch_cases(preset_source).filter_map { |dispatch| fx_arm_branch(dispatch, effect) }.first
  return false unless branch

  fx_arm_reads_key?(branch, effect, key)
end

# One `case fx` per grade_* helper: an effect's arm lives in whichever helper
# owns it, so the search covers every dispatch case rather than the first.
def fx_dispatch_cases(preset_source)
  require "prism"
  parsed = Prism.parse(preset_source)
  return [] unless parsed.success?

  # Ruby executes the first matching when branch. Later duplicate labels are
  # unreachable and must not lend a key read to the active effect arm.
  pending = [parsed.value]
  cases = []
  until pending.empty?
    node = pending.shift
    if node.is_a?(Prism::CaseNode) &&
       node.predicate.is_a?(Prism::LocalVariableReadNode) &&
       node.predicate.name == :fx
      cases << node
    end
    pending.concat(node.child_nodes.compact)
  end
  cases
end

def fx_arm_branch(dispatch, effect)
  dispatch.conditions.find do |candidate|
    candidate.is_a?(Prism::WhenNode) &&
      candidate.conditions.any? do |condition|
        condition.is_a?(Prism::StringNode) && condition.unescaped == effect.to_s
      end
  end
end

def fx_arm_reads_key?(branch, effect, key)
  pending = [branch.statements].compact
  until pending.empty?
    candidate = pending.pop
    if candidate.is_a?(Prism::CallNode) && candidate.receiver.nil? && candidate.name.to_s == effect.to_s
      return true if postpro_node_reads_p_key?(candidate, key)
    end
    pending.concat(candidate.child_nodes.compact)
  end
  false
end

# Preset data has a closed vocabulary. A newly added field must either be a
# built-in dispatch field, a mechanism-level field (iso), or have an explicit
# effect reader below. Unknown knobs must fail loudly rather than disappear.
def auditable_preset_rows(presets)
  return [{}, ["PRESETS is not a table"]] unless presets.is_a?(Hash)

  rows = {}
  problems = []
  presets.each do |name, definition|
    if definition.is_a?(Hash)
      rows[name] = definition
    else
      problems << "#{name}: preset definition is not a table"
    end
  rescue StandardError => e
    problems << "#{name}: preset definition cannot be read: #{e.class}: #{e.message}"
  end
  [rows, problems]
rescue StandardError => e
  [{}, ["PRESETS audit raises #{e.class}: #{e.message}"]]
end

def preset_unregistered_keys(preset_data, key_readers)
  return [[:invalid_preset_data, preset_data.class.name]] unless preset_data.is_a?(Hash)

  base_keys = %i[fx stock intensity iso]
  invalid_key_types = preset_data.keys.reject { |key| key.is_a?(Symbol) }
    .map { |key| [:invalid_key_type, key.inspect] }
  unknown = preset_data.keys.select { |key| key.is_a?(Symbol) } - base_keys - key_readers.keys
  unknown + invalid_key_types
end

# Keep checking the remaining probe presets after one renderer raises. A single
# broken chain must not hide later independent failures from the operator.
def preset_smoke_problems(names, probe)
  Array(names).filter_map do |name|
    begin
      out = yield(probe, name)
      "preset #{name} returned nothing for an 8x8 probe" unless out
    rescue StandardError => e
      "preset #{name} raises on an 8x8 probe: #{e.class}: #{e.message}"
    end
  end
end

# The finishing-grain bypass is a separate runtime proof. Its failure must be
# recorded as a finding, not allowed to abort the table diagnostics that follow.
def finishing_grain_probe_problems(names, probe)
  name = Array(names).first
  return ["no preset grains in its own chain; finishing-grain bypass cannot be verified"] unless name

  passed_through = yield(probe, name)
  return [] if passed_through == probe

  ["apply_finishing_grain still runs over a chain that grains itself"]
rescue StandardError => e
  ["finishing-grain bypass probe raises: #{e.class}: #{e.message}"]
end

# A broken H&D table is a finding, not a reason the rest of --vocab-check dies.
# Validate the numeric domain before asking the curve code to evaluate powers or
# divide by the pivot; keep each channel's failure local to its own record.
def hd_curve_problems(name, channel, parameters)
  values = parameters.is_a?(Array) ? parameters : []
  valid_numbers = values.length == 4 && values.all? do |value|
    value.is_a?(Numeric) && value.real? && value.to_f.finite?
  end
  return ["#{name} #{channel}: curve parameters must be four finite real numbers"] unless valid_numbers

  dmin, dmax, pivot, gamma = values
  problems = []
  problems << "#{name} #{channel}: Dmin #{dmin} is not below Dmax #{dmax}" unless dmin < dmax
  problems << "#{name} #{channel}: Dmin #{dmin} is outside [0, 1]" unless dmin >= 0 && dmin <= 1
  problems << "#{name} #{channel}: Dmax #{dmax} is outside [0, 1]" unless dmax >= 0 && dmax <= 1
  problems << "#{name} #{channel}: pivot #{pivot} is outside (Dmin, Dmax)" unless dmin < pivot && pivot < dmax
  problems << "#{name} #{channel}: pivot #{pivot} is outside (0, 1)" unless pivot > 0 && pivot < 1
  problems << "#{name} #{channel}: gamma #{gamma} is not positive" unless gamma > 0
  return problems unless problems.empty?

  drops = HD.channel_curve(values).each_cons(2).count { |a, b| b < a }
  problems << "#{name} #{channel}: curve inverts at #{drops} of 255 steps" if drops.positive?
  problems
rescue StandardError => e
  ["#{name} #{channel}: curve evaluation raises #{e.class}: #{e.message}"]
end

def stock_matrix_audit(name, matrix)
  return { offset: nil, problem: nil } if matrix.nil?

  valid = matrix.is_a?(Array) && matrix.length == 9 && matrix.all? do |value|
    value.is_a?(Numeric) && value.real? && value.to_f.finite?
  end
  return { offset: nil, problem: "#{name}: colour matrix must contain nine finite real numbers" } unless valid

  offset = matrix.each_slice(3).map { |row| (row.sum - 1.0).abs }.max
  { offset:, problem: nil }
rescue StandardError => e
  { offset: nil, problem: "#{name}: colour matrix audit raises #{e.class}: #{e.message}" }
end

def grain_knot_problems(name, knots)
  return [] if knots.nil?

  valid = knots.is_a?(Array) && knots.all? do |value|
    value.is_a?(Numeric) && value.real? && value.to_f.finite?
  end
  return ["#{name} grain_knots must be an array of finite real numbers"] unless valid

  problems = []
  problems << "#{name} grain_knots needs at least two knots" if knots.length < 2
  problems << "#{name} grain_knots go negative" if knots.any?(&:negative?)
  problems
rescue StandardError => e
  ["#{name} grain_knots audit raises #{e.class}: #{e.message}"]
end

def stock_grain_levels(stocks, scale)
  levels = {}
  problems = []
  stocks.each do |name, data|
    unless data.is_a?(Hash)
      problems << "#{name}: stock definition is not a table"
      next
    end

    grain = data[:grain]
    next if grain.nil?
    unless grain.is_a?(Numeric) && grain.real? && grain.to_f.finite? && grain >= 0
      problems << "#{name}: grain must be a finite nonnegative number"
      next
    end

    level = grain * scale
    unless level.to_f.finite?
      problems << "#{name}: scaled grain is not finite"
      next
    end
    levels[name] = level
  rescue StandardError => e
    problems << "#{name}: grain measurement raises #{e.class}: #{e.message}"
  end
  [levels, problems]
end

# Does every preset name things that exist, and does every table have a row for
# every stock that reaches it?
#
# Nothing asked, and the answers were no. preset() returned the image unchanged
# for an fx name it had no arm for while still logging the step as run; five
# presets declared a lens that no chain applied; four stocks had no row in
# RECIPROCITY_SHIFT and one none in PUSH_RESPONSE, so they silently borrowed
# Portra's; every STOCKS entry carried a colour matrix that nothing read; and
# recipe() called two thirds of its allowed effects with an intensity in the
# slot where a stock symbol, an RGB triplet or a Kelvin value belongs.
#
# None of it raised. That is the whole reason for this: the failure mode of a
# table-driven pipeline is not a crash, it is a picture that came out slightly
# wrong and a log that says everything ran.
#
# No image processing and no files touched — it reads the tables.
# What grain does this scan actually carry?
#
# Until this existed the only way to set STOCKS[:grain] was to choose a number
# that looked about right, and every number in that column was chosen that way.
# Zhang, Wang, Tian and Pappas (TOG 42:4, 2023) derive the Boolean model's
# statistics in closed form and, with them, estimators that run backwards from
# a scan to the parameters. This is that estimator at the resolution this file
# needs: sigma per tone, which is the scaling function, and the correlation
# radius, which is the crystal.
#
# Point it at a flat frame — a sky, a wall, a grey card, a clear rebate.
# Structure in the picture reads as grain and inflates the answer, which is why
# the bins are printed rather than one confident number.
#
# Run against this file's own output at a known strength it reads about 15% low
# and one step fine: tri_x rendered at a declared 6.0 levels and a 4.0 px
# crystal comes back 5.0 and 3.4. The residual is a high-pass, so the grain's
# coarsest octave is subtracted along with the picture. Read the figures as a
# floor, and read the knots, which are a ratio and carry none of the bias.
FIT_GRAIN_BINS = 16
FIT_GRAIN_LAGS = 12

# nil means the scan could not be read; the CLI owns the exit code so a
# missing file cannot look like a measurement.
def fit_grain(path)
  image = load_image(path)
  return nil unless image

  luma = rgb_bands(image).colourspace("b-w").cast("float")
  local = luma.gaussblur(4.0)
  residual = luma - local
  pixels = luma.width * luma.height

  bins = (0...FIT_GRAIN_BINS).map do |bin|
    low = bin * 256.0 / FIT_GRAIN_BINS
    mask = ((local >= low) & (local < low + 256.0 / FIT_GRAIN_BINS)).linear([1.0 / 255], [0])
    share = mask.avg
    next [low.round, nil, 0] if share * pixels < 256

    [low.round, Math.sqrt((residual * residual * mask).avg / share), (share * pixels).round]
  end

  [fit_grain_report(path, luma, bins), fit_grain_correlation(residual)].join("\n")
end

# The first lag at which the residual stops agreeing with itself is the
# crystal, in pixels of this scan.
def fit_grain_correlation(residual)
  width = residual.width
  variance = residual.deviate**2
  return "  correlation: flat residual, nothing to measure" if variance < 1e-9

  correlations = (1..FIT_GRAIN_LAGS).map do |lag|
    shifted = residual.extract_area(lag, 0, width - lag, residual.height)
    (residual.extract_area(0, 0, width - lag, residual.height) * shifted).avg / variance
  end
  crossing = correlations.index { |c| c < Math::E**-1 }
  radius = crossing ? crossing + 1 : FIT_GRAIN_LAGS
  implied = radius * GRAIN_REFERENCE_WIDTH / width
  format("  correlation radius %d px at this width, which is GRAIN_CELL_BASE %.1f at the 2048 px reference\n" \
         "  lags 1..%d: %s", radius, implied, FIT_GRAIN_LAGS, correlations.map { |c| c.round(2) }.join(" "))
end

def fit_grain_report(path, luma, bins)
  midtone = bins.map { |low, sigma, _| [((low + 8) - 128).abs, sigma] }.reject { |_, s| s.nil? }.min_by(&:first)
  peak = midtone&.last
  knots = bins.map { |_, sigma, _| peak && sigma ? (sigma / peak).round(3) : 0.0 }
  lines = ["fit-grain #{File.basename(path)} #{luma.width}x#{luma.height}"]
  bins.each do |low, sigma, count|
    lines << format("  sRGB %3d-%3d  sigma %s  (%d px)", low, low + (256 / FIT_GRAIN_BINS) - 1,
                    sigma ? format("%5.2f", sigma) : "    -", count)
  end
  lines << format("  mid-grey sigma %.2f levels, which is STOCKS[:grain] %.0f at GRAIN_SIGMA_SCALE %.2f",
                  peak || 0.0, (peak || 0.0) / GRAIN_SIGMA_SCALE, GRAIN_SIGMA_SCALE)
  lines << "  grain_knots: [#{knots.join(", ")}]"
  # Newson et al. (SSVM 2017): coverage u of a Boolean crystal field has
  # variance u(1-u). GRAIN_SCALING_KNOTS is that envelope. R² against it says
  # whether this scan is emulsion or a LUT.
  r2 = boolean_envelope_r2(knots)
  lines << format("  Boolean envelope R² %.3f (Newson u(1-u); a LUT stock lands well below 0.9)", r2)
  lines.join("\n")
end

def boolean_envelope_knots(bins = FIT_GRAIN_BINS)
  denom = [bins - 1, 1].max.to_f
  (0...bins).map do |index|
    coverage = index / denom
    Math.sqrt(coverage * (1.0 - coverage)) * 2.0
  end
end

def boolean_envelope_r2(measured)
  model = boolean_envelope_knots(measured.size)
  n = measured.size.to_f
  mean_m = measured.sum / n
  mean_b = model.sum / n
  cov = measured.zip(model).sum { |m, b| (m - mean_m) * (b - mean_b) }
  var_m = measured.sum { |m| (m - mean_m)**2 }
  var_b = model.sum { |b| (b - mean_b)**2 }
  return 0.0 if var_m < 1e-12 || var_b < 1e-12

  (cov / Math.sqrt(var_m * var_b))**2
end
