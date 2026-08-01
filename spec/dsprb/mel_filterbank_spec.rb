# frozen_string_literal: true

RSpec.describe DSP::MelFilterbank do
  subject(:filterbank) { described_class.new(sample_rate: 16_000, size: 512) }

  describe "#bands" do
    it "builds one band per filter" do
      expect(filterbank.bands.length).to(eq(described_class::DEFAULT_FILTERS))
    end

    it "peaks at unity in every band" do
      expect(filterbank.bands.map { |band| band.weights.max }).to(all(be_within(1e-12).of(1.0)))
    end

    it "keeps every weight inside the unit interval" do
      expect(filterbank.bands.flat_map(&:weights)).to(all(be_between(0.0, 1.0)))
    end

    it "rises then falls inside each band" do
      filterbank.bands.each do |band|
        peak = band.weights.index(band.weights.max)

        expect(band.weights[0..peak]).to(eq(band.weights[0..peak].sort))
        expect(band.weights[peak..]).to(eq(band.weights[peak..].sort.reverse))
      end
    end

    it "orders the bands by increasing frequency" do
      offsets = filterbank.bands.map(&:offset)

      expect(offsets).to(eq(offsets.sort))
    end

    it "stays inside the spectrum" do
      highest = filterbank.bands.map { |band| band.offset + band.length - 1 }.max

      expect(highest).to(be <= 512 / 2)
    end

    it "spaces the centers linearly on the mel scale" do
      mels = filterbank.center_frequencies.map { |hz| DSP::Scales.hz_to_mel(hz) }
      steps = mels.each_cons(2).map { |low, high| high - low }

      expect(steps).to(all(be_within(1e-6).of(steps.first)))
    end
  end

  describe "#energies" do
    it "sums the weighted power of each band" do
      power = Array.new(257, 1.0)
      band = filterbank.bands.first

      expect(filterbank.energies(power).first).to(be_within(1e-12).of(band.weights.sum))
    end

    it "scales linearly with the power spectrum" do
      power = Array.new(257) { |bin| bin.to_f }
      doubled = power.map { |value| value * 2.0 }

      filterbank.energies(doubled).each_with_index do |value, index|
        expect(value).to(be_within(1e-9).of(2.0 * filterbank.energies(power)[index]))
      end
    end

    it "vanishes for a silent spectrum" do
      expect(filterbank.energies(Array.new(257, 0.0))).to(all(eq(0.0)))
    end
  end

  describe "#log_energies" do
    it "floors the logarithm of a silent band" do
      expect(filterbank.log_energies(Array.new(257, 0.0)))
        .to(all(be_within(1e-12).of(Math.log(described_class::ENERGY_FLOOR))))
    end

    it "is the logarithm of the linear energies" do
      power = Array.new(257) { |bin| (bin + 1).to_f }

      filterbank.log_energies(power).each_with_index do |value, index|
        expect(value).to(be_within(1e-12).of(Math.log(filterbank.energies(power)[index])))
      end
    end
  end

  describe "vocal tract length warping" do
    it "shifts the band centers upwards for a warp above one" do
      warped = described_class.new(sample_rate: 16_000, size: 512, warp: 1.1)

      expect(warped.center_frequencies.last).to(be > filterbank.center_frequencies.last)
    end

    it "leaves the bank unchanged at a warp of one" do
      expect(described_class.new(sample_rate: 16_000, size: 512, warp: 1.0).bands).to(eq(filterbank.bands))
    end
  end

  describe "construction" do
    it "defaults the ceiling to Nyquist" do
      expect(filterbank.high).to(eq(8000.0))
    end

    it "rejects a non-positive filter count" do
      expect { described_class.new(sample_rate: 16_000, size: 512, filters: 0) }
        .to(raise_error(ArgumentError, /filters/))
    end

    it "rejects a non-positive warp" do
      expect { described_class.new(sample_rate: 16_000, size: 512, warp: 0.0) }
        .to(raise_error(ArgumentError, /warp/))
    end

    it "rejects an inverted band range" do
      expect { described_class.new(sample_rate: 16_000, size: 512, low: 4000.0, high: 1000.0) }
        .to(raise_error(ArgumentError, /low/))
    end

    it "is immutable" do
      expect(filterbank).to(be_frozen)
    end
  end
end
