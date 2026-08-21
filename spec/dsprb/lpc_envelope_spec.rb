# frozen_string_literal: true

RSpec.describe DSP::Lpc::Envelope do
  subject(:envelope) { described_class.new(points: 128, order: 10) }

  let(:model) do
    samples, = resonator_response(frequency: 800.0, radius: 0.94, length: 1024)
    DSP::Lpc.solve(DSP::Framing.preemphasis(samples), order: 10)
  end

  def direct(coefficients, points)
    span = points - 1

    Array.new(points) do |point|
      omega = Math::PI * point / span
      real = 0.0
      imaginary = 0.0
      coefficients.each_with_index do |value, index|
        real += value * Math.cos(-omega * index)
        imaginary += value * Math.sin(-omega * index)
      end

      denominator = (real * real) + (imaginary * imaginary)
      denominator < DSP::Lpc::DENOMINATOR_FLOOR ? DSP::Lpc::UNBOUNDED_MAGNITUDE : 1.0 / denominator
    end
  end

  describe "#call" do
    # The autocorrelation form must agree with evaluating the polynomial itself.
    it "matches a direct evaluation of the transfer function" do
      expected = direct(model.coefficients, 128)

      envelope.call(model.coefficients).each_with_index do |value, point|
        expect(value).to(be_within(1e-6 * expected[point].abs).of(expected[point]))
      end
    end

    it "returns one value per grid point" do
      expect(envelope.call(model.coefficients).length).to(eq(128))
    end

    it "is positive everywhere" do
      expect(envelope.call(model.coefficients)).to(all(be > 0.0))
    end

    it "peaks near the resonance that produced it" do
      samples, = resonator_response(frequency: 1200.0, radius: 0.95, length: 1024)
      fitted = DSP::Lpc.solve(DSP::Framing.preemphasis(samples), order: 10)
      values = described_class.new(points: 512, order: 10).call(fitted.coefficients)
      peak = values.each_with_index.max_by(&:first).last

      expect(peak * (sample_rate / 2.0) / 511).to(be_within(120.0).of(1200.0))
    end

    it "accepts a predictor shorter than the declared order" do
      expect(envelope.call([1.0, -0.5]).length).to(eq(128))
    end

    it "rejects a predictor longer than the declared order" do
      expect { envelope.call(Array.new(20, 0.1)) }.to(raise_error(ArgumentError, /coefficients/))
    end

    it "reports an unbounded magnitude where the denominator vanishes" do
      expect(described_class.new(points: 4, order: 1).call([0.0, 0.0])).to(
        all(eq(DSP::Lpc::UNBOUNDED_MAGNITUDE))
      )
    end
  end

  describe ".for" do
    it "shares one grid between callers asking for the same sizes" do
      expect(described_class.for(points: 64, order: 8)).to(be(described_class.for(points: 64, order: 8)))
    end

    it "keeps different sizes apart" do
      expect(described_class.for(points: 64, order: 8)).not_to(be(described_class.for(points: 64, order: 6)))
    end
  end

  describe "construction" do
    it "rejects fewer than two points" do
      expect { described_class.new(points: 1, order: 4) }.to(raise_error(ArgumentError, /points/))
    end

    it "rejects a negative order" do
      expect { described_class.new(points: 8, order: -1) }.to(raise_error(ArgumentError, /order/))
    end

    it "is immutable" do
      expect(envelope).to(be_frozen)
    end
  end
end
