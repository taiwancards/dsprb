# frozen_string_literal: true

RSpec.describe "Recorded and synthetic vowels against numpy, scipy and python_speech_features" do
  let(:data) { fixture("speech") }
  let(:formant_tolerance) { 1e-6 }

  def expect_peaks(peaks, expected)
    expect(peaks.length).to(eq(expected.length))
    peaks.zip(expected).each do |peak, (frequency, bandwidth, amplitude)|
      expect(peak.frequency).to(be_within(formant_tolerance).of(frequency))
      expect(peak.bandwidth).to(be_within(formant_tolerance).of(bandwidth))
      expect(peak.amplitude).to(be_within(formant_tolerance).of(amplitude))
    end
  end

  describe "the CNS11643 recordings" do
    it "covers [a], [i] and [u] from both voices" do
      expect(data["recordings"].map { |entry| entry["file"] }).to(
        eq(%w[a wu yi].flat_map { |vowel| %w[female male].map { |voice| "cns_#{voice}_#{vowel}.wav" } }.sort)
      )
    end

    it "decode as scipy.io.wavfile reads them, divided by 32768" do
      data["recordings"].each do |entry|
        signal = DSP.read(fixture_path("speech", entry["file"]))

        expect(signal.sample_rate).to(eq(entry["sample_rate"]))
        expect(signal.length).to(eq(entry["length"]))
        expect(signal.samples.sum).to(be_within(1e-9).of(entry["checksum"]))
        expect(signal.samples.sum { |value| value * value }).to(be_within(1e-9).of(entry["sum_of_squares"]))
      end
    end

    it "give the MFCC of python_speech_features, frame for frame" do
      data["recordings"].each do |entry|
        rows = DSP.mfcc(DSP.read(fixture_path("speech", entry["file"])))

        expect(rows.length).to(eq(entry["mfcc"].length))
        rows.zip(entry["mfcc"]).each { |row, expected| expect(max_abs_difference(row, expected)).to(be <= 1e-11) }
      end
    end

    it "give the formants of the same pipeline built from scipy.signal, scipy.linalg and numpy.roots" do
      data["recordings"].each do |entry|
        signal = DSP.read(fixture_path("speech", entry["file"]))
        frame = signal.with(samples: signal.samples[entry["frame_start"], entry["frame_length"]])

        expect_peaks(DSP::Formants.new.peaks(frame), entry["peaks"])
      end
    end
  end

  describe "synthetic vowels" do
    it "give the formants of the same pipeline built from scipy.signal, scipy.linalg and numpy.roots" do
      data["synthetic"].each do |entry|
        expect_peaks(DSP::Formants.new.peaks(waveform(from_pcm(entry["frame"]), sample_rate: 22_050)), entry["peaks"])
      end
    end
  end
end
