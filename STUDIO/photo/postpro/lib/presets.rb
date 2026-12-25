# Per-stock data: grain sigma (legacy), 3x3 colour matrix, and characteristic
# curve [Dmin, Dmax, pivot, gamma] per R/G/B. Dmin lifts shadows (base+fog),
# Dmax caps highlights (shoulder), pivot is the linear midtone fulcrum (≈0.18),
# gamma is contrast (>1 = steeper). Per-channel offsets create stock colour cast.
STOCKS = {
  kodak_portra: { grain: 15, speed: 400,
                  sublayers: [{ sensitivity_shift: 0.0, grain_scale: 1.4, weight: 0.45 },
                               { sensitivity_shift: -0.5, grain_scale: 1.0, weight: 0.55 }],
                  matrix: [1.05, -0.02, -0.03, 0.02, 0.98, 0.00, 0.01, -0.05, 1.04],
                  hd: { r: [0.06, 0.93, 0.18, 1.10], g: [0.05, 0.94, 0.18, 1.10], b: [0.04, 0.92, 0.20, 1.05] } },
  kodak_vision3: { grain: 20, speed: 500,
                   sublayers: [{ sensitivity_shift: 0.3, grain_scale: 1.5, weight: 0.40 },
                                { sensitivity_shift: 0.0, grain_scale: 1.1, weight: 0.35 },
                                { sensitivity_shift: -0.6, grain_scale: 0.85, weight: 0.25 }],
                   matrix: [1.08, -0.05, -0.03, 0.03, 0.95, 0.02, 0.02, -0.08, 1.06],
                   hd: { r: [0.07, 0.95, 0.17, 1.15], g: [0.06, 0.95, 0.18, 1.20], b: [0.08, 0.90, 0.20, 1.10] } },
  kodak_vision3_50d: { grain: 8, speed: 50, matrix: [1.06, -0.03, -0.02, 0.02, 0.96, 0.01, 0.01, -0.05, 1.04],
                       hd: { r: [0.05, 0.95, 0.18, 1.08], g: [0.04, 0.95, 0.18, 1.12], b: [0.03, 0.93, 0.20, 1.05] } },
  kodak_vision3_500t: { grain: 20, speed: 500, matrix: [1.10, -0.06, -0.04, 0.04, 0.94, 0.03, 0.04, -0.10, 1.09],
                        hd: { r: [0.07, 0.95, 0.18, 1.18], g: [0.06, 0.95, 0.18, 1.18], b: [0.08, 0.93, 0.19, 1.16] },
                        focal_plane_offset: 1.1 },
  cinestill_800t: { grain: 22, speed: 800,
                    sublayers: [{ sensitivity_shift: 0.4, grain_scale: 1.6, weight: 0.35 },
                                 { sensitivity_shift: 0.0, grain_scale: 1.2, weight: 0.40 },
                                 { sensitivity_shift: -0.5, grain_scale: 0.9, weight: 0.25 }],
                    matrix: [1.12, -0.07, -0.05, 0.04, 0.93, 0.03, 0.05, -0.12, 1.10],
                    hd: { r: [0.08, 0.96, 0.18, 1.20], g: [0.07, 0.95, 0.18, 1.20], b: [0.09, 0.92, 0.19, 1.18] },
                    halation: 0.8, focal_plane_offset: 1.2 },
  ektachrome_100: { grain: 10, speed: 100, matrix: [1.08, -0.04, -0.04, 0.02, 1.02, -0.02, 0.01, -0.08, 1.07],
                    hd: { r: [0.02, 0.97, 0.18, 1.30], g: [0.02, 0.97, 0.18, 1.35], b: [0.03, 0.96, 0.20, 1.25] } },
  fuji_velvia: { grain: 8, speed: 50, matrix: [1.12, -0.08, -0.04, 0.05, 1.05, -0.02, 0.01, -0.12, 1.11],
                 hd: { r: [0.02, 0.97, 0.18, 1.45], g: [0.02, 0.98, 0.18, 1.50], b: [0.03, 0.95, 0.20, 1.40] } },
  tri_x: { grain: 25, speed: 400, matrix: [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
            hd: { r: [0.05, 0.95, 0.18, 1.30], g: [0.05, 0.95, 0.18, 1.30], b: [0.05, 0.95, 0.18, 1.30] } },
  # Kodachrome: steep gamma, no in-film couplers, external development process.
  # Punchy reds, heavy yellow separation, minimal shadow fog.
  kodachrome: { grain: 12, speed: 64, matrix: [1.15, -0.10, -0.05, 0.03, 1.00, -0.03, 0.00, -0.10, 1.10],
                hd: { r: [0.02, 0.97, 0.18, 1.42], g: [0.03, 0.97, 0.18, 1.36], b: [0.04, 0.95, 0.20, 1.20] } },

  # --- 2026-07-30 ------------------------------------------------------------
  # Nine stocks, and seven of them Kodak. The table could do warm-and-forgiving
  # (Portra), cine (Vision3), saturated reversal (Velvia) and one black and
  # white — and nothing else at all: no fast grainy B&W, no cool palette, no
  # instant film, no saturated NEGATIVE as opposed to slide.
  #
  # Each new entry carries a row in all five per-stock tables below it, because
  # a stock missing from GRAIN_CHAN_SCALE silently grains like Portra, one
  # missing from PUSH_RESPONSE pushes like Portra, and one missing from
  # FILM_BASE has no base fog. vocab-check now refuses a stock with a gap.

  # Reportage black and white. Enormous latitude, forgiving of being wrong by
  # two stops in either direction, and grainier than Tri-X at the same speed.
  ilford_hp5: { grain: 22, speed: 400,
                sublayers: [{ sensitivity_shift: 0.2, grain_scale: 1.35, weight: 0.5 },
                            { sensitivity_shift: -0.4, grain_scale: 1.0, weight: 0.5 }],
                matrix: [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
                hd: { r: [0.06, 0.94, 0.18, 1.22], g: [0.06, 0.94, 0.18, 1.22], b: [0.06, 0.94, 0.18, 1.22] } },

  # Available darkness. Nominally 3200 and actually closer to 1000 pushed hard,
  # which is why the grain is enormous and the highlights never reach full
  # density -- the low Dmax here is the stock, not an error.
  ilford_delta3200: { grain: 38, speed: 3200,
                      sublayers: [{ sensitivity_shift: 0.6, grain_scale: 1.9, weight: 0.45 },
                                  { sensitivity_shift: 0.0, grain_scale: 1.3, weight: 0.35 },
                                  { sensitivity_shift: -0.5, grain_scale: 1.0, weight: 0.20 }],
                      matrix: [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
                      hd: { r: [0.11, 0.88, 0.18, 1.08], g: [0.11, 0.88, 0.18, 1.08], b: [0.11, 0.88, 0.18, 1.08] } },

  # The saturated NEGATIVE, which is a different animal from a saturated slide:
  # Velvia's colour comes with Velvia's two-stop latitude, Ektar's does not.
  # Reds are the point.
  kodak_ektar100: { grain: 6, speed: 100,
                    matrix: [1.14, -0.09, -0.05, 0.02, 1.03, -0.05, 0.00, -0.09, 1.09],
                    hd: { r: [0.03, 0.96, 0.18, 1.34], g: [0.03, 0.96, 0.18, 1.32], b: [0.04, 0.94, 0.20, 1.28] } },

  # The cool one. Everything else in this table warms; Pro 400H leans green and
  # cyan and holds pastel skin, which is the whole reason it was worth having.
  fuji_pro400h: { grain: 16, speed: 400,
                  sublayers: [{ sensitivity_shift: 0.1, grain_scale: 1.25, weight: 0.45 },
                              { sensitivity_shift: -0.45, grain_scale: 0.95, weight: 0.55 }],
                  matrix: [0.97, 0.02, 0.01, -0.02, 1.02, 0.00, 0.00, 0.04, 1.02],
                  hd: { r: [0.05, 0.92, 0.18, 1.05], g: [0.05, 0.93, 0.18, 1.06], b: [0.06, 0.93, 0.20, 1.04] } },

  # Instant film. High base fog, a Dmax that never gets near black, and a gamma
  # under 1 -- an integral print developing in daylight in ninety seconds cannot
  # do contrast, and that softness is the look.
  polaroid_sx70: { grain: 14, speed: 150,
                   matrix: [1.06, 0.02, -0.04, 0.01, 0.98, 0.03, 0.03, 0.02, 0.99],
                   hd: { r: [0.15, 0.86, 0.20, 0.95], g: [0.14, 0.85, 0.20, 0.93], b: [0.13, 0.84, 0.22, 0.90] } },
}.freeze

# Black-and-white stocks record one silver image of the scene's luminance. Their
# equal per-channel curves only discard a colour cast, so a chain on one of them
# kept the photograph's colour (a "silver gelatin" take came out in colour).
# film_curve develops these from a panchromatic luminance image instead.
MONOCHROME_STOCKS = %i[tri_x ilford_hp5 ilford_delta3200].freeze

def panchromatic(image)
  r, g, b = rgb_bands(image).cast("float").bandsplit
  luma = r * 0.2126 + g * 0.7152 + b * 0.0722
  luma.bandjoin([luma, luma]).copy(interpretation: :srgb)
end

# Lens character: data-driven table drives vintage_lens().
# vignette/glow/micro_contrast/chroma are intensity multipliers [0,1].
LENSES = {
  zeiss: { micro_contrast: 0.40, flare: 0.08 },
  leica: { micro_contrast: 0.45, glow: 0.25 },
  helios: { micro_contrast: 0.30, chroma: 0.05 },
  cooke: { micro_contrast: 0.20, warmth: 0.10 },
  anamorphic: { micro_contrast: 0.25, chroma: 0.08, flare: 0.50 },
  # A lens is defined as much by how it fails as by how it resolves, and the
  # five above are all variations on "sharp, with a little something". These
  # are the failures: a Petzval that only holds the centre, uncoated glass that
  # veils, a plastic Lomo meniscus, a soft-focus portrait lens that halates on
  # purpose. Only the modern Summicron entry is another sharp one, and it is
  # there so there is something at the top of the range to compare against.
  petzval: { micro_contrast: 0.35, glow: 0.18, chroma: 0.06 },
  takumar: { micro_contrast: 0.28, warmth: 0.16, glow: 0.10 },
  lomo: { micro_contrast: 0.12, chroma: 0.10, glow: 0.16, flare: 0.18 },
  soft_focus: { micro_contrast: 0.08, glow: 0.45 },
  uncoated: { micro_contrast: 0.18, glow: 0.20, flare: 0.35, warmth: 0.08 },
  summicron: { micro_contrast: 0.50, flare: 0.04 },
}.freeze

# Per-stock R/G/B channel amplitude ratios for grain — mirrors the three
# dye-layer sensitivities. Red layer is reference (1.00), green and blue
# attenuated to match the stock's measured dye-cloud statistics.
GRAIN_CHAN_SCALE = {
  kodak_portra: [1.00, 0.85, 0.70],
  kodak_vision3: [1.00, 0.90, 0.80],
  kodak_vision3_50d: [1.00, 0.88, 0.75],
  kodak_vision3_500t: [1.00, 0.88, 0.72],
  cinestill_800t: [1.05, 0.88, 0.75],
  ektachrome_100: [0.95, 0.95, 1.05],
  fuji_velvia: [1.00, 1.10, 0.90],
  tri_x: [1.00, 1.00, 1.00],
  kodachrome: [1.00, 0.92, 0.82],
  ilford_hp5: [1.00, 1.00, 1.00],
  ilford_delta3200: [1.00, 1.00, 1.00],
  kodak_ektar100: [1.00, 0.86, 0.72],
  fuji_pro400h: [0.96, 0.92, 0.86],
  polaroid_sx70: [1.00, 0.94, 0.88],
}.freeze

# Per-channel spatial frequency ratios for grain — red layer (σ×1.00) is coarsest,
# blue (σ×0.72) finest, matching measured dye-cloud PSF widths per layer depth.
GRAIN_CHANNEL_SPATIAL = [1.00, 0.85, 0.72].freeze

# Lognormal grain amplitude distribution. Silver halide crystals cluster in groups;
# the cluster field drives amplitude modulation on top of the base Perlin layer.
GRAIN_LOGNORM_SIGMA = 0.55
GRAIN_LOGNORM_MEAN = Math.exp(GRAIN_LOGNORM_SIGMA**2 / 2.0)

# Print film stocks: H&D per channel, warmth triplet, grain amplitude.
# Applied as a final projection stage emulating contact or optical printing.
PRINT_STOCKS = {
  kodak_2383: {
    hd: { r: [0.03, 0.98, 0.18, 1.38], g: [0.02, 0.97, 0.18, 1.34], b: [0.04, 0.96, 0.18, 1.28] },
    grain: 3, warmth: 0.055, cool_shadow: 0.042
  },
  kodak_2302: {
    hd: { r: [0.05, 0.95, 0.18, 1.50], g: [0.05, 0.95, 0.18, 1.50], b: [0.05, 0.95, 0.18, 1.50] },
    grain: 5,
  },
}.freeze

# Per-stock reciprocity failure color shifts. Blue layer lags most under long
# exposures; green-magenta crossover happens first. Offsets in scRGB units per
# decade of EV (ev = log2(secs) / 10).
RECIPROCITY_SHIFT = {
  cinestill_800t: { r: 0.02, g: -0.04, b: 0.14 },
  kodak_vision3_500t: { r: 0.01, g: -0.03, b: 0.11 },
  kodak_vision3: { r: 0.01, g: -0.03, b: 0.10 },
  tri_x: { r: 0.02, g: -0.05, b: 0.16 },
  kodak_portra: { r: 0.01, g: -0.02, b: 0.09 },
  # Four of the nine stocks had no row here and one had none in PUSH_RESPONSE,
  # so reciprocity_failure and push_pull fell through to a hard-coded default
  # and every one of those stocks failed reciprocity like Portra. Reversal
  # stocks in fact fail hardest and fastest -- Velvia is notorious for going
  # green past a few seconds -- which is the opposite of the default they got.
  kodak_vision3_50d: { r: 0.01, g: -0.02, b: 0.08 },
  ektachrome_100: { r: 0.03, g: -0.06, b: 0.13 },
  fuji_velvia: { r: 0.04, g: -0.08, b: 0.15 },
  kodachrome: { r: 0.03, g: -0.05, b: 0.12 },
  ilford_hp5: { r: 0.02, g: -0.05, b: 0.15 },
  ilford_delta3200: { r: 0.03, g: -0.06, b: 0.18 },
  kodak_ektar100: { r: 0.02, g: -0.04, b: 0.11 },
  fuji_pro400h: { r: 0.01, g: -0.03, b: 0.10 },
  polaroid_sx70: { r: 0.04, g: -0.03, b: 0.09 },
}.freeze

# Per-stock push response ratios. Blue dye layer develops faster under push;
# green is the reference (1.00). Ratios are per-stop multipliers relative to
# the nominal exposure-doubling factor.
PUSH_RESPONSE = {
  kodak_vision3_500t: { g: 1.00, b: 0.92 },
  kodak_vision3: { g: 1.00, b: 0.93 },
  cinestill_800t: { g: 0.97, b: 0.89 },
  kodak_portra: { g: 1.00, b: 0.94 },
  tri_x: { g: 1.00, b: 0.97 },
  fuji_velvia: { g: 1.00, b: 0.88 },
  ektachrome_100: { g: 0.99, b: 0.91 },
  kodachrome: { g: 0.98, b: 0.90 },
  kodak_vision3_50d: { g: 1.00, b: 0.95 },
  # HP5 and Delta are the two stocks people actually push, and they take it
  # better than anything else here.
  ilford_hp5: { g: 1.00, b: 0.98 },
  ilford_delta3200: { g: 1.00, b: 0.99 },
  kodak_ektar100: { g: 0.99, b: 0.90 },
  fuji_pro400h: { g: 1.00, b: 0.96 },
  # An instant print cannot be pushed at all; development is fixed by the pod.
  polaroid_sx70: { g: 1.00, b: 1.00 },
}.freeze

# Stocks with integral colored couplers (C-41 process) — get orange mask treatment.
C41_STOCKS = %i[
  kodak_portra kodak_vision3 kodak_vision3_50d kodak_vision3_500t cinestill_800t
  kodak_ektar100 fuji_pro400h
].freeze

# Per-stock film base density tints. Each emulsion has a characteristic base fog
# color: C-41 negatives are orange-masked; reversal stocks are nearly neutral;
# B&W silver prints are pure white. Applied at low opacity over the whole frame
# so dark areas pick up the tint more than highlights (density-sensitive).
FILM_BASE = {
  kodak_portra: [255, 245, 228],
  kodak_vision3: [255, 246, 226],
  kodak_vision3_50d: [255, 248, 232],
  kodak_vision3_500t: [255, 247, 225],
  cinestill_800t: [255, 243, 218],
  ektachrome_100: [248, 250, 255],
  fuji_velvia: [250, 251, 255],
  tri_x: [255, 255, 255],
  kodachrome: [255, 246, 222],
  ilford_hp5: [255, 255, 255],
  ilford_delta3200: [255, 255, 255],
  kodak_ektar100: [255, 244, 224],
  fuji_pro400h: [255, 247, 233],
  # An instant print has no film base at all — the "base" is the white receiving
  # sheet, and what tints it is the reagent, which reads warm.
  polaroid_sx70: [255, 250, 240],
}.freeze


# frozen_string_literal: true

# Physics-ordered 6-8 step chains: optical_blur → exposure/temp → film_curve
# → chemistry → optical_effect → print → grain. One contrast mode and one
# color temperature approach per preset — no stacking.

# Presets follow the physical order of the analog process.
PRESETS_FIRST_HALF = {
  # The house grade, and the default: the whole analog path rather than a
  # selection from it.
  #
  # Every other preset here is a look — a choice of some effects over others.
  # This one is the answer to "put the full treatment on it", which is what the
  # tool is for when nobody has asked for a particular film. Eighteen steps
  # against the ten of the richest preset before it.
  #
  # Ordered by where each thing physically happens, not by taste, because the
  # order is the difference between emulation and a stack of filters:
  #
  #   lens        optical_blur, vintage_lens, chromatic_aberration
  #   exposure    spectral_temp, halation      (halation is light reflecting off
  #                                            the film base back through the
  #                                            emulsion, so it precedes the curve)
  #   emulsion    emulsion_defocus             (dye layers sit at different depths)
  #   development film_curve, stock_matrix, dir_coupler, adjacency_effects
  #   negative    orange_mask
  #   print       print_film
  #   tone        skin_protect, shadow_lift, highlight_roll, micro_contrast
  #   grain       last, because it is a property of the emulsion the print sees
  #   gate        film_curl_vignette
  #
  # Safe as a default only because the source-aware scaling above exists: on a
  # photograph that already has texture and contrast, the defocus goes to zero
  # and the curve backs off, so eighteen steps do not mean eighteen
  # subtractions. Against a generated image it runs at full strength, which is
  # what a generated image needs.
  # Two effects are deliberately NOT in this chain, having been measured in it
  # and taken out. chromatic_aberration cost 0.0265 of texture and
  # film_curl_vignette 0.0428 — together two thirds of the picture's
  # micro-detail, and a vignette that dropped mean brightness by 53.8 levels.
  # Both are legitimate and both remain available to the presets that want
  # them; neither belongs in the one grade that runs when nobody chose.
  #
  # They are scaled now rather than merely excluded. When this was written the
  # taper reached only the defocus and the curve, and the paragraph above was
  # the only thing standing between a photograph and the damage — a note is not
  # a mechanism. head[:fringe] and head[:vignette] taper on texture, so the two
  # presets that want each still get them at a strength the source can afford.
  # Keeping them out of the default is a separate decision and it stands.
  #
  # NOTHING IN THIS CHAIN SOFTENS THE PICTURE.
  #
  # optical_blur, emulsion_defocus and vintage_lens are all out — the last one
  # took `lens:` with it, since it was that key's only reader and an unread key
  # is a --vocab-check failure. They are lens simulation, and lens simulation on
  # a frame that was already taken through a lens is invention, not emulation.
  # Softness is also the one artefact that cannot be undone downstream, which
  # makes it the wrong thing for a default to add on the operator's behalf.
  #
  # What is left is tone, colour and emulsion: the H&D curve, dye crosstalk,
  # coupler inhibition, adjacency, the negative's mask, the print stock, and
  # grain. Halation stays and is not a blur — it adds light that bounced off the
  # film base back through the emulsion, which is why it glows rather than
  # smears, and it measured at -0.0001 texture.
  #
  # This is the difference between a film emulation and a lo-fi filter. No lomo,
  # no scan lines, no vignette, no defocus.
  house: { fx: %w[spectral_temp halation film_curve stock_matrix dir_coupler
                  adjacency_effects orange_mask print_film skin_protect
                  shadow_lift highlight_roll micro_contrast grain],
           stock: :kodak_portra, print_stock: :kodak_2383,
           temp: 5400, intensity: 0.80 },

  portrait: { fx: %w[optical_blur spectral_temp film_curve dir_coupler orange_mask skin_protect shadow_lift highlight_roll grain],
              stock: :kodak_portra, temp: 5200, intensity: 0.85 },

  # `lens:` is not metadata: vintage_lens is the effect that reads it. Every
  # preset declaring a lens must include this step, or the look silently loses
  # its named optical character and falls back to an unrelated default.
  indie: { fx: %w[optical_blur spectral_temp vintage_lens film_curve orange_mask shadow_lift split_toning chromatic_aberration grain],
           stock: :kodak_portra, temp: 5400, intensity: 0.85, lens: "helios" },

  polaroid: { fx: %w[optical_blur spectral_temp film_curve faded_print warmth bloom_pro shadow_lift grain],
              stock: :kodak_portra, temp: 5000, intensity: 0.85 },

  landscape: { fx: %w[optical_blur vintage_lens spectral_temp halation film_curve stock_matrix color_separate
                      micro_contrast grain],
               stock: :fuji_velvia, temp: 5800, intensity: 0.90, lens: "zeiss" },

  magic_hour: { fx: %w[optical_blur spectral_temp halation film_curve warmth bloom_pro grain],
                stock: :fuji_velvia, temp: 4800, intensity: 0.90 },

  reversal: { fx: %w[optical_blur spectral_temp halation film_curve stock_matrix color_separate highlight_roll
                     micro_contrast grain],
              stock: :fuji_velvia, temp: 5600, intensity: 0.90 },

  process_e6: { fx: %w[optical_blur spectral_temp push_pull halation film_curve color_separate highlight_roll grain],
                stock: :ektachrome_100, temp: 5600, intensity: 0.90, stops: 2.0 },

  cinematic: { fx: %w[optical_blur spectral_temp halation tonemap film_curve orange_mask shadow_lift print_film grain],
               stock: :kodak_vision3_500t, temp: 4500, intensity: 0.90, print_stock: :kodak_2383 },

  blockbuster: { fx: %w[optical_blur spectral_temp halation tonemap bleach_bypass film_curve orange_mask teal_orange print_film grain],
                 stock: :kodak_vision3, temp: 4800, intensity: 0.90, print_stock: :kodak_2383 },

  golden_age: { fx: %w[optical_blur spectral_temp vintage_lens film_curve orange_mask technicolor warmth dir_coupler bloom_pro grain],
                stock: :kodak_vision3_50d, temp: 5200, intensity: 0.85, lens: "cooke" },

  bleached: { fx: %w[optical_blur spectral_temp tonemap bleach_bypass film_curve split_grade highlight_roll grain],
              stock: :kodak_vision3, temp: 4800, intensity: 0.90 },

  neon_night: { fx: %w[optical_blur spectral_temp push_pull reciprocity_failure halation film_curve orange_mask
                       bloom_pro grain],
                stock: :cinestill_800t, temp: 3200, intensity: 0.90,
                stops: 0.5, exposure_secs: 30.0 },

  tokyo_night: { fx: %w[optical_blur spectral_temp push_pull reciprocity_failure halation film_curve orange_mask
                        teal_orange grain],
                 stock: :cinestill_800t, temp: 3000, intensity: 0.90,
                 stops: 1.0, exposure_secs: 45.0 },

  tungsten: { fx: %w[optical_blur spectral_temp reciprocity_failure halation film_curve orange_mask push_pull
                     shadow_lift grain],
              stock: :kodak_vision3_500t, temp: 3200, intensity: 0.90,
              stops: 0.3, exposure_secs: 8.0 },

  street: { fx: %w[optical_blur spectral_temp tonemap bleach_bypass push_pull film_curve adjacency_effects shadow_lift micro_contrast grain],
            stock: :tri_x, temp: 5600, intensity: 0.90, stops: 1.0 },

  war_doc: { fx: %w[optical_blur spectral_temp tonemap push_pull film_curve bleach_bypass green_push grain],
             stock: :tri_x, temp: 5600, intensity: 0.90, stops: 2.0 },

  # Restrained editorial prints: no synthetic blur, patina or restoration.
  silver_presence: { fx: %w[film_curve highlight_roll grain],
                     stock: :ilford_hp5, intensity: 0.45 },

  silver_depth: { fx: %w[film_curve adjacency_effects highlight_roll grain],
                  stock: :tri_x, intensity: 0.60 },

  chromatic_restraint: { fx: %w[film_curve highlight_roll grain],
                         stock: :kodak_portra, intensity: 0.35 },

  silver_gelatin: { fx: %w[optical_blur spectral_temp film_curve push_pull adjacency_effects shadow_lift highlight_roll grain],
                    stock: :tri_x, temp: 5600, intensity: 0.85, stops: 0.5 },

  lith: { fx: %w[optical_blur spectral_temp film_curve push_pull lith_print split_toning grain],
          stock: :tri_x, temp: 5600, intensity: 0.90, stops: 1.5 },

  noir: { fx: %w[optical_blur spectral_temp tonemap push_pull film_curve bleach_bypass desaturate shadow_lift grain],
          stock: :tri_x, temp: 5600, intensity: 0.90, stops: 2.0 },

  dream: { fx: %w[optical_blur spectral_temp vintage_lens halation film_curve bloom_pro desaturate split_toning grain],
           stock: :ektachrome_100, temp: 5800, intensity: 0.85, lens: "leica" },

  dreamscape: { fx: %w[optical_blur spectral_temp halation film_curve bloom_pro split_toning grain],
                stock: :ektachrome_100, temp: 5800, intensity: 0.85 },

  lo_fi: { fx: %w[optical_blur spectral_temp vintage_lens film_curve push_pull faded_print warmth chromatic_aberration grain],
           stock: :kodak_portra, temp: 4800, intensity: 0.85, lens: "helios" },

  horror: { fx: %w[optical_blur spectral_temp tonemap film_curve bleach_bypass green_push desaturate grain],
            stock: :tri_x, temp: 5600, intensity: 0.90 },

  arctic: { fx: %w[optical_blur spectral_temp tonemap film_curve desaturate bleach_bypass highlight_roll grain],
            stock: :tri_x, temp: 6500, intensity: 0.90 },

  kodachrome_look: { fx: %w[optical_blur spectral_temp halation tonemap film_curve stock_matrix kodachrome_sim dir_coupler grain],
                     stock: :kodachrome, temp: 5600, intensity: 0.90 },

  technicolor_3strip: { fx: %w[optical_blur spectral_temp film_curve stock_matrix technicolor dir_coupler bloom_pro grain],
                        stock: :kodachrome, temp: 5500, intensity: 0.90 },

  cross_process: { fx: %w[optical_blur spectral_temp push_pull film_curve color_separate teal_orange split_toning grain],
                   stock: :fuji_velvia, temp: 5500, intensity: 0.90, stops: 0.5 },

  vintage_chrome: { fx: %w[optical_blur film_curve stock_matrix dir_coupler spectral_temp color_separate split_toning grain],
                    stock: :ektachrome_100, temp: 5200, intensity: 0.85 },

  infrared_look: { fx: %w[optical_blur spectral_temp push_pull infrared film_curve bleach_bypass highlight_roll grain],
                   stock: :tri_x, temp: 5600, intensity: 0.90, stops: 0.5 },

  cyanotype_look: { fx: %w[optical_blur spectral_temp film_curve desaturate cyanotype shadow_lift grain],
                    stock: :tri_x, temp: 6000, intensity: 0.85 },

  analog_scan: { fx: %w[optical_blur spectral_temp film_curve grain scan_noise dust_and_hair newton_rings],
                 stock: :kodak_portra, temp: 5200, intensity: 0.80 },

  aged_chrome: { fx: %w[optical_blur spectral_temp film_curve dye_fade selenium_tone faded_print grain],
                 stock: :ektachrome_100, temp: 5600, intensity: 0.85, age: 0.60 },

  # LENSES[:anamorphic] was the one entry in that table no preset reached at
  # all. The preset named after it is the obvious home for it.
  anamorphic: { fx: %w[optical_blur vintage_lens longitudinal_ca spectral_temp halation tonemap film_curve anamorphic_flare grain],
                stock: :kodak_vision3_500t, temp: 4200, intensity: 0.90, lens: "anamorphic" },
}.freeze

PRESETS = PRESETS_FIRST_HALF.merge({
  contact_print: { fx: %w[optical_blur spectral_temp adjacency_effects film_curve darkroom_print shadow_lift grain],
                   stock: :tri_x, temp: 5600, intensity: 0.85 },

  aged_kodachrome: { fx: %w[optical_blur spectral_temp film_curve dye_fade kodachrome_sim dir_coupler grain],
                     stock: :kodachrome, temp: 5600, intensity: 0.88, age: 0.50 },

  wide_angle: { fx: %w[optical_blur lens_distortion spectral_temp halation film_curve grain],
                stock: :fuji_velvia, temp: 5800, intensity: 0.90, k1: -0.14 },

  cinema_scan: { fx: %w[optical_blur spectral_temp longitudinal_ca halation tonemap film_curve orange_mask bokeh_rendering print_film grain],
                 stock: :kodak_vision3, temp: 4600, intensity: 0.90, print_stock: :kodak_2383 },

  diffraction: { fx: %w[optical_blur spectral_temp diffraction_blur film_curve micro_contrast grain],
                 stock: :fuji_velvia, temp: 5600, intensity: 0.85, f_number: 22.0 },

  nitrate: { fx: %w[optical_blur spectral_temp film_curve dye_fade faded_print adjacency_effects grain scan_noise],
             stock: :kodachrome, temp: 4800, intensity: 0.85, age: 0.80 },

  fiber_print: { fx: %w[optical_blur spectral_temp adjacency_effects darkroom_print paper_texture dodgeburn_artifacts grain],
                 stock: :tri_x, temp: 5600, intensity: 0.85 },

  expired: { fx: %w[optical_blur spectral_temp film_curve expired_film gate_weave],
             stock: :kodak_portra, temp: 5200, intensity: 0.90, age: 0.65 },

  # The two presets below carry effects recovered from this file's first
  # generation. Added as NEW presets rather than folded into the fifty-eight
  # that existed at the time, because those were tuned looks and a recovered effect is
  # not a reason to move one.
  #
  # A cassette that has been opened, or a back that no longer seals. The leak
  # arrives from a frame edge and fogs the shadows first, so it belongs after
  # the curve — the fog is light the emulsion received, not a grade applied to
  # what it recorded.
  light_leak: { fx: %w[optical_blur spectral_temp halation film_curve light_leaks grain],
                stock: :kodak_portra, temp: 5600, intensity: 0.85 },

  # Daylight printed as moonlight. A convention rather than a process — real
  # moonlight is neither this blue nor this directional, and an audience reads
  # it as night because film has always shown it this way.
  day_for_night: { fx: %w[optical_blur spectral_temp film_curve day_for_night shadow_lift grain],
                   stock: :kodak_vision3_500t, temp: 4100, intensity: 0.85 },

  reticulated: { fx: %w[optical_blur spectral_temp film_curve reticulation fixing_bath_fog grain],
                 stock: :tri_x, temp: 5600, intensity: 0.80 },

  ortho: { fx: %w[optical_blur spectral_temp ortho_film film_curve adjacency_effects grain],
           stock: :tri_x, temp: 5600, intensity: 0.85 },

  tilt_shift_look: { fx: %w[optical_blur spectral_temp halation film_curve tilt_shift grain],
                     stock: :kodak_portra, temp: 5200, intensity: 0.80 },

  haunted: { fx: %w[optical_blur spectral_temp expired_film reticulation fixing_bath_fog lens_ghosting gate_weave grain],
             stock: :kodachrome, temp: 4600, intensity: 0.90, age: 0.80 },

  quality_uplift: { fx: %w[spectral_temp adaptive_contrast film_shoulder clarity edge_aware_nr selective_sharpen film_curve grain],
                    stock: :kodak_portra, temp: 5600, intensity: 0.75 },

  vhs_tape: { fx: %w[optical_blur spectral_temp vhs_luma_bleed vhs_chroma_delay vhs_tracking_noise vhs_interlace_comb vhs_head_switch_band],
              stock: :kodak_portra, temp: 6500, intensity: 0.80 },

  crt_broadcast: { fx: %w[optical_blur spectral_temp crt_phosphor_bloom crt_scanlines hi8_chroma_noise],
                   stock: :kodak_portra, temp: 6500, intensity: 0.75 },

  camcorder_glitch: { fx: %w[optical_blur spectral_temp vhs_chroma_delay minidv_block_dropout vhs_tracking_noise crt_scanlines],
                      stock: :kodak_portra, temp: 6500, intensity: 0.85 },


  # 2026-07-30. One preset per new stock and per new lens, so nothing added
  # above is reachable only by hand-editing a recipe.


  # HP5 in daylight, developed normally, printed straight. The plainest thing
  # this file can do, and there was no preset for it: every black-and-white
  # preset here bleaches, pushes, tones, solarises or otherwise intervenes.
  # print_stock: kodak_2302 is the black-and-white print film in PRINT_STOCKS,
  # and until this preset no chain projected onto it — the table had two entries
  # and one reader.
  reportage: { fx: %w[optical_blur spectral_temp vintage_lens film_curve adjacency_effects micro_contrast print_film grain],
               stock: :ilford_hp5, temp: 5600, intensity: 0.85, lens: "summicron", print_stock: :kodak_2302 },

  # Delta 3200 at night, which is the only place it makes sense. Grain is not a
  # side effect of this preset, it is the subject.
  available_darkness: { fx: %w[optical_blur spectral_temp film_curve push_pull shadow_lift adjacency_effects grain],
                        stock: :ilford_delta3200, temp: 3400, intensity: 0.90, stops: 1.5 },

  # Ektar, with the colour matrix doing the work its data was written for.
  saturated_negative: { fx: %w[optical_blur spectral_temp vintage_lens film_curve stock_matrix orange_mask color_separate micro_contrast grain],
                        stock: :kodak_ektar100, temp: 5500, intensity: 0.90, lens: "zeiss" },

  # Pro 400H: cool, pastel, and the only preset here that does not warm up.
  pastel_portrait: { fx: %w[optical_blur spectral_temp vintage_lens film_curve stock_matrix orange_mask skin_protect highlight_roll grain],
                     stock: :fuji_pro400h, temp: 6200, intensity: 0.80, lens: "soft_focus" },

  # An SX-70 print: milky blacks, a ceiling on the highlights, and the whole
  # thing a little faded before it has finished developing.
  instant_pack: { fx: %w[optical_blur spectral_temp film_curve stock_matrix faded_print film_base_density bloom_pro grain],
                  stock: :polaroid_sx70, temp: 5800, intensity: 0.85, age: 0.35 },

  # The Petzval swirl, as far as a per-pixel pipeline can carry it: centre
  # holding, everything else glowing and coming apart at the edges.
  swirl_portrait: { fx: %w[optical_blur spectral_temp vintage_lens film_curve orange_mask film_curl_vignette skin_protect grain],
                    stock: :kodak_portra, temp: 5200, intensity: 0.85, lens: "petzval" },

  # Uncoated pre-war glass: no anti-reflection coating, so every highlight
  # veils the shadows next to it and contrast is a suggestion.
  uncoated_glass: { fx: %w[optical_blur spectral_temp vintage_lens film_curve shadow_lift adjacency_effects grain],
                    stock: :ilford_hp5, temp: 5400, intensity: 0.85, lens: "uncoated" },

  # A plastic meniscus and expired consumer film, which is most of what the
  # word "lomo" ever meant.
  plastic_lens: { fx: %w[optical_blur spectral_temp vintage_lens film_curve expired_film film_curl_vignette grain],
                  stock: :fuji_pro400h, temp: 5000, intensity: 0.85, lens: "lomo", age: 0.5 },

  # Radioactive thorium glass yellows with age; a Takumar shot today is warmer
  # than the one that left the factory.
  takumar_sun: { fx: %w[optical_blur spectral_temp vintage_lens film_curve stock_matrix orange_mask warmth grain],
                 stock: :kodak_ektar100, temp: 5000, intensity: 0.85, lens: "takumar" },

  legacy_polaroid: { fx: %w[spectral_temp film_curve faded_print polaroid_frame], stock: :polaroid_sx70,
                     temp: 5800, intensity: 0.82 },

  legacy_super8: { fx: %w[spectral_temp super8_flicker film_curve film_scratches], stock: :kodak_vision3_50d,
                   temp: 5600, intensity: 0.78 },

  legacy_cinemascope: { fx: %w[spectral_temp halation film_curve print_film cinemascope_bars], stock: :kodak_vision3_500t,
                        temp: 4500, intensity: 0.78, print_stock: :kodak_2383 },

  legacy_halftone: { fx: %w[spectral_temp film_curve halftone_print], stock: :kodak_portra,
                     temp: 5400, intensity: 0.72 },

  legacy_vhs: { fx: %w[spectral_temp vhs_degrade], stock: :kodak_portra,
                temp: 6500, intensity: 0.72 },

  legacy_anamorphic: { fx: %w[spectral_temp halation film_curve print_film anamorphic_simulation], stock: :kodak_vision3_500t,
                       temp: 4200, intensity: 0.80, print_stock: :kodak_2383 },

  legacy_tape: { fx: %w[spectral_temp film_curve tape_degradation color_fade], stock: :kodak_portra,
                 temp: 5200, intensity: 0.70 },

  legacy_frame: { fx: %w[spectral_temp film_curve frame_distortion film_scratches], stock: :ilford_hp5,
                  temp: 5600, intensity: 0.70 },

  legacy_sprocket: { fx: %w[spectral_temp film_curve sprocket_holes], stock: :kodak_portra,
                     temp: 5400, intensity: 0.80 },

  legacy_flare: { fx: %w[spectral_temp film_curve lens_flare], stock: :kodak_vision3,
                  temp: 5400, intensity: 0.70 },

  legacy_soft_focus: { fx: %w[spectral_temp film_curve soft_focus grain], stock: :kodak_portra,
                       temp: 5200, intensity: 0.72 },

  legacy_scratch_print: { fx: %w[spectral_temp film_curve film_scratches color_fade], stock: :kodachrome,
                          temp: 5400, intensity: 0.68 },

  legacy_cross_process: { fx: %w[spectral_temp film_curve cross_process film_halation grain], stock: :fuji_velvia,
                          temp: 5500, intensity: 0.72 },

  legacy_golden_hour: { fx: %w[spectral_temp film_curve golden_hour_glow], stock: :kodak_portra,
                        temp: 4800, intensity: 0.72 },

  legacy_lomo: { fx: %w[spectral_temp vintage_lens film_curve lomo grain], stock: :fuji_pro400h,
                 temp: 5000, intensity: 0.70, lens: "lomo" },

  legacy_sepia: { fx: %w[spectral_temp film_curve sepia grain], stock: :ilford_hp5,
                  temp: 5400, intensity: 0.68 },

  legacy_glitch: { fx: %w[spectral_temp glitch], stock: :kodak_portra,
                   temp: 6500, intensity: 0.68 },

  dilla_vinyl_hot: { fx: %w[spectral_temp dilla_head_bump dilla_vinyl_bandlimit dilla_phasy grain],
                     stock: :kodak_portra, temp: 5000, intensity: 0.72 },

  dilla_summing_phasy: { fx: %w[spectral_temp dilla_head_bump dilla_phasy film_curve grain],
                         stock: :kodak_ektar100, temp: 5200, intensity: 0.70 },

  dilla_tape: { fx: %w[spectral_temp dilla_head_bump dilla_tape_saturation dilla_vinyl_bandlimit grain],
                stock: :kodak_vision3_500t, temp: 4700, intensity: 0.74 },

  dilla_acetate: { fx: %w[spectral_temp dilla_head_bump dilla_tape_saturation dilla_vinyl_bandlimit film_curve],
                   stock: :fuji_pro400h, temp: 4900, intensity: 0.68 },
}).freeze

RECIPE_ALLOWED = %w[
  grain film_curve highlight_roll shadow_lift micro_contrast color_separate
  chromatic_aberration vintage_lens split_toning split_grade bleach_bypass
  push_pull halation optical_blur tonemap dir_coupler spectral_temp color_temp
  skin_protect desaturate warmth green_push cross_fade infrared cyanotype
  lith_print technicolor kodachrome_sim faded_print base_tint dual_base_density
  reciprocity_failure bloom_pro teal_orange relight aerial_depth
  emulsion_defocus adjacency_effects longitudinal_ca lens_distortion bokeh_rendering
  anamorphic_flare diffraction_blur scan_noise newton_rings dust_and_hair
  film_curl_vignette selenium_tone dye_fade darkroom_print film_base_density
  paper_texture dodgeburn_artifacts local_dodge_burn fixing_bath_fog reticulation expired_film
  gate_weave lens_ghosting ortho_film tilt_shift stock_matrix
  adaptive_contrast film_shoulder clarity edge_aware_nr selective_sharpen
  vhs_luma_bleed vhs_chroma_delay vhs_head_switch_band vhs_tracking_noise
  vhs_interlace_comb crt_phosphor_bloom crt_scanlines minidv_block_dropout hi8_chroma_noise
  double_exposure polaroid_frame tape_degradation frame_distortion super8_flicker
  cinemascope_bars halftone_print film_scratches film_stock_emulation sprocket_holes
  lens_flare vhs_degrade color_fade anamorphic_simulation soft_focus
  film_grain film_halation bloom_effect cross_process golden_hour_glow lomo sepia
  teal_and_orange glitch dilla_head_bump dilla_tape_saturation dilla_vinyl_bandlimit
  dilla_phasy dilla_console_sum
].freeze

# The stock a recipe step names, or the default when it names none it knows.
def recipe_stock(params, default = :kodak_portra)
  name = params["stock"]&.to_sym
  STOCKS.key?(name) ? name : default
end

# A recipe grades exactly as a preset does: every step through grade_step, so
# it gets the same per-effect mix, the same source-aware taper and the same
# float pipeline with one clamp at the end. It used to call each effect at its
# raw recipe number with none of the three, and that difference, not the
# effects, is what wrecked most random takes.
def recipe(image, recipe_data)
  head = source_headroom(image)
  $postpro_float_pipeline = true
  processed = recipe_data.reduce(image) do |picture, (fx, params)|
    # Evaluated per step, as preset does: left lazy, the take check and the
    # write each ran the whole nested gaussblur chain, so a chain cost twice.
    recipe_step(picture, fx, params, head).copy_memory
  end
  $postpro_float_pipeline = false
  safe_cast(processed)
ensure
  $postpro_float_pipeline = false
end

def recipe_step(image, fx, params, head)
  method = fx.gsub("_professional", "")
  unless RECIPE_ALLOWED.include?(method)
    $cli_logger.warn "recipe: #{fx} is not an allowed effect - skipped"
    return image
  end

  grade_step(method, image, recipe_preset(params), head, "recipe step #{fx}")
end

# A recipe step's numbers in the shape grade_step reads from a preset. A bare
# number is the intensity; the object form may also name a stock, a print
# stock, a temperature, stops, an exposure time, an age, a lens or a tonemap.
# nil.to_f is 0.0, so an object without "intensity" runs at 1.0: absent means
# default, not off.
def recipe_preset(params)
  opts = params.is_a?(Hash) ? params : {}
  intensity = params.is_a?(Hash) ? opts.fetch("intensity", 1.0).to_f : params.to_f
  {
    intensity:, stock: recipe_stock(opts),
    temp: (opts["target_kelvin"] || opts["kelvin"] || 5600).to_f,
    print_stock: PRINT_STOCKS.key?(opts["print_stock"]&.to_sym) ? opts["print_stock"].to_sym : nil,
    # A random push_pull step's number is its stops, as it always was.
    stops: (opts["stops"] || intensity).to_f,
    # Reciprocity failure is a function of time; a step's number picks a long
    # exposure of up to half a minute, a night frame rather than a star trail.
    exposure_secs: (opts["exposure_seconds"] || (1.0 + (intensity * 30.0))).to_f,
    age: (opts["age"] || intensity).to_f,
    lens: LENSES.key?((opts["lens"] || opts["type"]).to_s.to_sym) ? (opts["lens"] || opts["type"]).to_s : nil,
    tonemap: opts["tonemap"]&.to_sym, iso: opts["iso"],
    second_image: opts["second_image_path"] || opts["image"], blend_mode: opts["blend_mode"],
    region: opts["region"]
  }.compact
end

# Export a 3D LUT (.cube) for a preset. size³ lattice points; 17 is standard
# for color-grading workflows, 33 for higher precision.
def export_lut(preset_name, path, size = 17)
  step = 1.0 / (size - 1)
  lines = ["LUT_3D_SIZE #{size}", "DOMAIN_MIN 0.0 0.0 0.0", "DOMAIN_MAX 1.0 1.0 1.0", ""]
  size.times do |bi|
    size.times do |gi|
      size.times do |ri|
        pix = Vips::Image.black(1, 1, bands: 3) + [ri * step * 255, gi * step * 255, bi * step * 255]
        out = preset(pix.cast("uchar"), preset_name)
        ro = out.extract_band(0).avg / 255.0
        go = out.extract_band(1).avg / 255.0
        bo = out.extract_band(2).avg / 255.0
        lines << "%.6f %.6f %.6f" % [ro.clamp(0, 1), go.clamp(0, 1), bo.clamp(0, 1)]
      end
    end
  end
  File.write(path, lines.join("\n") + "\n")
  $cli_logger.info "LUT exported: #{path} (#{size}^3)"
rescue StandardError => e
  $cli_logger.error "export_lut failed: #{e.message}"
end

# A contact page of every render in a folder, written beside the renders it lists.
def write_gallery(directory)
  require "cgi"
  folder = File.expand_path(directory)
  names = Dir.glob(File.join(folder, "postpro_*.{jpg,jpeg,png}")).sort.map { |path| File.basename(path) }
  cells = names.map do |name|
    safe = CGI.escapeHTML(name)
    "<a href='#{safe}' style='width:320px'><img src='#{safe}' style='width:320px;display:block' loading=lazy>" \
      "<div>#{CGI.escapeHTML(name[0, 52])}</div></a>"
  end
  page = "<!doctype html><meta charset=utf-8><title>postpro renders</title>" \
         "<body style='margin:0;background:#111;color:#ccc;font:12px monospace'>" \
         "<div style='display:flex;flex-wrap:wrap;gap:4px;padding:4px'>#{cells.join}</div>"
  File.write(File.join(folder, "index.html"), page)
  $cli_logger.info "gallery: #{names.size} renders listed in #{File.join(folder, "index.html")}"
end

# Introspection
def describe_preset(name)
  p = PRESETS[name.to_sym] or return "unknown preset: #{name}"
  stock = STOCKS[p[:stock]]
  [
    "#{name}: #{p[:stock]} / #{p.fetch(:temp, "?")}K / intensity #{p[:intensity]}",
    "fx: #{p[:fx].join(" -> ")}",
    stock ? "grain σ=#{stock[:grain]}" : nil,
  ].compact.join("\n")
end

def list_presets = PRESETS.keys.map { |k| describe_preset(k) }.join("\n\n")
def list_stocks = STOCKS.keys.join(", ")
def list_lenses = LENSES.keys.join(", ")

# CSS filter string approximating a preset — for lightweight web previews.
def css_filter(preset_name = :portrait)
  p = PRESETS[preset_name.to_sym] || PRESETS[:portrait]
  stock = STOCKS[p[:stock]] || {}
  hd = stock[:hd] || {}
  contrast = (1 + ((hd[:r]&.last || 1.0) - 1.0) * 0.25).round(2)
  saturate = if p[:fx].include?("teal_orange")
1.20
else
p[:fx].include?("desaturate") ? 0.65 : 1.0
end
  parts = ["contrast(#{contrast})", "saturate(#{saturate})"]
  parts << "sepia(0.12)" if %i[kodak_portra kodak_vision3_50d].include?(p[:stock])
  parts << "grayscale(0.9)" if p[:stock] == :tri_x
  parts.join(" ")
end

# Replicate Integration
def check_replicate
  return unless REPLICATE_PRESENT

  $cli_logger.info "Replicate detected! Auto-processing generated images..."

  recent_files = Dir.glob("*_generated_*.{jpg,jpeg,png,webp}")
                    .select { |f| File.mtime(f) > (Time.now - 300) }

  return unless recent_files.any?
    $cli_logger.info "Found #{recent_files.count} recent Replicate outputs"
    preset_name = PROMPT ? PROMPT.select("Choose preset for Replicate outputs:", PRESETS.keys) : (CONFIG["default_preset"] || "house")
    recent_files.each { |file| process_file(file, 2, preset_name) }

end

def preset_chain(image, names)
  names.reduce(image) { |img, name| preset(img, name) }
end

# The dispatch method. Its `case fx` arms live in the grade_* helpers beside it,
# so --vocab-check reads the whole source for the arms and uses this name in
# messages.
EFFECT_DISPATCH = "grade_step"

# What one call of process_file grades: the source, its camera-corrected
# picture, and either a preset or a random recipe with the take it belongs to.
GradeRequest = Data.define(:file, :image, :preset_name, :recipe, :take)
