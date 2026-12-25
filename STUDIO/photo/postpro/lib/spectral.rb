# frozen_string_literal: true

# Spectral chromatic adaptation. Black-body physics, not ad-hoc R/G/B
# multipliers. Each pixel's RGB is upsampled to a 31-sample spectrum via a
# Gaussian basis calibrated so that under D65 the round-trip is identity;
# then reweighted by I_target/I_source (Planck's law); then re-integrated
# against CIE 1931 2° CMFs and projected to sRGB. All steps are linear, so
# they collapse to a single 3×3 matrix at runtime — applied via recomb in
# linear scrgb space.
module Spectral
  WAVELENGTHS = (400..700).step(10).to_a.freeze
  DELTA = 10.0

  CMF_X = [0.0143, 0.0435, 0.1344, 0.2839, 0.3483, 0.3362, 0.2908, 0.1954,
           0.0956, 0.0320, 0.0049, 0.0093, 0.0633, 0.1655, 0.2904, 0.4334,
           0.5945, 0.7621, 0.9163, 1.0263, 1.0622, 1.0026, 0.8544, 0.6424,
           0.4479, 0.2835, 0.1649, 0.0874, 0.0468, 0.0227, 0.0114].freeze
  CMF_Y = [0.0004, 0.0012, 0.0040, 0.0116, 0.0230, 0.0380, 0.0600, 0.0910,
           0.1390, 0.2080, 0.3230, 0.5030, 0.7100, 0.8620, 0.9540, 0.9950,
           0.9950, 0.9520, 0.8700, 0.7570, 0.6310, 0.5030, 0.3810, 0.2650,
           0.1750, 0.1070, 0.0610, 0.0320, 0.0170, 0.0082, 0.0041].freeze
  CMF_Z = [0.0679, 0.2074, 0.6456, 1.3856, 1.7471, 1.7721, 1.6692, 1.2876,
           0.8130, 0.4652, 0.2720, 0.1582, 0.0782, 0.0422, 0.0203, 0.0087,
           0.0039, 0.0021, 0.0017, 0.0011, 0.0008, 0.0003, 0.0002, 0.0000,
           0.0000, 0.0000, 0.0000, 0.0000, 0.0000, 0.0000, 0.0000].freeze

  XYZ_TO_SRGB = [[ 3.2406, -1.5372, -0.4986],
                 [-0.9689, 1.8758, 0.0415],
                 [ 0.0557, -0.2040, 1.0570]].freeze

  PLANCK_C1 = 2 * 6.62607015e-34 * (2.99792458e8)**2
  PLANCK_C2 = 6.62607015e-34 * 2.99792458e8 / 1.380649e-23
  D65_KELVIN = 6504.0
  PRIMARY_CENTERS = [611.0, 549.0, 464.0].freeze
  PRIMARY_SIGMA = 30.0
  # A module ivar rather than a constant, for the reason spelled out over
  # HD.cache above: calibrated_basis memoises into it, and an autofix that
  # freezes every constant took this file out twice.
  def self.cache = (@cache ||= {})

  module_function

  def planckian(kelvin)
    WAVELENGTHS.map do |nm|
      l = nm * 1e-9
      PLANCK_C1 / (l**5 * (Math.exp(PLANCK_C2 / (l * kelvin)) - 1))
    end
  end

  def normalize_to_y1(spd)
    y = spd.zip(CMF_Y).sum { |s, c| s * c } * DELTA
    spd.map { |v| v / y }
  end

  def gaussian_basis
    PRIMARY_CENTERS.map do |c|
      WAVELENGTHS.map { |λ| Math.exp(-(λ - c)**2 / (2 * PRIMARY_SIGMA**2)) }
    end
  end

  def spd_to_xyz(spd, illuminant)
    weighted = spd.each_with_index.map { |s, i| s * illuminant[i] }
    [CMF_X, CMF_Y, CMF_Z].map { |cmf| weighted.zip(cmf).sum { |w, c| w * c } * DELTA }
  end

  def matvec3(m, v)
    (0..2).map { |i| (0..2).sum { |j| m[i][j] * v[j] } }
  end

  def inv3(m)
    a, b, c = m[0]; d, e, f = m[1]; g, h, i = m[2]
    det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
    raise "singular" if det.abs < 1e-12
    inv = 1.0 / det
    [[(e * i - f * h) * inv, (c * h - b * i) * inv, (b * f - c * e) * inv],
     [(f * g - d * i) * inv, (a * i - c * g) * inv, (c * d - a * f) * inv],
     [(d * h - e * g) * inv, (b * g - a * h) * inv, (a * e - b * d) * inv]]
  end

  def calibrated_basis
    cache[:basis] ||= begin
      raw = gaussian_basis
      d65 = normalize_to_y1(planckian(D65_KELVIN))
      cols = raw.map { |b| matvec3(XYZ_TO_SRGB, spd_to_xyz(b, d65)) }
      m = [[cols[0][0], cols[1][0], cols[2][0]],
           [cols[0][1], cols[1][1], cols[2][1]],
           [cols[0][2], cols[1][2], cols[2][2]]]
      m_inv = inv3(m)
      (0..2).map do |j|
        WAVELENGTHS.each_index.map do |λi|
          (0..2).sum { |k| m_inv[k][j] * raw[k][λi] }
        end
      end
    end
  end

  def integration_matrix(illuminant)
    basis = calibrated_basis
    (0..2).map do |i|
      (0..2).map do |j|
        WAVELENGTHS.each_index.sum do |λi|
          xyz_dot = XYZ_TO_SRGB[i][0] * CMF_X[λi] +
                    XYZ_TO_SRGB[i][1] * CMF_Y[λi] +
                    XYZ_TO_SRGB[i][2] * CMF_Z[λi]
          basis[j][λi] * illuminant[λi] * xyz_dot * DELTA
        end
      end
    end
  end

  def matmul3(a, b)
    (0..2).map { |i| (0..2).map { |j| (0..2).sum { |k| a[i][k] * b[k][j] } } }
  end

  def adaptation_matrix(source_kelvin, target_kelvin)
    src = normalize_to_y1(planckian(source_kelvin))
    tgt = normalize_to_y1(planckian(target_kelvin))
    matmul3(integration_matrix(tgt), inv3(integration_matrix(src)))
  end
