# frozen_string_literal: true

module DSP
  module Lpc
    DENOMINATOR_FLOOR = 1e-18
    UNBOUNDED_MAGNITUDE = 1e9

    # Samples 1 / |A(e^{i w})|^2 over [0, pi] on a fixed grid. Squaring the
    # polynomial first leaves a sum over its autocorrelation, which is real and
    # even, so only cosines remain and the grid precomputes once:
    #
    #   |A(w)|^2 = c[0] + 2 sum_{m=1..order} c[m] cos(w m)
    class Envelope
      extend Prepared

      attr_reader :points, :order

      def self.for(points:, order:) = prepared([points, order]) { new(points: points, order: order) }

      def initialize(points:, order:)
        @points = Check.at_least!(Integer(points), 2, "points")
        @order = Check.non_negative!(Integer(order), "order")

        span = (@points - 1).to_f
        @cosines = Array
          .new(@points) do |point|
            Array.new(@order + 1) { |lag| Math.cos(Math::PI * point * lag / span) }.freeze
          end
          .freeze
        freeze
      end

      def call(coefficients)
        highest = coefficients.length - 1
        if highest > @order
          raise ArgumentError, "expected at most #{@order + 1} coefficients, got #{coefficients.length}"
        end

        correlation = Autocorrelation.call(coefficients, highest)
        out = Array.new(@points)

        point = 0
        while point < @points
          row = @cosines[point]
          total = correlation[0]
          lag = 1
          while lag <= highest
            total += 2.0 * correlation[lag] * row[lag]
            lag += 1
          end

          out[point] = total < DENOMINATOR_FLOOR ? UNBOUNDED_MAGNITUDE : 1.0 / total
          point += 1
        end

        out
      end
    end

    Model = Data.define(:coefficients, :error) do
      def order = coefficients.length - 1

      def envelope(points:) = Envelope.for(points: points, order: order).call(coefficients)
    end

    module_function

    def solve(frame, order:) = levinson(Autocorrelation.call(frame, order), order)

    # Levinson-Durbin recursion, O(order^2), stopping early when a reflection
    # coefficient leaves the unit circle.
    def levinson(autocorrelation, order)
      coefficients = Array.new(order + 1, 0.0)
      coefficients[0] = 1.0
      error = autocorrelation[0].to_f
      return Model.new(coefficients: coefficients, error: 0.0) unless error.positive?

      (1..order).each do |step|
        total = autocorrelation[step]
        (1...step).each { |index| total += coefficients[index] * autocorrelation[step - index] }
        reflection = -total / error
        return Model.new(coefficients: coefficients, error: error) if reflection.abs >= 1.0

        coefficients = advance(coefficients, step, reflection)
        error *= 1.0 - (reflection * reflection)
        return Model.new(coefficients: coefficients, error: error) unless error.positive?
      end

      Model.new(coefficients: coefficients, error: error)
    end

    def advance(coefficients, step, reflection)
      updated = coefficients.dup
      (1...step).each { |index| updated[index] = coefficients[index] + (reflection * coefficients[step - index]) }
      updated[step] = reflection
      updated
    end
  end
end
