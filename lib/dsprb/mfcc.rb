# frozen_string_literal: true

module DSP
  class Mfcc
    DEFAULT_COEFFICIENTS = 13
    DEFAULT_SIZE = 512
    DEFAULT_WINDOW_SECONDS = 0.025
    DEFAULT_HOP_SECONDS = 0.010

    attr_reader :filterbank, :spectrum, :coefficients

    def self.for(sample_rate:, size: DEFAULT_SIZE, coefficients: DEFAULT_COEFFICIENTS, **options)
      new(
        filterbank: MelFilterbank.new(sample_rate: sample_rate, size: size, **options),
        coefficients: coefficients
      )
    end

    def initialize(filterbank:, coefficients: DEFAULT_COEFFICIENTS, spectrum: nil)
      @filterbank = filterbank
      @coefficients = Integer(coefficients)
      @spectrum = spectrum || Spectrum.new(filterbank.size)

      raise ArgumentError, "coefficients must be positive, got #{@coefficients}" unless @coefficients.positive?

      freeze
    end

    def call(power) = Dct.two(@filterbank.log_energies(power), @coefficients)

    def sequence(
      waveform,
      window_seconds: DEFAULT_WINDOW_SECONDS,
      hop_seconds: DEFAULT_HOP_SECONDS,
      window: Window::DEFAULT,
      preemphasis: Framing::DEFAULT_PREEMPHASIS
    )
      assert_rate!(waveform)

      length = waveform.seconds_to_samples(window_seconds)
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
