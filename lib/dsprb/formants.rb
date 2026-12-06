# frozen_string_literal: true

module DSP
  class Formants
    Peak = Data.define(:frequency, :amplitude, :bandwidth) do
      def initialize(frequency:, amplitude:, bandwidth: nil) = super
    end

    # Conventional ceiling for adult speech; the first four formants fall below it.
    DEFAULT_MAXIMUM_HZ = 5500.0
    DEFAULT_COUNT = 4

    # Deprecated and ignored.
    DEFAULT_RESOLUTION = 512
    DEFAULT_SEPARATION_HZ = 250.0

    # Praat's margin: a root this close to 0 Hz or Nyquist shapes the spectral slope.
    DEFAULT_EDGE_MARGIN_HZ = 50.0

    # Above the bandwidth of 99 % of F1 and F2 in recorded vowels, below that of the spare
    # pole pair a tenth-order fit leaves in the wide F1-F2 gap of [i].
    MAXIMUM_BANDWIDTH_HZ = 1000.0

    MINIMUM_SAMPLES = 40

    ENERGY_FLOOR = 1e-10
    LOG_FLOOR = 1e-18

    attr_reader :maximum_frequency, :count, :resolution, :separation, :edge_margin, :order

    def initialize(
      maximum_frequency: DEFAULT_MAXIMUM_HZ,
      count: DEFAULT_COUNT,
      resolution: DEFAULT_RESOLUTION,
      separation: DEFAULT_SEPARATION_HZ,
      edge_margin: DEFAULT_EDGE_MARGIN_HZ
    )
      @maximum_frequency = Float(maximum_frequency)
      @count = Integer(count)
      @resolution = Integer(resolution)
      @separation = Float(separation)
      @edge_margin = Float(edge_margin)

      Check.positive!(@count, "count")
      Check.at_least!(@resolution, 2, "resolution")
      Check.non_negative!(@edge_margin, "edge_margin")

      @order = (2 * @count) + 2
      freeze
    end

    def call(waveform) = peaks(waveform).map(&:frequency)

    def peaks(waveform)
      reduced = reduce(waveform)
      return [] if reduced.length < MINIMUM_SAMPLES

      model = fit(reduced)
      return [] if model.nil?

      resonances(model.coefficients, reduced.sample_rate).first(@count)
    end

    private

    def reduce(waveform) = Decimator.to(waveform, 2.0 * @maximum_frequency)

    def fit(waveform)
      windowed = Window.apply(waveform.samples, Window.hamming(waveform.length))
      correlation = Autocorrelation.call(Framing.preemphasis(windowed), @order)
      return nil if correlation[0] <= ENERGY_FLOOR

      Lpc.levinson(correlation, @order)
    end

    # A pole r e^{i w} of the predictor resonates at w fs / 2 pi with a
    # bandwidth of -ln(r) fs / pi.
    def resonances(coefficients, sample_rate)
      nyquist = sample_rate / 2.0

      Polynomial
        .roots(coefficients)
        .filter_map do |root|
          next unless root.imaginary > Float::EPSILON * root.abs

          frequency = root.arg * nyquist / Math::PI
          bandwidth = -Math.log(root.abs) * sample_rate / Math::PI
          next unless frequency > @edge_margin && frequency < nyquist - @edge_margin
          next unless bandwidth < MAXIMUM_BANDWIDTH_HZ

          Peak.new(frequency: frequency, amplitude: level(coefficients, root.arg), bandwidth: bandwidth)
        end
        .sort_by(&:frequency)
    end

    # ln 1 / |A(e^{i w})|^2, the all-pole envelope at the resonance.
    def level(coefficients, angle)
      real = 0.0
      imaginary = 0.0
      coefficients.each_with_index do |coefficient, lag|
        real += coefficient * Math.cos(angle * lag)
        imaginary -= coefficient * Math.sin(angle * lag)
      end

      total = (real * real) + (imaginary * imaginary)
      Math.log((total < Lpc::DENOMINATOR_FLOOR ? Lpc::UNBOUNDED_MAGNITUDE : 1.0 / total) + LOG_FLOOR)
    end
  end
end
