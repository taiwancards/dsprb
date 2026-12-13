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

  describe ".taps_for" do
    it "keeps the minimum up to a factor of four" do
      expect((1..4).map { |factor| described_class.taps_for(factor) }).to(eq([31, 31, 31, 31]))
    end

    it "grows by eight taps per factor beyond four" do
      expect((5..8).map { |factor| described_class.taps_for(factor) }).to(eq([39, 47, 55, 63]))
    end
  end

  describe "default kernel up to a factor of four" do
    it "is the 31 tap kernel" do
      (1..4).each do |factor|
        expect(described_class.new(factor).kernel).to(eq(described_class.new(factor, taps: 31).kernel))
      end
    end

    it "keeps its coefficients" do
      kernel = described_class.new(4).kernel

      expect(kernel.values_at(0, 7, 15)).to(
        match(
          [
            be_within(1e-15).of(-0.0015699421172322098),
            be_within(1e-15).of(-0.01151569129946121),
            be_within(1e-15).of(0.2252174088135526)
          ]
        )
      )
    end

    it "keeps the output of decimating by four" do
      samples = Array.new(512) do |index|
        Math.sin(2.0 * Math::PI * 200 * index / 16_000.0) + (0.5 * Math.sin(2.0 * Math::PI * 6100 * index / 16_000.0))
      end

      reduced = DSP.decimate(waveform(samples), 4).samples

      expect(reduced.values_at(0, 10, 64, 127)).to(
        match(
          [
            be_within(1e-12).of(0.05893376467468915),
            be_within(1e-12).of(0.0004832847628594122),
            be_within(1e-12).of(0.9511330678032989),
            be_within(1e-12).of(0.8199478855678894)
          ]
        )
      )
    end
  end

  describe "default kernel beyond a factor of four" do
    (5..12).each do |factor|
      context("at a factor of #{factor}") do
        let(:kernel) { described_class.new(factor).kernel }
        let(:nyquist) { 0.5 / factor }

        it "has eight taps per factor less one" do
          expect(kernel.length).to(eq((8 * factor) - 1))
        end

        it "passes half the new Nyquist within 0.2 dB" do
          expect(response_db(kernel, 0.5 * nyquist)).to(be_within(0.2).of(0.0))
        end

        it "stays 50 dB down from one and a half times the new Nyquist" do
          low = 1.5 * nyquist
          grid = (0..800).map { |step| low + ((0.5 - low) * step / 800.0) }

          expect(grid.map { |frequency| response_db(kernel, frequency) }.max).to(be <= -50.0)
        end
      end
    end
  end

  describe "aliasing at a factor of eight" do
    def gain_db(frequency)
      reduced = described_class.new(8).call(tone(frequency: frequency, length: 44_100, sample_rate: 44_100))
      interior = reduced.samples[16...-16]

      20.0 * Math.log10(rms(interior) * Math.sqrt(2.0))
    end

    it "suppresses a tone above one and a half times the new Nyquist by 50 dB" do
      expect(gain_db(4500.0)).to(be <= -50.0)
    end

    it "passes a tone at a quarter of the new Nyquist within 0.2 dB" do
      expect(gain_db(44_100 / 8.0 / 8.0)).to(be_within(0.2).of(0.0))
    end
  end

  describe "explicit taps" do
    it "win over the default" do
      expect(described_class.new(8, taps: 31).kernel.length).to(eq(31))
    end

    it "share a prepared decimator with the default they match" do
      expect(described_class.for(4, taps: 31)).to(be(described_class.for(4)))
    end

    it "keep a prepared decimator apart from a default they do not match" do
      expect(described_class.for(8, taps: 31)).not_to(be(described_class.for(8)))
    end

    it "reject an even count at any factor" do
      expect { described_class.new(8, taps: 64) }.to(raise_error(ArgumentError, /odd/))
    end

    it "reject a count that is not positive" do
      [0, -1, -31].each do |taps|
        expect { described_class.new(8, taps: taps) }.to(raise_error(ArgumentError, /positive/))
      end
    end
  end

  describe "callers of the default" do
    let(:signal) { tone(frequency: 300, length: 4410, sample_rate: 44_100) }

    it "include DSP.decimate" do
      expect(DSP.decimate(signal, 8).samples).to(eq(described_class.new(8, taps: 63).call(signal).samples))
    end

    it "include .to" do
      expect(described_class.to(signal, 5512.5).samples).to(eq(described_class.new(8, taps: 63).call(signal).samples))
    end
  end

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
