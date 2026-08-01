# frozen_string_literal: true

RSpec.describe DSP::Energy do
  describe ".frame_db" do
    it "reports zero decibels for unit power" do
      expect(described_class.frame_db(Array.new(16, 1.0))).to(be_within(1e-9).of(0.0))
    end

    it "reports minus six decibels for half the amplitude" do
      expect(described_class.frame_db(Array.new(16, 0.5))).to(be_within(1e-6).of(10.0 * Math.log10(0.25)))
    end

    it "floors digital silence near minus one hundred and twenty decibels" do
      expect(described_class.frame_db(Array.new(16, 0.0))).to(be_within(1e-9).of(-120.0))
    end

    it "reports the root mean square, not the peak" do
      expect(described_class.frame_db(sine(frequency: 1000, length: 1600)))
        .to(be_within(0.05).of(10.0 * Math.log10(0.5)))
    end

    it "rises by six decibels when the amplitude doubles" do
      quiet = described_class.frame_db(sine(frequency: 1000, length: 800, amplitude: 0.25))
      loud = described_class.frame_db(sine(frequency: 1000, length: 800, amplitude: 0.5))

      expect(loud - quiet).to(be_within(0.01).of(20.0 * Math.log10(2.0)))
    end

    it "rejects an empty frame" do
      expect { described_class.frame_db([]) }.to(raise_error(ArgumentError, /empty/))
    end
  end

  describe ".zero_crossing_rate" do
    it "counts the sign changes of a sinusoid" do
      frequency = 500.0
      rate = 16_000
      expected = 2.0 * frequency / rate

      expect(described_class.zero_crossing_rate(sine(frequency: frequency, length: 1600)))
        .to(be_within(0.005).of(expected))
    end

    it "rises with frequency" do
      low = described_class.zero_crossing_rate(sine(frequency: 200, length: 1600))
      high = described_class.zero_crossing_rate(sine(frequency: 4000, length: 1600))

      expect(high).to(be > low)
    end

    it "vanishes for a constant signal" do
      expect(described_class.zero_crossing_rate(Array.new(64, 0.5))).to(eq(0.0))
    end

    it "reaches unity for an alternating signal" do
      alternating = Array.new(64) { |index| index.even? ? 1.0 : -1.0 }

      expect(described_class.zero_crossing_rate(alternating)).to(eq(1.0))
    end

    it "reports zero for a frame that cannot cross" do
      expect(described_class.zero_crossing_rate([1.0])).to(eq(0.0))
    end
  end

  describe ".envelope_db" do
    it "returns one value per hop" do
      expect(described_class.envelope_db(Array.new(1000, 0.5), window: 400, hop: 200).length)
        .to(eq(DSP::Framing.frame_count(1000, window: 400, hop: 200)))
    end

    it "is flat for a stationary signal" do
      envelope = described_class.envelope_db(Array.new(2000, 0.5), window: 400, hop: 200)

      expect(envelope).to(all(be_within(1e-9).of(envelope.first)))
    end

    it "agrees with the frame energy computed directly" do
      samples = sine(frequency: 300, length: 2000)
      envelope = described_class.envelope_db(samples, window: 400, hop: 200)

      expect(envelope[2]).to(be_within(1e-9).of(described_class.frame_db(samples[400, 400])))
    end

    it "follows a rising signal" do
      ramp = Array.new(2000) { |index| index / 2000.0 }
      envelope = described_class.envelope_db(ramp, window: 400, hop: 200)

      expect(envelope).to(eq(envelope.sort))
    end

    it "returns nothing when the signal is shorter than one window" do
      expect(described_class.envelope_db(Array.new(10, 1.0), window: 400, hop: 200)).to(eq([]))
    end

    it "rejects a non-positive window" do
      expect { described_class.envelope_db([1.0], window: 0, hop: 1) }.to(raise_error(ArgumentError, /window/))
    end

    it "rejects a non-positive hop" do
      expect { described_class.envelope_db([1.0], window: 1, hop: 0) }.to(raise_error(ArgumentError, /hop/))
    end
  end
end
