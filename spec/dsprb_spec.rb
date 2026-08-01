# frozen_string_literal: true

RSpec.describe DSP do
  let(:signal) { tone(frequency: 220, length: 8192) }

  describe "VERSION" do
    it "follows semantic versioning" do
      expect(DSP::VERSION).to(match(/\A\d+\.\d+\.\d+\z/))
    end
  end

  describe ".decode" do
    it "reads a waveform out of a RIFF stream" do
      decoded = described_class.decode(wav_bytes(samples: [0.0, 0.5, -0.5], bits: 16))

      expect(decoded).to(be_a(DSP::Waveform))
      expect(decoded.length).to(eq(3))
    end
  end

  describe ".read" do
    it "reads a waveform from disk" do
      path = File.join(Dir.tmpdir, "dsprb-facade-#{Process.pid}.wav")
      File.binwrite(path, wav_bytes(samples: [0.0, 0.25], bits: 16))

      begin
        expect(described_class.read(path).length).to(eq(2))
      ensure
        File.delete(path)
      end
    end
  end

  describe ".pitch" do
    it "returns a pitch track" do
      expect(described_class.pitch(signal)).to(be_a(DSP::PitchTrack))
    end

    it "agrees with an explicitly constructed estimator" do
      expect(described_class.pitch(signal)).to(eq(DSP::Yin.new.call(signal)))
    end

    it "forwards the search range" do
      expect(described_class.pitch(signal, minimum_frequency: 300.0, maximum_frequency: 600.0).voiced_ratio)
        .to(be < 0.2)
    end
  end

  describe ".formants" do
    it "agrees with an explicitly constructed extractor" do
      resonant = waveform(resonator_response(frequency: 900.0, radius: 0.95, length: 2048).first)

      expect(described_class.formants(resonant)).to(eq(DSP::Formants.new.call(resonant)))
    end

    it "forwards the formant count" do
      resonant = waveform(resonator_response(frequency: 900.0, radius: 0.95, length: 2048).first)

      expect(described_class.formants(resonant, count: 2).length).to(be <= 2)
    end
  end

  describe ".mfcc" do
    it "returns one row per frame" do
      rows = described_class.mfcc(signal)

      expect(rows.length).to(eq(DSP::Framing.frame_count(signal.length, window: 400, hop: 160)))
    end

    it "forwards the coefficient count" do
      expect(described_class.mfcc(signal, coefficients: 20).first.length).to(eq(20))
    end

    it "forwards filterbank options" do
      quiet = described_class.mfcc(signal, filters: 40)

      expect(quiet.first.length).to(eq(13))
    end
  end

  describe ".decimate" do
    it "reduces the sample rate" do
      expect(described_class.decimate(signal, 4).sample_rate).to(eq(4000.0))
    end
  end

  describe ".lowpass" do
    it "preserves the sample rate" do
      expect(described_class.lowpass(signal, cutoff: 1000.0).sample_rate).to(eq(signal.sample_rate))
    end

    it "attenuates a tone above the cutoff" do
      high = tone(frequency: 6000, length: 4096)
      filtered = described_class.lowpass(high, cutoff: 500.0)

      expect(filtered.samples.last(1000).map(&:abs).max).to(be < 0.05)
    end
  end

  describe ".highpass" do
    it "removes a constant offset" do
      offset = waveform(Array.new(4096, 1.0))

      expect(described_class.highpass(offset, cutoff: 200.0).samples.last).to(be_within(1e-6).of(0.0))
    end
  end
end
