# frozen_string_literal: true

RSpec.describe DSP::Curve do
  describe ".resample" do
    it "returns the requested length" do
      expect(described_class.resample([0.0, 1.0, 2.0], 7).length).to(eq(7))
    end

    it "preserves both endpoints" do
      resampled = described_class.resample([3.0, 5.0, 9.0], 11)

      expect(resampled.first).to(eq(3.0))
      expect(resampled.last).to(eq(9.0))
    end

    it "interpolates linearly when upsampling" do
      expect(described_class.resample([0.0, 10.0], 3)).to(eq([0.0, 5.0, 10.0]))
    end

    it "selects evenly spaced values when downsampling" do
      expect(described_class.resample([0.0, 1.0, 2.0, 3.0, 4.0], 3)).to(eq([0.0, 2.0, 4.0]))
    end

    it "reproduces a linear ramp at its original resolution" do
      ramp = Array.new(6) { |index| index.to_f }

      expect(described_class.resample(ramp, 6)).to(eq(ramp))
    end

    it "keeps a straight line straight" do
      resampled = described_class.resample([0.0, 4.0], 5)
      steps = resampled.each_cons(2).map { |low, high| high - low }

      expect(steps).to(all(be_within(1e-12).of(1.0)))
    end

    it "repeats a single value" do
      expect(described_class.resample([7.0], 3)).to(eq([7.0, 7.0, 7.0]))
    end

    it "keeps the first value when reduced to one point" do
      expect(described_class.resample([1.0, 2.0, 3.0], 1)).to(eq([1.0]))
    end

    it "returns zeros for an empty curve" do
      expect(described_class.resample([], 3)).to(eq([0.0, 0.0, 0.0]))
    end

    it "rejects a non-positive length" do
      expect { described_class.resample([1.0], 0) }.to(raise_error(ArgumentError, /length/))
    end
  end
end
