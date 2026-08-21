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

    # An order above twice the highest tracked f0, so periodicity survives while
    # the O(window * lags) search stays cheap.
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
          frequency, weight = evaluate(normalized, lag, shortest, longest, rate)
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
    def search(samples, position, window, shortest, longest)
      normalized = Array.new(longest + 1, 1.0)
      running = 0.0
      best = shortest
      lowest = Float::INFINITY
      chosen = nil

      lag = shortest
      while lag <= longest
        raw = difference(samples, position, window, lag)
        running += raw
        value = running.zero? ? 1.0 : raw * (lag - shortest + 1) / running
        normalized[lag] = value

        if value < lowest
          lowest = value
          best = lag
        end

        previous = lag - 1
        if chosen.nil? &&
            previous > shortest &&
            previous < longest &&
            normalized[previous] < @threshold &&
            normalized[previous] <= value
          chosen = previous
          break
        end

        lag += 1
      end

      [normalized, chosen || best]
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

    def evaluate(normalized, lag, shortest, longest, rate)
      return [0.0, 0.0] unless lag > shortest && lag < longest

      offset = Parabolic.vertex_offset(normalized[lag - 1], normalized[lag], normalized[lag + 1])
      frequency = rate / (lag + offset)
      dip = normalized[lag]
      return [0.0, 0.0] unless dip < @voiced_threshold && frequency.between?(@minimum_frequency, @maximum_frequency)

      [frequency, (1.0 - dip).clamp(0.0, 1.0)]
    end
  end
end
