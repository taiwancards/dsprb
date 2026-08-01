# frozen_string_literal: true

RSpec.describe DSP::Scales do
  describe "mel scale" do
    it "maps direct current onto zero mel" do
      expect(described_class.hz_to_mel(0.0)).to(eq(0.0))
    end

    it "inverts itself" do
      [50.0, 440.0, 1000.0, 8000.0].each do |hz|
        expect(described_class.mel_to_hz(described_class.hz_to_mel(hz))).to(be_within(1e-9).of(hz))
      end
    end

    it "is strictly increasing" do
      mels = [100.0, 500.0, 1000.0, 4000.0].map { |hz| described_class.hz_to_mel(hz) }

      expect(mels).to(eq(mels.sort))
    end

    it "compresses the upper spectrum relative to the lower one" do
      low_span = described_class.hz_to_mel(1000.0) - described_class.hz_to_mel(500.0)
      high_span = described_class.hz_to_mel(8000.0) - described_class.hz_to_mel(7500.0)

      expect(high_span).to(be < low_span)
    end

    it "is nearly linear below the break frequency" do
      expect(described_class.hz_to_mel(100.0) / 100.0)
        .to(be_within(0.1).of(described_class.hz_to_mel(200.0) / 200.0))
    end
  end

  describe "semitone scale" do
    it "reports zero for a unison" do
      expect(described_class.hz_to_semitones(440.0, reference: 440.0)).to(eq(0.0))
    end

    it "reports twelve semitones for an octave" do
      expect(described_class.hz_to_semitones(880.0, reference: 440.0)).to(be_within(1e-12).of(12.0))
    end

    it "reports minus twelve semitones for an octave below" do
      expect(described_class.hz_to_semitones(220.0, reference: 440.0)).to(be_within(1e-12).of(-12.0))
    end

    it "inverts itself" do
      expect(
        described_class.semitones_to_hz(7.0, reference: 440.0).then { |hz|
          described_class.hz_to_semitones(hz, reference: 440.0)
        }
      )
        .to(be_within(1e-12).of(7.0))
    end

    it "places the equal-tempered fifth near a ratio of three halves" do
      expect(described_class.semitones_to_hz(7.0, reference: 440.0) / 440.0).to(be_within(0.005).of(1.5))
    end
  end
end
