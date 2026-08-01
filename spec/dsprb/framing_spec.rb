# frozen_string_literal: true

RSpec.describe DSP::Framing do
  describe ".frames" do
    it "splits a signal into overlapping frames" do
      expect(described_class.frames([1, 2, 3, 4, 5], window: 3, hop: 1)).to(eq([[1, 2, 3], [2, 3, 4], [3, 4, 5]]))
    end

    it "drops the tail that cannot fill a frame" do
      expect(described_class.frames([1, 2, 3, 4, 5], window: 3, hop: 2)).to(eq([[1, 2, 3], [3, 4, 5]]))
    end

    it "returns nothing when the signal is shorter than one frame" do
      expect(described_class.frames([1, 2], window: 3, hop: 1)).to(eq([]))
    end

    it "agrees with the frame count formula" do
      samples = Array.new(1000) { |index| index }

      expect(described_class.frames(samples, window: 400, hop: 160).length)
        .to(eq(described_class.frame_count(1000, window: 400, hop: 160)))
    end

    it "rejects a non-positive window" do
      expect { described_class.frames([1, 2], window: 0, hop: 1) }.to(raise_error(ArgumentError, /window/))
    end

    it "rejects a non-positive hop" do
      expect { described_class.frames([1, 2], window: 1, hop: 0) }.to(raise_error(ArgumentError, /hop/))
    end
  end

  describe ".frame_count" do
    it "counts zero frames for a short signal" do
      expect(described_class.frame_count(10, window: 20, hop: 5)).to(eq(0))
    end

    it "counts one frame when the signal fills exactly one window" do
      expect(described_class.frame_count(20, window: 20, hop: 5)).to(eq(1))
    end
  end

  describe ".preemphasis" do
    it "leaves the first sample untouched" do
      expect(described_class.preemphasis([2.0, 3.0, 4.0]).first).to(eq(2.0))
    end

    it "applies the first-order difference" do
      emphasized = described_class.preemphasis([1.0, 2.0, 3.0], coefficient: 0.5)

      expect(emphasized[1]).to(be_within(1e-12).of(1.5))
      expect(emphasized[2]).to(be_within(1e-12).of(2.0))
    end

    it "attenuates a constant signal" do
      emphasized = described_class.preemphasis(Array.new(8, 1.0))

      expect(emphasized.drop(1)).to(all(be_within(1e-12).of(0.03)))
    end

    it "leaves a signal unchanged at a coefficient of zero" do
      samples = [1.0, -2.0, 3.0]

      expect(described_class.preemphasis(samples, coefficient: 0.0)).to(eq(samples))
    end

    it "boosts high frequencies relative to low ones" do
      low = described_class.preemphasis(sine(frequency: 100, length: 512))
      high = described_class.preemphasis(sine(frequency: 4000, length: 512))

      expect(high.sum { |value| value * value }).to(be > low.sum { |value| value * value })
    end

    it "returns nothing for an empty signal" do
      expect(described_class.preemphasis([])).to(eq([]))
    end
  end
end
