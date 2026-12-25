# frozen_string_literal: true

# How much of a look's intensity each effect gets. A preset or a recipe step
# names one intensity for the whole look; each effect is mixed down from it by
# its own factor here, calibrated per effect, because a colourist runs a look
# below full strength and some effects (a bloom, a bleach) read at a quarter of
# the strength others need. Effects not listed take the intensity as it comes,
# or scale it in their own arm of grade_step where the source also has a say.
EFFECT_MIX = {
  "adaptive_contrast" => 0.70,
  "adjacency_effects" => 0.25,
  "aerial_depth" => 0.45,
  "anamorphic_flare" => 0.50,
  "bleach_bypass" => 0.40,
  "bloom_pro" => 0.25,
  "bokeh_rendering" => 0.35,
  "clarity" => 0.65,
  "color_separate" => 0.55,
  "color_temp" => 0.50,
  "cross_fade" => 0.40,
  "crt_phosphor_bloom" => 0.50,
  "crt_scanlines" => 0.35,
  "darkroom_print" => 0.50,
  "day_for_night" => 0.70,
  "desaturate" => 0.45,
  # A band-pass lift of 2.8x its intensity: at full look strength it embossed
  # the frame. This lands it beside clarity, about a third of the band at most.
  "dilla_head_bump" => 0.12,
  "dir_coupler" => 0.12,
  "dodgeburn_artifacts" => 0.40,
  "dust_and_hair" => 0.50,
  "edge_aware_nr" => 0.55,
  "film_shoulder" => 0.75,
  "fixing_bath_fog" => 0.30,
  "gate_weave" => 0.40,
  "green_push" => 0.15,
  "halation" => 0.60,
  "hi8_chroma_noise" => 0.40,
  "highlight_roll" => 0.50,
  "infrared" => 0.85,
  "kodachrome_sim" => 0.75,
  "lens_ghosting" => 0.35,
  "light_leaks" => 0.45,
  "lith_print" => 0.75,
  "longitudinal_ca" => 0.50,
  "micro_contrast" => 0.20,
  "minidv_block_dropout" => 0.35,
  "newton_rings" => 0.12,
  "orange_mask" => 0.90,
  "ortho_film" => 0.80,
  "paper_texture" => 0.35,
  "print_film" => 0.70,
  "relight" => 0.55,
  "reticulation" => 0.50,
  "scan_noise" => 0.40,
  "selective_sharpen" => 0.65,
  "selenium_tone" => 0.45,
  "spectral_temp" => 0.50,
  "split_grade" => 0.25,
  "stock_matrix" => 0.85,
  "teal_orange" => 0.80,
  "technicolor" => 0.55,
  "tilt_shift" => 0.70,
  "tonemap" => 0.85,
  "vhs_chroma_delay" => 0.40,
  "vhs_head_switch_band" => 0.40,
  "vhs_interlace_comb" => 0.40,
  "vhs_luma_bleed" => 0.40,
  "vhs_tracking_noise" => 0.40,
  "vintage_lens" => 0.70,
  "warmth" => 0.25,
}.freeze

