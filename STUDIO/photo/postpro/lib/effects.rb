# frozen_string_literal: true

# OLPF (optical low-pass filter) simulation. Two-gaussian PSF: sharp core (84%)
# + wide skirt (16%) matches the Lorentzian wings measured on real lens MTFs.
# Below this the lens is sharper than the sampling grid and there is nothing to
# simulate. Needed because of the floors below: they keep gaussblur off zero,
# and in doing so they also meant a sigma scaled down toward nothing still blurred
# at full strength. Asking for a tenth of the defocus produced all of it, so the
# source-aware scaling in preset() had no effect here until this existed.
OPTICAL_BLUR_FLOOR = 0.12

# Light striking the film outside the gate.
#
# Recovered from the first generation of this file, and rebuilt rather than
# restored. The original drew two to eight filled circles at random coordinates,
# which is not what a light leak is: light enters at a cassette seam, a failing
# door hinge or the film gate, so it arrives from a FRAME EDGE and falls off
# inward. A disc in the middle of the picture has no physical account at all.
#
# Built as a distance ramp from one edge, raised to a power for the falloff and
# added rather than blended, because fogging is additive exposure — the emulsion
# receives light it should not have, and the shadows go first. That is also why
# it lifts blacks far more visibly than highlights without any explicit masking.
#
# The warm colour is not a style choice. A leak is usually red-to-orange because
# the film base and the cassette felt pass long wavelengths most readily, and
# because the red-sensitive layer sits deepest and takes the most stray light.
#
# Seeded through postpro_seed, so which edge and how wide are reproducible. The
# original called bare rand() and could not be reproduced twice.
LEAK_TINT = [1.00, 0.62, 0.34].freeze

def light_leaks(image, intensity = 0.5, edge: nil)
  return image if intensity <= 0

  picker = Random.new(postpro_seed(31))
  edge ||= %i[left right top bottom][picker.rand(4)]
  # How far across the frame the fog reaches: a seam leak is narrow, a failing
  # back is wide.
  reach = 0.18 + picker.rand * 0.22

  w = image.width
  h = image.height
  # A 0..1 ramp that is 1 at the chosen edge and 0 by `reach` across the frame.
  ramp =
    case edge
    when :left then Vips::Image.xyz(w, h)[0].linear(-1.0 / (w * reach), 1.0)
    when :right then Vips::Image.xyz(w, h)[0].linear(1.0 / (w * reach), 1.0 - (1.0 / reach))
    when :top then Vips::Image.xyz(w, h)[1].linear(-1.0 / (h * reach), 1.0)
    else Vips::Image.xyz(w, h)[1].linear(1.0 / (h * reach), 1.0 - (1.0 / reach))
    end
  ramp = clamp01(ramp)
  # Squared falloff: a leak has a soft core and a long tail, not a linear wedge.
  ramp = (ramp**2.2) * (255.0 * intensity * 0.55)

  bands = LEAK_TINT.map { |t| ramp * t }
  safe_cast(image.cast("float") + Vips::Image.bandjoin(bands))
rescue StandardError => e
  $logger.error "light_leaks: #{e.message}"; image
end

# Underexposing and cooling a daylight frame to read as moonlight.
#
# Also recovered, and this one was already close to right, because it models a
# real practice rather than an artefact: shoot in daylight, stop down hard,
# print cold. Kept as it was in substance — darken, then lift blue — with the
# random component removed so the same call gives the same result, and the blue
# lift moved onto the shadows where moonlight actually reads.
#
# Not a physical process, unlike everything around it. It is a convention: an
# audience reads cold-and-dark as night because film has always shown it that
# way, and real moonlight is neither as blue nor as directional as this.
def day_for_night(image, intensity = 0.6)
  return image if intensity <= 0

  darkened = image.cast("float").linear([1.0 - (0.42 * intensity)], [-18.0 * intensity])
  r, g, b = darkened.bandsplit
  # Weight the cast toward the low end. A uniform blue gain tints the highlights
  # too, which reads as a filter over a daylight shot rather than as night.
  luma = darkened.colourspace("b-w").cast("float") / 255.0
  shadow_weight = clamp01(luma.linear(-1, 1))
  b = b + (shadow_weight * 26.0 * intensity)
  g = g + (shadow_weight * 6.0 * intensity)
  safe_cast(Vips::Image.bandjoin([r, g, b]))
rescue StandardError => e
  $logger.error "day_for_night: #{e.message}"; image
end

def optical_blur(image, sigma = 0.6)
  return image if sigma < OPTICAL_BLUR_FLOOR

  core = image.gaussblur([sigma * 0.6, 0.3].max)
  skirt = image.gaussblur([sigma * 2.8, 0.5].max)
  safe_cast(core.cast("float") * 0.84 + skirt.cast("float") * 0.16)
rescue StandardError => e
  $logger.error "optical_blur: #{e.message}"; image
end

# Emulsion depth defocus: each dye layer sits at a different depth in the
# multilayer emulsion stack. Blue layer (top, nearest lens) is sharpest;
# red (deepest) sees the most focus spread from incident + substrate-reflected
# light. focal_plane_offset is stock-specific — cinestill_800t (remjet removed)
# has the most scatter; slow daylight stocks have little.
def emulsion_defocus(image, stock = :kodak_portra)
  data = STOCKS[stock] || STOCKS[:kodak_portra]
  offset = data.fetch(:focal_plane_offset, 1.0)
  r, g, b = image.bandsplit
  r2 = offset > 0 ? safe_cast(r.gaussblur(0.6 * offset)) : r
  g2 = offset > 0 ? safe_cast(g.gaussblur(0.3 * offset)) : g
  safe_cast(Vips::Image.bandjoin([r2, g2, b]))
rescue StandardError => e
  $logger.error "emulsion_defocus: #{e.message}"; image
end

# Lateral + longitudinal chromatic aberration. Lateral: R/B registration shift
# at sensor edges. Longitudinal: wavelength-dependent focus depth — blue blurs
# before the focal plane, red sharpest (as in `longitudinal_ca`).
def chromatic_aberration(image, strength = 0.5)
  shift = [(strength * 3.0).round, 1].max
  r, g, b = image.bandsplit
  r2 = r.embed(shift, 0, image.width, image.height)
  b2 = b.embed(-shift, 0, image.width, image.height)
  long_sigma = [strength * 0.9, 0.3].max
  r3 = r2.gaussblur([long_sigma * 0.35, 0.3].max)
  b3 = b2.gaussblur([long_sigma, 0.3].max)
  safe_cast(Vips::Image.bandjoin([r3, g, b3]))
rescue StandardError => e
  $logger.error "chromatic_aberration: #{e.message}"; image
end

# DIR coupler inhibition: development byproducts from one dye layer inhibit
# adjacent layers, slightly desaturating pure hues and sharpening edges.
def dir_coupler(image, strength = 0.15)
  blurred = image.gaussblur(2.0)
  high_pass = image.cast("float") - blurred.cast("float")
  gray = image.colourspace("grey16").colourspace("srgb").cast("float")
  img_f = image.cast("float") / 255.0
  # Lateral inhibition: each dye layer's development byproducts diffuse σ≈0.8px
  # and suppress adjacent layers — desaturates pure hues, sharpens colour edges.
  #
  # The diffusion is on the INHIBITOR, not on the picture. It used to be on
  # both: every band of the output was built from `r_d, g_d, b_d`, the blurred
  # channels, so the whole frame was replaced by a σ=0.8 gaussian of itself and
  # only `strength * 0.5` of the high-pass came back — about 5% at the strength
  # `portrait` calls it with. On a photograph that cost 52% of the picture's
  # texture in one step, which is more than every other effect in the chain
  # combined, while the log reported spread-2.38 and looked unremarkable.
  #
  # It also inverted what the line above claims. A layer's own density is sharp;
  # what reaches it from its neighbours has diffused. Subtracting a blurred
  # neighbour from a sharp channel IS an unsharp mask, so written this way the
  # edge effect falls out of the physics instead of being bolted on after it —
  # which is what "sharpens colour edges" meant.
  r_s, g_s, b_s = img_f.bandsplit
  r_d, g_d, b_d = [r_s, g_s, b_s].map { |ch| ch.gaussblur(0.8) }
  inhibition = Vips::Image.bandjoin([
    r_s - g_d * (0.08 * strength) - b_d * (0.04 * strength),
    g_s - r_d * (0.12 * strength) - b_d * (0.07 * strength),
    b_s - r_d * (0.06 * strength) - g_d * (0.10 * strength),
  ])
  inhibited = clamp01(inhibition) * 255.0
  desatd = inhibited * (1.0 - strength * 0.3) + gray * (strength * 0.3)
  safe_cast((desatd + high_pass * (strength * 0.5)).cast("uchar"))
rescue StandardError => e
  $logger.error "dir_coupler: #{e.message}"; image
end

# Bleach bypass leaves the silver in, and silver is neutral density. On the
# print, Kodak's description: shadows darker and richer, contrast up, colour
# muted. Density adds in log space, so in transmittance every channel is
# multiplied by the scene's own luminance to a power: out = in * Y^k. Shadows,
# where Y is small, crush most; highlights, where Y is near 1, hold. The dyes
# keep their differences while the silver greys them, so saturation falls, and
# a little more is taken to match the muted colour. A screen blend with a lifted
# shadow floor, the tempting shortcut, makes the picture lighter and milkier,
# the opposite of the look, and costs more structure than any other step.
BLEACH_SILVER_POWER = 0.8
BLEACH_DESATURATION = 0.3

