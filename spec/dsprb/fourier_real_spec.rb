# frozen_string_literal: true

RSpec.describe DSP::Fourier::Real do
  subject(:transform) { described_class.new(32) }

  let(:random) { Random.new(20260821) }

  def random_frame(length) = Array.new(length) { random.rand(-1.0..1.0) }

  def complex_reference(frame, size)
    real = Array.new(size, 0.0)
    imaginary = Array.new(size, 0.0)
    frame.first(size).each_with_index { |value, index| real[index] = value }
    DSP::Fourier::Radix2.new(size).call(real, imaginary)

    [real, imaginary]
  end

  describe "#call" do
    it "matches the complex transform of the same real input" do
      frame = random_frame(32)
      expected_real, expected_imaginary = complex_reference(frame, 32)
      real, imaginary = transform.call(frame)

      real.each_with_index { |value, bin| expect(value).to(be_within(1e-9).of(expected_real[bin])) }
      imaginary.each_with_index { |value, bin| expect(value).to(be_within(1e-9).of(expected_imaginary[bin])) }
    end

    it "returns the non-redundant half of the spectrum" do
      real, imaginary = transform.call(random_frame(32))

      expect(real.length).to(eq(17))
      expect(imaginary.length).to(eq(17))
    end

    it "places a real signal's direct current bin on the sum of the samples" do
      frame = random_frame(32)
      real, imaginary = transform.call(frame)

      expect(real.first).to(be_within(1e-9).of(frame.sum))
      expect(imaginary.first).to(be_within(1e-12).of(0.0))
    end

    # The Nyquist twiddle is -1 and cannot be read from a half length table,
    # so it is the one bin a packed real transform is likely to get wrong.
    it "resolves the Nyquist bin as the alternating sum" do
      frame = random_frame(32)
      expected = frame.each_with_index.sum { |value, index| index.even? ? value : -value }
      real, imaginary = transform.call(frame)

      expect(real.last).to(be_within(1e-9).of(expected))
      expect(imaginary.last).to(be_within(1e-12).of(0.0))
    end

    it "agrees with the complex transform bin by bin over several sizes" do
      [4, 8, 64, 256].each do |size|
        frame = random_frame(size)
        expected_real, expected_imaginary = complex_reference(frame, size)
        real, imaginary = described_class.new(size).call(frame)

        (0..(size / 2)).each do |bin|
          expect(real[bin]).to(be_within(1e-9).of(expected_real[bin]))
          expect(imaginary[bin]).to(be_within(1e-9).of(expected_imaginary[bin]))
        end
      end
    end

    it "zero-pads a frame shorter than the transform" do
      real, = transform.call([2.0])

      expect(real).to(all(be_within(1e-12).of(2.0)))
    end

    it "truncates a frame longer than the transform" do
      long = Array.new(100) { |index| index < 32 ? 1.0 : 9.0 }

      expect(transform.call(long).first.first).to(be_within(1e-9).of(32.0))
    end
  end

  describe "#power" do
    it "is the squared magnitude of the transform" do
      frame = random_frame(32)
      real, imaginary = transform.call(frame)

      transform.power(frame).each_with_index do |value, bin|
        expect(value).to(be_within(1e-9).of((real[bin] ** 2) + (imaginary[bin] ** 2)))
      end
    end

    it "peaks at the bin of a tone on a bin center" do
      frame = Array.new(32) { |index| Math.cos(2.0 * Math::PI * 5 * index / 32) }

      expect(transform.power(frame).each_with_index.max_by(&:first).last).to(eq(5))
    end
  end

  describe "construction" do
    it "rejects an odd size whose half is a power of two" do
      expect { described_class.new(1025) }.to(raise_error(ArgumentError, /power of two, got 1025/))
    end

    it "rejects a size below the minimum" do
      expect { described_class.new(2) }.to(raise_error(ArgumentError, /at least/))
    end

    it "rejects a size that is not a power of two" do
      expect { described_class.new(12) }.to(raise_error(ArgumentError, /power of two/))
    end

    it "reports the bin count" do
      expect(transform.bins).to(eq(17))
    end

    it "is immutable" do
      expect(transform).to(be_frozen)
    end
  end
end