# One step of a grade, calibrated. Every effect is mixed down from the look's
# intensity by its own factor here, the subtractive ones are scaled by what the
# source arrived with (`head`), and the stock, print stock, stops and the rest
# come from `p`. preset() and recipe() both grade through this, so a random
# take built from a look is that look and not its effects at raw strength:
# measured 2026-10-27, the uncalibrated path ran bloom at four times and bleach
# at two and a half times the strength the presets give them, blurred sharp
# photographs the taper would have spared, and wrecked 69% of its takes.
def grade_step(fx, processed, p, head, owner = "chain", frame_context: nil)
  level = p[:intensity]
  mix = level * EFFECT_MIX.fetch(fx, 1.0)
  stock = p[:stock]
  result = grade_tone_and_film_response(fx, processed, p, head, level, mix, stock, frame_context)
  result = grade_micro_texture_and_depth(fx, processed, p, head, level, mix, stock) if result.nil?
  result = grade_colour_and_fade(fx, processed, p, head, level, mix, stock) if result.nil?
  result = grade_print_and_darkroom(fx, processed, p, head, level, mix, stock) if result.nil?
  result = grade_sharpness_and_tape(fx, processed, p, head, level, mix, stock, frame_context) if result.nil?
  result = grade_format_and_camera(fx, processed, p, head, level, mix, stock, frame_context) if result.nil?
  result = grade_glitch_and_dilla(fx, processed, p, head, level, mix, stock) if result.nil?
  return result unless result.nil?

  # Was a bare `else processed` — an fx name with no arm here returned
  # the image untouched, and the dmesg line below then reported the
  # step as having run. A preset could be four steps short of what
  # it says it is and the log would agree with the preset.
  message = "fx=#{fx} has no implementation; #{owner} is short a step"
  PostproBootstrap.dmesg "ERROR #{message}"
  raise ArgumentError, message
end

def grade_tone_and_film_response(fx, processed, p, head, level, mix, stock, frame_context)
  case fx
  when "optical_blur" then optical_blur(processed, 0.5 * head[:blur])
  when "tonemap" then tonemap(processed, type: p.fetch(:tonemap, :aces2), exposure: p.fetch(:tonemap_ev, 0.0), intensity: mix)
  when "halation" then halation(processed, mix, tint: halation_tint_for(stock))
  when "film_curve" then film_curve(processed, stock, level * head[:curve])
  when "stock_matrix" then stock_matrix(processed, stock, mix)
  when "spectral_temp" then spectral_temp(processed, source_kelvin: 6504, target_kelvin: p[:temp], intensity: mix)
  when "color_temp" then color_temp(processed, p[:temp], mix)
  when "dir_coupler" then dir_coupler(processed, mix)
  when "push_pull" then push_pull(processed, p.fetch(:stops, 1.0), stock)
  when "bleach_bypass" then bleach_bypass(processed, mix)
  when "reciprocity_failure" then reciprocity_failure(processed, p.fetch(:exposure_secs, 10.0), stock)
  when "orange_mask" then orange_mask(processed, stock, mix)
  when "print_film" then print_film(processed, p.fetch(:print_stock, :kodak_2383), mix)
  when "split_grade" then split_grade(processed, intensity: mix)
  when "split_toning" then split_toning(processed)
  when "skin_protect" then skin_protect(processed, level)
  when "shadow_lift" then shadow_lift(processed, SHADOW_TOE_TARGET, true)
  when "light_leaks" then light_leaks(processed, mix)
  when "day_for_night" then day_for_night(processed, mix)
  when "highlight_roll" then highlight_roll(processed, 200, mix)
  end
end

def grade_micro_texture_and_depth(fx, processed, p, head, level, mix, stock)
  case fx
  when "micro_contrast" then micro_contrast(processed, 5, mix)
  # Was a hard-coded 800 for every preset. grain's whole ISO term is
  # sqrt(iso/100), so a constant made it a constant: Velvia 50 and
  # Delta 3200 were graining at the same speed and differed only by
  # their sigma. Now each stock states its own box speed, and a push
  # raises the effective one, which is what pushing IS -- rating the
  # film faster than it is and paying for it in grain. Safe to change
  # today of all days: grain raised on every call until this session,
  # so no render anywhere has a grain pattern to preserve.
  when "grain" then grain(processed, preset_effective_iso(p), stock, level)
  when "color_separate" then color_separate(processed, mix)
  when "chromatic_aberration" then chromatic_aberration(processed, level * 0.25 * head[:fringe])
  when "vintage_lens" then vintage_lens(processed, p.fetch(:lens, "zeiss"), mix)
  when "teal_orange" then teal_orange(processed, mix)
  when "bloom_pro" then bloom_pro(processed, mix)
  # The measured depth map rides along on both shape stages; a cache
  # miss costs about twelve seconds, which the chain spends in
  # glows anyway. nil degrades both to their own cues.
  when "relight" then relight(processed, mix, azimuth: p.fetch(:azimuth, 135.0), shape: p.fetch(:shape, 1.25), depth: Postpro::Depth.near(processed))
  when "aerial_depth" then aerial_depth(processed, mix, depth: Postpro::Depth.near(processed))
  end