def bleach_bypass(image, intensity = 0.5)
  linear = image.colourspace("scrgb")
  r, g, b = linear.bandsplit
  luma = clamp01(r * 0.2126 + g * 0.7152 + b * 0.0722)
  silver = ((luma > 1e-4).ifthenelse(luma, 1e-4)**(BLEACH_SILVER_POWER * intensity))
  dense = linear * silver.bandjoin([silver, silver])
  grey = (dense.extract_band(0) * 0.2126 + dense.extract_band(1) * 0.7152 + dense.extract_band(2) * 0.0722)
  share = BLEACH_DESATURATION * intensity
  muted = dense * (1.0 - share) + grey.bandjoin([grey, grey]) * share
  safe_cast(clamp01(muted).colourspace("srgb"))
rescue StandardError => e
  $logger.error "bleach_bypass: #{e.message}"; image
end

# Push and pull are development, not exposure. A push rates the film faster,
# underexposing it by `stops`, and develops longer to make up for it: midtones
# come back to about where they belong, the curve steepens so contrast rises,
# thin shadows stay thin, and the densest highlights block up toward a shoulder
# instead of clipping. A pull is the reverse, a softer curve. Per channel the
# steepening follows PUSH_RESPONSE, since the layers develop at different rates.
# This used to multiply linear light by 2^stops and clip, which on noir's
# two-stop push was four times the exposure and burnt highlights: a gain, which
# no lab ever applied.
PUSH_GAMMA_PER_STOP = 0.15
PUSH_PIVOT = 0.18
PUSH_SHOULDER = 0.80

def push_pull(image, stops = 1.0, stock = :kodak_portra)
  resp = PUSH_RESPONSE[stock] || { g: 1.00, b: 0.94 }
  linear = image.colourspace("scrgb")
  developed = linear.bandsplit.zip([1.0, resp[:g], resp[:b]]).map do |channel, response|
    gamma = (1.0 + PUSH_GAMMA_PER_STOP * stops * response).clamp(0.4, 2.0)
    positive = (channel > 1e-6).ifthenelse(channel, 1e-6)
    push_shoulder(((positive / PUSH_PIVOT)**gamma) * PUSH_PIVOT)
  end
  safe_cast(Vips::Image.bandjoin(developed).colourspace("srgb"))
rescue StandardError => e
  $logger.error "push_pull: #{e.message}"; image
end

# Above the shoulder density builds ever more slowly, an exponential approach
# to white, so a pushed highlight blocks up rather than clipping.
def push_shoulder(value)
  head = 1.0 - PUSH_SHOULDER
  over = value - PUSH_SHOULDER
  rolled = over.linear(-1.0 / head, 0).exp.linear(-head, PUSH_SHOULDER + head)
  (over > 0).ifthenelse(rolled, value)
end

# Split toning: shadow and highlight color casts weighted by luminance.
# shadow_rgb / hi_rgb are [R,G,B] triplets in 0-255.
def split_toning(image, shadow_rgb = [45, 35, 60], hi_rgb = [255, 240, 210], intensity = 0.30)
  luma = image.colourspace("b-w").cast("float") / 255.0
  img_f = image.cast("float") / 255.0
  s_clr = (Vips::Image.black(image.width, image.height, bands: 3) + shadow_rgb).cast("float") / 255.0
  h_clr = (Vips::Image.black(image.width, image.height, bands: 3) + hi_rgb).cast("float") / 255.0
  s_w = luma.linear(-1, 1) * intensity * 0.55
  h_w = luma * intensity * 0.55
  result = img_f + (s_clr - img_f) * s_w + (h_clr - img_f) * h_w
  safe_cast(clamp01(result) * 255.0)
rescue StandardError => e
  $logger.error "split_toning: #{e.message}"; image
end

# Three-way color corrector: independent shadow / midtone / highlight casts.
def split_grade(image, shadow_rgb = [30, 40, 60], mid_rgb = [255, 255, 248], hi_rgb = [255, 245, 220], intensity: 0.25)
  luma = image.colourspace("b-w").cast("float") / 255.0
  img_f = image.cast("float") / 255.0
  s_clr = (Vips::Image.black(image.width, image.height, bands: 3) + shadow_rgb).cast("float") / 255.0
  m_clr = (Vips::Image.black(image.width, image.height, bands: 3) + mid_rgb).cast("float") / 255.0
  h_clr = (Vips::Image.black(image.width, image.height, bands: 3) + hi_rgb).cast("float") / 255.0
  s_w = (luma.linear(-1, 1) ** 2.0) * intensity * 0.5
  m_w = (luma * luma.linear(-1, 1) * 4.0) * intensity * 0.5
  h_w = (luma ** 2.0) * intensity * 0.5
  result = img_f + (s_clr - img_f) * s_w + (m_clr - img_f) * m_w + (h_clr - img_f) * h_w
  safe_cast(clamp01(result) * 255.0)
rescue StandardError => e
  $logger.error "split_grade: #{e.message}"; image
end

# Film base density: multiplicative dye-density layer that shifts both color
# and overall density — warmer and slightly darker than a simple tint.
def dual_base_density(image, color = [255, 248, 235], opacity = 0.07)
  r_m, g_m, b_m = color.map { |c| c / 255.0 }
  img_f = image.cast("float") / 255.0
  multiplied = img_f.linear([r_m, g_m, b_m], [0, 0, 0])
  result = img_f * (1.0 - opacity) + multiplied * opacity
  safe_cast(clamp01(result) * 255.0)
rescue StandardError => e
  $logger.error "dual_base_density: #{e.message}"; image
end

# Reciprocity failure: past about a second, film needs more exposure than the
# reciprocity law says, and each layer a different amount more, so a long
# exposure comes out underexposed and with a cast. Lost exposure is a gain
# below one on linear light, per channel, growing with the decades past a
# second; RECIPROCITY_SHIFT is each stock's per-layer shift in stops a decade,
# on top of RECIPROCITY_LOSS for the whole emulsion. Adding those figures to
# linear light as offsets, the obvious shortcut, lays a flat veil over every
# pixel, shadows most, rather than a cast.
RECIPROCITY_LOSS = 0.5

def reciprocity_failure(image, exposure_seconds = 10.0, stock = :cinestill_800t)
  decades = Math.log10([exposure_seconds, 1.0].max)
  shift = RECIPROCITY_SHIFT[stock] || RECIPROCITY_SHIFT[:cinestill_800t]
  gains = %i[r g b].map { |layer| 2.0**((shift[layer] - RECIPROCITY_LOSS) * decades) }
  safe_cast(clamp01(image.colourspace("scrgb").linear(gains, [0, 0, 0])).colourspace("srgb"))
rescue StandardError => e
  $logger.error "reciprocity_failure: #{e.message}"; image
end

# The light branch is 1 - 2(1-a)(1-b), which meets the dark branch 2ab exactly
# where the blur crosses mid grey. A plain screen there jumps by up to half the
# scale at that crossing, and every place the blurred copy passed 0.5 printed
# as a hard-edged blotch.
def soft_light(base, blend)
  lighter = (base.linear(-1, 1) * blend.linear(-1, 1)).linear(-2, 1)
  (blend < 0.5).ifthenelse(base * blend * 2.0, lighter)
end

# Dreamy soft cross-fade: soft-light blend of a blurred copy over the image.
def cross_fade(image, intensity = 0.4)
  img_f = clamp01(image.cast("float") / 255.0)
  soft = soft_light(img_f, clamp01(image.gaussblur(12.0).cast("float") / 255.0))
  result = img_f * (1.0 - intensity) + soft * intensity
  safe_cast(clamp01(result) * 255.0)
rescue StandardError => e
  $logger.error "cross_fade: #{e.message}"; image
end

# Infrared simulation: green channel → bright (foliage), blue → dark (sky).
# Heavy green mix approximates IR film's extended-red/near-IR sensitivity.
def infrared(image, intensity = 0.8)
  r, g, b = image.cast("float").bandsplit
  ir = r * 0.20 + g * 0.80 + (b > 0).ifthenelse(b, 0).linear(-1, 0) * 0.15
  ir = (ir > 0).ifthenelse(ir, 0)
  glow = ir.gaussblur(8.0) * 0.25
  ir3 = Vips::Image.bandjoin([ir + glow, ir + glow, ir + glow])
  result = image.cast("float") * (1.0 - intensity) + ir3 * intensity
  safe_cast(result.cast("uchar"))
rescue StandardError => e
  $logger.error "infrared: #{e.message}"; image
end

# Cyanotype alt-process: Prussian blue shadows [0,52,102] to white highlights.
def cyanotype(image, intensity = 0.90)
  shadow = [0, 52, 102]
  luma = image.colourspace("b-w").cast("float") / 255.0
  r = luma * (255 - shadow[0]) + shadow[0]
  g = luma * (255 - shadow[1]) + shadow[1]
  b = luma * (255 - shadow[2]) + shadow[2]
  cyan = Vips::Image.bandjoin([r, g, b])
  result = image.cast("float") * (1.0 - intensity) + cyan * intensity
  safe_cast(result.cast("uchar"))
rescue StandardError => e
  $logger.error "cyanotype: #{e.message}"; image
end

# Lith printing: aggressive contrast, warm sepia shadows, near-white highlights.
def lith_print(image, intensity = 0.80)
  gray = image.colourspace("b-w").cast("float") / 255.0
  hi = clamp01(gray ** 0.55 * 1.1)
  s_w = (gray.linear(-1, 1) ** 2.0) * 255.0
  r = hi * 255.0 + s_w * 0.12
  g = hi * 255.0 - s_w * 0.04
  b = hi * 255.0 - s_w * 0.16
  lith = Vips::Image.bandjoin([r, g, b])
  result = image.cast("float") * (1.0 - intensity) + lith * intensity
  safe_cast(result.cast("uchar"))
