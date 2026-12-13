# frozen_string_literal: true

module Signals
  SAMPLE_RATE = 16_000

  def sample_rate = SAMPLE_RATE

  def sine(frequency:, length:, sample_rate: SAMPLE_RATE, amplitude: 1.0, phase: 0.0)
    Array.new(length) { |index| amplitude * Math.sin((2.0 * Math::PI * frequency * index / sample_rate) + phase) }
  end

  def silence(length) = Array.new(length, 0.0)

  def waveform(samples, sample_rate: SAMPLE_RATE) = DSP::Waveform.new(samples: samples, sample_rate: sample_rate)

  def tone(frequency:, length:, sample_rate: SAMPLE_RATE, amplitude: 1.0)
    waveform(
      sine(frequency: frequency, length: length, sample_rate: sample_rate, amplitude: amplitude),
      sample_rate: sample_rate
    )
  end

  # Impulse response of an all-pole resonator with poles at the given radius and
  # frequency, so that linear prediction can recover its coefficients exactly.
  def resonator_response(frequency:, radius:, length:, sample_rate: SAMPLE_RATE)
    angle = 2.0 * Math::PI * frequency / sample_rate
    first = 2.0 * radius * Math.cos(angle)
    second = -(radius ** 2)

    samples = Array.new(length, 0.0)
    samples[0] = 1.0
    (1...length).each do |index|
      older = index >= 2 ? samples[index - 2] : 0.0
      samples[index] = (first * samples[index - 1]) + (second * older)
    end

    [samples, [1.0, -first, -second]]
  end

  # Sum of the first harmonics of f0 at falling amplitude 1/k, all below Nyquist.
  def harmonics(frequency:, length:, sample_rate: SAMPLE_RATE, count: 20)
    partials = (1..count).select { |order| order * frequency < sample_rate / 2.0 }
    samples = Array.new(length) do |index|
      partials.sum { |order| Math.sin(2.0 * Math::PI * order * frequency * index / sample_rate) / order }
    end

    waveform(samples, sample_rate: sample_rate)
  end

  # Pulse train shaped by a glottal low-pass pole and two-pole resonators of
  # the given frequency and bandwidth, then differentiated for lip radiation.
  def vowel(f0:, formants:, length:, sample_rate: SAMPLE_RATE)
    period = (sample_rate / f0).round
    pulses = Array.new(length) { |index| (index % period).zero? ? 1.0 : 0.0 }
    shaped = ([[0.0, 100.0]] + formants).reduce(pulses) do |signal, (frequency, bandwidth)|
      resonate(signal, frequency, bandwidth, sample_rate)
    end

    waveform(shaped.each_cons(2).map { |earlier, later| later - earlier }, sample_rate: sample_rate)
  end

  def resonate(samples, frequency, bandwidth, sample_rate)
    radius = Math.exp(-Math::PI * bandwidth / sample_rate)
    first = 2.0 * radius * Math.cos(2.0 * Math::PI * frequency / sample_rate)
    second = -(radius ** 2)
    previous = 0.0
    older = 0.0

    samples.map do |value|
      output = value + (first * previous) + (second * older)
      older = previous
      previous = output
    end
  end

  def wav_bytes(samples:, sample_rate: SAMPLE_RATE, bits: 16, channels: 1, format: DSP::Wav::PCM)
    data = encode_samples(samples, bits, format)
    block_align = channels * bits / 8
    header = [format, channels, sample_rate, sample_rate * block_align, block_align, bits].pack("vvVVvv")

    riff(chunk("fmt ", header) + chunk("data", data))
  end

  def riff(body) = "RIFF".b + [4 + body.bytesize].pack("V") + "WAVE".b + body

  def chunk(identifier, body)
    identifier.b + [body.bytesize].pack("V") + body + (body.bytesize.odd? ? "\x00".b : "".b)
  end

  def encode_samples(samples, bits, format)
    case [format, bits]
    in [DSP::Wav::PCM, 8]
      samples.map { |value| ((value * 128.0) + 128.0).round.clamp(0, 255) }.pack("C*")
    in [DSP::Wav::PCM, 16]
      quantize(samples, 15).pack("s<*")
    in [DSP::Wav::PCM, 24]
      pack_24(quantize(samples, 23))
    in [DSP::Wav::PCM, 32]
      quantize(samples, 31).pack("l<*")
    in [DSP::Wav::IEEE_FLOAT, 32]
      samples.pack("e*")
    in [DSP::Wav::IEEE_FLOAT, 64]
      samples.pack("E*")
    end
  end

  def quantize(samples, magnitude_bits)
    full_scale = 1 << magnitude_bits
    samples.map { |value| (value * full_scale).round.clamp(-full_scale, full_scale - 1) }
  end

  def pack_24(integers)
    integers
      .flat_map do |value|
        unsigned = value.negative? ? value + 0x1000000 : value
        [unsigned & 0xFF, (unsigned >> 8) & 0xFF, (unsigned >> 16) & 0xFF]
      end
      .pack("C*")
  end

  def naive_dft(real, imaginary)
    length = real.length

    Array.new(length) do |bin|
      accumulated_real = 0.0
      accumulated_imaginary = 0.0

      length.times do |index|
        angle = -2.0 * Math::PI * bin * index / length
        cosine = Math.cos(angle)
        sine_value = Math.sin(angle)
        accumulated_real += (real[index] * cosine) - (imaginary[index] * sine_value)
        accumulated_imaginary += (real[index] * sine_value) + (imaginary[index] * cosine)
      end

      [accumulated_real, accumulated_imaginary]
    end
  end

  # Magnitude of the kernel's frequency response, in decibels, at a frequency in cycles per sample.
  def response_db(kernel, frequency)
    angle = 2.0 * Math::PI * frequency
    real = 0.0
    imaginary = 0.0
    kernel.each_with_index do |coefficient, index|
      real += coefficient * Math.cos(angle * index)
      imaginary -= coefficient * Math.sin(angle * index)
    end

    10.0 * Math.log10((real * real) + (imaginary * imaginary))
  end

  def median(values)
    sorted = values.sort
    middle = sorted.length / 2
    sorted.length.odd? ? sorted[middle] : 0.5 * (sorted[middle - 1] + sorted[middle])
  end
end
