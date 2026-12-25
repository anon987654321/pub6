# frozen_string_literal: true

# Random Effects
# A random chain, grown rather than sampled.
#
# A random subset without a shared process is the Photoshop filter menu, and it
# looks like one: tilt-shift and selenium toning and teal-orange on the same
# frame, each at half strength, none of them agreeing about what the picture is.
# What makes a chain read as a grade instead is that its steps belong to one
# process — a stock, a development, a print, one way of having been damaged.
#
# Nobody declares those families here. They are read off the eighty-two presets,
# each a colourist's answer to the same question: a candidate may
# join the chain only where some preset already puts it beside everything
# already picked. The graph is dense enough to carry it — greedy walks run five
# to thirteen effects, median eight — so the constraint buys coherence without
# costing variety.
RANDOM_CHAIN_LENGTH = (4..8)
# Grain is not optional, ever. The argument of this whole file is that an
# emulsion is a physical process, and a chain with no crystals in it is a colour
# filter with opinions.
RANDOM_ALWAYS = "grain"
RANDOM_VARIATIONS = (5..10)
RANDOM_VARIATION_RANGE = RANDOM_VARIATIONS.freeze

RANDOM_ANALOG_CORE = %w[
  film_curve halation stock_matrix dir_coupler adjacency_effects film_base_density
  orange_mask print_film paper_texture dilla_head_bump dilla_tape_saturation
  dilla_vinyl_bandlimit dilla_phasy dilla_console_sum
].freeze

# Grain is removed from every lane pool: `random_finish` appends the
# always-grain once at the end, and a lane draw putting another grain earlier
# in the chain made "grainx2" — two passes of what compositors forbid stacking
# ("don't mix grain on top of grain in the plate"). One grain pass, last.

RANDOM_LANES = {
  subtle_analog: {
    effects: %w[
      spectral_temp film_curve stock_matrix dir_coupler adjacency_effects halation
      film_base_density orange_mask print_film shadow_lift highlight_roll micro_contrast
      warmth
    ].freeze,
    strength: (0.16..0.42),
  },
  cinematic_color: {
    effects: %w[
      spectral_temp color_temp film_curve stock_matrix halation orange_mask print_film
      tonemap split_toning teal_orange warmth shadow_lift highlight_roll micro_contrast
    ].freeze,
    strength: (0.24..0.58),
  },
  artistic_analog: {
    effects: %w[
      film_curve halation stock_matrix dir_coupler adjacency_effects bloom_pro
      double_exposure lith_print cyanotype technicolor faded_print polaroid_frame
      soft_focus golden_hour_glow cross_process lens_flare film_scratches
      dilla_head_bump dilla_tape_saturation dilla_vinyl_bandlimit dilla_phasy
    ].freeze,
    strength: (0.34..0.72),
  },
  bleeding_edge_analog: {
    effects: %w[
      film_curve halation stock_matrix dilla_head_bump dilla_tape_saturation
      dilla_vinyl_bandlimit dilla_phasy dilla_console_sum vhs_luma_bleed
      vhs_chroma_delay vhs_head_switch_band vhs_tracking_noise vhs_interlace_comb
      crt_phosphor_bloom crt_scanlines minidv_block_dropout hi8_chroma_noise
      scan_noise newton_rings reticulation gate_weave lens_ghosting anamorphic_flare
    ].freeze,
    strength: (0.48..0.88),
  },
}.freeze

RANDOM_LANE_NAMES = RANDOM_LANES.keys.freeze

def random_lane(rng)
  RANDOM_LANE_NAMES.sample(random: rng)
end

# One or two steps carry the look and the rest are barely there.
#
# Nine effects at half strength each is mud, and it is the clearest tell of an
# amateur stack: everything turned up, nothing decided. A grade has a subject.
RANDOM_LEADS = (1..2)
# Every chain shapes the light, because a chain that leaves the light alone is
# a chain about texture, and texture is the shallow half of a photograph. One
# of these runs in every picture, and it leads.
RANDOM_SHAPES = %w[relight aerial_depth].freeze