end

def grade_colour_and_fade(fx, processed, p, head, level, mix, stock)
  case fx
  when "desaturate" then desaturate(processed, mix)
  when "warmth" then warmth(processed, mix)
  when "green_push" then green_push(processed, mix)
  when "cross_fade" then cross_fade(processed, mix)
  when "infrared" then infrared(processed, mix)
  when "lith_print" then lith_print(processed, mix)
  when "kodachrome_sim" then kodachrome_sim(processed, mix)
  when "technicolor" then technicolor(processed, mix)
  when "cyanotype" then cyanotype(processed, level)
  when "faded_print" then faded_print(processed, p.fetch(:age, 0.40))
  end
end

def grade_print_and_darkroom(fx, processed, p, head, level, mix, stock)
  case fx
  when "base_tint" then base_tint(processed, [255, 250, 242], 0.07)
  when "dual_base_density" then dual_base_density(processed, [255, 248, 236], 0.06)
  when "emulsion_defocus" then emulsion_defocus(processed, stock)
  when "adjacency_effects" then adjacency_effects(processed, mix)
  when "longitudinal_ca" then longitudinal_ca(processed, mix)
  when "lens_distortion" then lens_distortion(processed, p.fetch(:k1, -0.12))
  when "bokeh_rendering" then bokeh_rendering(processed, mix)
  when "anamorphic_flare" then anamorphic_flare(processed, mix)
  when "diffraction_blur" then diffraction_blur(processed, p.fetch(:f_number, 16.0))
  when "scan_noise" then scan_noise(processed, mix)
  when "newton_rings" then newton_rings(processed, mix)
  when "dust_and_hair" then dust_and_hair(processed, mix)
  when "film_curl_vignette" then film_curl_vignette(processed, level * 0.45 * head[:vignette])
  when "selenium_tone" then selenium_tone(processed, mix)
  when "dye_fade" then dye_fade(processed, stock, p.fetch(:age, 0.50))
  when "darkroom_print" then darkroom_print(processed, mix)
  when "film_base_density" then film_base_density(processed, stock, 0.06)
  when "paper_texture" then paper_texture(processed, mix)
  when "dodgeburn_artifacts" then dodgeburn_artifacts(processed, mix)
  when "local_dodge_burn" then local_dodge_burn(processed, p.fetch(:region, nil))
  when "fixing_bath_fog" then fixing_bath_fog(processed, mix)
  end
end

def grade_sharpness_and_tape(fx, processed, p, head, level, mix, stock, frame_context)
  case fx
  when "reticulation" then reticulation(processed, mix)
  when "expired_film" then expired_film(processed, p.fetch(:age, 0.60))
  when "gate_weave" then gate_weave(processed, mix, offsets: frame_context&.gate_weave)
  when "lens_ghosting" then lens_ghosting(processed, mix)
  when "ortho_film" then ortho_film(processed, mix)
  when "tilt_shift" then tilt_shift(processed, mix)
  when "adaptive_contrast" then adaptive_contrast(processed, mix)
  when "film_shoulder" then film_shoulder(processed, mix)
  when "clarity" then clarity(processed, 15, mix)
  when "edge_aware_nr" then edge_aware_nr(processed, mix)
  when "selective_sharpen" then selective_sharpen(processed, mix)
  when "vhs_luma_bleed" then vhs_luma_bleed(processed, mix)
  when "vhs_chroma_delay" then vhs_chroma_delay(processed, mix)
  when "vhs_head_switch_band" then vhs_head_switch_band(processed, mix)
  when "vhs_tracking_noise" then vhs_tracking_noise(processed, mix)
  when "vhs_interlace_comb" then vhs_interlace_comb(processed, mix)
  when "crt_phosphor_bloom" then crt_phosphor_bloom(processed, mix)
  when "crt_scanlines" then crt_scanlines(processed, mix)
  when "minidv_block_dropout" then minidv_block_dropout(processed, mix)
  when "hi8_chroma_noise" then hi8_chroma_noise(processed, mix)
  end
