# frozen_string_literal: true

RSpec.describe DSP::SpectralMoments do
  let(:size) { 1024 }
  let(:spectrum) { DSP::Spectrum.new(size) }

  def moments_of(samples, **options)
    described_class.of(spectrum.power(samples), sample_rate: sample_rate, size: size, **options)
  end

  describe ".of" do
    it "places the centroid at the frequency of a single tone" do
      expect(moments_of(sine(frequency: 3000, length: size)).centroid).to(be_within(60.0).of(3000.0))
    end

    it "follows the tone as it moves" do
      low = moments_of(sine(frequency: 2000, length: size)).centroid
      high = moments_of(sine(frequency: 5000, length: size)).centroid

      expect(high).to(be > low)
    end

    it "reports a narrow spread for a single tone" do
      tonal = moments_of(sine(frequency: 3000, length: size))
      broadband = moments_of(Array.new(size) { |index| Math.sin(index.to_f) })

      expect(tonal.spread).to(be < broadband.spread)
    end

    it "reports a symmetric spectrum as unskewed" do
      centre = 4000.0
      offset = 1500.0
      pair = Array.new(size) do |index|
        Math.sin(2.0 * Math::PI * (centre - offset) * index / sample_rate) +
          Math.sin(2.0 * Math::PI * (centre + offset) * index / sample_rate)
      end

      expect(moments_of(pair).skewness).to(be_within(0.15).of(0.0))
    end

    it "reports positive skewness when energy leans low" do
      leaning = Array.new(size) do |index|
        Math.sin(2.0 * Math::PI * 1000 * index / sample_rate) +
          (0.2 * Math.sin(2.0 * Math::PI * 6000 * index / sample_rate))
      end

      expect(moments_of(leaning).skewness).to(be > 0.0)
    end

    it "reports high excess kurtosis for a concentrated spectrum" do
      expect(moments_of(sine(frequency: 3000, length: size)).kurtosis).to(be > 0.0)
    end

    it "reports zero moments for a silent spectrum" do
      expect(moments_of(silence(size))).to(eq(described_class.zero))
    end

    it "confines the measurement to the requested band" do
      signal = Array.new(size) do |index|
        Math.sin(2.0 * Math::PI * 800 * index / sample_rate) +
          Math.sin(2.0 * Math::PI * 5000 * index / sample_rate)
      end

      expect(moments_of(signal, low: 3000.0).centroid).to(be_within(100.0).of(5000.0))
    end

    it "ignores energy above the ceiling" do
      signal = Array.new(size) do |index|
        Math.sin(2.0 * Math::PI * 1000 * index / sample_rate) +
          Math.sin(2.0 * Math::PI * 6000 * index / sample_rate)
      end

      expect(moments_of(signal, low: 200.0, high: 3000.0).centroid).to(be_within(100.0).of(1000.0))
    end

    it "is invariant to a uniform gain" do
      power = spectrum.power(sine(frequency: 3000, length: size))
      scaled = power.map { |value| value * 17.0 }

      expect(described_class.of(scaled, sample_rate: sample_rate, size: size).centroid)
        .to(be_within(1e-6).of(described_class.of(power, sample_rate: sample_rate, size: size).centroid))
    end
  end

  describe ".zero" do
    it "carries no energy in any moment" do
      expect(described_class.zero.to_h.values).to(all(eq(0.0)))
    end
  end

  describe "value semantics" do
    it "is frozen" do
      expect(described_class.zero).to(be_frozen)
    end

    it "exposes its members as a Hash" do
      expect(described_class.zero.to_h.keys).to(eq(%i[centroid spread skewness kurtosis]))
    end
  end
end
