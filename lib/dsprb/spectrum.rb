# frozen_string_literal: true

module DSP
  class Spectrum
    attr_reader :size, :bins, :transform

    def initialize(size, transform: nil)
      @size = Integer(size)
      @transform = transform || Fourier::Radix2.new(@size)
      @bins = (@size / 2) + 1
      freeze
    end

    def power(frame)
      real = Array.new(@size, 0.0)
      imaginary = Array.new(@size, 0.0)
      limit = [frame.length, @size].min
      index = 0
      while index < limit
        real[index] = frame[index].to_f
        index += 1
      end

      @transform.call(real, imaginary)

      Array.new(@bins) { |bin| (real[bin] * real[bin]) + (imaginary[bin] * imaginary[bin]) }
    end

    def magnitude(frame) = power(frame).map { |value| Math.sqrt(value) }

    def frequencies(sample_rate) = Array.new(@bins) { |bin| bin * sample_rate / @size.to_f }

    def bin_of(frequency, sample_rate) = (frequency * @size / sample_rate.to_f).round
  end
end