end

def grade_format_and_camera(fx, processed, p, head, level, mix, stock, frame_context)
  case fx
  when "double_exposure" then double_exposure(processed, p[:second_image], p.fetch(:blend_mode, "over"))
  when "polaroid_frame" then polaroid_frame(processed, level, p.fetch(:border_style, "classic"))
  when "tape_degradation" then tape_degradation(processed, level)
  when "frame_distortion" then frame_distortion(processed, level)
  when "super8_flicker" then super8_flicker(processed, mix, exposure_ev: frame_context&.flicker_ev)
  when "cinemascope_bars" then cinemascope_bars(processed, level, p.fetch(:aspect_ratio, "2.35:1"))
  when "halftone_print" then halftone_print(processed, level)
  when "film_scratches" then film_scratches(processed, level)
  when "film_stock_emulation" then film_stock_emulation(processed, level, p.fetch(:stock, "kodak_portra"))
  when "sprocket_holes" then sprocket_holes(processed, level)
  when "lens_flare" then lens_flare(processed, level)
  when "vhs_degrade" then vhs_degrade(processed, level)
  when "color_fade" then color_fade(processed, level)
  when "anamorphic_simulation" then anamorphic_simulation(processed, level)
  when "soft_focus" then soft_focus(processed, level)
  when "film_grain" then film_grain(processed, level)
  when "film_halation" then film_halation(processed, level)
  when "bloom_effect" then bloom_effect(processed, level)
  when "cross_process" then cross_process(processed, level)
  when "golden_hour_glow" then golden_hour_glow(processed, level)
  when "lomo" then lomo(processed, level)
  when "sepia" then sepia(processed, level)
  when "teal_and_orange" then teal_and_orange(processed, level)
  end
end

def grade_glitch_and_dilla(fx, processed, p, head, level, mix, stock)
  case fx
  when "glitch" then glitch(processed, level)
  when "dilla_head_bump" then dilla_head_bump(processed, mix)
  when "dilla_tape_saturation" then dilla_tape_saturation(processed, level)
  when "dilla_vinyl_bandlimit" then dilla_vinyl_bandlimit(processed, level)
  when "dilla_phasy" then dilla_phasy(processed, level)
  when "dilla_console_sum" then dilla_console_sum(processed, level)
  end
end

# `stock:` swaps the film under an otherwise unchanged chain, which is how the
# stock sheet shows one grade on every emulsion.
def preset(image, name, stock: nil, frame_context: nil)
  p = PRESETS[name.to_sym] or
    raise ArgumentError, "unknown preset #{name.inspect}; have #{PRESETS.keys.join(', ')}"

  p = p.merge(stock:) if stock
  t_start = Time.now
  n_steps = p[:fx].length
  head = source_headroom(image)
  # Headroom on, for the whole chain. Values may exceed 0..255 between steps and
  # only the final clamp decides what becomes white.
  $postpro_float_pipeline = true
  PostproBootstrap.dmesg "preset=#{name} stock=#{p[:stock]} steps=#{n_steps} intensity=#{p[:intensity]}"
  if head[:reading]
    PostproBootstrap.dmesg format("source %s -> blur x%.2f curve x%.2f",
                                  head[:reading], head[:blur], head[:curve])
  end

  processed = run_preset_steps(image, name, p, head, n_steps, frame_context:)

  PostproBootstrap.dmesg "preset=#{name} done total=%.2fs" % (Time.now - t_start)
  # The single clamp. Everything above ran in unbounded float; this is where
  # the negative becomes a print.
  $postpro_float_pipeline = false
  safe_cast(processed)