# The wear shelf: dust, scanner noise, tape dropouts, fogged fixer, gate weave.
#
# Off by default, and that is the change. These may not lead — dust and hair at
# 0.94 is the amateur move in a single line, the artefact becoming the picture
# — but the deeper problem is that they are loud by construction. They read as
# an effect where the rest of this file is trying to read as a photograph.
# `--rough` brings them back for the runs that want a handled print, still
# capped and still never leading. A preset is free to disagree; a preset was
# written by somebody.
RANDOM_WEAR = %w[dust_and_hair newton_rings scan_noise gate_weave
                        dodgeburn_artifacts fixing_bath_fog reticulation
                        film_curl_vignette lens_ghosting anamorphic_flare
                        vhs_luma_bleed vhs_chroma_delay vhs_head_switch_band
                        vhs_tracking_noise vhs_interlace_comb
                        crt_phosphor_bloom crt_scanlines minidv_block_dropout
                        hi8_chroma_noise].freeze

# A lead has to read. At 0.38 to 0.66 with supports at 0.05 to 0.16 the stack summed
# to almost nothing and five takes of one frame looked like one take (operator
# review, 2026-10-20), so the leads sit high and the supports are audible.
RANDOM_LEAD_STRENGTH = (0.55..0.9)
RANDOM_SUPPORT_STRENGTH = (0.12..0.28)
# And one step is allowed to disagree with the family, quietly. A chain that is
# only coherent is a template; the interest is in the one thing that should not
# be there, at a strength that makes it a suggestion rather than a joke.
RANDOM_WILDCARD_CHANCE = 0.5

RANDOM_WILDCARD_STRENGTH = (0.1..0.25)
# Heavy mode (--heavy) starts each take from a named look and deals the lanes
# round-robin so one run spans subtle analog to bleeding edge. It is opt-in:
# measured on nine photographs (2026-10-27), 69% of its takes lost the
# source's colour or shapes against 10% of light takes, and its damage rose
# with chain length (53% at 9-11 steps, 100% past 15) and with the strength
# lift it used to apply. A look keeps all its own steps; the random steps grown
# around it stop at HEAVY_MAX_STEPS, and every strength sits in the same band
# as a light take's, since professional practice mixes a look below full
# strength rather than above it.
HEAVY_MAX_STEPS = 10

# Ten takes per photograph in either mode, the top of the constitution's
# five-to-ten range: heavy's lane deal goes round twice and HEAVY_LOOKS has
# eighteen looks, so no two of ten share one. --count sets any other number.
RANDOM_TAKES = 10
HEAVY_LANE_DEAL = %i[
  subtle_analog cinematic_color artistic_analog bleeding_edge_analog bleeding_edge_analog
].freeze

def heavy_mode? = ENV.fetch("POSTPRO_HEAVY", "0") == "1"
# The maximal emulation stack, asked for by name. It is not a default and must
# never become one: this file's whole argument above is that a chain has a
# subject, and this mode deliberately refuses that argument because the
# operator asked to hear every effect at once. --rough admits the wear shelf;
# --all-effects admits the wear shelf, the softening and artefact shelves, and
# lifts the step cap, so one take runs the full effect vocabulary in physical
# stage order with a single grain pass last.
def all_effects_mode? = ENV.fetch("POSTPRO_ALL_EFFECTS", "0") == "1" || ARGV.include?("--all-effects")
# Two marks of wear is a print that has been handled. Five is a prop.
# --all-effects is the one caller that wants the prop shelf whole.
RANDOM_WEAR_CEILING = 2
def wear_ceiling = all_effects_mode? ? Float::INFINITY : RANDOM_WEAR_CEILING
# A repeat is a second pass, not a second effect: halation twice at different
# radii is what a bright window through a thick base does, and it only means
# anything when the first pass was one of the leads.
RANDOM_DUPLICATE_CHANCE = 0.3
# No two pictures out of one run may be near neighbours. Jaccard over the effect
# sets, with a fresh stock each time.
RANDOM_SIMILARITY_CEILING = 0.34
RANDOM_DRAW_ATTEMPTS = 40

# Effects that can start a chain: not damage, not the backbone, and known to
# some preset, so that the walk has somewhere to go.
# What a chain may draw from. The wear shelf is not in it unless --rough says
# so, and the shape step is appended rather than drawn, so it never has to
# argue with the co-occurrence graph it appears in no preset of.
def random_seeds(lane = nil)
  (random_pool(lane) - random_common_spine) & random_affinity.keys.flatten.uniq
end

