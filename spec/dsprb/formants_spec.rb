# frozen_string_literal: true

RSpec.describe DSP::Formants do
  subject(:extractor) { described_class.new }

  # Formant frequency and bandwidth pairs, in Hz.
  let(:back_rounded) { [[350, 60], [650, 80], [2400, 150], [3400, 250]] }
  let(:mid_back) { [[570, 80], [840, 90], [2410, 160], [3400, 250]] }
  let(:front) { [[300, 60], [2300, 100], [3000, 170], [3700, 250]] }
  let(:broad) { [[500, 200], [1500, 300], [2500, 400], [3500, 500]] }

  # A 25 ms frame at 22050 Hz, as in the speech analysis this library serves.
  def frame(formants, f0:)
    signal = vowel(f0: f0, formants: formants, length: 4410, sample_rate: 22_050)
    waveform(signal.samples[2000, 551], sample_rate: 22_050)
  end

  # Summed impulse responses of two-pole resonators, given as frequency and pole radius.
  def resonances(*poles)
    responses = poles.map { |frequency, radius|
      resonator_response(frequency: frequency, radius: radius, length: 2048).first
    }

    waveform(responses.transpose.map(&:sum))
  end

  describe "#call" do
    it "separates F1 and F2 of a back rounded vowel across voice pitches" do
      [110.0, 160.0, 220.0, 260.0].each do |f0|
        first, second, third = extractor.call(frame(back_rounded, f0: f0))

        expect(first).to(be_within(35.0).of(350.0))
        expect(second).to(be_within(65.0).of(650.0))
        expect(third).to(be_within(100.0).of(2400.0))
      end
    end

    it "separates F1 and F2 of a mid back vowel" do
      first, second = extractor.call(frame(mid_back, f0: 160.0))

      expect(first).to(be_within(57.0).of(570.0))
      expect(second).to(be_within(84.0).of(840.0))
    end

    it "keeps F2 and F3 of a front vowel apart from F1" do
      first, second, third = extractor.call(frame(front, f0: 120.0))

      expect(first).to(be_within(30.0).of(300.0))
      expect(second).to(be_within(100.0).of(2300.0))
      expect(third).to(be_within(100.0).of(3000.0))
    end

    it "orders the formants by increasing frequency" do
      found = extractor.call(frame(front, f0: 120.0))

      expect(found).to(eq(found.sort))
    end

    it "returns the requested number of formants" do
      expect(described_class.new(count: 2).call(frame(front, f0: 120.0)).length).to(eq(2))
    end

    it "reports nothing above the Nyquist frequency of the decimated rate" do
      found = described_class.new(maximum_frequency: 2750.0).call(frame(back_rounded, f0: 120.0))

      expect(found).to(all(be < 22_050 / 4 / 2.0))
    end

    it "discards a root within the edge margin of 0 Hz" do
      signal = resonances([300.0, 0.99], [1500.0, 0.97])

      expect(extractor.call(signal).first).to(be_between(50.0, 400.0))
      expect(described_class.new(edge_margin: 400.0).call(signal)).to(all(be > 400.0))
    end

    it "does not take a real root for a resonance" do
      [[30.0, 0.995], [150.0, 0.99]].each do |low|
        signal = resonances(low, [1000.0, 0.97])

        expect(described_class.new(edge_margin: 0.0).call(signal)).to(all(be > 1000.0))
      end
    end

    it "returns nothing for a frame that is too short" do
      expect(extractor.call(waveform(silence(20)))).to(eq([]))
    end

    it "returns nothing for a silent frame" do
      expect(extractor.call(waveform(silence(2048)))).to(eq([]))
    end
  end

  describe "#peaks" do
    it "reports the higher envelope level at the sharper resonance" do
      sharp_low = extractor.peaks(resonances([700.0, 0.98], [2200.0, 0.93]))
      sharp_high = extractor.peaks(resonances([700.0, 0.93], [2200.0, 0.98]))

      expect(sharp_low[0].amplitude).to(be > sharp_low[1].amplitude)
      expect(sharp_high[1].amplitude).to(be > sharp_high[0].amplitude)
    end

    it "agrees with the frequencies reported by call" do
      signal = frame(front, f0: 120.0)

      expect(extractor.peaks(signal).map(&:frequency)).to(eq(extractor.call(signal)))
    end
  end

  describe "bandwidths" do
    it "estimates the bandwidths of F1 and F2 to within 30 %" do
      [100.0, 120.0, 200.0].each do |f0|
        first, second = extractor.peaks(frame(broad, f0: f0))

        expect(first.bandwidth).to(be_within(60.0).of(200.0))
        expect(second.bandwidth).to(be_within(90.0).of(300.0))
      end
    end

    # A tenth-order fit of these vowels leaves a spare pole 1000 to 2000 Hz wide above F3.
    it "drops every root wider than the limit" do
      [back_rounded, mid_back].product([110.0, 160.0]).each do |formants, f0|
        peaks = extractor.peaks(frame(formants, f0: f0))

        expect(peaks.map(&:bandwidth)).to(all(be < 1000.0))
      end
    end
  end

  describe "deprecated options" do
    it "accepts and ignores separation and resolution" do
      signal = frame(back_rounded, f0: 120.0)

      expect(described_class.new(separation: 600.0, resolution: 64).call(signal)).to(eq(extractor.call(signal)))
    end
  end

  describe "construction" do
    it "rejects a non-positive count" do
      expect { described_class.new(count: 0) }.to(raise_error(ArgumentError, /count/))
    end

    it "rejects a resolution below two" do
      expect { described_class.new(resolution: 1) }.to(raise_error(ArgumentError, /resolution/))
    end

    it "rejects a negative edge margin" do
      expect { described_class.new(edge_margin: -10) }.to(raise_error(ArgumentError, /edge_margin/))
    end

    it "is immutable" do
      expect(extractor).to(be_frozen)
    end
  end
end