end

def spectral_temp(image, source_kelvin: 5500, target_kelvin: 6504, intensity: 1.0)
  matrix = Spectral.adaptation_matrix(source_kelvin, target_kelvin)
  linear = image.colourspace("scrgb")
  graded = linear.recomb(matrix)
  blended = linear * (1.0 - intensity) + graded * intensity
  safe_cast(blended.colourspace("srgb"))
end

def color_temp(image, kelvin, intensity = 1.0)
  factor = kelvin / 5500.0
  r_mult, g_mult, b_mult = if factor < 1.0
                             [1.0, factor**0.5, factor**2]
                           else
                             [factor**-0.3, 1.0, 1.0 + (factor - 1.0) * 0.5]
                           end
  safe_cast(image.linear([
    1.0 + (r_mult - 1.0) * intensity,
    1.0 + (g_mult - 1.0) * intensity,
    1.0 + (b_mult - 1.0) * intensity,
  ], [0, 0, 0]))
end

# Keep skin inside the saturation range skin actually occupies.
#
# The previous body ended `image * inv_protection + image * protection_rgb`,
# where inv_protection is 1 - protection. That is image * (1 - p) + image * p,
# which is image, for every pixel and every intensity -- an algebraic identity
# dressed as a blend. It computed a hue mask, a saturation mask, a protection
# weight and a complement, and then returned its own argument. Everything
# downstream that leans on it inherited the nothing: the portrait preset lists
# skin_protect as a step, and teal_orange opens by calling it before pushing
# oranges into exactly the pixels it was meant to hold back.
#
# A "protect" pass that has one image to work with can only do one useful
# thing: stop skin from going anywhere the grade after it would take it. Real
# skin sits under roughly half saturation in HSV regardless of tone; capping it
# there, and only inside the skin hue band, leaves everything else free while
# taking the headroom out of the faces.
SKIN_SAT_CEILING = 128.0

# Where skin is, 0 to 1: the CIELAB hue band skin occupies (20 to 75 degrees;
# most skin sits under 55), at the chroma and lightness skin has. The HSV band
# this file used before, 36 to 90 degrees, was yellow and missed most faces.
# Shared by skin_protect, teal_orange and the take check's skin budget.
def skin_key(image)
  lightness, chroma, hue = rgb_bands(image).cast("float").copy(interpretation: :srgb).colourspace(:lch).bandsplit
  skin_tones(lightness, chroma, hue).cast("float") / 255.0
end

def skin_protect(image, intensity = 1.0)
  h, s, v = image.colourspace("hsv").bandsplit
  skin = skin_key(image) * intensity.clamp(0.0, 1.0)

  s_f = s.cast("float")
  capped = (s_f > SKIN_SAT_CEILING).ifthenelse(SKIN_SAT_CEILING, s_f)
  s_out = (s_f * skin.linear([-1.0], [1.0])) + (capped * skin)

  toned = h.bandjoin([s_out.cast("uchar"), v]).copy(interpretation: :hsv)
  safe_cast(toned.colourspace("srgb"))
rescue StandardError => e
  $logger.error "skin_protect: #{e.message}"
  image
end

