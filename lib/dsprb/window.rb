# frozen_string_literal: true

module DSP
  module Window
    # w[i] = sum_k (-1)^k a_k cos(2 pi k i / (N - 1)).
    HAMMING = [0.54, 0.46].freeze
    HANN = [0.5, 0.5].freeze
    BLACKMAN = [0.42, 0.5, 0.08].freeze

    extend Prepared

    module_function

    def rectangular(length)
      assert_length!(length)

      Window.prepared([:rectangular, length]) { Array.new(length, 1.0).freeze }
    end

    def hamming(length) = cosine_sum(length, HAMMING)

    def hann(length) = cosine_sum(length, HANN)

    def blackman(length) = cosine_sum(length, BLACKMAN)

    def cosine_sum(length, coefficients)
      assert_length!(length)

      Window.prepared([:cosine_sum, length, coefficients]) { build_cosine_sum(length, coefficients).freeze }
    end

    def build_cosine_sum(length, coefficients)
      return [1.0] if length == 1

      span = (length - 1).to_f
      terms = coefficients.length

      Array.new(length) do |index|
        phase = 2.0 * Math::PI * index / span
        total = 0.0
        term = 0
        while term < terms
          total += (term.even? ? coefficients[term] : -coefficients[term]) * Math.cos(term * phase)
          term += 1
        end

        total
      end
    end

    def apply(frame, window) = Array.new(frame.length) { |index| frame[index] * window[index] }

    def assert_length!(length)
      return if length.is_a?(Integer) && length.positive?

      raise ArgumentError, "window length must be a positive Integer, got #{length.inspect}"
    end

    REGISTRY = {
      rectangular: method(:rectangular),
      hamming: method(:hamming),
      hann: method(:hann),
      blackman: method(:blackman)
    }.freeze

    DEFAULT = :hamming

    def resolve(window) = Resolver.call(window, REGISTRY, "window")
  end
end
