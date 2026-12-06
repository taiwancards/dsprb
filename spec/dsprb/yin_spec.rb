# frozen_string_literal: true

RSpec.describe DSP::Yin do
  subject(:estimator) { described_class.new }

  def estimated_f0(frequency, length: 8192)
    estimator.call(tone(frequency: frequency, length: length)).voiced_f0.then { |values| median(values) }
  end

  describe "#call" do
    it "recovers the frequency of a pure tone to within 0.3 %" do
      [90.0, 100.0, 150.0, 220.0, 300.0, 440.0].each do |frequency|
        expect(estimated_f0(frequency)).to(be_within(frequency * 0.003).of(frequency))
      end
    end

    # Glottal pulses through four formants, f0 rounded to a whole period at 22050 Hz.
    it "tracks synthetic vowels without octave or gross errors" do
      formants = [[570, 80], [840, 90], [2410, 160], [3400, 250]]

      [85.0, 110.0, 160.0, 220.0, 300.0].each do |f0|
        expected = 22_050.0 / (22_050 / f0).round
        track = estimator.call(vowel(f0: f0, formants: formants, length: 22_050, sample_rate: 22_050))

        expect(track.voiced_ratio).to(eq(1.0))
        expect(track.voiced_f0).to(all(be_within(expected * 0.03).of(expected)))
        expect(median(track.voiced_f0)).to(be_within(expected * 0.003).of(expected))
      end
    end

    it "is unaffected by amplitude" do
      quiet = estimator.call(tone(frequency: 200, length: 8192, amplitude: 0.01))
      loud = estimator.call(tone(frequency: 200, length: 8192, amplitude: 1.0))

      expect(median(quiet.voiced_f0)).to(be_within(1e-6).of(median(loud.voiced_f0)))
    end

    it "reports high confidence for a clean tone" do
      track = estimator.call(tone(frequency: 200, length: 8192))

      expect(track.confidence.reject(&:zero?).min).to(be > 0.8)
    end

    it "marks silence as unvoiced" do
      track = estimator.call(waveform(silence(8192)))

      expect(track.f0).to(all(eq(0.0)))
      expect(track.confidence).to(all(eq(0.0)))
    end

    it "marks a tone below the search range as unvoiced" do
      track = described_class
        .new(minimum_frequency: 200.0, maximum_frequency: 400.0)
        .call(tone(frequency: 100, length: 8192))

      expect(track.voiced_ratio).to(eq(0.0))
    end

    it "aligns the frame times with the reported hop" do
      track = estimator.call(tone(frequency: 200, length: 8192))

      track.times.each_cons(2) { |early, late| expect(late - early).to(be_within(1e-9).of(track.hop_seconds)) }
    end

    it "reports one confidence and one time per estimate" do
      track = estimator.call(tone(frequency: 200, length: 8192))

      expect(track.confidence.length).to(eq(track.length))
      expect(track.times.length).to(eq(track.length))
    end

    it "returns an empty track for a signal shorter than one analysis window" do
      expect(estimator.call(tone(frequency: 200, length: 64))).to(be_empty)
    end

    it "tracks a tone recorded at a higher sample rate" do
      track = estimator.call(tone(frequency: 200, length: 32_768, sample_rate: 44_100))

      expect(median(track.voiced_f0)).to(be_within(0.6).of(200.0))
    end
  end

  describe "the top of the range" do
    def harmonic_f0(frequency, **options)
      described_class
        .new(hop_seconds: 0.01, **options)
        .call(harmonics(frequency: frequency, length: 11_025, sample_rate: 22_050))
        .voiced_f0
        .then { |values| values.empty? ? 0.0 : median(values) }
    end

    it "tracks harmonic signals up to the default maximum" do
      [440.0, 470.0, 490.0].each do |frequency|
        expect(harmonic_f0(frequency)).to(be_within(frequency * 0.01).of(frequency))
      end
    end

    it "tracks them at a finer working rate" do
      [450.0, 470.0, 490.0].each do |frequency|
        expect(harmonic_f0(frequency, working_rate: 11_025.0)).to(be_within(frequency * 0.01).of(frequency))
      end
    end

    it "tracks them below a lowered maximum" do
      expect(harmonic_f0(285.0, maximum_frequency: 300.0)).to(be_within(2.85).of(285.0))
    end

    it "keeps the low end" do
      [80.0, 120.0].each do |frequency|
        expect(harmonic_f0(frequency)).to(be_within(frequency * 0.01).of(frequency))
      end
    end

    # A constant offset far above the variation is near-silence as recorded
    # through a DC-coupled input; d does not depend on the offset.
    it "marks near-silence on a DC offset as unvoiced" do
      [0.1, 0.9].product([1e-9, 1e-6, 1.0 / 32_768]).each do |offset, spread|
        random = Random.new(7)
        quiet = waveform(Array.new(22_050) { offset + ((random.rand - 0.5) * spread) }, sample_rate: 22_050)

        expect(described_class.new.call(quiet).voiced_frames).to(eq(0))
      end
    end

    it "marks a constant signal unvoiced where the shortest lag is exactly the maximum" do
      [0.1, 0.3, 0.5, -0.7, 3.0 / 32_768].each do |offset|
        expect(described_class.new.call(waveform(Array.new(16_000, offset))).voiced_frames).to(eq(0))
      end
    end

    it "tracks a harmonic signal on a DC offset as without it" do
      plain = harmonics(frequency: 470.0, length: 11_025, sample_rate: 22_050)
      raised = waveform(plain.samples.map { |value| value + 0.5 }, sample_rate: 22_050)
      estimator = described_class.new(hop_seconds: 0.01)

      expect(median(estimator.call(raised).voiced_f0)).to(be_within(0.01).of(median(estimator.call(plain).voiced_f0)))
    end

    it "marks white noise as unvoiced" do
      random = Random.new(20_261_206)
      noise = waveform(Array.new(22_050) { random.rand(-0.3..0.3) }, sample_rate: 22_050)

      expect(described_class.new(hop_seconds: 0.01).call(noise).voiced_ratio).to(eq(0.0))
    end
  end

  describe "construction" do
    it "rejects an inverted frequency range" do
      expect { described_class.new(minimum_frequency: 400.0, maximum_frequency: 100.0) }
        .to(raise_error(ArgumentError, /minimum_frequency/))
    end

    it "rejects a non-positive minimum frequency" do
      expect { described_class.new(minimum_frequency: 0.0) }.to(raise_error(ArgumentError, /minimum_frequency/))
    end

    it "rejects a non-positive hop" do
      expect { described_class.new(hop_seconds: 0.0) }.to(raise_error(ArgumentError, /hop_seconds/))
    end

    it "rejects a non-positive working rate" do
      expect { described_class.new(working_rate: 0.0) }.to(raise_error(ArgumentError, /working_rate/))
    end

    it "is immutable" do
      expect(estimator).to(be_frozen)
    end
  end

  describe "the silence gate" do
    let(:half_silent) do
      voiced = tone(frequency: 180.0, length: sample_rate)
      waveform(Array.new(sample_rate, 0.0) + voiced.samples)
    end

    # Skipping the lag search on frames that cannot carry a pitch is the
    # difference between paying for a recording and paying for its speech.
    it "reports a quiet frame unvoiced without searching it" do
      gated = described_class.new(hop_seconds: 0.01, minimum_rms: 0.05).call(half_silent)
      leading = gated.f0.first(gated.f0.length / 4)

      expect(leading).to(all(eq(0.0)))
    end

    it "leaves the voiced frames exactly as an ungated run finds them" do
      plain = described_class.new(hop_seconds: 0.01).call(half_silent)
      gated = described_class.new(hop_seconds: 0.01, minimum_rms: 0.05).call(half_silent)

      plain.f0.each_with_index do |value, index|
        next unless value.positive? && gated.f0[index].positive?

        expect(gated.f0[index]).to(eq(value))
      end
    end

    it "changes nothing when left at its default" do
      plain = described_class.new(hop_seconds: 0.01).call(half_silent)
      explicit = described_class.new(hop_seconds: 0.01, minimum_rms: 0.0).call(half_silent)

      expect(explicit.f0).to(eq(plain.f0))
      expect(explicit.confidence).to(eq(plain.confidence))
    end

    it "silences everything when the gate is above the whole signal" do
      gated = described_class.new(hop_seconds: 0.01, minimum_rms: 10.0).call(half_silent)

      expect(gated.f0).to(all(eq(0.0)))
      expect(gated.confidence).to(all(eq(0.0)))
    end

    it "rejects a negative gate" do
      expect { described_class.new(minimum_rms: -1.0) }.to(raise_error(ArgumentError, /minimum_rms/))
    end
  end
end