def film_curve(image, stock = :kodak_portra, intensity = 1.0)
  data = STOCKS[stock] || STOCKS[:kodak_portra]
  image = panchromatic(image) if MONOCHROME_STOCKS.include?(stock)
  developed = HD.apply(image, data)
  safe_cast(image * (1 - intensity) + developed * intensity)
end

# The other half of a film stock, and until now the half nobody used.
#
# Every STOCKS entry carries a 3x3 matrix -- the table's own header calls it
# "3x3 colour matrix" in its first line. Before this effect existed, nine then-
# defined stock matrices had no readers, so film_curve applied the H&D curves
# alone: stocks differed in contrast and density and barely in hue.
#
# Deliberately NOT folded into film_curve: that would repaint all 73 presets
# that call it in one move. It is its own step, added to the presets
# whose entire point is colour separation, and available to any recipe.
def stock_matrix(image, stock = :kodak_portra, intensity = 1.0)
  flat = (STOCKS[stock] || STOCKS[:kodak_portra])[:matrix]
  return image unless flat.is_a?(Array) && flat.length == 9

  # Rows normalised to sum to 1 so the matrix maps white to white.
  #
  # A 3x3 whose rows do not sum to 1 moves neutrals, and seven of the fourteen
  # here do: Velvia's green row sums to 1.08, an eight percent green lift on
  # every grey in the frame. That is a white-balance shift wearing a saturation
  # matrix's clothes, and it would be applied on top of the cast the H&D curves
  # already carry -- the STOCKS header says in as many words that the per-channel
  # curve offsets are what "create stock colour cast". Two jobs, two mechanisms;
  # the matrix's job is dye crosstalk, which is what is left once the row sums
  # are taken out of it.
  #
  # Normalised here rather than in the table so the authored numbers stay as
  # written and no future entry can reintroduce the shift by being typed.
  rows = flat.each_slice(3).map do |row|
    sum = row.sum
    sum.abs < 1e-6 ? row : row.map { |v| v / sum }
  end
  linear = image.colourspace("scrgb")
  graded = linear.recomb(rows)
  safe_cast((linear * (1.0 - intensity) + graded * intensity).colourspace("srgb"))
rescue StandardError => e
  $logger.error "stock_matrix: #{e.message}"
  image
end

def highlight_roll(image, threshold = 200, intensity = 1.0)
  mask = image > threshold
  over_exposed = image - threshold
  rolled_off = ((over_exposed * 0.3) ** 0.7) + threshold
  result = mask.ifthenelse(rolled_off, image)
  safe_cast(image * (1 - intensity) + result * intensity)
end

# A film toe: the blacks sit slightly off zero rather than crushed to it.
#
# Expressed as a TARGET rather than an amount, which is the whole fix. An
# amount cannot know what it is being added to, so the same call that puts a
# gentle toe under a crushed render turns a photograph milky — the photograph
# already had its toe and got a second one on top. A target is self-limiting:
# reach it from below, and do nothing at all when the picture is already there.
#
# 0.045 of full scale, about 11/255. Chosen as a film toe rather than measured
# from a stock, and worth saying so — STOCKS carries H&D curves but no toe
# density, so there is nothing in the table to derive this from.
SHADOW_TOE_TARGET = 0.045

def shadow_lift(image, lift = SHADOW_TOE_TARGET, preserve_blacks = true)
  gray = image.colourspace("b-w").cast("float") / 255.0
  inv_gray = gray.linear(-1, 1)

  # `lift` is the fraction of full scale added at the darkest point, applied
  # ONCE. It used to be applied twice on the false branch (`inv_gray * lift`
  # and again in `* 255 * lift`, so 0.12 meant 0.0144) and replaced by a
  # constant 0.8 on the true branch — which made `preserve_blacks: true` lift
  # pure black by 30.6 levels against the other branch's 5.7. The flag named
  # for preserving blacks raised them 5.4x harder than the flag that does not.
  shadow_mask = preserve_blacks ? inv_gray**2.0 : inv_gray

  # Only the distance still to travel. A frame whose blacks already sit at or
  # above the toe gets nothing, so this can no longer stack onto a photograph
  # that had already been graded, scanned, or simply exposed properly.
  headroom = [lift - Postpro::Uncanny.black_point(image), 0.0].max
  return image if headroom <= 0.0

  lift_rgb = shadow_mask.bandjoin([shadow_mask, shadow_mask])
  safe_cast(image + lift_rgb * 255 * headroom)
end

def micro_contrast(image, radius = 5, intensity = 0.3)
  blurred = image.gaussblur(radius)
  high_pass = image - blurred
  safe_cast(image + high_pass * intensity)
end