ensure
  # One clamp, at the end, whatever happened in between — including a raise,
  # which is why this is an ensure rather than a line before the return. Leaving
  # the flag set would make every later bare effect call return unbounded float
  # to a caller expecting 8-bit.
  $postpro_float_pipeline = false
end

def run_preset_steps(image, name, p, head, n_steps, frame_context:)
  processed = image
  p[:fx].each_with_index do |fx, i|
    t0 = Time.now
    # What the picture looked like before this step, when asked. POSTPRO_EXPLAIN=1
    # turns the dmesg line below into a report of what each effect actually did,
    # rather than only that it ran.
    #
    # This file already carries the reason: an fx name with no arm in the case
    # returned the image untouched while the log reported the step as having run,
    # so a preset could be four steps short of what it says it is and the log
    # would agree with the preset. That was fixed for the missing-arm case. It
    # does not cover the arm that exists, runs, and changes nothing — which looks
    # identical from outside.
    before_stats = PostproExplain.snapshot(processed)
    processed = grade_step(fx, processed, p, head, "preset #{name}", frame_context:)
    processed = processed.copy_memory
    GC.start(full_mark: false) if (i % 4).zero?
    PostproBootstrap.dmesg "fx=#{fx} step=#{i + 1}/#{n_steps} time=%.3fs%s" %
                           [(Time.now - t0), PostproExplain.delta(before_stats, processed)]
  end
  processed
end

# Filmic tonemap in linear (exposure) space. ACES is the Narkowicz fit to the
# Academy RRT+ODT — fast, photometric, the canonical "filmic" curve. Hable is
# Uncharted-2's S-curve, slightly more controllable shoulder, used in many
# cinematic productions. Both per-channel; chroma drift in the shoulder is the
# expected filmic behaviour. Exposure is applied in stops (2^EV) before the
# curve, so a +1.0 stop doubles linear light pre-tonemap.
TONEMAP_ACES = { a: 2.51, b: 0.03, c: 2.43, d: 0.59, e: 0.14 }.freeze
TONEMAP_HABLE = { a: 0.15, b: 0.50, c: 0.10, d: 0.20, e: 0.02, f: 0.30, w: 1.0 }.freeze
# Hejl-Burgess-Dawson: no division path in shadows, slight toe lift.
# Good for scenes where ACES reads too contrasty in the blacks.
TONEMAP_HBD = { a: 6.2, b: 0.5, c: 1.7, d: 0.06 }.freeze
# AgX (Troy Sobotka): rotate into a narrower set of primaries, log-encode,
# run a sigmoid there, rotate back. The rotation is the point — it is what
# stops a channel reaching clip from dragging hue with it, which is exactly
# what the 2016 per-channel fit above does to a saturated light source.
AGX_INSET = [[0.842401070950469, 0.042401070950469, 0.042401070950469],
             [0.078436501561803, 0.878436501561803, 0.078436501561803],
             [0.079162427487729, 0.079162427487729, 0.879162427487729]].freeze
AGX_OUTSET = [[1.196998661311914, -0.053001338688086, -0.053001338688086],
              [-0.098045626952253, 1.151954373047747, -0.098045626952253],
              [-0.098953034359661, -0.098953034359661, 1.151046965640339]].freeze
AGX_MIN_EV = -12.473931188332413
AGX_MAX_EV = 4.026068811667588
# The published sixth-order fit to AgX's default contrast curve.
AGX_SIGMOID = [-0.00232, 0.1191, 0.4298, -6.868, 31.96, -40.14, 15.5].freeze
# The ACES 2 tone scale — Daniele Evo, a Michaelis-Menten curve with a flare
# term — at SDR peak luminance. ACES 1's RRT is the fit in TONEMAP_ACES, and
# its highlight desaturation is the "ACES look" ACES 2 was built to remove.
#
# The tone scale only. ACES 2 also carries chroma compression and gamut
# mapping in a JMh appearance model, which is a colour pipeline rather than a
# curve and does not belong inside a per-channel tonemap; AgX above is the
# hue-preserving option here.
ACES2_PEAK_LUMINANCE = 100.0