rescue StandardError => e
  $logger.error "lith_print: #{e.message}"; image
end

# Technicolor three-strip dye transfer printed each colour record with its own
# pure dye, so colours separated and grew dense rather than merely saturated,
# and the three matrices never registered perfectly. Approximated by stronger
# separation (the crosstalk removal color_separate does), a chroma lift in Lab
# that eases off where colour is already strong, and the one-pixel misregister.
# A global HSV saturation boost is the Photoshop slider, not the process: it
# brightens saturated colours and drags neutrals with them.
TECHNICOLOR_CHROMA_LIFT = 0.35
TECHNICOLOR_CHROMA_KNEE = 60.0

def technicolor(image, intensity = 0.60)
  r, g, b = image.bandsplit
  registered = Vips::Image.bandjoin([r.embed(1, 0, image.width, image.height), g,
                                     b.embed(-1, 1, image.width, image.height)])
  separated = color_separate(registered, intensity)
  l, a, bb = clamp01(separated.cast("float") / 255.0).linear(255.0, 0).cast("uchar")
             .copy(interpretation: :srgb).colourspace(:lab).bandsplit
  chroma = ((a * a) + (bb * bb))**0.5
  gain = (chroma.linear(1.0 / TECHNICOLOR_CHROMA_KNEE, 1.0)**-1).linear(TECHNICOLOR_CHROMA_LIFT * intensity, 1.0)
  dyed = l.bandjoin([a * gain, bb * gain]).copy(interpretation: :lab).colourspace(:srgb)
  safe_cast(image.cast("float") * (1.0 - intensity) + dyed.cast("float") * intensity)
rescue StandardError => e
  $logger.error "technicolor: #{e.message}"; image
end

# Kodachrome simulation: steep per-channel H&D curve + external coupler saturation.
def kodachrome_sim(image, intensity = 0.70)
  result = film_curve(image, :kodachrome, intensity * 0.85)
  hsv = result.colourspace("hsv")
  h, s, v = hsv.bandsplit
  s_hi = safe_cast(s.linear([1.0 + intensity * 0.45], [0]))
  v_hi = safe_cast(v.linear([1.0 + intensity * 0.08], [0]))
  saturated = Vips::Image.bandjoin([h, s_hi, v_hi]).colourspace("srgb")
  safe_cast((result.cast("float") * (1.0 - intensity * 0.25) +
             saturated.cast("float") * intensity * 0.25).cast("uchar"))
rescue StandardError => e
  $logger.error "kodachrome_sim: #{e.message}"; image
end

# Aged photographic print with differential dye fading. Cyan is least stable —
# absorbs visible light, degrades fastest → warm shift. Yellow moderate.
# Magenta most stable. Contrast compression + shadow floor models paper base fog.
def faded_print(image, age = 0.5)
  img_f = image.cast("float") / 255.0
  r, g, b = img_f.bandsplit
  cyan_fade = age * 0.65
  yellow_fade = age * 0.28
  r_faded = clamp01(r + cyan_fade * 0.22 + age * 0.06)
  g_faded = clamp01(g + age * 0.04)
  b_faded = clamp01(b * (1.0 - yellow_fade * 0.20) + yellow_fade * 0.05)
  comp = 1.0 - age * 0.28
  r_out = r_faded * comp + age * 0.07
  g_out = g_faded * comp + age * 0.045
  b_out = b_faded * comp + age * 0.02
  result = Vips::Image.bandjoin([r_out, g_out, b_out])
  result = result.gaussblur(age * 0.9) if age > 0.3
  safe_cast(clamp01(result) * 255.0)
rescue StandardError => e
  $logger.error "faded_print: #{e.message}"; image
end

# Adjacency / Eberhard effect: developer exhaustion at bright edges creates a
# dark inhibition band on the bright side and a slight bright band on the dark side.
# Physically: development byproducts diffuse outward and locally suppress nearby
# grains. Subtract a fraction of the high-pass edge signal → local undershoot.
def adjacency_effects(image, intensity = 0.25)
  blurred = image.gaussblur(1.8)
  edge = image.cast("float") - blurred.cast("float")
  result = clamp01((image.cast("float") - edge * (intensity * 0.45)) / 255.0) * 255.0
  safe_cast(result)
rescue StandardError => e
  $logger.error "adjacency_effects: #{e.message}"; image
end

# Longitudinal (axial) chromatic aberration: wavelengths focus at different depths.
# Blue focuses short of the plane; green slightly soft; red sharpest at the focal plane.
# Axial chromatic aberration: a lens focuses blue in front of the sensor and
# red behind it, so at any one focus setting the channels are not equally sharp.
#
# The sigmas were 0.4*strength and 0.9*strength, which at the strength presets
# actually pass (0.5) come to 0.2px and 0.45px -- both below the 0.3px floor for
# green, and both far below what survives being quantised back to 8-bit. The
# effect ran, raised nothing, and changed not a single pixel value. Widened to
# where the defocus is visible while still reading as a lens rather than a blur.
def longitudinal_ca(image, strength = 0.50)
  r, g, b = image.bandsplit
  g2 = g.gaussblur([0.9 * strength, 0.3].max)
  b2 = b.gaussblur([2.2 * strength, 0.3].max)
  safe_cast(Vips::Image.bandjoin([r, g2, b2]))
rescue StandardError => e
  $logger.error "longitudinal_ca: #{e.message}"; image
end

# Radial lens distortion via mapim. k1 < 0 = barrel (wide-angle); k1 > 0 = pincushion.
# First-order Brown-Conrady model — single coefficient, adequate for cinematic emulation.
def lens_distortion(image, k1 = -0.12)
  w, h = image.width, image.height
  cx, cy = w / 2.0, h / 2.0
  idx = Vips::Image.xyz(w, h)
  xn = (idx.extract_band(0).cast("float") - cx) / cx
  yn = (idx.extract_band(1).cast("float") - cy) / cy
  r2 = xn * xn + yn * yn
  factor = r2.linear([k1], [1.0])
  xs = (xn * factor * cx + cx).cast("float")
  ys = (yn * factor * cy + cy).cast("float")
  image.mapim(Vips::Image.bandjoin([xs, ys]))
rescue StandardError => e
  $logger.error "lens_distortion: #{e.message}"; image
end

# Bokeh highlight ring structure: out-of-focus highlights from lens element edges
# produce an onion-ring artifact. Detected by finding the bright-disk edge and
# adding a warm ring there. Red dominant — lens coatings transmit red more at edges.
def bokeh_rendering(image, intensity = 0.35)
  linear = image.colourspace("scrgb")
  r, g, b = linear.bandsplit
  luma = r * 0.2126 + g * 0.7152 + b * 0.0722
  bright = (luma > 0.65).ifthenelse(luma - 0.65, 0)
  ring = (bright.gaussblur(4.0) - bright.gaussblur(2.0)).linear([1], [0])
  ring = (ring > 0).ifthenelse(ring, 0).linear([intensity * 2.5], [0])
  result = Vips::Image.bandjoin([r + ring * 0.90, g + ring * 0.55, b + ring * 0.15])
  safe_cast(clamp01(result).colourspace("srgb"))
rescue StandardError => e
  $logger.error "bokeh_rendering: #{e.message}"; image
end

# Anamorphic lens flare: horizontal blue-cyan streak through brightest highlights.
# Real anamorphic streaks are produced by cylindrical front element edge diffraction.
# Approximated with a wide 1-D horizontal convolution over the highlight mask.
def anamorphic_flare(image, intensity = 0.50)
  w = image.width
  linear = image.colourspace("scrgb")
  r, g, b = linear.bandsplit
  luma = r * 0.2126 + g * 0.7152 + b * 0.0722
  bright = (luma > 0.78).ifthenelse(luma - 0.78, 0)
  kw = [w / 10, 31].min
  kw = kw.even? ? kw + 1 : kw
  kernel = Vips::Image.new_from_array([Array.new(kw, 1.0 / kw)])
  streak = bright.conv(kernel, precision: :float)
  streakc = Vips::Image.bandjoin([streak * 0.10, streak * 0.45, streak * 1.00]) * (intensity * 0.55)
  safe_cast(clamp01(linear + streakc).colourspace("srgb"))
rescue StandardError => e
  $logger.error "anamorphic_flare: #{e.message}"; image
end

# Diffraction softening at small apertures. The Airy disc diameter grows with f-number;
# at f/16+ the disc exceeds the Nyquist limit and detail visibly softens.
def diffraction_blur(image, f_number = 16.0, intensity = 1.0)
  sigma = ([((f_number - 8.0) / 5.0) * intensity, 0.3].max).clamp(0.3, 6.0)
  safe_cast(image.gaussblur(sigma))
rescue StandardError => e
  $logger.error "diffraction_blur: #{e.message}"; image
end

# Flatbed scanner CCD noise floor. Electronic in origin — independent of film grain,
# lower amplitude, no spatial correlation. Adds a second fine incoherent texture.
def scan_noise(image, intensity = 0.40)
  noise = Vips::Image.gaussnoise(image.width, image.height, sigma: 5.0 * intensity, mean: 0.0)
  safe_cast(image.cast("float") + rgb_bands(noise) * 0.06 * intensity)
rescue StandardError => e
  $logger.error "scan_noise: #{e.message}"; image
end