def color_separate(image, intensity = 0.6)
  r, g, b = image.bandsplit

  r_diff = r - (g * 0.08 * intensity) - (b * 0.05 * intensity)
  g_diff = g - (r * 0.06 * intensity) - (b * 0.10 * intensity)
  b_diff = b - (r * 0.04 * intensity) - (g * 0.07 * intensity)
  r_clean = (r_diff > 0).ifthenelse(r_diff, 0)
  g_clean = (g_diff > 0).ifthenelse(g_diff, 0)
  b_clean = (b_diff > 0).ifthenelse(b_diff, 0)

  separated = Vips::Image.bandjoin([r_clean, g_clean, b_clean])
  safe_cast(image * (1 - intensity) + separated * intensity)
end

# Finishing grain uses the preset's own stock and box speed, not a second
# Portra-400 emulsion on top of Tri-X. Random/unspecified presets fall back
# to Portra so the four output paths still share one call.
# The last pass of grain, for the chains that carry none of their own.
#
# It used to run on every output, which grained 57 of the 61 presets twice and
# stood as a --vocab-check note for as long as the note has existed. Two passes
# add in quadrature, so a stock quoted at 6.0 levels of granularity arrived at
# 8.5 — which cost nothing while the grain was invisible and costs the whole
# calibration now that it is not.
def apply_finishing_grain(image, preset_name = nil, grained: nil)
  data = PRESETS[preset_name.to_s.to_sym] || {}
  already = grained.nil? ? Array(data[:fx]).include?("grain") : grained
  return image if already

  grain(image, preset_effective_iso(data), data[:stock] || :kodak_portra, 0.70)
end

# Box speed, doubled per stop of push. A preset may override with iso:.
def preset_effective_iso(preset_data)
  return preset_data[:iso].to_f if preset_data[:iso]

  box = (STOCKS[preset_data[:stock]] || STOCKS[:kodak_portra])[:speed] || 400
  stops = Array(preset_data[:fx]).include?("push_pull") ? preset_data.fetch(:stops, 1.0).to_f : 0.0
  box * (2.0**stops.clamp(-3.0, 4.0))
end

def halation_tint_for(stock)
  case stock
  when :kodak_vision3, :kodak_vision3_500t then HALATION_TINT_VISION3
  when :cinestill_800t then HALATION_TINT_VISION3
  when :kodak_portra, :kodak_vision3_50d then HALATION_TINT_PORTRA
  when :tri_x, :ilford_hp5, :ilford_delta3200 then HALATION_TINT_TRI_X
  when :ektachrome_100 then HALATION_TINT_PORTRA
  when :kodachrome then HALATION_TINT_PORTRA
  when :kodak_ektar100, :fuji_pro400h, :polaroid_sx70 then HALATION_TINT_PORTRA
  else HALATION_TINT_VISION3
  end
end

# Per-channel characteristic curve baked into a 256-entry LUT. Each channel
# carries [Dmin, Dmax, pivot, gamma] — pivot is the linear midtone fulcrum
# (≈0.18 for ISO-calibrated film), gamma is contrast, Dmin/Dmax are the
# shadow floor and highlight ceiling in linear output. Operates in
# linearized sRGB so middle gray maps to itself, and per-channel offset
# from neutral creates the colour cast that defines a stock's look.
# One maplut at runtime; CPU spent only on cache miss.
module HD
  # An instance variable, NOT a constant, and that is the whole point.
  #
  # This was `CACHE = {}` with a comment above it saying "NOT frozen -- this is
  # a memo table and freezing it turns every write into a FrozenError". The
  # comment was right and the code under it said `.freeze` anyway, twice, in
  # this module and in Spectral: MASTER's IMMUTABLE rule ("mutable constant —
  # append .freeze") fires on `CACHE = {}` and cannot tell a lookup table from
  # a cache, so every autofix pass over this file put the freeze back.
  #
  # The cost was total. At the time, film_curve appeared in 46 of the 58 chains
  # and called HD.apply; spectral_temp called Spectral.adaptation_matrix. With either
  # frozen, `--preset portrait` dies on "can't modify frozen Hash" before the
  # second effect runs — postpro could not grade a single image. --vocab-check
  # does not catch it, because it reads tables and never touches a pixel: the
  # file reported 0 problems throughout.
  #
  # Arguing with the scanner in a comment lost twice. A module ivar is not a
  # constant, so IMMUTABLE has nothing to fire on and there is no argument.
  def self.cache = (@cache ||= {})

  module_function

  def srgb_to_linear(v)
    v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055)**2.4
  end

  def linear_to_srgb(v)
    v <= 0.0031308 ? v * 12.92 : 1.055 * v**(1.0 / 2.4) - 0.055
  end

  def develop(linear, params)
    d_min, d_max, pivot, gamma = params
    if linear < pivot
      d_min + (pivot - d_min) * (linear / pivot)**(1.0 / gamma)
    else
      pivot + (d_max - pivot) * ((linear - pivot) / (1.0 - pivot))**gamma
    end
  end

  def channel_curve(params)
    (0..255).map do |i|
      out = develop(srgb_to_linear(i / 255.0), params)
      (linear_to_srgb(out.clamp(0, 1)) * 255.0).round.clamp(0, 255)
    end
  end

  def build_lut(stock_data)
    hd = stock_data[:hd] or return
    bands = %i[r g b].map { |c| Vips::Image.new_from_array([channel_curve(hd[c])]) }
    Vips::Image.bandjoin(bands).cast("uchar")
  end

  def lut_for(stock_data)
    cache[stock_data.object_id] ||= build_lut(stock_data)
  end

  def apply(image, stock_data)
    lut = lut_for(stock_data)
    lut ? image.maplut(lut) : image
  end
