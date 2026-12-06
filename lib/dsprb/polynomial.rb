# frozen_string_literal: true

module DSP
  module Polynomial
    MAXIMUM_ITERATIONS = 100
    TOLERANCE = 1e-12

    # Rotates the starting circle off the real axis, where the roots of a real
    # polynomial come in conjugate pairs and a symmetric start would stall.
    STARTING_ANGLE = 0.4

    module_function

    # Roots of c[0] z^n + c[1] z^(n-1) + ... + c[n] by the Aberth-Ehrlich
    # iteration from a fixed circle whose radius is the geometric mean of the
    # root moduli. Each root is updated in place as soon as its correction is
    # known, and the walk stops when the largest relative correction is below
    # the tolerance or after a fixed number of sweeps.
    def roots(coefficients)
      leading = coefficients.index { |value| !value.zero? }
      return [] if leading.nil?

      trailing = coefficients.rindex { |value| !value.zero? }
      zeros = Array.new(coefficients.length - 1 - trailing) { Complex(0.0, 0.0) }
      monic = coefficients[leading..trailing].map { |value| value.to_f / coefficients[leading] }
      degree = monic.length - 1
      return zeros if degree.zero?

      real, imaginary = start(monic, degree)
      iterate(monic, degree, real, imaginary)

      Array.new(degree) { |index| Complex(real[index], imaginary[index]) } + zeros
    end

    def start(monic, degree)
      radius = monic[degree].abs ** (1.0 / degree)
      angles = Array.new(degree) { |index| (2.0 * Math::PI * index / degree) + STARTING_ANGLE }

      [angles.map { |angle| radius * Math.cos(angle) }, angles.map { |angle| radius * Math.sin(angle) }]
    end

    def iterate(monic, degree, real, imaginary)
      sweep = 0
      while sweep < MAXIMUM_ITERATIONS
        largest = 0.0
        root = 0
        while root < degree
          correction = correct(monic, degree, real, imaginary, root)
          largest = correction if correction > largest
          root += 1
        end

        break if largest < TOLERANCE

        sweep += 1
      end
    end

    # Newton's ratio p/p' from one Horner pass, then Aberth's repulsion from
    # the other estimates. Returns the size of the step relative to the root.
    def correct(monic, degree, real, imaginary, root)
      at_real = real[root]
      at_imaginary = imaginary[root]

      value_real = 1.0
      value_imaginary = 0.0
      slope_real = 0.0
      slope_imaginary = 0.0
      index = 1
      while index <= degree
        next_slope = (slope_real * at_real) - (slope_imaginary * at_imaginary) + value_real
        slope_imaginary = (slope_real * at_imaginary) + (slope_imaginary * at_real) + value_imaginary
        slope_real = next_slope
        next_value = (value_real * at_real) - (value_imaginary * at_imaginary) + monic[index]
        value_imaginary = (value_real * at_imaginary) + (value_imaginary * at_real)
        value_real = next_value
        index += 1
      end

      slope_norm = (slope_real * slope_real) + (slope_imaginary * slope_imaginary)
      return 0.0 if slope_norm.zero?

      ratio_real = ((value_real * slope_real) + (value_imaginary * slope_imaginary)) / slope_norm
      ratio_imaginary = ((value_imaginary * slope_real) - (value_real * slope_imaginary)) / slope_norm

      repulsion_real = 0.0
      repulsion_imaginary = 0.0
      other = 0
      while other < degree
        unless other == root
          gap_real = at_real - real[other]
          gap_imaginary = at_imaginary - imaginary[other]
          gap_norm = (gap_real * gap_real) + (gap_imaginary * gap_imaginary)
          unless gap_norm.zero?
            repulsion_real += gap_real / gap_norm
            repulsion_imaginary -= gap_imaginary / gap_norm
          end
        end

        other += 1
      end

      divisor_real = 1.0 - ((ratio_real * repulsion_real) - (ratio_imaginary * repulsion_imaginary))
      divisor_imaginary = -((ratio_real * repulsion_imaginary) + (ratio_imaginary * repulsion_real))
      divisor_norm = (divisor_real * divisor_real) + (divisor_imaginary * divisor_imaginary)
      if divisor_norm.zero?
        step_real = ratio_real
        step_imaginary = ratio_imaginary
      else
        step_real = ((ratio_real * divisor_real) + (ratio_imaginary * divisor_imaginary)) / divisor_norm
        step_imaginary = ((ratio_imaginary * divisor_real) - (ratio_real * divisor_imaginary)) / divisor_norm
      end

      real[root] = at_real - step_real
      imaginary[root] = at_imaginary - step_imaginary

      step = (step_real * step_real) + (step_imaginary * step_imaginary)
      Math.sqrt(step / ((at_real * at_real) + (at_imaginary * at_imaginary)))
    end

    private_class_method :start, :iterate, :correct
  end
end