def tonemap(image, type: :aces, exposure: 0.0, intensity: 1.0)
  linear = image.colourspace("scrgb")
  exposed = linear.linear([2.0**exposure] * 3, [0, 0, 0])
  curved = case type.to_sym
            when :hable then tonemap_hable(exposed)
            when :hbd then tonemap_hbd(exposed)
            when :agx then tonemap_agx(exposed)
            when :aces2 then tonemap_aces2(exposed)
            else tonemap_aces(exposed)
            end
  blended = linear * (1 - intensity) + clamp01(curved) * intensity
  safe_cast(blended.colourspace("srgb"))
end

def clamp01(image)
  lifted = (image > 0).ifthenelse(image, 0)
  (lifted < 1).ifthenelse(lifted, 1)
end

def tonemap_aces(linear)
  a, b, c, d, e = TONEMAP_ACES.values_at(:a, :b, :c, :d, :e)
  sq = linear * linear
  num = sq.linear([a] * 3, [0, 0, 0]) + linear.linear([b] * 3, [0, 0, 0])
  den = sq.linear([c] * 3, [0, 0, 0]) + linear.linear([d] * 3, [e] * 3)
  num / den
end

def tonemap_hable(linear)
  a, b, c, d, e, f, w = TONEMAP_HABLE.values_at(:a, :b, :c, :d, :e, :f, :w)
  white = ((w * (a * w + c * b) + d * e) / (w * (a * w + b) + d * f)) - e / f
  curved = linear.bandsplit.map do |x|
    num = (x * x).linear([a], [0]) + x.linear([c * b], [d * e])
    den = (x * x).linear([a], [0]) + x.linear([b], [d * f])
    num / den - e / f
  end
  Vips::Image.bandjoin(curved).linear([1.0 / white] * 3, [0, 0, 0])
end

def tonemap_agx(linear)
  positive = (linear > 1e-10).ifthenelse(linear, 1e-10)
  log2 = positive.log10.linear([1.0 / Math.log10(2.0)] * 3, [0, 0, 0])
  span = AGX_MAX_EV - AGX_MIN_EV
  x = clamp01(log2.linear([1.0 / span] * 3, [-AGX_MIN_EV / span] * 3))
  shaped = AGX_SIGMOID.each_with_index.reduce(nil) do |sum, (coefficient, power)|
    term = (power.zero? ? x.linear([0] * 3, [coefficient] * 3) : (x**power) * coefficient)
    sum ? sum + term : term
  end
  # AgX hands back a display-encoded picture; tonemap's callers expect display
  # LINEAR, so decode before returning rather than gamma-encoding twice.
  srgb_decode(clamp01(shaped)).recomb(AGX_OUTSET)
end

# The sRGB transfer function, backwards, on an image rather than a scalar.
def srgb_decode(image)
  bands = image.bands
  low = image.linear([1.0 / 12.92] * bands, [0] * bands)
  high = image.linear([1.0 / 1.055] * bands, [0.055 / 1.055] * bands)**2.4
  (image <= 0.04045).ifthenelse(low, high)
end