# Newton rings: thin-film interference fringes where film lifts off scanner glass.
# Sinusoidal concentric rings centered near a corner with radial intensity falloff.
def newton_rings(image, intensity = 0.12)
  w, h = image.width, image.height
  cx = w * 0.12
  cy = h * 0.10
  idx = Vips::Image.xyz(w, h)
  xd = idx.extract_band(0).cast("float") - cx
  yd = idx.extract_band(1).cast("float") - cy
  rad = ((xd * xd) + (yd * yd))**0.5
  rings = rad.linear([Math::PI * 2.0 / 28.0], [0]).math(:sin).linear([0.5], [0.5])
  fade = clamp01(rad.linear([-1.2 / [w, h].max], [1.2]))
  mod = (rings - 0.5) * fade * intensity * 0.10
  mod3 = mod.bandjoin([mod, mod])
  safe_cast(clamp01(image.cast("float") / 255.0 + mod3) * 255.0)
rescue StandardError => e
  $logger.error "newton_rings: #{e.message}"; image
end

# Dust specks and hair strands on negative or scanner glass. Procedurally drawn
# at random positions; dark specks more common than bright (dust blocks light).
def dust_and_hair(image, intensity = 0.50)
  w, h = image.width, image.height
  rng = postpro_rng(41)
  overlay = Vips::Image.black(w, h, bands: 3).cast("float")
  (intensity * 14).round.times do
    x = rng.rand(w)
    y = rng.rand(h)
    val = rng.rand > 0.65 ? [230.0, 228.0, 225.0] : [8.0, 6.0, 5.0]
    overlay = overlay.draw_circle(val, x, y, 1 + rng.rand(2), fill: true)
  end
  (intensity * 2).round.times do
    x1 = rng.rand(w)
    y1 = rng.rand(h)
    angle = rng.rand * Math::PI * 2
    len = 30 + rng.rand(110)
    x2 = (x1 + len * Math.cos(angle)).to_i.clamp(0, w - 1)
    y2 = (y1 + len * Math.sin(angle)).to_i.clamp(0, h - 1)
    overlay = overlay.draw_line([14.0, 12.0, 10.0], x1, y1, x2, y2)
  end
  blended = image.cast("float") + overlay.gaussblur(0.5) * 0.45
  safe_cast(clamp01(blended / 255.0) * 255.0)
rescue StandardError => e
  $logger.error "dust_and_hair: #{e.message}"; image
end

# Film curl / frame-holder vignette. Steeper radial falloff (power 8) than the
# smooth lens vignette (power 2) — mimics the mechanical shadow of the film gate.
def film_curl_vignette(image, intensity = 0.45)
  w, h = image.width, image.height
  idx = Vips::Image.xyz(w, h)
  xn = (idx.extract_band(0).cast("float") - w * 0.5) / (w * 0.5)
  yn = (idx.extract_band(1).cast("float") - h * 0.5) / (h * 0.5)
  r2 = xn * xn + yn * yn
  vign = clamp01((r2**4.0).linear([intensity * 6.0], [0]))
  v3 = vign.bandjoin([vign, vign])
  # `1.0 - v3` asks Ruby to subtract a Vips::Image from a Float, which raises
  # TypeError -- there is no coercion in that direction. The vips way to write
  # 1 - x is linear(-1, 1), which is what every other inversion in this file
  # uses. Rescued to `image`, so the vignette never darkened a corner.
  safe_cast(clamp01(image.cast("float") / 255.0 * v3.linear([-1.0], [1.0])) * 255.0)
rescue StandardError => e
  $logger.error "film_curl_vignette: #{e.message}"; image
end

# Video/broadcast artifacts — composite tape and CRT display, distinct signal
# path from the film-scan artifacts above (no emulsion, no optics).

# VHS luma bleed: composite video's luma channel has far narrower bandwidth
# than a digital signal, so bright edges smear into the pixels to their right.
def vhs_luma_bleed(image, intensity = 0.40)
  luma = image.colourspace("b-w")
  taps = (3 + intensity * 6).round
  weights = (0...taps).map { |i| Math.exp(-i / (taps * 0.5)) }
  total = weights.sum
  trail = (0...taps).zip(weights).reduce(luma * 0) do |acc, (i, wt)|
    acc + luma.embed(i, 0, image.width, image.height) * (wt / total)
  end
  bleed = rgb_bands(trail) - rgb_bands(luma)
  safe_cast(image.cast("float") + bleed * intensity)
rescue StandardError => e
  $logger.error "vhs_luma_bleed: #{e.message}"; image
end

# VHS chroma delay: the chroma subcarrier lags the luma signal through the tape
# path. Decompose to luma + chroma residual (not a naive per-channel shift —
# that would also drag brightness), delay chroma only, recombine.
def vhs_chroma_delay(image, intensity = 0.40)
  r, g, b = image.cast("float").bandsplit
  luma = r * 0.2126 + g * 0.7152 + b * 0.0722
  shift = (2 + intensity * 10).round
  [r, g, b].map { |c| c - luma }.then do |cr, cg, cb|
    cr_s = cr.embed(shift, 0, image.width, image.height)
    cg_s = cg.embed(shift, 0, image.width, image.height)
    cb_s = cb.embed(shift, 0, image.width, image.height)
    safe_cast(Vips::Image.bandjoin([luma + cr_s, luma + cg_s, luma + cb_s]))
  end
rescue StandardError => e
  $logger.error "vhs_chroma_delay: #{e.message}"; image
end

# VHS head-switching band: the bottom strip of an NTSC/PAL frame is where the
# spinning tape head crosses over — a jittered, noisy band a few scanlines tall.
def vhs_head_switch_band(image, intensity = 0.40)
  w, h = image.width, image.height
  band_h = [(h * 0.02 * (0.5 + intensity)).round, 2].max
  top = image.crop(0, 0, w, h - band_h)
  band = image.crop(0, h - band_h, w, band_h)
  shift = (6 + intensity * 18).round
  jittered = band.embed(postpro_rng(43).rand(-shift..shift), 0, w, band_h)
  noisy = jittered.cast("float") + rgb_bands(Vips::Image.gaussnoise(w, band_h, sigma: 30 * intensity, seed: postpro_seed(43)))
  safe_cast(top.join(clamp01(noisy / 255.0) * 255.0, :vertical))
rescue StandardError => e
  $logger.error "vhs_head_switch_band: #{e.message}"; image
end

# VHS mistracking: worn tape/misaligned heads read each horizontal strip with
# a different lateral offset, worst near the bottom edge of the frame.
def vhs_tracking_noise(image, intensity = 0.40)
  w, h = image.width, image.height
  strips = 24
  strip_h = (h.to_f / strips).ceil
  rows = (0...strips).filter_map do |i|
    y0 = i * strip_h
    sh = [y0 + strip_h, h].min - y0
    next nil if sh <= 0
    strip = image.crop(0, y0, w, sh)
    phase = i.to_f / strips
    shift = (Math.sin(phase * Math::PI * 10) * intensity * 14 * (phase**3)).round
    shift.zero? ? strip : strip.embed(shift, 0, w, sh)
  end
  safe_cast(rows.reduce { |acc, r| acc.join(r, :vertical) })
rescue StandardError => e
  $logger.error "vhs_tracking_noise: #{e.message}"; image
end

# Interlace combing: odd and even fields captured 1/60s apart under motion,
# displaced horizontally from each other when deinterlaced naively.
def vhs_interlace_comb(image, intensity = 0.40)
  w, h = image.width, image.height
  shift = (1 + intensity * 4).round
  shifted = image.embed(shift, 0, w, h)
  odd_row = (Vips::Image.xyz(w, h).extract_band(1).cast("int") & 1).cast("uchar") * 255
  safe_cast((rgb_bands(odd_row) > 0).ifthenelse(shifted, image))
rescue StandardError => e
  $logger.error "vhs_interlace_comb: #{e.message}"; image
end

# CRT phosphor bloom: P22 phosphor persistence glows green-dominant (human eye
# is most sensitive there, and it decays slowest) — distinct from bloom_pro's
# neutral highlight glow.
def crt_phosphor_bloom(image, intensity = 0.5)
  linear = image.colourspace("scrgb")
  r, g, b = linear.bandsplit
  excess = (g * 0.9 + r * 0.4 + b * 0.3).linear([1], [-0.55])
  bright = (excess > 0).ifthenelse(excess, 0)
  sigma = [image.width / 60.0, 4.0].max
  glow_r = bright.gaussblur(sigma) * (0.35 * intensity)
  glow_g = bright.gaussblur(sigma * 1.3) * (0.85 * intensity)
  glow_b = bright.gaussblur(sigma * 0.8) * (0.30 * intensity)
  glow = Vips::Image.bandjoin([glow_r, glow_g, glow_b])
  safe_cast(clamp01(linear + glow).colourspace("srgb"))
rescue StandardError => e
  $logger.error "crt_phosphor_bloom: #{e.message}"; image
end

# CRT scanline response: the raster gap between phosphor lines darkens every
# other row — a hard row-parity mask, not a continuous wave (which aliases to
# zero at integer pixel rows for a 2px period).
def crt_scanlines(image, intensity = 0.35)
  w, h = image.width, image.height
  odd_row = (Vips::Image.xyz(w, h).extract_band(1).cast("int") & 1).cast("uchar") * 255
  dark = image.cast("float") * (1.0 - intensity)
  safe_cast((rgb_bands(odd_row) > 0).ifthenelse(image, dark))
rescue StandardError => e
  $logger.error "crt_scanlines: #{e.message}"; image
end

