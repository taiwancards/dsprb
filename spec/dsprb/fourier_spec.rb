# frozen_string_literal: true

RSpec.describe DSP::Fourier::Radix2 do
  subject(:transform) { described_class.new(16) }

  let(:random) { Random.new(20260801) }

  def random_buffer(length) = Array.new(length) { random.rand(-1.0..1.0) }

  describe "#call" do
    it "matches a naive discrete Fourier transform" do
      real = random_buffer(16)
      imaginary = random_buffer(16)
      expected = naive_dft(real, imaginary)

      transform.call(real, imaginary)

      expected.each_with_index do |(expected_real, expected_imaginary), bin|
        expect(real[bin]).to(be_within(1e-9).of(expected_real))
        expect(imaginary[bin]).to(be_within(1e-9).of(expected_imaginary))
      end
    end

    it "matches a naive transform for a purely real input" do
      real = random_buffer(32)
      expected = naive_dft(real, Array.new(32, 0.0))
      imaginary = Array.new(32, 0.0)

      described_class.new(32).call(real, imaginary)

      expect(real.first).to(be_within(1e-9).of(expected.first.first))
      expect(real[7]).to(be_within(1e-9).of(expected[7].first))
      expect(imaginary[7]).to(be_within(1e-9).of(expected[7].last))
    end

    it "maps a unit impulse onto a flat spectrum" do
      real = [1.0] + Array.new(15, 0.0)
      imaginary = Array.new(16, 0.0)

      transform.call(real, imaginary)

      expect(real).to(all(be_within(1e-12).of(1.0)))
      expect(imaginary).to(all(be_within(1e-12).of(0.0)))
    end

    it "concentrates a constant signal at the zero bin" do
      real = Array.new(16, 1.0)
      imaginary = Array.new(16, 0.0)

      transform.call(real, imaginary)

      expect(real.first).to(be_within(1e-12).of(16.0))
      expect(real.drop(1)).to(all(be_within(1e-12).of(0.0)))
    end

    it "preserves energy up to the transform length, as Parseval requires" do
      real = random_buffer(16)
      imaginary = Array.new(16, 0.0)
      before = real.sum { |value| value * value }

      transform.call(real, imaginary)
      after = real.each_with_index.sum { |value, bin| (value * value) + (imaginary[bin] * imaginary[bin]) }

      expect(after / 16).to(be_within(1e-9).of(before))
    end

    it "is linear" do
      first = random_buffer(16)
      second = random_buffer(16)
      combined = first.each_with_index.map { |value, index| value + second[index] }
      zeros = -> { Array.new(16, 0.0) }

      transform.call(first, zeros.call)
      transform.call(second, zeros.call)
      transform.call(combined, zeros.call)

      combined.each_with_index do |value, bin|
        expect(value).to(be_within(1e-9).of(first[bin] + second[bin]))
      end
    end

    it "returns the mutated buffers" do
      real = [1.0, 0.0]
      imaginary = [0.0, 0.0]

      expect(described_class.new(2).call(real, imaginary)).to(eq([real, imaginary]))
    end

    it "rejects buffers of the wrong length" do
      expect { transform.call(Array.new(8, 0.0), Array.new(8, 0.0)) }
        .to(raise_error(ArgumentError, /length 16/))
    end
  end

  describe "construction" do
    it "reports its size" do
      expect(transform.size).to(eq(16))
    end

    it "accepts a size of one" do
      expect(described_class.new(1).size).to(eq(1))
    end

    it "rejects a size that is not a power of two" do
      expect { described_class.new(12) }.to(raise_error(ArgumentError, /power of two/))
    end

    it "rejects a zero size" do
      expect { described_class.new(0) }.to(raise_error(ArgumentError, /power of two/))
    end

    it "is immutable" do
      expect(transform).to(be_frozen)
    end
  end
end