# Michaelis-Menten with a flare term, per the ACES 2 tone scale library.
def aces2_tonescale_params(peak = ACES2_PEAK_LUMINANCE)
  @aces2_tonescale_params ||= {}
  @aces2_tonescale_params[peak] ||= begin
    n_r = 100.0
    g = 1.15
    t_1 = 0.04
    r_hit = 128.0 + (896.0 - 128.0) * (Math.log(peak / n_r) / Math.log(100.0))
    m_1 = 0.5 * ((peak / n_r) + Math.sqrt((peak / n_r) * ((peak / n_r) + 4.0 * t_1)))
    m = m_1 / (((r_hit / m_1) / ((r_hit / m_1) + 1.0))**g)
    c_t = 10.013 / n_r * (1.0 + (Math.log(peak / 100.0) / Math.log(2.0)) * 0.14)
    g_ip = 0.5 * (c_t + Math.sqrt(c_t * (c_t + 4.0 * t_1)))
    w_2 = 0.18 / (-(m_1 * ((g_ip / m)**(1.0 / g))) / (((g_ip / m)**(1.0 / g)) - 1.0))
    { g:, t_1:, s_2: w_2 * m_1, m_2: m_1 / (((r_hit / m_1) / ((r_hit / m_1) + w_2))**g) }
  end
end

def tonemap_aces2(linear)
  p = aces2_tonescale_params
  positive = (linear > 0).ifthenelse(linear, 0)
  curved = positive.bandsplit.map do |x|
    f = ((x / x.linear([1], [p[:s_2]]))**p[:g]) * p[:m_2]
    (f * f) / f.linear([1], [p[:t_1]])
  end
  Vips::Image.bandjoin(curved)
end

def tonemap_hbd(linear)
  a, b, c, d = TONEMAP_HBD.values_at(:a, :b, :c, :d)
  curved = linear.bandsplit.map do |x|
    num = (x * x).linear([a], [0]) + x.linear([b], [0])
    den = (x * x).linear([a], [0]) + x.linear([c], [d])
    num / den
  end
  Vips::Image.bandjoin(curved)
end

# How much of the grade this picture actually needs.
#
# Every preset here was tuned against generated images, and against those it is
# purely additive: a render arrives with no micro-texture and no toe, so
# optical_blur costs nothing (there is no detail to lose), film_curve has the
# whole tonal range to play with, and grain is the point of the exercise.
#
# Point the same chain at a photograph and each of those becomes a subtraction.
# Measured on a phone photograph through `portrait`: film_curve took 14.7 levels
# of contrast out and added 11.4 of brightness, shadow_lift another 4.3, and
# optical_blur removed roughly four times more texture than grain put back. The
# result is milky, flat and pink, and it is worse than the input by every number
# uncanny.rb reports.
#
# So the subtractive steps are scaled by what the source arrived with. A flat
# render measures near zero on both axes and gets the full grade unchanged —
# which the golden-grade suite pins, since `portrait` must still put texture
# into a flat field. A photograph measures high and gets the smoothing and the
# curve backed off, while grain, the stock's colour and the toe still apply.
#
# On by default and not reachable by a flag, deliberately: a grade that damages
# real photographs unless you know to disable it is a grade that damages real
# photographs.
#
# The knees are calibrated, not guessed. Below TEXTURE_FLOOR is rescue.rb's
# definition of "no micro-detail" — phone noise reduction, a beauty filter, or
# a diffusion model. TEXTURE_NATIVE is the low end of the nine phone photographs
# measured here, which ran 0.015 to 0.092. The tonal pair is the same idea on
# the contrast axis: those photographs ran 0.15 to 0.28.
TEXTURE_FLOOR = 0.004
TEXTURE_NATIVE = 0.015
TONAL_FLOOR = 0.10
TONAL_NATIVE = 0.22
# The curve never scales to nothing: the stock has a look, and a photograph
# that needs none of the repair should still come out graded rather than
# untouched. Defocus does scale to nothing, because simulated lens softness is
# not a look anyone asked for on a frame that is already sharp — it is only
# ever there to give grain something to sit on.
#
# 0.70, raised from 0.25, because 0.25 was protecting the picture from the
# grade rather than from damage. On a set of ordinary phone photographs the
# taper measured them as already-good and cut the curve to a quarter, which
# moved the mean about four levels and was invisible — the operator's report
# was that postpro had never run, and the files had in fact been graded twice.
#
# The confusion was mine: I conflated subtractive with damaging. A film curve
# compresses contrast, and that compression IS the look — the shoulder, the toe,
# the way a highlight rolls instead of clipping. Measured on a real photograph,
# the difference between 0.25 and 0.70 is eight points of texture (99% kept
# against 91%, both comfortably inside the golden suite's 75% floor) and a
# tonal shift from -0.05 to -0.07. Cheap, and the difference between a grade
# you can see and one you cannot.
#
# What actually damaged photographs was never the curve. It was dir_coupler
# rebuilding every band from a blurred copy, and defocus whose sigma floors
# ignored any request to soften less. Both are fixed at the mechanism. The
# taper should hold back the effects that destroy information and let the ones
# that shape tone do their work.
GRADE_FLOOR = 0.70