# MiniDV block dropout: a digital tape read error corrupts one DCT macroblock
# at a time — a small solid-fill rectangle, not noise.
def minidv_block_dropout(image, intensity = 0.35)
  w, h = image.width, image.height
  processed = image
  rng = postpro_rng(47)
  (intensity * 6).round.times do
    bw = 8 + rng.rand(w / 12)
    bh = 8 + rng.rand(h / 20)
    x = rng.rand([w - bw, 1].max)
    y = rng.rand([h - bh, 1].max)
    shade = rng.rand < 0.5 ? [20, 20, 24] : [180, 180, 190]
    processed = processed.draw_rect(shade, x, y, bw, bh, fill: true)
  end
  processed
rescue StandardError => e
  $logger.error "minidv_block_dropout: #{e.message}"; image
end

# Hi8 chroma noise: analog Hi8's chroma subcarrier has a much worse SNR than
# its luma — noise piled onto the chroma residual only, luma stays clean.
def hi8_chroma_noise(image, intensity = 0.40)
  r, g, b = image.cast("float").bandsplit
  luma = r * 0.2126 + g * 0.7152 + b * 0.0722
  noise = Vips::Image.gaussnoise(image.width, image.height, sigma: 18 * intensity)
  cr_n = (r - luma) + noise
  cg_n = (g - luma) + noise * 0.6
  cb_n = (b - luma) + noise
  safe_cast(Vips::Image.bandjoin([luma + cr_n, luma + cg_n, luma + cb_n]))
rescue StandardError => e
  $logger.error "hi8_chroma_noise: #{e.message}"; image
end

# Selenium toning: silver areas in shadow zones chemically convert to selenium
# compounds — blue-violet shift in the deepest densities, neutral in highlights.
def selenium_tone(image, intensity = 0.45)
  img_f = image.cast("float") / 255.0
  luma = img_f.colourspace("b-w").cast("float") / 255.0
  shad_w = clamp01(luma.linear([-1], [1])**1.5) * (intensity * 0.65)
  r, g, b = img_f.bandsplit
  result = Vips::Image.bandjoin([clamp01(r + shad_w * 0.12), g, clamp01(b + shad_w * 0.28)])
  safe_cast(result * 255.0)
rescue StandardError => e
  $logger.error "selenium_tone: #{e.message}"; image
end

# Per-stock dye fading. Each emulsion has a characteristic failure mode over decades:
# Kodachrome: greens hold, reds drift to orange, shadows warm. Ektachrome: cyan fades,
# image shifts magenta-red. Velvia: magenta dye weakens. C-41: yellow cast + desaturation.
def dye_fade(image, stock = :kodak_portra, age = 0.50)
  img_f = image.cast("float") / 255.0
  r, g, b = img_f.bandsplit
  faded = case stock
          when :kodachrome
            Vips::Image.bandjoin([r.linear([1.0], [age * 0.08]), g,
                                  b.linear([1.0 - age * 0.16], [age * 0.05])])
          when :ektachrome_100
            Vips::Image.bandjoin([r.linear([1.0 + age * 0.13], [0]),
                                  g.linear([1.0 + age * 0.04], [0]), b])
          when :fuji_velvia
            Vips::Image.bandjoin([r, g.linear([1.0], [age * 0.05]),
                                  b.linear([1.0 - age * 0.08], [age * 0.03])])
          else
            Vips::Image.bandjoin([r.linear([1.0], [age * 0.06]),
                                  g.linear([1.0], [age * 0.04]),
                                  b.linear([1.0 - age * 0.10], [age * 0.02])])
          end
  gray = img_f.colourspace("b-w").colourspace("srgb").cast("float")
  result = clamp01(faded) * (1.0 - age * 0.18) + gray * (age * 0.18)
  safe_cast(clamp01(result) * 255.0)
rescue StandardError => e
  $logger.error "dye_fade: #{e.message}"; image
end

# Darkroom print tone compression. Optical enlarger prints cannot reproduce the full
# DR of a negative. Highlights block at paper Dmax; shadows print lighter than film.
# Slight gamma lift + shadow floor raise compress the tonal scale to print-medium range.
def darkroom_print(image, intensity = 0.50)
  img_f = image.cast("float") / 255.0
  lifted = img_f**(1.0 + (intensity * 0.28))
  floored = clamp01(lifted.linear([1.0], [intensity * 0.018]))
  safe_cast(floored * 255.0)
rescue StandardError => e
  $logger.error "darkroom_print: #{e.message}"; image
end

# Per-stock film base density tint. Applies the FILM_BASE color at low opacity
# so shadow areas pick up more tint than highlights — physically correct since
# tint is always present and highlights burn through it.
def film_base_density(image, stock = :kodak_portra, opacity = 0.06)
  tint = FILM_BASE[stock] || [255, 255, 255]
  dual_base_density(image, tint, opacity)
rescue StandardError => e
  $logger.error "film_base_density: #{e.message}"; image
end

# C-41 integral orange mask. Colored couplers in the negative create a
# characteristic orange base density that raises shadows toward orange-amber.
# Reversal and B&W stocks have no mask — only applied to C41_STOCKS.
def orange_mask(image, stock = :kodak_portra, intensity = 1.0)
  return image unless C41_STOCKS.include?(stock)
  mask = case stock
         when :cinestill_800t, :kodak_vision3_500t then 0.09
         when :kodak_vision3, :kodak_vision3_50d then 0.08
         else 0.07
         end * intensity
  img_f = image.cast("float") / 255.0
  shadow_w = image.colourspace("b-w").cast("float") / 255.0
  shadow_w = shadow_w.linear(-1, 1)
  r, g, b = img_f.bandsplit
  result = Vips::Image.bandjoin([
    clamp01(r + shadow_w * mask * 0.55),
    clamp01(g + shadow_w * mask * 0.18),
    clamp01(b - shadow_w * mask * 0.35),
  ])
  safe_cast(result * 255.0)
rescue StandardError => e
  $logger.error "orange_mask: #{e.message}"; image
end

# Print film projection. Applies a print stock's H&D curve, warmth, cool-shadow
# grading, and fine grain as a final projection stage — analogous to printing
# from a negative onto Kodak 2383 (or 2302 for B&W).
def print_film(image, stock = :kodak_2383, intensity = 0.70)
  pdata = PRINT_STOCKS[stock]
  return image unless pdata
  hd = pdata[:hd]
  bands = %i[r g b].map { |c| Vips::Image.new_from_array([HD.channel_curve(hd[c])]) }
  lut = Vips::Image.bandjoin(bands).cast("uchar")
  # maplut hands back the LUT's interpretation, which is :matrix, so the
  # colourspace("b-w") below was a no-op returning three bands: hi_mask became
  # three bands, the bandjoin made a nine-band image, and `add` raised
  # "not one band or 9 bands" straight into the rescue. cinematic, blockbuster
  # and cinema_scan have therefore never had a print stage at all. Restoring
  # the interpretation is metadata only — the pixels are identical.
  developed = image.maplut(lut).copy(interpretation: image.interpretation)
  img_f = developed.cast("float") / 255.0
  luma = developed.colourspace("b-w").cast("float") / 255.0
  if pdata[:warmth]
    img_f = print_warmth(img_f, luma, pdata)
  end
  if pdata[:grain].to_i > 0
    amp = pdata[:grain] * 0.25 / 255.0
    noise = Vips::Image.gaussnoise(image.width, image.height, sigma: pdata[:grain].to_f * 0.3, mean: 0.0)
    img_f = clamp01(img_f + rgb_bands(noise).cast("float") * amp)
  end
  safe_cast(image * (1.0 - intensity) + safe_cast(img_f * 255.0) * intensity)
rescue StandardError => e
  $logger.error "print_film: #{e.message}"; image
end

def print_warmth(img_f, luma, pdata)
  hi_mask = luma ** 2.8
  sh_mask = luma.linear(-1, 1) ** 2.8
  r, g, b = img_f.bandsplit
  Vips::Image.bandjoin([
    clamp01(r + hi_mask * pdata[:warmth] * 0.8),
    clamp01(g + hi_mask * pdata[:warmth] * 0.15),
    clamp01(b - hi_mask * pdata[:warmth] * 0.35 + sh_mask * (pdata[:cool_shadow] || 0)),
  ])
end

def paper_texture(image, intensity = 0.35)
  w, h = image.width, image.height
  base = Vips::Image.perlin(w, h, cell_size: 12).linear([intensity * 0.018], [1.0])
  fiber = Vips::Image.perlin(w, h, cell_size: 3).linear([intensity * 0.008], [0.0])
  texture = (base + fiber).gaussblur(0.4)
  safe_cast(image * texture.bandjoin([texture, texture]))
rescue StandardError => e
  $logger.error "paper_texture: #{e.message}"; image
end

def dodgeburn_artifacts(image, intensity = 0.40)
  w, h = image.width, image.height
  cx, cy = w / 2.0, h / 2.0
  x = Vips::Image.xyz(w, h).extract_band(0).linear([1.0], [-cx])
  y = Vips::Image.xyz(w, h).extract_band(1).linear([1.0], [-cy])
  r = (((x * x) + (y * y))**0.5).linear([1.0 / [w, h].max], [0.0])
  dodge = r.linear([-intensity * 0.18], [1.0 + intensity * 0.06])
  mask = dodge.bandjoin([dodge, dodge])
  safe_cast(image * mask)
rescue StandardError => e
  $logger.error "dodgeburn_artifacts: #{e.message}"; image
end

def fixing_bath_fog(image, intensity = 0.30)
  floor = intensity * 0.04
  cast = [1.0 + intensity * 0.012, 1.0 + intensity * 0.006, 1.0]
  lifted = image.linear([(1.0 - floor)], [floor])
  safe_cast(lifted.linear(cast, [0.0, 0.0, 0.0]))
