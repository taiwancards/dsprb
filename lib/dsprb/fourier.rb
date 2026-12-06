# frozen_string_literal: true

module DSP
  module Fourier
    class Radix2
      attr_reader :size

      def initialize(size)
        @size = Check.power_of_two!(Integer(size), "FFT size")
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
              top = block + index
              bottom = top + half
              cosine = cosines[index]
              sine = sines[index]
              real_bottom = real[bottom]
              imaginary_bottom = imaginary[bottom]
              rotated_real = (real_bottom * cosine) - (imaginary_bottom * sine)
              rotated_imaginary = (real_bottom * sine) + (imaginary_bottom * cosine)

              real[bottom] = real[top] - rotated_real
              imaginary[bottom] = imaginary[top] - rotated_imaginary
              real[top] += rotated_real
              imaginary[top] += rotated_imaginary
              index += 1
            end

            block += span
          end

          span <<= 1
        end

        [real, imaginary]
      end

      private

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
    end

    # Transform of a real signal. The even and odd samples are packed into one
    # complex sequence of half the length and untangled afterwards, so a real
    # frame costs about half of the complex transform.
    class Real
      MINIMUM_SIZE = 4

      attr_reader :size, :bins

      def initialize(size)
        @size = Check.power_of_two!(Check.at_least!(Integer(size), MINIMUM_SIZE, "size"), "FFT size")
        @half = @size / 2
        @inner = Radix2.new(@half)
        @bins = @half + 1
        @cosines = Array.new(@half) { |bin| Math.cos(-Math::PI * bin / @half) }.freeze
        @sines = Array.new(@half) { |bin| Math.sin(-Math::PI * bin / @half) }.freeze
        freeze
      end

      # Bins 0..size/2, the non-redundant half. The frame is read up to size
      # samples and zero padded.
      def call(frame)
        real, imaginary = pack(frame)
        @inner.call(real, imaginary)
        untangle(real, imaginary)
      end

      def power(frame)
        real, imaginary = call(frame)

        Array.new(@bins) { |bin| (real[bin] * real[bin]) + (imaginary[bin] * imaginary[bin]) }
      end

      private

      def pack(frame)
        real = Array.new(@half, 0.0)
        imaginary = Array.new(@half, 0.0)
        limit = frame.length < @size ? frame.length : @size
        index = 0
        while index < limit
          if index.even?
            real[index >> 1] = frame[index].to_f
          else
            imaginary[index >> 1] = frame[index].to_f
          end

          index += 1
        end

        [real, imaginary]
      end

      def untangle(real, imaginary)
        out_real = Array.new(@bins)
        out_imaginary = Array.new(@bins)

        bin = 0
        while bin <= @half
          low = bin == @half ? 0 : bin
          high = (@half - bin) % @half

          even_real = (real[low] + real[high]) * 0.5
          even_imaginary = (imaginary[low] - imaginary[high]) * 0.5
          odd_real = (imaginary[low] + imaginary[high]) * 0.5
          odd_imaginary = (real[high] - real[low]) * 0.5

          # The Nyquist twiddle is -1, which a half length table cannot hold.
          cosine = bin == @half ? -1.0 : @cosines[bin]
          sine = bin == @half ? 0.0 : @sines[bin]

          out_real[bin] = even_real + ((odd_real * cosine) - (odd_imaginary * sine))
          out_imaginary[bin] = even_imaginary + ((odd_real * sine) + (odd_imaginary * cosine))
          bin += 1
        end

        [out_real, out_imaginary]
      end
    end
  end
end
