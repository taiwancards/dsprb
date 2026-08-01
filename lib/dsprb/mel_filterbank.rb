# frozen_string_literal: true

module DSP
  class MelFilterbank
    Band = Data.define(:offset, :weights) do
      def length = weights.length
    end

    DEFAULT_FILTERS = 26
    DEFAULT_LOW_HZ = 50.0

    # Keeps the logarithm of a band that collected no energy finite.
    ENERGY_FLOOR = 1e-12

    attr_reader :sample_rate, :size, :filters, :low, :high, :warp, :bands

    # warp rescales the band centers for vocal tract length normalization:
    # values above 1 shift the bank upwards, suiting shorter vocal tracts.
    def initialize(sample_rate:, size:, filters: DEFAULT_FILTERS, low: DEFAULT_LOW_HZ, high: nil, warp: 1.0)
      @sample_rate = Float(sample_rate)
      @size = Integer(size)
      @filters = Integer(filters)
      @low = Float(low)
      @high = Float(high || (@sample_rate / 2.0))
      @warp = Float(warp)

      validate!
      @bands = build_bands.freeze
      freeze
    end

    def energies(power)
      @bands.map do |band|
        weights = band.weights
        offset = band.offset
        total = 0.0
        index = 0
        while index < weights.length
          total += weights[index] * power[offset + index]
          index += 1
        end

        total
      end
    end

    def log_energies(power) = energies(power).map { |value| Math.log([value, ENERGY_FLOOR].max) }

    def center_frequencies = @centers

    private

    def validate!
      raise ArgumentError, "filters must be positive, got #{@filters}" unless @filters.positive?
      raise ArgumentError, "warp must be positive, got #{@warp}" unless @warp.positive?
      raise ArgumentError, "low must be below high, got #{@low} and #{@high}" unless @low < @high
    end

    def build_bands
      edges = mel_spaced_edges
      @centers = edges[1..-2].freeze
      bins = edges.map { |frequency| ((@size + 1) * frequency / @sample_rate).floor }
      highest = (@size / 2)

      (0...@filters).map do |filter|
        left = [bins[filter], 0].max
        right = [bins[filter + 2], highest].min
        center = bins[filter + 1].clamp(left + 1, [right - 1, left + 1].max)

        Band.new(offset: left, weights: triangle(left, center, right).freeze)
      end
    end

    def mel_spaced_edges
      low_mel = Scales.hz_to_mel(@low)
      high_mel = Scales.hz_to_mel(@high)
      span = high_mel - low_mel

      Array.new(@filters + 2) do |index|
        Scales.mel_to_hz(low_mel + (span * index / (@filters + 1).to_f)) * @warp
      end
    end

    def triangle(left, center, right)
      (left..right).map do |bin|
        if bin < center
          (bin - left).to_f / [center - left, 1].max
        elsif bin == center
          1.0
        else
          (right - bin).to_f / [right - center, 1].max
        end
      end
    end
  end
end
