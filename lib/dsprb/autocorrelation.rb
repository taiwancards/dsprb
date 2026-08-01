# frozen_string_literal: true

module DSP
  module Autocorrelation
    module_function

    # Unbiased-denominator-free autocorrelation r[k] = sum_i x[i] x[i + k], k = 0..order.
    def call(frame, order)
      raise ArgumentError, "order must be non-negative, got #{order}" if order.negative?

      length = frame.length

      Array.new(order + 1) do |lag|
        total = 0.0
        index = 0
        limit = length - lag
        while index < limit
          total += frame[index] * frame[index + lag]
          index += 1
        end

        total
      end
    end
  end
end
