# frozen_string_literal: true

module DSP
  module Dct
    # X[k] = sum_i x[i] cos(pi k (i + 1/2) / N), unnormalized DCT-II.
    class Two
      extend Prepared

      attr_reader :length, :count

      def self.for(length, count) = prepared([length, count]) { new(length, count) }

      def initialize(length, count)
        @length = Check.positive!(Integer(length), "length")
        @count = Check.positive!(Integer(count), "count")

        @basis = Array
          .new(@count) do |coefficient|
            Array.new(@length) { |index| Math.cos(Math::PI * coefficient * (index + 0.5) / @length) }.freeze
          end
          .freeze
        freeze
      end

      def call(values)
        Array.new(@count) do |coefficient|
          row = @basis[coefficient]
          total = 0.0
          index = 0
          while index < @length
            total += values[index] * row[index]
            index += 1
          end

          total
        end
      end
    end

    module_function

    def two(values, count) = Two.for(values.length, count).call(values)
  end
end
