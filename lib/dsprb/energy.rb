# frozen_string_literal: true

module DSP
  module Energy
    # Keeps the logarithm of a silent frame finite, placing digital silence near -120 dB.
    FLOOR = 1e-12

    module_function

    def frame_db(frame)
      raise ArgumentError, "frame must not be empty" if frame.empty?

      total = 0.0
      index = 0
      while index < frame.length
        total += frame[index] * frame[index]
        index += 1
      end

      to_db(total / frame.length)
    end

    def zero_crossing_rate(frame)
      return 0.0 if frame.length < 2

      crossings = 0
      index = 1
      while index < frame.length
        crossings += 1 if frame[index].negative? != frame[index - 1].negative?
        index += 1
      end

      crossings.to_f / (frame.length - 1)
    end

    def envelope_db(samples, window:, hop:)
      raise ArgumentError, "window must be positive, got #{window}" unless window.positive?
      raise ArgumentError, "hop must be positive, got #{hop}" unless hop.positive?
      return [] if samples.length < window

      running = 0.0
      index = 0
      while index < window
        running += samples[index] * samples[index]
        index += 1
      end

      out = [to_db(running / window)]
      position = hop
      while position + window <= samples.length
        running = slide(samples, running, position, hop, window)
        out << to_db([running, 0.0].max / window)
        position += hop
      end

      out
    end

    def slide(samples, running, position, hop, window)
      index = position - hop
      while index < position
        running -= samples[index] * samples[index]
        running += samples[index + window] * samples[index + window]
        index += 1
      end

      running
    end

    def to_db(power) = 10.0 * Math.log10(power + FLOOR)
  end
end
