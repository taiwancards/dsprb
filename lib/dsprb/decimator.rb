# frozen_string_literal: true

module DSP
  class Decimator
    # An odd tap count centers the symmetric kernel on a sample, so the output is not shifted in time.
    DEFAULT_TAPS = 31

    # Cutoff as a fraction of the decimated rate, leaving a transition margin below Nyquist.
    CUTOFF_RATIO = 0.45

    extend Prepared

    attr_reader :factor, :taps, :kernel

    def self.factor_for(sample_rate, target) = [(sample_rate / target).floor, 1].max

    def self.for(factor, taps: DEFAULT_TAPS) = prepared([factor, taps]) { new(factor, taps: taps) }

    def self.to(waveform, target, taps: DEFAULT_TAPS)
      self.for(factor_for(waveform.sample_rate, target), taps: taps).call(waveform)
    end

    def initialize(factor, taps: DEFAULT_TAPS)
      @factor = Check.at_least!(Integer(factor), 1, "factor")
      @taps = Integer(taps)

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
        sinc = offset.zero? ? 2.0 * cutoff : Math.sin(2.0 * Math::PI * cutoff * offset) / (Math::PI * offset)
        sinc * taper[index]
      end

      total = raw.sum
      raw.map { |value| value / total }
    end

    # Only the first and last few outputs reach past the signal, so the bound
    # test is hoisted out of the interior and paid for by those alone.
    def filter(samples)
      length = samples.length
      kernel = @kernel
      taps = @taps
      out = Array.new((length + @factor - 1) / @factor)

      cursor = 0
      position = 0
      while position < length
        first = position - @middle
        total = 0.0
        if first >= 0 && first + taps <= length
          tap = 0
          while tap < taps
            total += kernel[tap] * samples[first + tap]
            tap += 1
          end
        else
          tap = 0
          while tap < taps
            index = first + tap
            total += kernel[tap] * samples[index] if index >= 0 && index < length
            tap += 1
          end
        end

        out[cursor] = total
        cursor += 1
        position += @factor
      end

      out
    end
  end
end
