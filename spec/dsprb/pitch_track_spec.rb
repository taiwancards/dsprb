# frozen_string_literal: true

RSpec.describe DSP::PitchTrack do
  subject(:track) do
    described_class.new(
      f0: [0.0, 220.0, 0.0, 440.0],
      confidence: [0.0, 0.9, 0.0, 0.8],
      times: [0.0, 0.01, 0.02, 0.03],
      hop_seconds: 0.01
    )
  end

  describe "#length" do
    it "counts the analysis frames" do
      expect(track.length).to(eq(4))
    end
  end

  describe "#empty?" do
    it "is false for a populated track" do
      expect(track).not_to(be_empty)
    end

    it "is true for a track without frames" do
      expect(described_class.new(f0: [], confidence: [], times: [], hop_seconds: 0.01)).to(be_empty)
    end
  end

  describe "#voiced_frames" do
    it "counts the frames carrying a pitch estimate" do
      expect(track.voiced_frames).to(eq(2))
    end
  end

  describe "#voiced_ratio" do
    it "reports the share of voiced frames" do
      expect(track.voiced_ratio).to(eq(0.5))
    end

    it "reports zero for an empty track" do
      expect(described_class.new(f0: [], confidence: [], times: [], hop_seconds: 0.01).voiced_ratio).to(eq(0.0))
    end
  end

  describe "#voiced_f0" do
    it "drops the unvoiced frames" do
      expect(track.voiced_f0).to(eq([220.0, 440.0]))
    end
  end

  describe "#each_voiced" do
    it "yields the frequency, time and confidence of every voiced frame" do
      expect(track.each_voiced.to_a).to(eq([[220.0, 0.01, 0.9], [440.0, 0.03, 0.8]]))
    end

    it "returns an enumerator without a block" do
      expect(track.each_voiced).to(be_a(Enumerator))
    end
  end

  describe "value semantics" do
    it "is frozen" do
      expect(track).to(be_frozen)
    end
  end
end