# What softens: lens and defocus simulations, diffusion, cross-fades, and the
# two effects that blur as a side effect (faded_print, vinyl band-limit).
RANDOM_SOFTENING = %w[
  optical_blur emulsion_defocus diffraction_blur tilt_shift bokeh_rendering soft_focus
  cross_fade cross_process bloom_pro golden_hour_glow vintage_lens faded_print dilla_vinyl_bandlimit
].freeze

# What prints a relief or a halo, fringes or bends the frame, or lays something over it.
RANDOM_ARTEFACTS = %w[
  dilla_head_bump adjacency_effects micro_contrast clarity selective_sharpen edge_aware_nr
  chromatic_aberration longitudinal_ca lens_distortion dilla_phasy lens_flare
  polaroid_frame film_scratches double_exposure
].freeze

# A random take never draws these unless --rough asks for them. Seen on the
# operator's photos, they made takes look embossed, blurred or broken; a random
# take is a clean film grade without them.
RANDOM_UNCLEAN = (RANDOM_SOFTENING + RANDOM_ARTEFACTS + RANDOM_WEAR).freeze

def random_pool(lane = nil)
  allowed = lane ? RANDOM_LANES.fetch(lane).fetch(:effects) : RECIPE_ALLOWED - [RANDOM_ALWAYS] - RANDOM_SHAPES
  allowed &= RECIPE_ALLOWED
  allowed -= RANDOM_SHAPES + %w[local_dodge_burn]
  return allowed if all_effects_mode?

  ARGV.include?("--rough") ? allowed : allowed - RANDOM_UNCLEAN
end

# Which effects a colourist actually puts together, counted off the presets.
def random_affinity
  @random_affinity ||= begin
    pairs = Hash.new(0)
    PRESETS.each_value { |p| Array(p[:fx]).uniq.combination(2) { |a, b| pairs[[a, b].sort] += 1 } }
    pairs
  end
end

# Where each effect belongs in a chain, measured across all eighty-two presets.
#
# A chain in a random order is mush: a print stock before the film curve, a
# vignette before the lens. Rather than declare a stage table that would drift
# from the presets, read the presets — each one is a colourist's ordering, and
# the mean normalised position of an effect across all of them is the order it
# wants to run in. An effect no preset uses sits with the artefacts, late.
def random_stage_rank
  @random_stage_rank ||= begin
    positions = Hash.new { |table, key| table[key] = [] }
    PRESETS.each_value do |p|
      chain = Array(p[:fx])
      chain.each_with_index do |fx, index|
        positions[fx] << (chain.size < 2 ? 0.5 : index.to_f / (chain.size - 1))
      end
    end
    measured = positions.transform_values { |seen| seen.sum / seen.size }
    # The finishing grain is appended after the drawn steps, so it ranks last.
    RECIPE_ALLOWED.to_h { |fx| [fx, measured.fetch(fx, 0.85)] }.merge(RANDOM_ALWAYS => 1.0)
  end
end

# An ordered list of [effect, params] pairs, which is what recipe() iterates. A
# list rather than a hash precisely so an effect can appear twice.
#
# `avoid` holds the chains this run has already drawn. A draw that overlaps one
# of them too far is thrown back, up to a bounded number of attempts, after
# which the least similar of them is used — a run of five pictures that are five
# versions of one picture is the other way to waste somebody's afternoon.
def random_chain(rng = Random.new(postpro_seed), avoid: [], lane: nil)
  closest = nil
  lane = random_lane(rng) if lane.nil?
  RANDOM_DRAW_ATTEMPTS.times do
    picked, wildcard = random_draw(rng, lane:)
    overlap = avoid.map { |other| random_similarity(picked, other.map(&:first)) }.max || 0.0
    return random_finish(picked, wildcard, rng, avoid, lane:) if overlap <= RANDOM_SIMILARITY_CEILING

    closest = [overlap, picked, wildcard] if closest.nil? || overlap < closest.first
  end
  random_finish(closest[1], closest[2], rng, avoid, lane:)
end

# Two chains that share optical_blur, spectral_temp and film_curve share a
# spine, not a look — most presets carry all three. Similarity is measured over
# what is distinctive, meaning the effects fewer than half the presets use, so
# the common backbone stops reading as a resemblance.
def random_similarity(one, two)
  left = random_distinctive(one)
  right = random_distinctive(two)
  return 0.0 if left.empty? || right.empty?

  (left & right).length.to_f / (left | right).length
