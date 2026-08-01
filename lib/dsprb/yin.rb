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

    # Decimation target, an order above twice the highest tracked f0, so that
    # periodicity survives while the O(window * lags) search stays cheap.
    DEFAULT_WORKING_RATE = 5512.5

    # Bounds the lag search for pathological rate and frequency combinations.
    MAXIMUM_LAG = 10_000

    attr_reader :minimum_frequency, :maximum_frequency, :hop_seconds, :threshold, :voiced_threshold, :working_rate

    def initialize(
      minimum_frequency: DEFAULT_MINIMUM_HZ,
      maximum_frequency: DEFAULT_MAXIMUM_HZ,
      hop_seconds: DEFAULT_HOP_SECONDS,
      threshold: DEFAULT_THRESHOLD,
      voiced_threshold: DEFAULT_VOICED_THRESHOLD,
      working_rate: DEFAULT_WORKING_RATE
    )
      @minimum_frequency = Float(minimum_frequency)
      @maximum_frequency = Float(maximum_frequency)
      @hop_seconds = Float(hop_seconds)
      @threshold = Float(threshold)
      @voiced_threshold = Float(voiced_threshold)
      @working_rate = Float(working_rate)

      validate!
      freeze
    end

    def call(waveform)
      reduced = Decimator.new(Decimator.factor_for(waveform.sample_rate, @working_rate)).call(waveform)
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

      raise ArgumentError, "hop_seconds must be positive, got #{@hop_seconds}" unless @hop_seconds.positive?
      raise ArgumentError, "working_rate must be positive, got #{@working_rate}" unless @working_rate.positive?
    end

    def track(samples, rate:, window:, hop:, shortest:, longest:)
      f0 = []
      confidence = []
      times = []

      position = 0
      while position + window + longest <= samples.length
        normalized = cumulative_mean_difference(samples, position, window, shortest, longest)
        frequency, weight = evaluate(normalized, select_lag(normalized, shortest, longest), shortest, longest, rate)
        f0 << frequency
        confidence << weight
        times << (position / rate)
        position += hop
      end

      PitchTrack.new(f0: f0, confidence: confidence, times: times, hop_seconds: hop / rate)
    end

    def cumulative_mean_difference(samples, position, window, shortest, longest)
      raw = squared_difference(samples, position, window, shortest, longest)
      normalized = Array.new(longest + 1, 1.0)
      running = 0.0

      lag = shortest
      while lag <= longest
        running += raw[lag]
        normalized[lag] = running.zero? ? 1.0 : raw[lag] * (lag - shortest + 1) / running
        lag += 1
      end

      normalized
    end

    def squared_difference(samples, position, window, shortest, longest)
      raw = Array.new(longest + 1, 0.0)

      lag = shortest
      while lag <= longest
        total = 0.0
        index = 0
        while index < window
          delta = samples[position + index] - samples[position + index + lag]
          total += delta * delta
          index += 1
        end

        raw[lag] = total
        lag += 1
      end

      raw
    end

    def select_lag(normalized, shortest, longest)
      lag = shortest + 1
      while lag < longest
        return lag if normalized[lag] < @threshold && normalized[lag] <= normalized[lag + 1]

        lag += 1
      end

      global_minimum(normalized, shortest, longest)
    end

    def global_minimum(normalized, shortest, longest)
      best = shortest
      lowest = normalized[shortest]

      lag = shortest + 1
      while lag <= longest
        if normalized[lag] < lowest
          lowest = normalized[lag]
          best = lag
        end

        lag += 1
      end

      best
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
