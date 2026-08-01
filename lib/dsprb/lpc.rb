# frozen_string_literal: true

module DSP
  module Lpc
    # Below this the all-pole denominator is treated as a pole on the unit circle.
    DENOMINATOR_FLOOR = 1e-18

    UNBOUNDED_MAGNITUDE = 1e9

    Model = Data.define(:coefficients, :error) do
      def order = coefficients.length - 1

      # Magnitude of the all-pole transfer function 1 / |A(e^{i w})|^2 sampled
      # over [0, pi], the spectral envelope the predictor implies.
      def envelope(points:)
        raise ArgumentError, "points must be at least two, got #{points}" unless points >= 2

        span = points - 1

        Array.new(points) do |index|
          real, imaginary = response(Math::PI * index / span)
          denominator = (real * real) + (imaginary * imaginary)
          denominator < DENOMINATOR_FLOOR ? UNBOUNDED_MAGNITUDE : 1.0 / denominator
        end
      end

      private

      def response(omega)
        real = 0.0
        imaginary = 0.0
        index = 0
        while index < coefficients.length
          angle = -omega * index
          real += coefficients[index] * Math.cos(angle)
          imaginary += coefficients[index] * Math.sin(angle)
          index += 1
        end

        [real, imaginary]
      end
    end

    module_function

    def solve(frame, order:) = levinson(Autocorrelation.call(frame, order), order)

    # Levinson-Durbin recursion: solves the Yule-Walker system in O(order^2),
    # stopping early when a reflection coefficient leaves the unit circle.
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
