# frozen_string_literal: true

RSpec.describe DSP::Biquad do
  let(:rate) { 16_000 }

  def steady_gain(filter, frequency, length: 4096)
    response = filter.call(sine(frequency: frequency, length: length, sample_rate: rate))
    settled = response.drop(length / 2)

    Math.sqrt(settled.sum { |value| value * value } / settled.length) / Math.sqrt(0.5)
  end

  describe ".lowpass" do
    subject(:filter) { described_class.lowpass(sample_rate: rate, cutoff: 1000.0) }

    it "passes direct current unchanged" do
      expect(filter.call(Array.new(512, 1.0)).last).to(be_within(1e-6).of(1.0))
    end

    it "passes a tone far below the cutoff" do
      expect(steady_gain(filter, 100.0)).to(be_within(0.05).of(1.0))
    end

    it "attenuates by three decibels at the cutoff" do
      expect(20.0 * Math.log10(steady_gain(filter, 1000.0))).to(be_within(0.5).of(-3.0))
    end

    it "attenuates a tone far above the cutoff" do
      expect(steady_gain(filter, 6000.0)).to(be < 0.05)
    end

    it "attenuates more the higher the tone" do
      expect(steady_gain(filter, 6000.0)).to(be < steady_gain(filter, 3000.0))
    end
  end

  describe ".highpass" do
    subject(:filter) { described_class.highpass(sample_rate: rate, cutoff: 1000.0) }

    it "blocks direct current" do
      expect(filter.call(Array.new(512, 1.0)).last).to(be_within(1e-6).of(0.0))
    end

    it "passes a tone far above the cutoff" do
      expect(steady_gain(filter, 6000.0)).to(be_within(0.05).of(1.0))
    end

    it "attenuates by three decibels at the cutoff" do
      expect(20.0 * Math.log10(steady_gain(filter, 1000.0))).to(be_within(0.5).of(-3.0))
    end

    it "attenuates a tone far below the cutoff" do
      expect(steady_gain(filter, 100.0)).to(be < 0.05)
    end
  end

  describe "#apply" do
    it "leaves a single section identical to a direct call" do
      filter = described_class.lowpass(sample_rate: rate, cutoff: 1000.0)
      samples = sine(frequency: 500, length: 256)

      expect(filter.apply(samples, sections: 1)).to(eq(filter.call(samples)))
    end

    it "steepens the roll-off as sections are cascaded" do
      filter = described_class.lowpass(sample_rate: rate, cutoff: 1000.0)
      samples = sine(frequency: 4000, length: 4096, sample_rate: rate)
      once = filter.apply(samples, sections: 1).last(1000)
      twice = filter.apply(samples, sections: 2).last(1000)

      expect(twice.map(&:abs).max).to(be < once.map(&:abs).max)
    end

    it "rejects a non-positive section count" do
      expect { described_class.lowpass(sample_rate: rate, cutoff: 100.0).apply([1.0], sections: 0) }
        .to(raise_error(ArgumentError, /sections/))
    end
  end

  describe "cutoff bounds" do
    it "clamps a cutoff at or beyond Nyquist" do
      expect { described_class.lowpass(sample_rate: rate, cutoff: rate) }.not_to(raise_error)
    end

    it "clamps a cutoff at direct current" do
      expect { described_class.highpass(sample_rate: rate, cutoff: 0.0) }.not_to(raise_error)
    end
  end

  describe "value semantics" do
    it "compares equal by coefficient" do
      expect(described_class.lowpass(sample_rate: rate, cutoff: 500.0))
        .to(eq(described_class.lowpass(sample_rate: rate, cutoff: 500.0)))
    end

    it "is frozen" do
      expect(described_class.lowpass(sample_rate: rate, cutoff: 500.0)).to(be_frozen)
    end

    it "accepts a custom quality factor" do
      resonant = described_class.lowpass(sample_rate: rate, cutoff: 1000.0, q: 5.0)

      expect(steady_gain(resonant, 1000.0)).to(be > 1.0)
    end
  end
end
