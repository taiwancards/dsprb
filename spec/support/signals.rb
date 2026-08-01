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
      previous = index >= 1 ? samples[index - 1] : 0.0
      older = index >= 2 ? samples[index - 2] : 0.0
      samples[index] = (first * previous) + (second * older)
    end

    [samples, [1.0, -first, -second]]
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

  def median(values)
    sorted = values.sort
    middle = sorted.length / 2
    sorted.length.odd? ? sorted[middle] : 0.5 * (sorted[middle - 1] + sorted[middle])
  end
end
