# frozen_string_literal: true

RSpec.describe DSP::Formants do
  subject(:extractor) { described_class.new }

  def two_resonances(low:, high:, length: 2048)
    first = resonator_response(frequency: low, radius: 0.95, length: length).first
    second = resonator_response(frequency: high, radius: 0.95, length: length).first

    waveform(first.each_with_index.map { |value, index| value + second[index] })
  end

  describe "#call" do
    it "recovers a pair of synthetic resonances" do
      found = extractor.call(two_resonances(low: 700.0, high: 2200.0))

      expect(found[0]).to(be_within(100.0).of(700.0))
      expect(found[1]).to(be_within(150.0).of(2200.0))
    end

    it "orders the formants by increasing frequency" do
      found = extractor.call(two_resonances(low: 500.0, high: 1800.0))

      expect(found).to(eq(found.sort))
    end

    it "returns at most the requested number" do
      expect(described_class.new(count: 2).call(two_resonances(low: 700.0, high: 2200.0)).length).to(be <= 2)
    end

    it "keeps every formant below the configured ceiling" do
      found = described_class.new(maximum_frequency: 4000.0).call(two_resonances(low: 700.0, high: 2200.0))

      expect(found).to(all(be < 4000.0))
    end

    it "tracks a resonance as it moves" do
      low = extractor.call(two_resonances(low: 400.0, high: 2200.0)).first
      high = extractor.call(two_resonances(low: 900.0, high: 2200.0)).first

      expect(high).to(be > low)
    end

    it "returns nothing for a frame that is too short" do
      expect(extractor.call(waveform(silence(20)))).to(eq([]))
    end

    it "returns nothing for a silent frame" do
      expect(extractor.call(waveform(silence(2048)))).to(eq([]))
    end

    it "is deterministic" do
      signal = two_resonances(low: 700.0, high: 2200.0)

      expect(extractor.call(signal)).to(eq(extractor.call(signal)))
    end
  end

  describe "#peaks" do
    it "reports the amplitude alongside the frequency" do
      peaks = extractor.peaks(two_resonances(low: 700.0, high: 2200.0))

      expect(peaks).to(all(be_a(DSP::Formants::Peak)))
      expect(peaks.first.frequency).to(be_within(100.0).of(700.0))
    end

    it "agrees with the frequencies reported by call" do
      signal = two_resonances(low: 700.0, high: 2200.0)

      expect(extractor.peaks(signal).map(&:frequency)).to(eq(extractor.call(signal)))
    end
  end

  describe "peak merging" do
    it "collapses peaks closer than the separation" do
      signal = two_resonances(low: 1000.0, high: 1100.0)
      wide = described_class.new(separation: 600.0).call(signal)
      narrow = described_class.new(separation: 20.0).call(signal)

      expect(wide.length).to(be <= narrow.length)
    end
  end

  describe "construction" do
    it "rejects a non-positive count" do
      expect { described_class.new(count: 0) }.to(raise_error(ArgumentError, /count/))
    end

    it "rejects a resolution below two" do
      expect { described_class.new(resolution: 1) }.to(raise_error(ArgumentError, /resolution/))
    end

    it "is immutable" do
      expect(extractor).to(be_frozen)
    end
  end
end
