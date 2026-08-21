# frozen_string_literal: true

RSpec.describe DSP::Decimator do
  subject(:decimator) { described_class.new(4) }

  describe "#call" do
    it "divides the sample rate" do
      expect(decimator.call(tone(frequency: 200, length: 4096)).sample_rate).to(eq(4000.0))
    end

    it "keeps one sample in every factor" do
      expect(decimator.call(tone(frequency: 200, length: 4096)).length).to(eq(1024))
    end

    it "returns the signal untouched at a factor of one" do
      signal = tone(frequency: 200, length: 64)

      expect(described_class.new(1).call(signal)).to(be(signal))
    end

    it "preserves a tone well below the new Nyquist" do
      reduced = decimator.call(tone(frequency: 200, length: 8192))
      correlation = DSP::Autocorrelation.call(reduced.samples, 40)
      period = (1..40).max_by { |lag| correlation[lag] }

      expect(reduced.sample_rate / period).to(be_within(10.0).of(200.0))
    end

    it "suppresses a tone above the new Nyquist" do
      loud = tone(frequency: 6000, length: 4096)
      reduced = decimator.call(loud)

      expect(rms(reduced.samples)).to(be < rms(loud.samples) / 100.0)
    end

    it "passes a constant signal at unit gain" do
      constant = waveform(Array.new(4096, 1.0))

      expect(decimator.call(constant).samples[64]).to(be_within(1e-9).of(1.0))
    end
  end

  describe "#kernel" do
    it "sums to unity so that direct current survives" do
      expect(decimator.kernel.sum).to(be_within(1e-12).of(1.0))
    end

    it "is symmetric, which keeps the phase linear" do
      decimator.kernel.each_with_index do |value, index|
        expect(value).to(be_within(1e-12).of(decimator.kernel.reverse[index]))
      end
    end

    it "has one tap per requested tap" do
      expect(described_class.new(2, taps: 15).kernel.length).to(eq(15))
    end
  end

  describe ".factor_for" do
    it "reports how far a rate can be reduced towards a target" do
      expect(described_class.factor_for(44_100, 5512.5)).to(eq(8))
    end

    it "never falls below one" do
      expect(described_class.factor_for(8000, 16_000)).to(eq(1))
    end
  end

  describe "construction" do
    it "rejects a factor below one" do
      expect { described_class.new(0) }.to(raise_error(ArgumentError, /factor/))
    end

    it "rejects an even tap count" do
      expect { described_class.new(2, taps: 16) }.to(raise_error(ArgumentError, /odd/))
    end

    it "is immutable" do
      expect(decimator).to(be_frozen)
    end
  end

  def rms(samples) = Math.sqrt(samples.sum { |value| value * value } / samples.length)

  describe ".for" do
    it "shares one prepared decimator between callers" do
      expect(described_class.for(3)).to(be(described_class.for(3)))
    end

    it "keeps different factors apart" do
      expect(described_class.for(3)).not_to(be(described_class.for(4)))
    end

    it "keeps different tap counts apart" do
      expect(described_class.for(3)).not_to(be(described_class.for(3, taps: 15)))
    end

    it "builds the same kernel as the constructor" do
      expect(described_class.for(3).kernel).to(eq(described_class.new(3).kernel))
    end
  end
end
