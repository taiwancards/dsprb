# frozen_string_literal: true

RSpec.describe DSP::Spectrum do
  subject(:spectrum) { described_class.new(64) }

  describe "#power" do
    it "peaks at the bin of a tone placed exactly on a bin center" do
      bin = 8
      frame = Array.new(64) { |index| Math.cos(2.0 * Math::PI * bin * index / 64) }

      expect(spectrum.power(frame).each_with_index.max_by(&:first).last).to(eq(bin))
    end

    it "places a constant signal at the zero bin" do
      power = spectrum.power(Array.new(64, 1.0))

      expect(power.first).to(be_within(1e-9).of(64.0 ** 2))
      expect(power.drop(1)).to(all(be_within(1e-9).of(0.0)))
    end

    it "returns one bin per non-negative frequency" do
      expect(spectrum.power(Array.new(64, 0.0)).length).to(eq(33))
    end

    it "zero-pads a frame shorter than the transform" do
      expect(spectrum.power([1.0])).to(all(be_within(1e-12).of(1.0)))
    end

    it "truncates a frame longer than the transform" do
      long = Array.new(200) { |index| index < 64 ? 1.0 : 5.0 }

      expect(spectrum.power(long).first).to(be_within(1e-9).of(64.0 ** 2))
    end

    it "scales quadratically with amplitude" do
      quiet = spectrum.power(sine(frequency: 1000, length: 64, amplitude: 1.0))
      loud = spectrum.power(sine(frequency: 1000, length: 64, amplitude: 2.0))

      expect(loud.max).to(be_within(1e-6).of(4.0 * quiet.max))
    end
  end

  describe "#magnitude" do
    it "is the square root of the power" do
      frame = sine(frequency: 1000, length: 64)
      magnitude = spectrum.magnitude(frame)

      spectrum.power(frame).each_with_index do |value, bin|
        expect(magnitude[bin]).to(be_within(1e-9).of(Math.sqrt(value)))
      end
    end
  end

  describe "#frequencies" do
    it "spans direct current to Nyquist" do
      frequencies = spectrum.frequencies(16_000)

      expect(frequencies.first).to(eq(0.0))
      expect(frequencies.last).to(eq(8000.0))
    end

    it "is uniformly spaced" do
      frequencies = spectrum.frequencies(16_000)
      steps = frequencies.each_cons(2).map { |low, high| high - low }

      expect(steps).to(all(be_within(1e-9).of(250.0)))
    end
  end

  describe "#bin_of" do
    it "inverts the frequency mapping" do
      expect(spectrum.bin_of(2000.0, 16_000)).to(eq(8))
    end
  end

  describe "construction" do
    it "exposes the bin count" do
      expect(spectrum.bins).to(eq(33))
    end

    it "rejects a size that is not a power of two at construction" do
      expect { described_class.new(1025) }.to(raise_error(ArgumentError, /power of two, got 1025/))
    end

    it "gives the same power through an injected complex transform" do
      complex = described_class.new(64, transform: DSP::Fourier::Radix2.new(64))

      [sine(frequency: 1000, length: 64), sine(frequency: 700, length: 40), sine(frequency: 300, length: 100)].each do |
          frame
        |
        complex.power(frame).zip(spectrum.power(frame)) { |value, expected|
          expect(value).to(be_within(1e-9).of(expected))
        }
      end
    end

    it "is immutable" do
      expect(spectrum).to(be_frozen)
    end
  end
end
