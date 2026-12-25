# frozen_string_literal: true

require "json"

# Measure one local WAV. Metrics only: level, band shares and onset density of
# the mix. It never plays, downloads or synthesizes, and it states no taste.
#   ruby measure_wav.rb input.wav --json features.json [--max-duration SECONDS]
module MeasureWav
  FRAME = 2048
  HOP = 4096
  BANDS = { "sub" => 20..80, "low" => 80..250, "mid" => 250..2000, "presence" => 2000..6000, "air" => 6000..20_000 }.freeze

  module_function

  def run(argv)
    path = argv.fetch(0) { abort "measure_wav: input.wav required" }
    out = argv[argv.index("--json").to_i + 1] if argv.include?("--json")
    limit = Float(argv[argv.index("--max-duration") + 1]) if argv.include?("--max-duration")
    features = measure(path, limit)
    json = JSON.pretty_generate(features)
    out ? File.write(out, json) : puts(json)
  end

  def measure(path, limit)
    rate, samples = read(path, limit)
    raise ArgumentError, "audio is empty" if samples.empty?

    spectrum = band_shares(samples, rate)
    { "duration_s" => (samples.size.to_f / rate).round(3), "sample_rate" => rate,
      "signal" => signal(samples), "band_share" => spectrum,
      "onsets_per_s" => onsets(samples, rate).round(2) }
  end

  def read(path, limit)
    bytes = File.binread(path)
    raise ArgumentError, "not a RIFF/WAVE file" unless bytes.start_with?("RIFF") && bytes[8, 4] == "WAVE"

    format = data = nil
    at = 12
    while at + 8 <= bytes.bytesize
      id, size = bytes[at, 8].unpack("a4V")
      body = bytes[at + 8, size]
      format = body.unpack("vvVVvv") if id == "fmt "
      data = body if id == "data"
      at += 8 + size + (size % 2)
    end
    raise ArgumentError, "fmt or data chunk missing" unless format && data

    tag, channels, rate, _, _, bits = format
    frames = channels * (bits / 8)
    data = data[0, (limit * rate).to_i * frames] if limit
    [rate, mono(decode(data, tag, bits), channels)]
  end

  def decode(data, tag, bits)
    case [tag, bits]
    when [1, 16] then data.unpack("s<*").map { |v| v / 32_768.0 }
    when [1, 24] then data.unpack("C*").each_slice(3).map { |a, b, c| (((c << 16) | (b << 8) | a) ^ 0x800000) - 0x800000 }.map { |v| v / 8_388_608.0 }
    when [1, 32] then data.unpack("l<*").map { |v| v / 2_147_483_648.0 }
    when [3, 32] then data.unpack("e*")
    else raise ArgumentError, "unsupported WAV format #{tag}/#{bits}"
    end
  end

  def mono(samples, channels)
    return samples if channels == 1

    samples.each_slice(channels).map { |frame| frame.sum / channels }
  end

  def signal(samples)
    peak = samples.map(&:abs).max
    rms = Math.sqrt(samples.sum { |v| v * v } / samples.size)
    { "peak_dbfs" => dbfs(peak), "rms_dbfs" => dbfs(rms), "crest_db" => (dbfs(peak) - dbfs(rms)).round(2),
      "dc_offset" => (samples.sum / samples.size).round(5), "clipped_samples" => samples.count { |v| v.abs >= 0.999 } }
  end

  def dbfs(value) = value.positive? ? (20 * Math.log10(value)).round(2) : -120.0

  def band_shares(samples, rate)
    power = Array.new(FRAME / 2, 0.0)
    frames = 0
    (0..samples.size - FRAME).step(HOP) do |start|
      spectrum(samples[start, FRAME]).each_with_index { |value, index| power[index] += value }
      frames += 1
    end
    total = power.sum
    BANDS.transform_values do |range|
      share = power.each_with_index.sum { |value, index| range.cover?(index * rate.to_f / FRAME) ? value : 0.0 }
      total.positive? ? (share / total).round(4) : 0.0
    end
  end

def onsets(samples, rate)
  previous = nil
  flux = []
  energy = []
  (0..samples.size - FRAME).step(FRAME / 2) do |start|
    current = spectrum(samples[start, FRAME])
    if previous
      flux << current.zip(previous).sum { |now, before| [now - before, 0].max }
      energy << current.sum
    end
    previous = current
  end
  return 0.0 if flux.size < 3

  mean = flux.sum / flux.size
  deviation = Math.sqrt(flux.sum { |v| (v - mean)**2 } / flux.size)
  # A steady tone has flux of rounding size; a hit adds a real share of a frame's power.
  floor = [mean + 1.5 * deviation, 0.25 * energy.sum / energy.size].max
  peaks = (1...flux.size - 1).count { |i| flux[i] > floor && flux[i] >= flux[i - 1] && flux[i] > flux[i + 1] }
  peaks / (samples.size.to_f / rate)
end

  # Power of one Hann-windowed frame, lower half of the spectrum.
  def spectrum(frame)
    real = frame.each_with_index.map { |v, i| v * (0.5 - 0.5 * Math.cos(2 * Math::PI * i / (FRAME - 1))) }
    imag = Array.new(FRAME, 0.0)
    fft!(real, imag)
    Array.new(FRAME / 2) { |i| real[i]**2 + imag[i]**2 }
  end

  def twiddle(length, k)
    @twiddles ||= {}
    @twiddles[[length, k]] ||= [Math.cos(-2 * Math::PI * k / length), Math.sin(-2 * Math::PI * k / length)]
  end

  def fft!(real, imag)
    bit_reverse!(real, imag)
    length = 2
    while length <= real.size
      butterflies!(real, imag, length)
      length <<= 1
    end
  end

  def bit_reverse!(real, imag)
    j = 0
    (1...real.size).each do |i|
      bit = real.size >> 1
      while j & bit != 0
        j ^= bit
        bit >>= 1
      end
      j ^= bit
      next unless i < j

      real[i], real[j] = real[j], real[i]
      imag[i], imag[j] = imag[j], imag[i]
    end
  end

  def butterflies!(real, imag, length)
    half = length / 2
    (0...real.size).step(length) do |start|
      half.times do |k|
        wr, wi = twiddle(length, k)
        a = start + k
        b = a + half
        tr = real[b] * wr - imag[b] * wi
        ti = real[b] * wi + imag[b] * wr
        real[b] = real[a] - tr
        imag[b] = imag[a] - ti
        real[a] += tr
        imag[a] += ti
      end
    end
  end
end

MeasureWav.run(ARGV) if $PROGRAM_NAME == __FILE__
