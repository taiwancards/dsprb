# frozen_string_literal: true

module DSP
  class Mfcc
    DEFAULT_COEFFICIENTS = 13

    # Deprecated: the default size follows the frame length (size_for).
    DEFAULT_SIZE = 512

    DEFAULT_WINDOW_SECONDS = 0.025
    DEFAULT_HOP_SECONDS = 0.010

    attr_reader :filterbank, :spectrum, :coefficients

    # The smallest transform that holds a frame of this many samples.
    def self.size_for(length) = [1 << (Integer(length) - 1).bit_length, Fourier::Real::MINIMUM_SIZE].max

    def self.for(sample_rate:, size: nil, coefficients: DEFAULT_COEFFICIENTS, **options)
      size ||= size_for((sample_rate * DEFAULT_WINDOW_SECONDS).round)

      new(
        filterbank: MelFilterbank.new(sample_rate: sample_rate, size: size, **options),
        coefficients: coefficients
      )
    end

    def initialize(filterbank:, coefficients: DEFAULT_COEFFICIENTS, spectrum: nil)
      @filterbank = filterbank
      @coefficients = Integer(coefficients)
      @spectrum = spectrum || Spectrum.new(filterbank.size)

      Check.positive!(@coefficients, "coefficients")
      @dct = Dct::Two.for(@filterbank.filters, @coefficients)
      freeze
    end

    def call(power) = @dct.call(@filterbank.log_energies(power))

    def sequence(
      waveform,
      window_seconds: DEFAULT_WINDOW_SECONDS,
      hop_seconds: DEFAULT_HOP_SECONDS,
      window: Window::DEFAULT,
      preemphasis: Framing::DEFAULT_PREEMPHASIS
    )
      assert_rate!(waveform)

      length = waveform.seconds_to_samples(window_seconds)
      Check.at_least!(@spectrum.size, length, "FFT size")
      taper = Window.resolve(window).call(length)
      emphasized = preemphasis ? Framing.preemphasis(waveform.samples, coefficient: preemphasis) : waveform.samples

      Framing
        .frames(emphasized, window: length, hop: waveform.seconds_to_samples(hop_seconds))
        .map { |frame| call(@spectrum.power(Window.apply(frame, taper))) }
    end

    private

    def assert_rate!(waveform)
      return if waveform.sample_rate == @filterbank.sample_rate

      raise(
        ArgumentError,
        "waveform sample rate #{waveform.sample_rate} does not match the filterbank rate #{@filterbank.sample_rate}"
      )
    end
  end
end