end

# While true, safe_cast keeps float and does not clamp. Set only by preset(),
# which clamps once at the end.
$postpro_float_pipeline = false

# Clamp to 0..255 and quantise to 8-bit — EXCEPT inside a preset chain.
#
# Every effect ends by calling this, so a sixteen-step chain used to round to
# 8-bit sixteen times and, worse, clamp sixteen times. The rounding costs
# precision; the clamping costs information that cannot be recovered. A step
# that pushes a highlight to 260 has it cut to 255 permanently, and the next
# step — the shoulder that exists precisely to roll that highlight back down —
# receives a flat white plateau where the negative had detail.
#
# That is the opposite of what the thing being emulated does. The whole point of
# a colour negative is latitude: it holds values far above and below what a
# print shows, and the curve decides afterwards what becomes white. Clamping at
# every stage models a sensor, not a film.
#
# So inside a chain the values stay float and unbounded, and preset() clamps
# once at the end. Outside a chain — a bare effect call, a recipe step, a caller
# that hands the result straight to write_to_file — behaviour is unchanged,
# because those have no later step to hand headroom to.
def safe_cast(image, format = "uchar")
  if format == "uchar"
    return image.cast("float") if $postpro_float_pipeline

    f = image.cast("float")
    f = (f > 0).ifthenelse(f, 0)
    f = (f < 255).ifthenelse(f, 255)
    f.cast("uchar")
  else
    image.cast(format)
  end
rescue StandardError => e
  $logger.error "Cast failed: #{e.message}"
  image
end

def rgb_bands(image, bands = 3)
  return image if image.bands == bands
  image.bands < bands ? image.bandjoin([image] * (bands - image.bands)) : image.extract_band(0, n: bands)
end

def load_image(file)
  return unless File.exist?(file) && File.readable?(file)
  image = Vips::Image.new_from_file(file, access: :random)
  image = image.colourspace("srgb") if image.bands < 3
  rgb_bands(image)
rescue StandardError => e
  $logger.error "Load failed #{file}: #{e.message}"
  nil
end

def normalize_camera_identifier(value)
  value.to_s.downcase.gsub(/[^a-z0-9]+/, " ").strip
end

def camera_profile_brand(make)
  value = normalize_camera_identifier(make)
  return "canon" if value.include?("canon")
  return "fujifilm" if value.include?("fujifilm") || value == "fuji"
  return "leica" if value.include?("leica")
  return "nikon" if value.include?("nikon")
  return "olympus" if value.include?("olympus")
  return "sony" if value.include?("sony")

  nil
end

def get_camera_profile(image)
  return if CAMERA_PROFILES.empty?

  begin
    make = image.get("exif-ifd0-Make")
    model = image.get("exif-ifd0-Model")
    normalized_model = normalize_camera_identifier(model)
    return if normalized_model.empty?

    # Some EXIF Model strings include the manufacturer; exact matching is safe
    # across the catalogue. A make-only fallback is never safe for a matrix.
    CAMERA_PROFILES.each_value do |profiles|
      return profiles[normalized_model] if profiles.key?(normalized_model)
    end

    brand = camera_profile_brand(make)
    return unless brand

    profiles = CAMERA_PROFILES[brand]
    return unless profiles.is_a?(Hash)

    combined = normalize_camera_identifier("#{brand} #{model}")
    profiles[combined]
  rescue StandardError => e
    $logger.debug "EXIF read failed: #{e.message}"
    nil
  end
end

CAMERA_PROFILE_MATRIX_CONTRACT = "linear_srgb_to_linear_srgb".freeze

def camera_profile_applicable?(profile)
  return false unless profile.is_a?(Hash)
  return false unless profile["matrix_contract"] == CAMERA_PROFILE_MATRIX_CONTRACT

  matrix = profile["color_matrix"]
  matrix.is_a?(Array) && matrix.length == 9 &&
    matrix.all? { |value| value.is_a?(Numeric) && value.finite? }
