# frozen_string_literal: true

module DSP
  class Decimator
    # An odd tap count keeps the FIR linear phase, so decimation adds no group delay skew.
    DEFAULT_TAPS = 31

    # Cutoff as a fraction of the decimated sample rate, leaving a transition margin below Nyquist.
    CUTOFF_RATIO = 0.45

    attr_reader :factor, :taps, :kernel

    def self.factor_for(sample_rate, target) = [(sample_rate / target).floor, 1].max

    def initialize(factor, taps: DEFAULT_TAPS)
      @factor = Integer(factor)
      @taps = Integer(taps)

      raise ArgumentError, "factor must be at least one, got #{@factor}" unless @factor >= 1
      raise ArgumentError, "taps must be a positive odd number, got #{@taps}" unless @taps.positive? && @taps.odd?

      @middle = (@taps - 1) / 2
      @kernel = build_kernel.freeze
      freeze
    end

    def call(waveform)
      return waveform if @factor == 1

      Waveform.new(samples: filter(waveform.samples), sample_rate: waveform.sample_rate / @factor)
    end

    private

    def build_kernel
      cutoff = CUTOFF_RATIO / @factor
      taper = Window.hamming(@taps)

      raw = Array.new(@taps) do |index|
        offset = index - @middle
        sinc = if offset.zero?
          2.0 * cutoff
        else
          Math.sin(2.0 * Math::PI * cutoff * offset) / (Math::PI * offset)
        end

        sinc * taper[index]
      end

      total = raw.sum
      raw.map { |value| value / total }
    end

    def filter(samples)
      out = []
      position = 0
      while position < samples.length
        total = 0.0
        tap = 0
        while tap < @taps
          index = position + tap - @middle
          total += @kernel[tap] * samples[index] if index >= 0 && index < samples.length
          tap += 1
        end

        out << total
        position += @factor
      end

      out
    end
  end
end
