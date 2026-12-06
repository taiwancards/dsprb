# frozen_string_literal: true

module DSP
  class Spectrum
    attr_reader :size, :bins, :transform

    # Defaults to the real-input transform; a complex one such as
    # Fourier::Radix2 may be injected instead.
    def initialize(size, transform: nil)
      @size = Check.power_of_two!(Integer(size), "FFT size")
      @bins = (@size / 2) + 1
      @transform = transform || Fourier::Real.new(@size)
      @real_input = @transform.respond_to?(:power)
      freeze
    end

    def power(frame) = @real_input ? @transform.power(frame) : complex_power(frame)

    def magnitude(frame) = power(frame).map { |value| Math.sqrt(value) }

    def frequencies(sample_rate) = Array.new(@bins) { |bin| bin * sample_rate / @size.to_f }

    def bin_of(frequency, sample_rate) = (frequency * @size / sample_rate.to_f).round

    private

    def complex_power(frame)
      real = Array.new(@size, 0.0)
      imaginary = Array.new(@size, 0.0)
      limit = frame.length < @size ? frame.length : @size
      index = 0
      while index < limit
        real[index] = frame[index].to_f
        index += 1
      end

      @transform.call(real, imaginary)

      Array.new(@bins) { |bin| (real[bin] * real[bin]) + (imaginary[bin] * imaginary[bin]) }
    end
  end
end