end

def random_distinctive(names) = names - random_common_spine

# The steps more than half the presets carry: today spectral_temp, film_curve,
# grain and optical_blur.
def random_common_spine
  @random_common_spine ||= begin
    counts = Hash.new(0)
    PRESETS.each_value { |p| Array(p[:fx]).uniq.each { |fx| counts[fx] += 1 } }
    counts.select { |_, n| n > PRESETS.length / 2 }.keys
  end
end

def random_chain_length = RANDOM_CHAIN_LENGTH

# Grow from one effect, admitting only what some preset puts beside all of it.
def random_draw(rng, lane:)
  pool = random_pool(lane)
  target = rng.rand(random_chain_length)
  # Seeded on something that could be the subject, and that can grow. Starting
  # from an artefact grows a chain of nothing but damage — reticulation into
  # fixing-bath fog into gate weave — and then something has to lead it, and dust
  # does. Starting from an effect no preset uses grows nothing at all: five of the
  # seventy-three have no affinity with anything, and seeding on one of those
  # rendered a picture whose whole grade was dual_base_density and grain. They
  # stay reachable as the wildcard, which is where a stranger belongs.
  seeds = random_seeds(lane)
  seeds = pool if seeds.empty?
  analog_pool = pool & (RANDOM_ANALOG_CORE - [RANDOM_ALWAYS])

  # Start with a seed plus two analog steps that are pairwise supported by the
  # observed preset graph. Adding arbitrary analog steps here broke the same
  # co-occurrence invariant the growth loop below enforces.
  picked = seeded_supported_pair(seeds, analog_pool, rng)
  picked ||= [seeds.sample(random: rng)]
  extend_analog_backbone(picked, analog_pool, rng)
  grow_admissible_chain(picked, pool, rng, target)
  wildcard = rng.rand < RANDOM_WILDCARD_CHANCE ? (pool - picked).sample(random: rng) : nil
  [picked + [wildcard].compact + [RANDOM_SHAPES.sample(random: rng)], wildcard]
end

def seeded_supported_pair(seeds, analog_pool, rng)
  seeds.shuffle(random: rng).each do |seed|
    pairs = (analog_pool - [seed]).combination(2).select do |left, right|
      [[seed, left], [seed, right], [left, right]].all? do |a, b|
        random_affinity[[a, b].sort].positive?
      end
    end
    next if pairs.empty?

    picked = [seed, *pairs.sample(random: rng)]
    return picked
  end
  nil
end

def extend_analog_backbone(picked, analog_pool, rng)
  2.times do
    analog = (analog_pool - picked).select do |candidate|
      picked.all? { |held| random_affinity[[candidate, held].sort].positive? }
    end.sample(random: rng)
    picked << analog if analog
  end
end

def grow_admissible_chain(picked, pool, rng, target)
  while picked.length < target
    admissible = (pool - picked).select do |candidate|
      next false if RANDOM_WEAR.include?(candidate) &&
                    (picked & RANDOM_WEAR).length >= wear_ceiling

      picked.all? { |held| random_affinity[[candidate, held].sort].positive? }
    end
    break if admissible.empty?

    picked << admissible.sample(random: rng)
  end
end