rescue StandardError => e
  $logger.error "fixing_bath_fog: #{e.message}"; image
end

def reticulation(image, intensity = 0.50)
  w, h = image.width, image.height
  coarse = Vips::Image.perlin(w, h, cell_size: 28).linear([intensity * 0.06], [1.0])
  mid = Vips::Image.perlin(w, h, cell_size: 9).linear([intensity * 0.03], [0.0])
  pattern = (coarse + mid).gaussblur(0.8)
  mask = pattern.bandjoin([pattern, pattern])
  safe_cast(image * mask)
rescue StandardError => e
  $logger.error "reticulation: #{e.message}"; image
end

def expired_film(image, age = 0.60)
  fogged = image.linear([(1.0 - age * 0.12)], [age * 0.06])
  r, g, b = fogged.bandsplit
  r = r.linear([1.0 + age * 0.08], [0.0])
  g = g.linear([1.0 + age * 0.03], [0.0])
  b = b.linear([1.0 - age * 0.05], [0.0])
  combined = r.bandjoin([g, b])
  grain_intensity = 0.20 + age * 0.35
  safe_cast(grain(combined, 800, :tri_x, grain_intensity))
rescue StandardError => e
  $logger.error "expired_film: #{e.message}"; image
end

def gate_weave(image, intensity = 0.40, offsets: nil)
  w, h = image.width, image.height
  if offsets.is_a?(Hash)
    # Motion supplies a continuous, seeded offset sampled at the video's frame
    # rate. Still images keep one stable, reproducible registration error.
    dx = Float(offsets.fetch(:x, 0.0)) * intensity * w * 0.00133
    dy = Float(offsets.fetch(:y, 0.0)) * intensity * h * 0.000667
  else
    rng = postpro_rng(53)
    dx = (rng.rand - 0.5) * intensity * w * 0.004
    dy = (rng.rand - 0.5) * intensity * h * 0.002
  end
  x = Vips::Image.xyz(w, h).extract_band(0).linear([1.0], [-dx])
  y = Vips::Image.xyz(w, h).extract_band(1).linear([1.0], [-dy])
  coords = x.bandjoin(y)
  image.mapim(coords, extend: :copy)
rescue StandardError => e
  $logger.error "gate_weave: #{e.message}"; image
end

def lens_ghosting(image, intensity = 0.35)
  w, h = image.width, image.height
  luma = image.colourspace(:b_w)
  threshold = 1.0 - intensity * 0.25
  highlights = (luma > threshold).gaussblur(12 * intensity)
  ghost = highlights.gaussblur(6).linear([intensity * 0.12], [0.0])
  offset_x = (w * 0.08).to_i
  offset_y = (h * 0.06).to_i
  ghost_rgb = ghost.bandjoin([ghost, ghost])
  flipped = ghost_rgb.flip(:horizontal).flip(:vertical)
  canvas = Vips::Image.black(w, h, bands: 3).linear([1.0], [0.0])
  x0 = [[w - offset_x - flipped.width, 0].max, w - 1].min
  y0 = [[h - offset_y - flipped.height, 0].max, h - 1].min
  blended = canvas.draw_image(flipped, x0, y0)
  safe_cast(image + blended)
rescue StandardError => e
  $logger.error "lens_ghosting: #{e.message}"; image
end

def ortho_film(image, intensity = 0.80)
  r, g, b = image.bandsplit
  grey = (b.linear([0.72], [0.0]) + g.linear([0.21], [0.0]) + r.linear([0.07], [0.0]))
  grey_rgb = grey.bandjoin([grey, grey])
  blended = image.linear([(1.0 - intensity)], [0.0]) + grey_rgb.linear([intensity], [0.0])
  safe_cast(blended)
rescue StandardError => e
  $logger.error "ortho_film: #{e.message}"; image
end

def tilt_shift(image, intensity = 0.70, focus_y = 0.5)
  w, h = image.width, image.height
  y_img = Vips::Image.xyz(w, h).extract_band(1).linear([1.0 / h], [0.0])
  dist = (y_img - focus_y).abs.linear([2.0], [0.0])**1.6
  blur_radius = (intensity * 8).clamp(1, 20).to_f
  blurred = image.gaussblur(blur_radius)
  # Vips::Image#clamp takes one argument, not two; `.clamp(0, 1)` raised
  # ArgumentError and the rescue returned the untouched image. clamp01 is the
  # helper this file already has for exactly this.
  mask = clamp01(dist.linear([intensity], [0.0]))
  mask3 = mask.bandjoin([mask, mask])
  safe_cast(image * (mask3.linear([-1.0], [1.0])) + blurred * mask3)
rescue StandardError => e
  $logger.error "tilt_shift: #{e.message}"; image
end

# Adaptive contrast: histogram normalization blended at partial opacity.
# Strongest single predictor of perceived photo quality in NIMA/AVA research.
def adaptive_contrast(image, intensity = 0.70)
  normalized = image.hist_norm
  safe_cast(image * (1.0 - intensity * 0.55) + normalized * (intensity * 0.55))
rescue StandardError => e
  $logger.error "adaptive_contrast: #{e.message}"; image
end

# Every graded picture needs a black and a white. Stacked lifts (shadow_lift,
# film_base_density, faded curves) leave the darkest pixel at 15% grey and the
# frame reads as milk, whatever the stock. The anchor stretches the picture's own
# 0.5th and 99.5th luma percentiles to a printed black and white with one gain on
# all three bands, so hue holds, then bends the midtones with a gentle S-curve.
# POSTPRO_ANCHOR=0 returns the unanchored grade.
ANCHOR_BLACK = 0.03
ANCHOR_WHITE = 0.975
ANCHOR_S_CURVE = 0.30
ANCHOR_MAX_GAIN = 2.4

def anchor_tones(image)
  return image if ENV["POSTPRO_ANCHOR"] == "0"

  luma = image.bandmean.cast("uchar")
  low = luma.percent(0.5)
  high = luma.percent(99.5)
  return image if high - low < 24

  gain = [(ANCHOR_WHITE - ANCHOR_BLACK) / ((high - low) / 255.0), ANCHOR_MAX_GAIN].min
  offset = ANCHOR_BLACK - (low / 255.0 * gain)
  bands = image.bands
  stretched = (image.cast("float") / 255.0).linear([gain] * bands, [offset] * bands)
  stretched = clamp01(stretched)
  smooth = stretched * stretched * stretched.linear([-2.0] * bands, [3.0] * bands)
  bent = stretched + ((smooth - stretched) * ANCHOR_S_CURVE)
  safe_cast(bent * 255.0)
rescue StandardError => e
  $logger.error "anchor_tones: #{e.message}"
  image
end

# Filmic shoulder + toe: raised shadow floor + soft highlight rolloff.
# Models the analog curve endpoints without stock-specific emulsion data.
def film_shoulder(image, intensity = 0.75)
  toe = intensity * 0.04 * 255.0
  lifted = image.linear([1.0 - intensity * 0.04], [toe])
  highlight_roll(lifted, (220 - (intensity * 20).to_i), intensity * 0.50)
    .then { |rolled| safe_cast(rolled) }
rescue StandardError => e
  $logger.error "film_shoulder: #{e.message}"; image
end

# Clarity: medium-radius unsharp on Lab L channel only — local contrast "3D pop"
# without hue shift or color fringing.
def clarity(image, radius = 15, intensity = 0.65)
  lab = image.colourspace("lab")
  l = lab.extract_band(0)
  a_ch = lab.extract_band(1)
  b_ch = lab.extract_band(2)
  detail = l - l.gaussblur(radius)
  l_new = l + detail.linear([intensity * 0.40], [0.0])
  safe_cast(Vips::Image.bandjoin([l_new, a_ch, b_ch]).colourspace("srgb"))
rescue StandardError => e
  $logger.error "clarity: #{e.message}"; image
end

# Edge-aware noise reduction: smooth flat areas, preserve edges.
# Approximated as luminance-masked Gaussian — clean base before film grain is added.
def edge_aware_nr(image, strength = 0.60)
  blurred = image.gaussblur(1.5 + strength * 2.0)
  quick = image.gaussblur(1.5)
  # `(image - quick) + (quick - image)` is a value plus its own negation:
  # identically zero at every pixel, so the mask was always 0 and this returned
  # a plain full-frame blur — measured bit-identical to gaussblur alone. The
  # edge term wants the magnitude of the detail, which is what selective_sharpen
  # sixteen lines below was already corrected to use.
  detail = image.cast("float") - quick.cast("float")
  edge_luma = ((detail.extract_band(0) * 0.299) +
               (detail.extract_band(1) * 0.587) +
               (detail.extract_band(2) * 0.114)).abs
  mask = (edge_luma > (12.0 * (1.0 - strength * 0.5))).ifthenelse(1, 0)
  mask3 = mask.bandjoin([mask, mask])
  safe_cast(image * mask3 + blurred * mask3.linear([-1.0], [1.0]))
rescue StandardError => e
  $logger.error "edge_aware_nr: #{e.message}"; image
end

