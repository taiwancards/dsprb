# frozen_string_literal: true

RSpec.describe DSP::Waveform do
  subject(:signal) { described_class.new(samples: Array.new(800, 0.0), sample_rate: 16_000) }

  describe "#duration" do
    it "divides the sample count by the rate" do
      expect(signal.duration).to(be_within(1e-12).of(0.05))
    end
  end

  describe "#length" do
    it "counts the samples" do
      expect(signal.length).to(eq(800))
    end
  end

  describe "#nyquist" do
    it "is half the sample rate" do
      expect(signal.nyquist).to(eq(8000.0))
    end
  end

  describe "#empty?" do
    it "is false for a populated signal" do
      expect(signal).not_to(be_empty)
    end

    it "is true for an empty signal" do
      expect(described_class.new(samples: [], sample_rate: 8000)).to(be_empty)
    end
  end

  describe "#seconds_to_samples" do
    it "rounds a duration to whole samples" do
      expect(signal.seconds_to_samples(0.025)).to(eq(400))
    end
  end

  describe "#frames" do
    it "delegates to the framing rules" do
      expect(signal.frames(window: 400, hop: 200).length).to(eq(3))
    end
  end

  describe "construction" do
    it "coerces the sample rate to a Float" do
      expect(described_class.new(samples: [], sample_rate: 8000).sample_rate).to(eql(8000.0))
    end

    it "rejects a zero sample rate" do
      expect { described_class.new(samples: [], sample_rate: 0) }.to(raise_error(ArgumentError, /positive/))
    end

    it "rejects a negative sample rate" do
      expect { described_class.new(samples: [], sample_rate: -1) }.to(raise_error(ArgumentError, /positive/))
    end
  end

  describe "value semantics" do
    it "is frozen" do
      expect(signal).to(be_frozen)
    end

    it "compares equal by member" do
      expect(described_class.new(samples: [1.0], sample_rate: 8000))
        .to(eq(described_class.new(samples: [1.0], sample_rate: 8000)))
    end

    it "derives a copy with replaced samples" do
      expect(signal.with(samples: [1.0]).sample_rate).to(eq(16_000.0))
    end
  end
end
