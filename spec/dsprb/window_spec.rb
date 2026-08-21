# frozen_string_literal: true

RSpec.describe DSP::Window do
  describe ".hamming" do
    it "ends at the pedestal of 0.08" do
      taper = described_class.hamming(64)

      expect(taper.first).to(be_within(1e-12).of(0.08))
      expect(taper.last).to(be_within(1e-12).of(0.08))
    end

    it "reaches unity at the center" do
      expect(described_class.hamming(65).max).to(be_within(1e-12).of(1.0))
    end

    it "is symmetric" do
      taper = described_class.hamming(32)

      taper.each_with_index { |value, index| expect(value).to(be_within(1e-12).of(taper.reverse[index])) }
    end
  end

  describe ".hann" do
    it "vanishes at both ends" do
      taper = described_class.hann(32)

      expect(taper.first).to(be_within(1e-12).of(0.0))
      expect(taper.last).to(be_within(1e-12).of(0.0))
    end

    it "reaches unity at the center" do
      expect(described_class.hann(65).max).to(be_within(1e-12).of(1.0))
    end
  end

  describe ".blackman" do
    it "vanishes at both ends" do
      taper = described_class.blackman(32)

      expect(taper.first).to(be_within(1e-12).of(0.0))
      expect(taper.last).to(be_within(1e-12).of(0.0))
    end

    it "tapers more aggressively than Hann" do
      expect(described_class.blackman(64).sum).to(be < described_class.hann(64).sum)
    end
  end

  describe ".rectangular" do
    it "leaves the frame untouched" do
      expect(described_class.rectangular(8)).to(eq(Array.new(8, 1.0)))
    end
  end

  describe "degenerate lengths" do
    it "returns unity for a single sample" do
      expect(described_class.hamming(1)).to(eq([1.0]))
    end

    it "rejects a zero length" do
      expect { described_class.hann(0) }.to(raise_error(ArgumentError, /positive Integer/))
    end

    it "rejects a non-integer length" do
      expect { described_class.hann(4.5) }.to(raise_error(ArgumentError, /positive Integer/))
    end
  end

  describe ".apply" do
    it "multiplies the frame element by element" do
      expect(described_class.apply([2.0, 4.0], [0.5, 0.25])).to(eq([1.0, 1.0]))
    end

    it "attenuates the edges of a frame" do
      frame = Array.new(64, 1.0)
      tapered = described_class.apply(frame, described_class.hann(64))

      expect(tapered.first).to(be < tapered[32])
    end
  end

  describe ".resolve" do
    it "maps a symbol to the registered window" do
      expect(described_class.resolve(:hann).call(8)).to(eq(described_class.hann(8)))
    end

    it "returns any object that responds to call" do
      custom = -> (length) { Array.new(length, 2.0) }

      expect(described_class.resolve(custom)).to(be(custom))
    end

    it "raises for an unregistered name" do
      expect { described_class.resolve(:kaiser) }.to(raise_error(DSP::UnknownStrategyError, /unknown window/))
    end

    it "defaults to Hamming" do
      expect(described_class.resolve(described_class::DEFAULT).call(8)).to(eq(described_class.hamming(8)))
    end
  end

  describe "caching" do
    # Framing asks for the same window on every frame; building it once is the
    # difference between a negligible cost and the dominant one.
    it "returns the same object for a repeated request" do
      expect(DSP::Window.hamming(64)).to(be(DSP::Window.hamming(64)))
    end

    it "keeps different lengths apart" do
      expect(DSP::Window.hamming(64)).not_to(be(DSP::Window.hamming(65)))
    end

    it "keeps different shapes apart" do
      expect(DSP::Window.hamming(64)).not_to(be(DSP::Window.hann(64)))
    end

    it "hands out a frozen window so a caller cannot corrupt the cache" do
      expect(DSP::Window.hamming(64)).to(be_frozen)
    end

    it "caches the rectangular window too" do
      expect(DSP::Window.rectangular(16)).to(be(DSP::Window.rectangular(16)))
    end
  end
end
