# frozen_string_literal: true

module DSP
  module Dct
    module_function

    # Unnormalized DCT-II: X[k] = sum_i x[i] cos(pi k (i + 1/2) / N).
    def two(values, count)
      length = values.length
      raise ArgumentError, "count must be positive, got #{count}" unless count.positive?

      Array.new(count) do |coefficient|
        total = 0.0
        index = 0
        while index < length
          total += values[index] * Math.cos(Math::PI * coefficient * (index + 0.5) / length)
          index += 1
        end

        total
      end
    end
  end
end