end

def apply_camera_profile(image, profile)
  return image unless camera_profile_applicable?(profile)

  begin
    matrix = profile["color_matrix"]
    linear = image.colourspace("scrgb")
    result = linear.recomb([
      [matrix[0], matrix[1], matrix[2]],
      [matrix[3], matrix[4], matrix[5]],
      [matrix[6], matrix[7], matrix[8]],
    ]).colourspace("srgb")

    safe_cast(profile_adjustments(result, profile))
  rescue StandardError => e
    $logger.error "Camera profile failed: #{e.message}"
    image
  end
end

# Apply optional adjustments
def profile_adjustments(result, profile)
  if profile["saturation"]
    hsv = result.colourspace("hsv")
    h, s, v = hsv.bandsplit
    s = s.linear([profile["saturation"]], [0])
    result = Vips::Image.bandjoin([h, s, v]).colourspace("srgb")
  end

  if profile["vibrance"]
    # Simple vibrance simulation
    result = result.linear([1.0 + profile["vibrance"] * 0.1], [0])
  end

  if profile["base_tint"]
    result = base_tint(result, profile["base_tint"], 0.1)
  end

  result
end

# Grain is a Boolean model. Silver halide crystals are disks dropped by a
# Poisson process whose density respects the local gray level, and the picture
# is what you see when you filter that binary field (Newson, Delon & Galerne,
# CGF 36, 2017). Two facts follow from it, and this file had both backwards.
#
# The filtered indicator has VARIANCE u(1-u), so the amplitude, being a standard
# deviation, goes as sqrt(u(1-u)). The envelope here was 4L^0.8(1-L) — the
# variance curve used as an amplitude — which cost a highlight about three times
# the grain it should carry against a midtone, where film costs it 1.7.
#
# And the crystal radius and the blur it is observed through are independent.
# One belongs to the emulsion, the other to the enlarger, the scanner and the
# eye; Newson keeps the filter in OUTPUT pixels for exactly that reason. This
# file derived both from one cell size, so the filter sat at roughly half the
# grain it was filtering at every resolution and no amplitude could survive it.
# Measured before the change: Portra at preset strength laid 0.27 levels of luma
# sigma on flat grey, against the 3 to 8 a 35 mm scan carries.
GRAIN_REFERENCE_WIDTH = 2048.0
# Crystal size in pixels at the reference width. An emulsion property, so it
# scales with the picture and a 600 px hero and a 4K print share a film.
GRAIN_CELL_BASE = 4.0
# The observer, in output pixels, and deliberately not a function of crystal
# size. Enlarger, scanner and eye, which is what Newson's sigma models.
GRAIN_SCAN_SIGMA = 0.62
# STOCKS[:grain] times this is the stock's peak luma sigma in 8-bit levels at
# midtone, and --fit-grain measures that same quantity off a scan. Tri-X at 25
# reads 6.0, Portra at 15 reads 3.6, Delta 3200 at 38 reads 9.1 — the band a
# 35 mm scan carries. It replaces GRAIN_AMP_SCALE = 141, a denominator in scRGB
# whose output no instrument could interpret and no measurement could check.
GRAIN_SIGMA_SCALE = 0.24
# Grain is exposed in linear light and read in 8-bit levels, and the sRGB
# transfer curve between them is steep in the shadows and flat in the
# highlights — at sRGB 16 a level is worth twelve times the linear light it is
# worth at sRGB 240. A constant linear amplitude therefore reads as four times
# the model's grain in the blacks and a fifth of it in the whites, which is the
# shape of a digital noise floor rather than of an emulsion.
#
# So the curve is carried in the domain it was measured in. This is the slope
# at mid-grey, which is the tone GRAIN_SIGMA_SCALE is quoted at, and
# grain_encoding_slope divides out the rest of it per tone.
GRAIN_MIDTONE_SLOPE = 255.0 * (1.055 / 2.4) * (HD.srgb_to_linear(128 / 255.0)**(1.0 / 2.4 - 1.0))

# 255 * d(sRGB)/d(linear) at the tone an 8-bit value encodes.
def grain_encoding_slope(value)
  linear = HD.srgb_to_linear(value / 255.0)
  return 255.0 * 12.92 if linear <= 0.0031308

  255.0 * (1.055 / 2.4) * (linear**(1.0 / 2.4 - 1.0))