def random_finish(picked, wildcard, rng, avoid = [], lane: random_lane(rng))
  # Nor is the backbone the subject. optical_blur, spectral_temp and film_curve
  # are in most presets because most pictures want a little of each; leading
  # with optical_blur at 0.95 is not a look, it is an out-of-focus photograph.
  candidates = picked - [wildcard] - RANDOM_WEAR - random_common_spine
  candidates = picked - [wildcard] if candidates.empty?
  # The shape step is one of the leads, not an extra one: three leads is three
  # things asking to be looked at.
  shaping = picked & RANDOM_SHAPES
  leads = shaping | candidates.sample(rng.rand(RANDOM_LEADS) - shaping.length, random: rng)
  # A second pass belongs a quarter of the way further along the process, not at
  # the end and not next to the first: two adjacent passes of one effect are
  # just one stronger pass, and the interest is in what happened in between.
  # Never the shape step. Relighting twice in a row is relighting once, harder,
  # and the whole argument for a repeat is what happens between the passes.
  repeatable = leads - RANDOM_SHAPES
  repeat = repeatable.sample(random: rng) if repeatable.any? && rng.rand < RANDOM_DUPLICATE_CHANCE
  keyed = picked.map { |fx| [fx, random_stage_rank[fx], rng.rand] }
  keyed << [repeat, [random_stage_rank[repeat] + 0.25, 1.0].min, rng.rand] if repeat
  ordered = keyed.sort_by { |_, rank, jitter| [rank, jitter] }.map(&:first)
  seen = Hash.new(0)
  chain = ordered.map do |fx|
    repeat = (seen[fx] += 1) > 1
    band = if repeat || fx == wildcard then wildcard_or_repeat_strength(fx, wildcard)
           elsif leads.include?(fx) then RANDOM_LEAD_STRENGTH
           else RANDOM_SUPPORT_STRENGTH
           end
    [fx, (band.first + rng.rand * (band.last - band.first)).round(2)]
  end
  band = RANDOM_LANES.fetch(lane).fetch(:strength)
  chain << [RANDOM_ALWAYS, { "intensity" => (band.first + rng.rand * (band.last - band.first)).round(2),
                             "stock" => random_stock(rng, avoid).to_s }]
end

# A repeat is a lighter second pass; a wildcard is a suggestion. Same band.
def wildcard_or_repeat_strength(_fx, _wildcard) = RANDOM_WILDCARD_STRENGTH

# A fresh emulsion per picture while there are any left unused this run.
def random_stock(rng, avoid)
  spent = avoid.filter_map { |chain| chain.last&.last }
               .filter_map { |params| params.is_a?(Hash) ? params["stock"] : nil }
  (STOCKS.keys - spent.map(&:to_sym)).then { |left| left.empty? ? STOCKS.keys : left }
                                     .sample(random: rng)
end

def random_chain_name(chain)
  chain.map { |fx, _| fx }.tally.map { |fx, n| n > 1 ? "#{fx}x#{n}" : fx }.join("-")
end

# Looks that commit. A heavy take starts from one of these named presets at full
# strength, so five takes of one frame differ in what they decided and not only in
# how much they changed it. They span stocks and colour worlds on purpose.
HEAVY_LOOKS = %i[
  noir neon_night tokyo_night bleached magic_hour kodachrome_look technicolor_3strip
  cross_process cyanotype_look infrared_look cinematic blockbuster golden_age
  day_for_night process_e6 reversal dream silver_gelatin
].freeze

# A preset written as the ordered recipe the random chains speak, so a look can be
# merged with drawn steps. Effects the recipe vocabulary lacks are dropped.
def preset_as_recipe(name)
  data = PRESETS.fetch(name.to_sym)
  stock = (data[:stock] || :kodak_portra).to_s
  intensity = (data[:intensity] || 0.8).to_f.clamp(0.3, 1.0)
  Array(data[:fx]).map(&:to_s).uniq.filter_map do |fx|
    next unless RECIPE_ALLOWED.include?(fx)

    [fx, look_step_params(data, fx, intensity, stock)]
  end
end

# Everything the preset tells its own steps, so a look-led take runs the look as
# the preset does: its stops, exposure time, print stock, lens and age, not
# only its intensity and stock.
def look_step_params(data, fx, intensity, stock)
  params = { "intensity" => intensity, "stock" => stock }
  params["target_kelvin"] = data[:temp].to_f if fx == "spectral_temp" && data[:temp]
  params["kelvin"] = data[:temp].to_f if fx == "color_temp" && data[:temp]
  params["stops"] = data[:stops].to_f if fx == "push_pull" && data[:stops]
  params["exposure_seconds"] = data[:exposure_secs].to_f if fx == "reciprocity_failure" && data[:exposure_secs]
  params["print_stock"] = data[:print_stock].to_s if fx == "print_film" && data[:print_stock]
  params["lens"] = data[:lens].to_s if fx == "vintage_lens" && data[:lens]
  params["age"] = data[:age].to_f if data[:age] && %w[faded_print dye_fade expired_film].include?(fx)
  params["tonemap"] = data[:tonemap].to_s if fx == "tonemap" && data[:tonemap]
  params
end

