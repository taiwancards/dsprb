# frozen_string_literal: true

module DSP
  module Fourier
    class Radix2
      attr_reader :size

      def initialize(size)
        @size = Integer(size)
        raise ArgumentError, "FFT size must be a positive power of two, got #{@size}" unless power_of_two?(@size)

        @stages = build_stages(@size)
        freeze
      end

      def call(real, imaginary)
        assert_size!(real, imaginary)
        permute(real, imaginary)

        span = 2
        while span <= @size
          cosines, sines = @stages[span]
          half = span / 2
          block = 0
          while block < @size
            index = 0
            while index < half
              butterfly(real, imaginary, block + index, half, cosines[index], sines[index])
              index += 1
            end

            block += span
          end

          span <<= 1
        end

        [real, imaginary]
      end

      private

      def power_of_two?(value) = value.positive? && (value & (value - 1)).zero?

      def build_stages(size)
        stages = {}
        span = 2
        while span <= size
          half = span / 2
          cosines = Array.new(half)
          sines = Array.new(half)
          index = 0
          while index < half
            angle = -2.0 * Math::PI * index / span
            cosines[index] = Math.cos(angle)
            sines[index] = Math.sin(angle)
            index += 1
          end

          stages[span] = [cosines.freeze, sines.freeze]
          span <<= 1
        end

        stages.freeze
      end

      def assert_size!(real, imaginary)
        return if real.length == @size && imaginary.length == @size

        raise ArgumentError, "expected two buffers of length #{@size}, got #{real.length} and #{imaginary.length}"
      end

      def permute(real, imaginary)
        target = 0
        source = 1
        while source < @size
          bit = @size >> 1
          while (target & bit) != 0
            target ^= bit
            bit >>= 1
          end

          target |= bit
          if source < target
            real[source], real[target] = real[target], real[source]
            imaginary[source], imaginary[target] = imaginary[target], imaginary[source]
          end

          source += 1
        end
      end

      def butterfly(real, imaginary, top, half, cosine, sine)
        bottom = top + half
        real_bottom = real[bottom]
        imaginary_bottom = imaginary[bottom]
        rotated_real = (real_bottom * cosine) - (imaginary_bottom * sine)
        rotated_imaginary = (real_bottom * sine) + (imaginary_bottom * cosine)

        real[bottom] = real[top] - rotated_real
        imaginary[bottom] = imaginary[top] - rotated_imaginary
        real[top] += rotated_real
        imaginary[top] += rotated_imaginary
      end
    end
  end
end