def source_headroom(image)
  reading = Postpro::Uncanny.read_image(image)
  { blur: taper(reading.texture, TEXTURE_FLOOR, TEXTURE_NATIVE, 0.0),
    curve: curve_strength(reading.tonal_range),
    # Two more effects that destroy what the source arrived with, and were
    # measured doing it before being taken out of `house`:
    # chromatic_aberration cost 0.0265 of texture and film_curl_vignette 0.0428
    # on one frame, together two thirds of its micro-detail.
    #
    # They were left unscaled with a note saying so, which made the note the
    # only thing standing between a photograph and the damage — and a note is
    # not a mechanism. Both are still available to the two presets each that
    # want them; those presets now get them at a strength the source can afford.
    #
    # Both taper on TEXTURE, not tonal range. Lateral CA blurs the red and blue
    # channels against green, and a vignette's falloff destroys detail in the
    # corners; neither is a tone curve, and neither has contrast to spend.
    fringe: taper(reading.texture, TEXTURE_FLOOR, TEXTURE_NATIVE, 0.30),
    vignette: taper(reading.texture, TEXTURE_FLOOR, TEXTURE_NATIVE, 0.35),
    reading: }
rescue StandardError => e
  # A measurement failure must not cost the grade. Full strength is what every
  # preset did before this existed.
  $logger.error "source_headroom: #{e.message}"
  { blur: 1.0, curve: 1.0, fringe: 1.0, vignette: 1.0, reading: nil }
end

# 1.0 at or below `floor`, `minimum` at or above `native`, linear between.
#
# Correct for a step that DESTROYS what the source already has: the more the
# picture arrived with, the less of that step it should get. Defocus is the
# case — a sharp frame wants none of it.
def taper(value, floor, native, minimum)
  return 1.0 if value <= floor
  return minimum if value >= native

  1.0 - ((value - floor) / (native - floor)) * (1.0 - minimum)
end

# How much film curve this picture can afford, which runs the OTHER way.
#
# The curve used to go through taper() with everything else, and that was a
# polarity error hiding behind a shared helper. taper() reduces a step as the
# source gets richer, which is right for defocus and exactly wrong here: an H&D
# curve does not add contrast, it compresses it — the toe and the shoulder are
# both reductions. So tapering it upward for flat images handed the most
# compression to the pictures with the least to spare.
#
# Measured across seven photographs: the most contrasty lost 26% of its tonal
# range and the flattest lost 46%. Backwards, and visible as muddiness in
# exactly the frames that were already soft.
#
# A film curve is a way of SPENDING contrast. A frame with plenty can afford the
# full shoulder and looks like film for it; a flat one has nothing to give and
# gets a light touch, because compressing an already-flat picture is not a look,
# it is a loss.
CURVE_FLOOR = 0.35

def curve_strength(tonal_range)
  return CURVE_FLOOR if tonal_range <= TONAL_FLOOR
  return 1.0 if tonal_range >= TONAL_NATIVE

  CURVE_FLOOR + ((tonal_range - TONAL_FLOOR) / (TONAL_NATIVE - TONAL_FLOOR)) * (1.0 - CURVE_FLOOR)
end