# Selective sharpening: high-pass at σ=1.2, applied only at high-edge regions.
# Lifts perceived acuity at detail without amplifying noise in smooth areas.
def selective_sharpen(image, intensity = 0.70)
  blurred = image.cast("float").gaussblur(1.2)
  detail = image.cast("float") - blurred
  # edge_diff was `detail + (blurred - image)`, which is (image - blurred) plus
  # its own negation: identically zero, at every pixel, for every image. The
  # mask was therefore always 0, mask3 always 0, and the return value always
  # `image + detail * 0`. Selective sharpening has never sharpened anything --
  # including in quality_uplift, the preset that exists to sharpen.
  #
  # What the mask wants is where detail is LARGE, which is its magnitude.
  edge_luma = ((detail.extract_band(0) * 0.299) +
               (detail.extract_band(1) * 0.587) +
               (detail.extract_band(2) * 0.114)).abs
  mask = (edge_luma > 8).ifthenelse(1, 0)
  mask3 = mask.bandjoin([mask, mask])
  safe_cast(image + detail * mask3 * (intensity * 0.55))
rescue StandardError => e
  $logger.error "selective_sharpen: #{e.message}"; image
end

# Complementary grading as a colourist does it: shadows toward teal, highlights
# toward warm, each by a luminance key, with skin held back by a hue key so
# faces stay faces. It used to apply flat gains to every pixel (red x1.25 + 8,
# blue x1.35), which is a colour cast rather than a grade, and it was the effect
# most associated with destroyed takes (96% against 58% without it, 2026-10-27).
TEAL_SHIFT = [-0.05, 0.015, 0.06].freeze
ORANGE_SHIFT = [0.06, 0.02, -0.05].freeze
TEAL_ORANGE_SKIN_HOLD = 0.85

def teal_orange(image, intensity = 1.0)
  colour = image.cast("float") / 255.0
  luma = clamp01(image.colourspace("b-w").cast("float") / 255.0)
  free = skin_key(image).gaussblur(2).linear(-TEAL_ORANGE_SKIN_HOLD, 1.0) * intensity
  shadows = (luma.linear(-1, 1)**2) * free
  highlights = (luma**2) * free
  shifted = colour.bandsplit.each_with_index.map do |channel, i|
    channel + shadows * TEAL_SHIFT[i] + highlights * ORANGE_SHIFT[i]
  end
  safe_cast(clamp01(Vips::Image.bandjoin(shifted)) * 255.0)
rescue StandardError => e
  $logger.error "teal_orange: #{e.message}"; image
end

# A diffusion filter (a Pro-Mist): glass in front of the lens scatters a share
# of every point's light into a wide kernel. It conserves energy, so it is a mix
# in linear light, (1 - p) * E + p * (K * E), with no threshold: highlights glow
# because they have the most light to spread, shadows lift a little from their
# neighbours, and the frame's total light is unchanged. K is a core, a halo and a
# long bloom, after spektrafilm's Pro-Mist family (weights 0.28, 0.42, 0.30), and
# p rises with strength as theirs does, about 0.35 at full. It used to double the
# whole frame and add its blur back, adding light that was never there, so every
# pixel glowed and the picture went milky.
BLOOM_KERNEL = [[1.0 / 400, 0.28], [1.0 / 60, 0.42], [1.0 / 15, 0.30]].freeze
BLOOM_MIX = 0.35

def bloom_pro(image, intensity = 1.0)
  linear = image.colourspace("scrgb")
  spread = BLOOM_KERNEL.map { |reach, weight| linear.gaussblur([image.width * reach, 0.5].max) * weight }.reduce(:+)
  mix = (BLOOM_MIX * intensity).clamp(0.0, 0.9)
  safe_cast(clamp01(linear * (1.0 - mix) + spread * mix).colourspace("srgb"))
rescue StandardError => e
  $logger.error "bloom_pro: #{e.message}"; image
end

# Halation in linear (exposure) space. Bright light penetrates the emulsion,
# reflects off the substrate's antihalation backing imperfectly, and re-exposes
# nearby grains. Red wavelengths penetrate deepest, so the rebound glow is
# red-orange — never neutral. Default tint matches Vision3-style stocks; Velvia
# antihalation is near-perfect (drop intensity), Tri-X has none (boost it).
# Pipeline: linearize → soft-threshold highlights at L≈0.7 → wide gaussian on
# the mono source map → tint asymmetrically (R>G>>B) → add back → re-encode.
# Physics-calibrated: fraction of incident energy reflected per dye layer depth.
# Red penetrates deepest (0.92), green mid-layer (0.15), blue nearest surface (0.04).
HALATION_TINT_VISION3 = [0.92, 0.15, 0.04].freeze
HALATION_TINT_PORTRA = [0.88, 0.12, 0.04].freeze
HALATION_TINT_TRI_X = [0.45, 0.45, 0.45].freeze
HALATION_THRESHOLD = 0.7
# Halation is an annulus. Light that gets through the emulsion reflects off the
# rear face of the base by total internal reflection and re-enters the emulsion
# a base-thickness away, so it re-exposes a ring around the highlight — not a
# halo centred on it. This summed a narrow and a wide Gaussian, which puts the
# most returned light exactly where the highlight already is, the one place it
# cannot land. A difference of Gaussians is the ring; the narrow lobe stays on
# as the scatter that never left the emulsion.
HALATION_SCATTER = 0.25
# A difference of Gaussians keeps a fraction of the energy the sum carried, so
# the strength has to come back somewhere. Measured on a probe carrying a blown
# specular, the summed form peaked at 5 levels on the highlight's own edge and
# this peaks at 7 a little outside it, which is the move that was wanted.
HALATION_GAIN = 2.6

# Halation: resolution-aware σ ≈ width/45 (≈43px at 2K, calibrated from agx
# emulsion measurements). Luma-based bright mask rather than red-only, so
# over-exposed highlights on any channel trigger the halo. Per-channel blur
# radii R>G>>B model wavelength-dependent penetration depth in the emulsion
# stack. Output clamp prevents HDR overshoot from adding solarization.
# This gates on luma > HALATION_THRESHOLD (0.7) in LINEAR scRGB, where 8-bit
# white is 1.0, so it fires on any real highlight. It belongs before
# film_curve, because it is exposure: light returning into the emulsion before
# anything is developed. Run after the curve, which compresses hard, nothing is
# left above the threshold and the step changes nothing while the log reports
# it ran (found with POSTPRO_EXPLAIN=1). Every preset now orders it first.
# The returned light, as a ring of radius sigma plus the scatter that stayed.
def halation_ring(bright, sigma)
  core = bright.gaussblur([sigma * 0.55, 0.3].max)
  ring = bright.gaussblur(sigma * 1.6) - core
  (ring > 0).ifthenelse(ring, 0) + core * HALATION_SCATTER
end

def halation(image, intensity = 1.0, tint: HALATION_TINT_VISION3)
  sigma_r = [image.width / 45.0, 6.0].max.clamp(6.0, 120.0)
  sigma_g = sigma_r * 0.55
  sigma_b = sigma_r * 0.25
  linear = image.colourspace("scrgb")
  r, g, b = linear.bandsplit
  luma = r * 0.2126 + g * 0.7152 + b * 0.0722
  excess = luma.linear([1], [-HALATION_THRESHOLD])
  bright = (excess > 0).ifthenelse(excess, 0) ** 2
  halo = Vips::Image.bandjoin([sigma_r, sigma_g, sigma_b].each_with_index.map do |sigma, band|
    halation_ring(bright, sigma) * (tint[band] * intensity * HALATION_GAIN)
  end)
  safe_cast(clamp01(linear + halo).colourspace("srgb"))
end

# The operator supplies a region, not an inferred face or a random mask.
def local_print_region(region)
  keys = %w[x y radius_x radius_y stops]
  unless region.is_a?(Hash) && region.keys.all? { |key| key.is_a?(String) } && region.keys.sort == keys.sort
    raise ArgumentError, "local dodge/burn requires x, y, radius_x, radius_y and stops"
  end

  values = keys.map { |key| Float(region.fetch(key)) }
  cx, cy, rx, ry, stops = values
  unless values.all?(&:finite?) && [cx, cy].all? { |v| v.between?(0, 1) } &&
         [rx, ry].all? { |v| v.positive? && v <= 1 } && stops.between?(-4, 4)
    raise ArgumentError, "invalid local dodge/burn region or exposure"
  end

  values
end

# Positive stops lighten; negative stops darken. Smooth compact support
# leaves pixels outside the selected ellipse unchanged.
def local_dodge_burn(image, region)
  cx, cy, rx, ry, stops = local_print_region(region)
  return image if stops.zero?

  source = rgb_bands(image)
  x, y = Vips::Image.xyz(source.width, source.height).cast(:float).bandsplit
  dx = (x / [source.width - 1, 1].max - cx) / rx
  dy = (y / [source.height - 1, 1].max - cy) / ry
  inside = (dx * dx + dy * dy) * -1 + 1
  edge = (inside > 0).ifthenelse(inside, 0)
  weight = edge * edge * (edge * -2 + 3)
  gain = weight * ((2.0**stops) - 1) + 1
  linear = source.colourspace("scrgb") * gain.bandjoin([gain, gain])
  graded = clamp01(linear).colourspace("srgb").cast(source.format)
  (weight > 0).ifthenelse(graded, source)
end

