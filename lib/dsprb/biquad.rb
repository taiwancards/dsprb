# frozen_string_literal: true

module DSP
  Biquad = Data.define(:b0, :b1, :b2, :a1, :a2) do
    # Q of a Butterworth section: the maximally flat passband alignment.
    BUTTERWORTH_Q = Math.sqrt(2.0) / 2.0

    # Normalized cutoff bounds, keeping the design away from DC and Nyquist.
    MINIMUM_NORMALIZED = 1e-4
    MAXIMUM_NORMALIZED = 0.49

    def self.lowpass(sample_rate:, cutoff:, q: BUTTERWORTH_Q) = design(sample_rate, cutoff, q, high: false)

    def self.highpass(sample_rate:, cutoff:, q: BUTTERWORTH_Q) = design(sample_rate, cutoff, q, high: true)

    def self.design(sample_rate, cutoff, q, high:)
      omega = 2.0 * Math::PI * (cutoff.to_f / sample_rate).clamp(MINIMUM_NORMALIZED, MAXIMUM_NORMALIZED)
      cosine = Math.cos(omega)
      alpha = Math.sin(omega) / (2.0 * q)
      scale = 1.0 + alpha

      numerator = if high
        [(1.0 + cosine) / 2.0, -(1.0 + cosine), (1.0 + cosine) / 2.0]
      else
        [(1.0 - cosine) / 2.0, 1.0 - cosine, (1.0 - cosine) / 2.0]
      end

      new(
        b0: numerator[0] / scale,
        b1: numerator[1] / scale,
        b2: numerator[2] / scale,
        a1: (-2.0 * cosine) / scale,
        a2: (1.0 - alpha) / scale
      )
    end

    private_class_method :design

    # Direct form II transposed, which keeps the state to two accumulators.
    def call(samples)
      first = 0.0
      second = 0.0
      out = Array.new(samples.length, 0.0)

      index = 0
      while index < samples.length
        input = samples[index]
        output = (b0 * input) + first
        first = (b1 * input) - (a1 * output) + second
        second = (b2 * input) - (a2 * output)
        out[index] = output
        index += 1
      end

      out
    end

    # Cascading n identical sections yields a filter of order 2n.
    def apply(samples, sections: 1)
      raise ArgumentError, "sections must be positive, got #{sections}" unless sections.positive?

      sections.times.reduce(samples) { |signal, _| call(signal) }
    end
  end
end
