# frozen_string_literal: true

module DSP
  class Formants
    Peak = Data.define(:frequency, :amplitude)

    # Conventional ceiling for adult speech; the first four formants fall below it.
    DEFAULT_MAXIMUM_HZ = 5500.0
    DEFAULT_COUNT = 4
    DEFAULT_RESOLUTION = 512

    # One resonance can split into twin envelope peaks; closer pairs are merged.
    DEFAULT_SEPARATION_HZ = 250.0

    # Peaks pinned against the band edges are artifacts of the truncated envelope.
    DEFAULT_EDGE_MARGIN_HZ = 150.0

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

      @order = (2 * @count) + 2
      @envelope = Lpc::Envelope.for(points: @resolution, order: @order)
      freeze
    end

    def call(waveform) = peaks(waveform).map(&:frequency)

    def peaks(waveform)
      reduced = reduce(waveform)
      return [] if reduced.length < MINIMUM_SAMPLES

      model = fit(reduced)
      return [] if model.nil?

      merge(extrema(@envelope.call(model.coefficients), reduced.sample_rate)).first(@count)
    end

    private

    def reduce(waveform) = Decimator.to(waveform, 2.0 * @maximum_frequency)

    def fit(waveform)
      windowed = Window.apply(waveform.samples, Window.hamming(waveform.length))
      correlation = Autocorrelation.call(Framing.preemphasis(windowed), @order)
      return nil if correlation[0] <= ENERGY_FLOOR

      Lpc.levinson(correlation, @order)
    end

    def extrema(envelope, sample_rate)
      nyquist = sample_rate / 2.0
      span = envelope.length - 1
      found = []

      index = 1
      while index < span
        found << refine(envelope, index, nyquist, span) if rising?(envelope, index)
        index += 1
      end

      found.compact
    end

    def rising?(envelope, index)
      envelope[index] > envelope[index - 1] && envelope[index] >= envelope[index + 1]
    end

    def refine(envelope, index, nyquist, span)
      previous = Math.log(envelope[index - 1] + LOG_FLOOR)
      current = Math.log(envelope[index] + LOG_FLOOR)
      following = Math.log(envelope[index + 1] + LOG_FLOOR)
      frequency = nyquist * (index + Parabolic.vertex_offset(previous, current, following)) / span
      return nil unless frequency > @edge_margin && frequency < nyquist - @edge_margin

      Peak.new(frequency: frequency, amplitude: current)
    end

    def merge(found)
      found.sort_by(&:frequency).each_with_object([]) do |peak, merged|
        if merged.any? && (peak.frequency - merged.last.frequency) < @separation
          merged[-1] = peak if peak.amplitude > merged.last.amplitude
        else
          merged << peak
        end
      end
    end
  end
end
