# frozen_string_literal: true

module DSP
  class Yin
    DEFAULT_MINIMUM_HZ = 70.0
    DEFAULT_MAXIMUM_HZ = 500.0
    DEFAULT_HOP_SECONDS = 0.008

    # Absolute threshold of the YIN paper: the first dip of the cumulative mean
    # normalized difference below it is taken as the period.
    DEFAULT_THRESHOLD = 0.15

    # A global minimum above this is too shallow to call the frame voiced.
    DEFAULT_VOICED_THRESHOLD = 0.35

    # A quarter of 22050 Hz, over five times the 1000 Hz needed for the default
    # 500 Hz maximum, and low enough to keep the O(window * lags) search cheap.
    DEFAULT_WORKING_RATE = 5512.5

    MAXIMUM_LAG = 10_000

    attr_reader(
      :minimum_frequency,
      :maximum_frequency,
      :hop_seconds,
      :threshold,
      :voiced_threshold,
      :working_rate,
      :minimum_rms
    )

    # minimum_rms reports frames quieter than it unvoiced without searching.
    def initialize(
      minimum_frequency: DEFAULT_MINIMUM_HZ,
      maximum_frequency: DEFAULT_MAXIMUM_HZ,
      hop_seconds: DEFAULT_HOP_SECONDS,
      threshold: DEFAULT_THRESHOLD,
      voiced_threshold: DEFAULT_VOICED_THRESHOLD,
      working_rate: DEFAULT_WORKING_RATE,
      minimum_rms: 0.0
    )
      @minimum_frequency = Float(minimum_frequency)
      @maximum_frequency = Float(maximum_frequency)
      @hop_seconds = Float(hop_seconds)
      @threshold = Float(threshold)
      @voiced_threshold = Float(voiced_threshold)
      @working_rate = Float(working_rate)
      @minimum_rms = Float(minimum_rms)

      validate!
      freeze
    end

    def call(waveform)
      reduced = Decimator.to(waveform, @working_rate)
      rate = reduced.sample_rate
      shortest = (rate / @maximum_frequency).floor.clamp(2, MAXIMUM_LAG)
      longest = (rate / @minimum_frequency).ceil.clamp(shortest + 2, MAXIMUM_LAG)
      window = longest * 2
      hop = [(rate * @hop_seconds).round, 1].max

      track(reduced.samples, rate: rate, window: window, hop: hop, shortest: shortest, longest: longest)
    end

    private

    def validate!
      unless @minimum_frequency.positive? && @minimum_frequency < @maximum_frequency
        raise(
          ArgumentError,
          "expected 0 < minimum_frequency < maximum_frequency, " \
            "got #{@minimum_frequency} and #{@maximum_frequency}"
        )
      end

      Check.positive!(@hop_seconds, "hop_seconds")
      Check.positive!(@working_rate, "working_rate")
      Check.non_negative!(@minimum_rms, "minimum_rms")
    end

    def track(samples, rate:, window:, hop:, shortest:, longest:)
      f0 = []
      confidence = []
      times = []

      position = 0
      while position + window + longest <= samples.length
        if quiet?(samples, position, window)
          f0 << 0.0
          confidence << 0.0
        else
          normalized, lag = search(samples, position, window, shortest, longest)
          frequency, weight = evaluate(normalized, lag, shortest - 1, longest, rate)
          f0 << frequency
          confidence << weight
        end

        times << (position / rate)
        position += hop
      end

      PitchTrack.new(f0: f0, confidence: confidence, times: times, hop_seconds: hop / rate)
    end

    def quiet?(samples, position, window)
      return false unless @minimum_rms.positive?

      total = 0.0
      index = 0
      while index < window
        value = samples[position + index]
        total += value * value
        index += 1
      end

      Math.sqrt(total / window) < @minimum_rms
    end

    # The cumulative mean normalization only looks back, so lags accumulate in
    # order and the walk stops at the first qualifying dip. A frame without one
    # has filled the whole array by the end, which the global minimum needs.
    # The lag below the range is filled only when the dip sits at the shortest
    # lag and the refinement needs both neighbors.
    def search(samples, position, window, shortest, longest)
      first = shortest - 1
      normalized = Array.new(longest + 1, 1.0)
      below = opening(samples, position, window, first)
      running = below
      best = shortest
      lowest = Float::INFINITY
      chosen = nil

      lag = shortest
      while lag <= longest
        raw = difference(samples, position, window, lag)
        running += raw
        value = running.zero? ? 1.0 : raw * lag / running
        normalized[lag] = value

        if value < lowest
          lowest = value
          best = lag
        end

        previous = lag - 1
        if chosen.nil? &&
            previous >= shortest &&
            previous < longest &&
            normalized[previous] < @threshold &&
            normalized[previous] <= value
          chosen = previous
          break
        end

        lag += 1
      end

      period = chosen || best
      if period == shortest && below.positive?
        normalized[first] = difference(samples, position, window, first) * first / below
      end

      [normalized, period]
    end

    # Sum of d(1..span), the lags the paper's mean includes below the search.
    # With S_i the sum of the span samples after x_i and E_j the energy of the
    # window shifted by j,
    #
    #   sum_{j=1..span} d(j) = span E_0 + sum_{j=1..span} E_j - 2 sum_i x_i S_i
    #
    # which costs one pass over the window rather than one per lag. The terms
    # cancel to rounding residue when an offset dwarfs the variation, so x is
    # measured from the mean of its first span + 1 samples; d does not depend
    # on that choice.
    def opening(samples, position, window, span)
      reference = 0.0
      offset = 0
      while offset <= span
        reference += samples[position + offset]
        offset += 1
      end

      reference /= span + 1

      ahead = 0.0
      offset = 1
      while offset <= span
        ahead += samples[position + offset] - reference
        offset += 1
      end

      energy = 0.0
      cross = 0.0
      current = samples[position] - reference
      cursor = position + 1
      limit = position + window
      while cursor <= limit
        value = samples[cursor]
        energy += current * current
        cross += current * ahead
        ahead += samples[cursor + span] - value
        current = value - reference
        cursor += 1
      end

      shifted = energy
      shifted_total = 0.0
      offset = 0
      while offset < span
        entering = samples[position + window + offset] - reference
        leaving = samples[position + offset] - reference
        shifted += (entering * entering) - (leaving * leaving)
        shifted_total += shifted
        offset += 1
      end

      total = (span * energy) + shifted_total - (2.0 * cross)
      total.negative? ? 0.0 : total
    end

    def difference(samples, position, window, lag)
      total = 0.0
      index = 0
      while index < window
        delta = samples[position + index] - samples[position + index + lag]
        total += delta * delta
        index += 1
      end

      total
    end

    def evaluate(normalized, lag, first, longest, rate)
      return [0.0, 0.0] unless lag > first && lag < longest

      offset = Parabolic.vertex_offset(normalized[lag - 1], normalized[lag], normalized[lag + 1])
      frequency = rate / (lag + offset)
      dip = normalized[lag]
      return [0.0, 0.0] unless dip < @voiced_threshold && frequency.between?(@minimum_frequency, @maximum_frequency)

      [frequency, (1.0 - dip).clamp(0.0, 1.0)]
    end
  end
end