# Relighting, which is the one thing a grade can do to light and the one thing
# this file could not do.
#
# A photograph fails on four layers — geometry, light, expression and optics —
# and light is PARTLY fixable: gradeable as tonality, and a grade
# cannot move a shadow to the other side of a nose. Both halves are true, and
# the gradeable half has a standard method nobody here had written.
#
# Split the picture into illumination and reflectance — a heavy blur of the
# luminance is the light, and what is left over is the surface — then put the
# light back differently and leave the surface alone. Because the correction
# rides as a RATIO on all three channels, texture, grain and hue survive it
# exactly; only the modelling moves. That is a power window, done by arithmetic
# rather than by hand, and it is why relighting belongs in a grade at all.
#
# `shape` above 1 deepens the modelling the light already made, which is depth
# without a single new pixel of contrast. `azimuth` swings the key around the
# frame. The ratio is bounded because an unbounded division by a blurred
# luminance will find a black background and multiply it by four hundred.
RELIGHT_SCALE = 12.0
# A blur whose sigma is a fraction of the frame is a blur nobody can afford at
# full resolution: sigma 227 on a 2720 px contact sheet took 65 seconds and
# killed a batch part way through. The field it produces is low-frequency by
# definition, so it is built on a small copy and resized back, which costs
# nothing the field had — this is the one place in the file where working at a
# lower resolution is not an approximation.
LOW_FREQUENCY_TILE = 256.0
RELIGHT_FLOOR = 0.004
RELIGHT_RATIO_CEILING = 3.0
RELIGHT_KEY_MIX = 0.65

def relight(image, intensity = 0.5, azimuth: 135.0, shape: 1.25, throw: 0.8, depth: nil)
  linear = image.colourspace("scrgb")
  r, g, b = linear.bandsplit
  light = low_frequency_field(r * 0.2126 + g * 0.7152 + b * 0.0722,
                             [image.width / RELIGHT_SCALE, 4.0].max)
  held = (light > RELIGHT_FLOOR).ifthenelse(light, RELIGHT_FLOOR)
  mean = [held.avg, RELIGHT_FLOOR].max
  # The light it already had, with its own falloff deepened.
  deepened = (held.linear([1.0 / mean], [0])**shape).linear([mean], [0])
  # And that light swung toward a new key, renormalised so the exposure holds.
  # With a measured depth map, the key also lands the way a real key does:
  # nearer the viewer collects more of it, far loses its share — the geometric
  # ramp alone would throw light across a wall the map knows is metres back.
  ramp = relight_key(held, azimuth, throw)
  ramp = ramp * proximity_bias(depth) if depth
  keyed = deepened * ramp
  keyed = keyed.linear([mean / [keyed.avg, RELIGHT_FLOOR].max], [0])
  mix = intensity * RELIGHT_KEY_MIX
  ratio = ((held.linear([1.0 - mix], [0]) + keyed.linear([mix], [0])) / held)
  bounded = (ratio < RELIGHT_RATIO_CEILING).ifthenelse(ratio, RELIGHT_RATIO_CEILING)
  safe_cast((linear * bounded.bandjoin([bounded, bounded])).colourspace("srgb"))
rescue StandardError => e
  $logger.error "relight: #{e.message}"
  image
end

# The near map rides as a multiplier on the key: a 1.0 keeps the full throw,
# the far wall holds 0.4 of it, and the curve is a straight blend because the
# physical falloff it stands in for is already in `throw`.
def proximity_bias(near)
  (near * 0.6).clamp01.linear(1.0, 0.4)
end

# A heavy blur, done where it is cheap.
def low_frequency_field(luma, sigma)
  shrink = luma.width / LOW_FREQUENCY_TILE
  return luma.gaussblur(sigma) if shrink <= 1.5

  small = luma.resize(1.0 / shrink)
  blurred = small.gaussblur([sigma / shrink, 0.6].max)
  grown = blurred.resize(luma.width.to_f / blurred.width,
                         vscale: luma.height.to_f / blurred.height)
  grown.embed(0, 0, luma.width, luma.height, extend: :copy)
end

# A normalised ramp across the frame, so the key falls off away from where it
# is thrown from. It multiplies the existing light rather than replacing it: a
# dark background stays dark, which is the difference between relighting a
# photograph and painting over one.
def relight_key(light, azimuth, throw)
  radians = azimuth * Math::PI / 180.0
  grid = Vips::Image.xyz(light.width, light.height)
  across = grid.extract_band(0).linear([1.0 / light.width], [-0.5]) * Math.cos(radians)
  down = grid.extract_band(1).linear([1.0 / light.height], [-0.5]) * Math.sin(radians)
  ramp = (across + down).linear([throw], [1.0])
  (ramp > 0.05).ifthenelse(ramp, 0.05)
end

# Depth, by the oldest cue in painting.
#
# Distance costs contrast, costs saturation and cools, because what is between
# you and the far thing is air full of scattered skylight. Every other depth
# cue in this file is optical — defocus, vignette, tilt — and optics is where
# the amateur version lives, because a blurred background reads as a filter
# while haze reads as a room.
#
# What is near is what is sharp, so local high-frequency energy stands in for
# proximity. It is a proxy and it is named as one: it will read a sharp cloud
# as near. On a portrait, which is what this is for, it reads the face.
AERIAL_HAZE = [0.74, 0.83, 1.00].freeze
AERIAL_DEPTH_CAP = 0.45
# The mask has to be selective or the effect is global haze wearing a depth
# cue as a name. Straight off the acutance it covers half the frame at a mean
# of 0.57; cubed it sits at 0.32 and lives where the detail is not. Measured
# over the sharpest fifth of a portrait it reads 0.00 either way, so the face
# was never at risk — what the curve buys is the middle distance.
AERIAL_FALLOFF = 3.0

# Aerial depth, and with a depth map, the same without the proxy.
#
# The acutance stand-in is only used when the neural map is absent: Postpro::Depth
# returns a measured `near` map for the frame, 1.0 at the viewer's side of the
# plane, and far is simply the rest of its span.
def aerial_depth(image, intensity = 0.5, depth: nil)
  linear = image.colourspace("scrgb")
  r, g, b = linear.bandsplit
  if depth
    far = clamp01(depth.linear([-1.0], [1.0]))**AERIAL_FALLOFF
  else
    luma = r * 0.2126 + g * 0.7152 + b * 0.0722
    acutance = low_frequency_field((luma - luma.gaussblur(2.0)).abs, [image.width / 40.0, 3.0].max)
    scale = [acutance.avg * 2.0, 1e-5].max
    far = clamp01(acutance.linear([-1.0 / scale], [1.0]))**AERIAL_FALLOFF
  end
  fade = far.linear([intensity * AERIAL_DEPTH_CAP], [0])
  level = [luma.avg, 0.02].max
  haze = Vips::Image.bandjoin(AERIAL_HAZE.map { |channel| fade.linear([0], [channel * level]) })
  keep = fade.linear([-1], [1])
  safe_cast((linear * keep.bandjoin([keep, keep]) + haze * fade.bandjoin([fade, fade]))
              .colourspace("srgb"))
rescue StandardError => e
  $logger.error "aerial_depth: #{e.message}"
  image
end

def base_tint(image, color = [252, 248, 240], intensity = 0.08)
  overlay = Vips::Image.black(image.width, image.height, bands: 3) + color
  overlay_norm = overlay.cast("float") / 255.0
  image_norm = image.cast("float") / 255.0

  inv_image = image_norm.linear(-1, 1)
  inv_overlay = overlay_norm.linear(-1, 1)
  multiply = image_norm * overlay_norm * 2
  screen = (inv_image * inv_overlay).linear(-2, 1)
  result = (overlay_norm < 0.5).ifthenelse(multiply, screen)

  blended = result * 255
  safe_cast(image * (1 - intensity) + blended * intensity)
end

def vintage_lens(image, type = "zeiss", intensity = 0.7)
  spec = LENSES[type.to_sym] || LENSES[:zeiss]
  processed = image
  processed = micro_contrast(processed, 4, spec[:micro_contrast] * intensity) if spec[:micro_contrast]
  if spec[:glow]
    glow = image.gaussblur(20) * (spec[:glow] * intensity)
    processed = safe_cast(processed + glow)
  end
  if spec[:chroma]
    shift = [(spec[:chroma] * intensity * 6).round, 1].max
    r, g, b = processed.bandsplit
    r = r.embed(shift, 0, processed.width, processed.height)
    b = b.embed(-shift, 0, processed.width, processed.height)
    processed = safe_cast(Vips::Image.bandjoin([r, g, b]))
  end
  processed = warmth(processed, spec[:warmth] * intensity) if spec[:warmth]
  # LENSES has carried a flare: figure on zeiss and anamorphic since it was
  # written and nothing read it, so a "flare" number described a veiling glare
  # that no render contained. Uncoated and early-coated glass scatters light
  # into the shadows; bloom_pro is the veiling this file already has.
  processed = bloom_pro(processed, spec[:flare] * intensity) if spec[:flare]
  processed
rescue StandardError => e
  $logger.error "vintage_lens failed: #{e.message}"
  image
end

def desaturate(image, amount = 0.5)
  gray = image.colourspace("grey16").colourspace("srgb")
  safe_cast(image * (1.0 - amount) + gray * amount)
rescue StandardError => e
  $logger.error "desaturate failed: #{e.message}"
  image
end

# Gentle warm color push: R+, G mild+, B-. Stays subtle — use amount ≤ 0.3.
def warmth(image, amount = 0.2)
  image.linear(
    [1.0 + 0.30 * amount, 1.0 + 0.08 * amount, 1.0 - 0.18 * amount],
    [0, 0, 0],
  ).then { |r| safe_cast(r) }
rescue StandardError => e
  $logger.error "warmth failed: #{e.message}"
  image
end

# Desaturated green push for horror / cold clinical grades.
def green_push(image, amount = 0.15)
  image.linear(
    [1.0 - amount * 0.50, 1.0 + amount, 1.0 - amount * 0.30],
    [0, 0, 0],
  ).then { |r| safe_cast(r) }
rescue StandardError => e
  $logger.error "green_push failed: #{e.message}"
  image
end