end
# One crystal layer shadows the next, so chroma grain is correlated with luma
# grain rather than drawn three times independently — AFGS1 signals the same
# thing as a luma-to-chroma coefficient. Mixed as sqrt(1-p^2) own + p shared,
# which is the mix that leaves the field at unit variance.
GRAIN_CHROMA_CORRELATION = 0.35
# Measured on flat grey through the portrait preset: the three channel fields
# laid 2.15 levels of independent chroma against 2.75 of luma, so grain of 2.75
# arrived as 78% hue speckle. Dye clouds do clump coarser than silver, but they
# carry less contrast — a scan sits nearer 45%. Attenuating each band's
# deviation from the luma field leaves the luma grain exactly as it measures,
# because the weighted sum of the attenuated bands is the luma field itself.
GRAIN_CHROMA_ATTENUATION = 0.55
# Worley, not Perlin: a Worley field is a random cell tessellation, which is
# what a halide layer is, where Perlin is a smooth gradient field, which is what
# a cloud is. Measured on the same construction, Worley returns kurtosis 3.50
# against Perlin's 3.05, and the heavy tail is the clumping — a scanned grain
# field runs 3.3 to 4, and a Gaussian is exactly 3. That is the difference
# between grain and noise.
#
# It costs: 2.3 s against 0.9 s for one grain pass over a 1024 x 1365 frame,
# because Worley's price is the cell count and the cells are small. Worth it on
# a still. :perlin is the fast path and is still a defensible emulsion.
GRAIN_CRYSTAL_FIELD = :worley
# The tile the normalisation is measured on.
GRAIN_STATISTICS_TILE = 384
# Film grain is slightly elongated along the transport axis.
# Built on first use: spectral loads without Vips.
def grain_aniso_kernel
  @grain_aniso_kernel ||= Vips::Image.new_from_array([[0.18, 0.64, 0.18]]).freeze
end
# AFGS1 carries grain strength as a piecewise-linear function of luma rather
# than as a formula, so that a measured emulsion is allowed to disagree with the
# model. These sixteen knots are the Boolean model's own sqrt(u(1-u)) normalised
# to peak at 1; a stock overrides them with `grain_knots:` when a scan says
# otherwise, and --fit-grain prints a measured set in this shape.
GRAIN_SCALING_KNOTS = [0.000, 0.499, 0.680, 0.800, 0.884, 0.943, 0.980, 0.998,
                       0.998, 0.980, 0.943, 0.884, 0.800, 0.680, 0.499, 0.000].freeze

# The scaling function as a 256-entry LUT: the knots interpolated, then divided
# by the encoding slope so that what comes out the other end follows the knots
# rather than the transfer curve. Normalised to 1 at mid-grey, which is where
# GRAIN_SIGMA_SCALE is calibrated.
def grain_scaling_lut(knots)
  (@grain_scaling_lut ||= {})[knots] ||= begin
    span = knots.length - 1
    table = (0...256).map do |i|
      position = (i / 255.0) * span
      low = position.floor.clamp(0, span)
      knots_at = knots[low] + (knots[[low + 1, span].min] - knots[low]) * (position - low)
      knots_at * GRAIN_MIDTONE_SLOPE / grain_encoding_slope(i)
    end
    midtone = table[128]
    Vips::Image.new_from_array([table.map { |v| v / midtone }]).cast("float")
  end
end

# Where on that curve each pixel sits.
#
# Indexed on the ENCODED gray level, not on linear light. The Boolean model's
# u is the fraction of the frame a crystal covers, which is the developed
# density — what a scan reads and what an 8-bit file stores. Indexing it on
# linear light instead reads midtone as u = 0.18, lands a third of the way up
# a curve that peaks at 0.5, and quietly costs every midtone a quarter of its
# grain. The noise is still ADDED in linear light, where the exposure happened.
def grain_envelope(image, stock_data)
  lut = grain_scaling_lut(stock_data[:grain_knots] || GRAIN_SCALING_KNOTS)
  rgb_bands(image).colourspace("b-w").cast("uchar").maplut(lut)
end

# A unit-variance crystal field at the given radius, seen through the observer.
#
# Normalising by the field's own measured deviation after the clumping and the
# blur is the whole trick: whatever the filter takes out, the measurement puts
# back, so crystal size and grain strength stop fighting each other and a stock
# can be quoted in levels rather than in an amplitude that survives by luck.
def grain_field(width, height, radius, sublayers, seed)
  cluster = Vips::Image.gaussnoise(width, height, sigma: GRAIN_LOGNORM_SIGMA, mean: 0.0, seed:)
                       .gaussblur([radius * 2.5, 0.4].max).exp
                       .linear([1.0 / GRAIN_LOGNORM_MEAN], [0])
  layers = sublayers.each_with_index.map do |sublayer, index|
    cell = [radius * (2.0**sublayer[:sensitivity_shift]) * sublayer[:grain_scale], 1.0].max.round
    crystals = grain_crystals(width, height, cell, seed + index * 7)
    # A second octave four times coarser is the multi-scale detail a single
    # cell size cannot carry; real emulsion clumps at more than one scale.
    coarse = grain_crystals(width, height, [cell * 4, 4].max, seed + index * 7 + 3)
    (crystals * 0.70 + coarse * 0.30).linear([sublayer[:weight]], [0])
  end
  raw = layers.reduce(:+) * cluster
  anisotropic = raw * 0.55 + raw.conv(grain_aniso_kernel, precision: :float) * 0.45
  # Materialised once. vips is lazy, so deviate, avg and the caller's use are
  # three passes over the same construction unless the field is held — and the
  # construction is sixteen noise images, which is most of what grain costs.
  observed = anisotropic.gaussblur(GRAIN_SCAN_SIGMA).copy_memory
  mean, deviation = grain_field_statistics(observed)
  return observed.linear([0], [0]) if deviation < 1e-9

  observed.linear([1.0 / deviation], [-mean / deviation])
