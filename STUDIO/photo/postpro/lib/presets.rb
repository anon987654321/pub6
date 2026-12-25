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
