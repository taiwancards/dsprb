# frozen_string_literal: true

RSpec.describe DSP::Lpc do
  let(:resonance) { 1000.0 }
  let(:response) { resonator_response(frequency: resonance, radius: 0.9, length: 2048) }
  let(:samples) { response.first }
  let(:generator) { response.last }

  describe ".solve" do
    it "recovers the coefficients of an all-pole resonator" do
      model = described_class.solve(samples, order: 2)

      model.coefficients.each_with_index do |value, index|
        expect(value).to(be_within(1e-9).of(generator[index]))
      end
    end

    it "reports the residual energy of the prediction" do
      expect(described_class.solve(samples, order: 2).error).to(be_within(1e-6).of(1.0))
    end

    it "leaves the leading coefficient at unity" do
      expect(described_class.solve(samples, order: 8).coefficients.first).to(eq(1.0))
    end

    it "never increases the residual as the order grows" do
      errors = [2, 4, 8, 12].map { |order| described_class.solve(samples, order: order).error }

      expect(errors).to(eq(errors.sort.reverse))
    end

    it "returns a zero residual for a silent frame" do
      expect(described_class.solve(Array.new(64, 0.0), order: 4).error).to(eq(0.0))
    end
  end

  describe DSP::Lpc::Model do
    subject(:model) { DSP::Lpc.solve(samples, order: 2) }

    describe "#order" do
      it "counts the prediction coefficients" do
        expect(model.order).to(eq(2))
      end
    end

    describe "#envelope" do
      it "returns the requested number of points" do
        expect(model.envelope(points: 256).length).to(eq(256))
      end

      it "is strictly positive" do
        expect(model.envelope(points: 128)).to(all(be > 0.0))
      end

      it "peaks at the resonance of the generating filter" do
        envelope = model.envelope(points: 512)
        peak = envelope.each_with_index.max_by(&:first).last
        frequency = peak * (sample_rate / 2.0) / 511

        expect(frequency).to(be_within(100.0).of(resonance))
      end

      it "resolves two resonances separately" do
        low = resonator_response(frequency: 700.0, radius: 0.95, length: 1024).first
        high = resonator_response(frequency: 2500.0, radius: 0.95, length: 1024).first
        mixed = low.each_with_index.map { |value, index| value + high[index] }
        envelope = DSP::Lpc.solve(mixed, order: 8).envelope(points: 512)

        peaks = (1...511).select { |index|
          envelope[index] > envelope[index - 1] && envelope[index] >= envelope[index + 1]
        }

        expect(peaks.length).to(be >= 2)
      end

      it "rejects fewer than two points" do
        expect { model.envelope(points: 1) }.to(raise_error(ArgumentError, /points/))
      end
    end

    describe "value semantics" do
      it "is frozen" do
        expect(model).to(be_frozen)
      end
    end
  end

  describe ".levinson" do
    it "stops early when a reflection coefficient leaves the unit circle" do
      degenerate = [1.0, 2.0, 3.0]

      expect(described_class.levinson(degenerate, 2).coefficients.first).to(eq(1.0))
    end

    it "returns a zero residual when the frame carries no energy" do
      expect(described_class.levinson([0.0, 0.0, 0.0], 2).error).to(eq(0.0))
    end
  end
end