# Each take must differ from the last in kind. The next look is drawn from the
# ones not yet used, on a stock no earlier take used, and a repeat of either is the
# last resort once the families run out.
def next_heavy_look(rng, used)
  stocks = used.map { |look| PRESETS.fetch(look)[:stock] }
  fresh = (HEAVY_LOOKS - used).shuffle(random: rng)
  fresh.find { |look| !stocks.include?(PRESETS.fetch(look)[:stock]) } || fresh.first || HEAVY_LOOKS.sample(random: rng)
end

# The look's own steps, then the strongest few steps of a random chain of light,
# texture and wear, up to HEAVY_MAX_STEPS in all, in physical order with one
# grain pass last.
# A look's own steps, less the unclean ones unless --rough admits them.
def clean_look_steps(look)
  steps = preset_as_recipe(look)
  ARGV.include?("--rough") ? steps : steps.reject { |step| RANDOM_UNCLEAN.include?(step.first) }
end

def look_led_chain(rng, look:, avoid: [], lane: nil)
  base = clean_look_steps(look)
  taken = base.map(&:first)
  drawn = random_chain(rng, avoid:, lane:).reject { |fx, _| taken.include?(fx) || fx == RANDOM_ALWAYS }
  stock = (PRESETS.fetch(look.to_sym)[:stock] || :kodak_portra).to_s
  grain = base.find { |fx, _| fx == RANDOM_ALWAYS } || [RANDOM_ALWAYS, { "intensity" => 0.6, "stock" => stock }]
  rank = random_stage_rank
  # --all-effects carries the whole vocabulary: the look's own steps at the
  # look's strength, then every remaining effect once at support strength, in
  # physical stage order, with the single grain pass last. No cap: the operator
  # asked to hear the whole shelf, so the strongest-few cap that keeps a normal
  # take coherent is exactly what this mode is asked not to apply.
  tail = if all_effects_mode?
           all_effect_tail(taken, stock, rng)
         else
           strongest_steps(drawn, HEAVY_MAX_STEPS - 1 - base.count { |fx, _| fx != RANDOM_ALWAYS })
         end
  body = (base.reject { |fx, _| fx == RANDOM_ALWAYS } + tail)
         .each_with_index.sort_by { |(fx, _), index| [rank.fetch(fx, 0.85), index] }.map(&:first)
  body << grain
end

# Every recipe effect the look did not already carry, once, at an audible
# support strength, in stage order. Grain is excluded because the caller appends
# the one closing pass.
ALL_EFFECTS_SUPPORT = (0.18..0.4)
def all_effect_tail(taken, stock, rng)
  (RECIPE_ALLOWED - [RANDOM_ALWAYS] - taken).uniq.map do |fx|
    [fx, { "intensity" => (ALL_EFFECTS_SUPPORT.first + rng.rand * (ALL_EFFECTS_SUPPORT.last - ALL_EFFECTS_SUPPORT.first)).round(2),
           "stock" => stock }]
  end
end

# The `room` strongest steps of a drawn chain, in their drawn order.
def strongest_steps(chain, room)
  return [] unless room.positive?

  kept = chain.each_with_index.max_by(room) { |(_, params), _| params.is_a?(Numeric) ? params : params["intensity"].to_f }
  kept.sort_by(&:last).map(&:first)
end

# A random take is named for what it is: its place in the run, the look it was
# built on, and the lane it was dealt. The number keeps one family's takes apart
# and in draw order; the dealt lane is named over the inferred one, which can
# read a bleeding-edge take as subtle. Without a take the chain stays in the
# name, which separates one-off random grades of the same photograph.
def random_take_label(chain, take = nil)
  lane = (take&.lane || random_chain_lane(chain)).to_s

  return "#{lane}_#{random_chain_name(chain)[0, 50]}" unless take

  [format("%02d", take.number), take.look, lane].compact.join("_")
end

# One take of a random run: its place in the run, the named look it was built
# on (nil outside heavy mode), and the lane it was dealt. It names the file and
# goes into the sidecar; every caller outside a random run leaves it out.
RandomTake = Data.define(:number, :look, :lane)

def random_chain_lane(chain)
  effects = chain.map(&:first).map(&:to_s)
  RANDOM_LANES.max_by do |_name, spec|
    (effects & spec.fetch(:effects)).uniq.length
  end&.first || :subtle_analog
end
