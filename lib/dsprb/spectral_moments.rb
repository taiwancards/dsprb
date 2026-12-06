# frozen_string_literal: true

module DSP
  SpectralMoments = Data.define(:centroid, :spread, :skewness, :kurtosis)

  class SpectralMoments
    # Below this the band carries no measurable energy and the moments are undefined.
    ENERGY_FLOOR = 1e-12
    VARIANCE_FLOOR = 1e-12

    # Fricative energy sits well above the voiced band, so the default window starts high.
    DEFAULT_LOW_HZ = 500.0

    # Keeps the anti-aliasing roll-off out of the measured band.
    HIGH_MARGIN_HZ = 200.0

    def self.zero = new(centroid: 0.0, spread: 0.0, skewness: 0.0, kurtosis: 0.0)

    def self.of(power, sample_rate:, size:, low: DEFAULT_LOW_HZ, high: nil)
      ceiling = high || ((sample_rate / 2.0) - HIGH_MARGIN_HZ)
      frequencies, weights, total = collect(power, sample_rate, size, low, ceiling)
      return zero if total <= ENERGY_FLOOR

      centroid = frequencies.each_with_index.sum { |frequency, index| frequency * weights[index] } / total
      from_central_moments(centroid, central_moments(frequencies, weights, centroid, total))
    end

    def self.collect(power, sample_rate, size, low, high)
      frequencies = []
      weights = []
      total = 0.0

      index = 0
      while index < power.length
        frequency = index * sample_rate / size.to_f
        if frequency >= low && frequency <= high
          frequencies << frequency
          weights << power[index]
          total += power[index]
        end

        index += 1
      end

      [frequencies, weights, total]
    end

    def self.central_moments(frequencies, weights, centroid, total)
      second = 0.0
      third = 0.0
      fourth = 0.0

      index = 0
      while index < frequencies.length
        deviation = frequencies[index] - centroid
        squared = deviation * deviation
        weight = weights[index]
        second += weight * squared
        third += weight * squared * deviation
        fourth += weight * squared * squared
        index += 1
      end

      [second / total, third / total, fourth / total]
    end

    # Kurtosis is reported in excess form, so a Gaussian spectrum yields zero.
    def self.from_central_moments(centroid, moments)
      second, third, fourth = moments
      deviation = Math.sqrt([second, VARIANCE_FLOOR].max)

      new(
        centroid: centroid,
        spread: deviation,
        skewness: third / (deviation ** 3),
        kurtosis: (fourth / (deviation ** 4)) - 3.0
      )
    end

    private_class_method :collect, :central_moments, :from_central_moments
  end
end