end

# Off a centre tile, not the whole frame. The field is stationary by
# construction, so a tile is the same measurement for a fraction of the work,
# and on a 24 MP scan that difference is most of a second.
def grain_field_statistics(field)
  side = [GRAIN_STATISTICS_TILE, field.width, field.height].min
  tile = field.extract_area((field.width - side) / 2, (field.height - side) / 2, side, side)
  [tile.avg, tile.deviate]
end

GRAIN_LUMA_WEIGHTS = [0.2126, 0.7152, 0.0722].freeze

# Three unit-variance channel fields, correlated by GRAIN_CHROMA_CORRELATION, do
# not sum to a unit-variance luma: the Rec.709 weights and the per-stock channel
# scales decide that, and they differ per stock. Dividing the factor out is what
# lets GRAIN_SIGMA_SCALE mean the same number of levels for Ektar and for Delta.
def grain_luma_factor(scales)
  weighted = GRAIN_LUMA_WEIGHTS.each_with_index.map { |weight, i| weight * scales[i] }
  cross = weighted.combination(2).sum { |a, b| a * b }
  Math.sqrt(weighted.sum { |v| v * v } + 2 * GRAIN_CHROMA_CORRELATION**2 * cross)
end

# Both fields are zero-mean and roughly unit-scale before normalisation; the
# caller normalises, so only the correlation structure matters here.
def grain_crystals(width, height, cell, seed)
  if GRAIN_CRYSTAL_FIELD == :worley
    Vips::Image.worley(width, height, cell_size: cell, seed: seed % 2_147_483_647).cast("float")
  else
    Vips::Image.perlin(width, height, cell_size: cell, seed: seed % 2_147_483_647)
  end
end

# Pull every band toward the luma field. The weighted sum of the result is the
# weighted sum of the input, so luma grain measures the same before and after.
def attenuate_chroma(bands)
  return bands if GRAIN_CHROMA_ATTENUATION >= 1.0

  luma = bands.each_with_index.map { |band, i| band * GRAIN_LUMA_WEIGHTS[i] }.reduce(:+)
  bands.map { |band| luma + (band - luma).linear([GRAIN_CHROMA_ATTENUATION], [0]) }
end

def grain(image, iso = 400, stock = :kodak_portra, intensity = 0.4)
  data = STOCKS[stock] || STOCKS[:kodak_portra]
  scales = GRAIN_CHAN_SCALE[stock] || [1.0, 1.0, 1.0]
  sublayers = data[:sublayers] || [{ sensitivity_shift: 0.0, grain_scale: 1.0, weight: 1.0 }]
  radius = [GRAIN_CELL_BASE * (image.width / GRAIN_REFERENCE_WIDTH), 0.5].max
  # Rated against the stock's OWN box speed: at box speed a film comes out at
  # its own granularity, and every stop of push costs sqrt(2) more.
  box_speed = (data[:speed] || 400).to_f
  levels = data[:grain].to_f * GRAIN_SIGMA_SCALE * Math.sqrt(iso.to_f / box_speed) * intensity
  peak = levels / (GRAIN_MIDTONE_SLOPE * grain_luma_factor(scales))

  linear = image.colourspace("scrgb")
  envelope = grain_envelope(image, data)
  shared = grain_field(image.width, image.height, radius, sublayers, postpro_seed(11))
  mix = Math.sqrt(1.0 - GRAIN_CHROMA_CORRELATION**2)

  bands = scales.each_with_index.map do |chan_scale, ci|
    own = grain_field(image.width, image.height, radius * GRAIN_CHANNEL_SPATIAL[ci], sublayers,
                      postpro_seed(100 + ci))
    (own * mix + shared * GRAIN_CHROMA_CORRELATION).linear([peak * chan_scale], [0])
  end
  bands = attenuate_chroma(bands)

  safe_cast((linear + Vips::Image.bandjoin(bands) * envelope).colourspace("srgb"))
rescue StandardError => e
  $logger.error "grain failed: #{e.message}"
  image
end
