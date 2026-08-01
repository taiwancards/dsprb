# frozen_string_literal: true

RSpec.describe DSP::Autocorrelation do
  describe ".call" do
    it "returns one value per lag up to the order" do
      expect(described_class.call([1.0, 2.0, 3.0], 2).length).to(eq(3))
    end

    it "reports the frame energy at lag zero" do
      frame = [1.0, -2.0, 3.0]

      expect(described_class.call(frame, 0).first).to(be_within(1e-12).of(14.0))
    end

    it "matches the defining sum" do
      frame = [1.0, 2.0, 3.0, 4.0]

      expect(described_class.call(frame, 1)[1]).to(be_within(1e-12).of((1 * 2) + (2 * 3) + (3 * 4)))
    end

    it "peaks at the period of a sinusoid" do
      period = 40
      frame = sine(frequency: sample_rate / period, length: 400)
      correlation = described_class.call(frame, 80)
      lags = (1..80).max_by(3) { |lag| correlation[lag] }

      expect(lags).to(include(be_within(1).of(period)))
    end

    it "decays for an uncorrelated signal" do
      random = Random.new(20260801)
      frame = Array.new(2000) { random.rand(-1.0..1.0) }
      correlation = described_class.call(frame, 20)

      expect(correlation[1..].map(&:abs).max).to(be < correlation[0] * 0.2)
    end

    it "vanishes entirely for a silent frame" do
      expect(described_class.call(Array.new(16, 0.0), 4)).to(all(eq(0.0)))
    end

    it "rejects a negative order" do
      expect { described_class.call([1.0], -1) }.to(raise_error(ArgumentError, /order/))
    end
  end
end
