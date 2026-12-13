# frozen_string_literal: true

RSpec.describe "Mel filterbank and MFCC against python_speech_features" do
  let(:data) { fixture("mel") }

  def dense(first, weights, bins)
    row = Array.new(bins, 0.0)
    weights.each_with_index { |weight, index| row[first + index] = weight }
    row
  end

  describe DSP::MelFilterbank do
    let(:banks) do
      data["filterbanks"].map do |entry|
        bank = described_class.new(
          sample_rate: entry["sample_rate"],
          size: entry["size"],
          filters: entry["filters"],
          low: entry["low"],
          high: entry["high"]
        )

        [bank, entry]
      end
    end

    it "builds the triangles of get_filterbanks, weight for weight" do
      banks.each do |bank, entry|
        bins = (entry["size"] / 2) + 1

        bank.bands.zip(entry["rows"]).each do |band, row|
          expect(dense(band.offset, band.weights, bins)).to(eq(dense(row["first"], row["weights"], bins)))
        end
      end
    end

    it "centers the bands on its mel points" do
      banks.each do |bank, entry|
        expect(bank.center_frequencies.length).to(eq(entry["filters"]))
        bank.center_frequencies.zip(entry["centers"]).each do |center, expected|
          expect(center).to(be_within(8.0 * Fixtures::EPSILON * expected).of(expected))
        end
      end
    end
  end

  describe DSP::Mfcc do
    let(:signal) { waveform(from_pcm(data["mfcc"]["samples"]), sample_rate: data["mfcc"]["sample_rate"]) }
    let(:tolerance) { 1e-11 }

    it "computes python_speech_features.mfcc in this library's scaling" do
      rows = DSP.mfcc(signal)

      expect(rows.length).to(eq(data["mfcc"]["coefficients"].length))
      rows.zip(data["mfcc"]["coefficients"]).each do |row, expected|
        expect(max_abs_difference(row, expected)).to(be <= tolerance)
      end
    end

    it "computes the log mel energies of python_speech_features.fbank times the transform size" do
      mfcc = DSP::Mfcc.for(sample_rate: signal.sample_rate)
      window = DSP::Window.hamming(400)
      emphasized = DSP::Framing.preemphasis(signal.samples)
      frames = DSP::Framing.frames(emphasized, window: 400, hop: 160)

      frames.zip(data["mfcc"]["log_mel"]).each do |frame, expected|
        energies = mfcc.filterbank.log_energies(mfcc.spectrum.power(DSP::Window.apply(frame, window)))

        expect(max_abs_difference(energies, expected)).to(be <= tolerance)
      end
    end
  end
end
