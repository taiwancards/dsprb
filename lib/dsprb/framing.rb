# frozen_string_literal: true

module DSP
  module Framing
    # First-order high-pass that flattens the -6 dB/octave tilt of the glottal source.
    DEFAULT_PREEMPHASIS = 0.97

    module_function

    def frames(samples, window:, hop:)
      raise ArgumentError, "window must be positive, got #{window}" unless window.positive?
      raise ArgumentError, "hop must be positive, got #{hop}" unless hop.positive?

      out = []
      position = 0
      while position + window <= samples.length
        out << samples[position, window]
        position += hop
      end

      out
    end

    def frame_count(length, window:, hop:)
      return 0 if length < window

      ((length - window) / hop) + 1
    end

    def preemphasis(samples, coefficient: DEFAULT_PREEMPHASIS)
      return [] if samples.empty?

      out = Array.new(samples.length)
      out[0] = samples[0].to_f
      index = 1
      while index < samples.length
        out[index] = samples[index] - (coefficient * samples[index - 1])
        index += 1
      end

      out
    end
  end
end
