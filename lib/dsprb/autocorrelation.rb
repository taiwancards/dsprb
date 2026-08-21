# frozen_string_literal: true

module DSP
  module Autocorrelation
    module_function

    # r[k] = sum_i x[i] x[i + k], k = 0..order, without a denominator.
    def call(frame, order)
      Check.non_negative!(order, "order")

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
