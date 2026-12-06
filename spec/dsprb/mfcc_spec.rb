# frozen_string_literal: true

RSpec.describe DSP::Mfcc do
  subject(:mfcc) { described_class.for(sample_rate: sample_rate) }

  let(:spectrum) { mfcc.spectrum }

  describe "#call" do
    it "returns the requested number of coefficients" do
      expect(mfcc.call(spectrum.power(sine(frequency: 1000, length: 512))).length).to(eq(13))
    end

    it "honors a smaller coefficient count" do
      bank = DSP::MelFilterbank.new(sample_rate: sample_rate, size: 512)

      expect(described_class.new(filterbank: bank, coefficients: 5).call(spectrum.power(silence(512))).length).to(eq(5))
    end

    it "is the discrete cosine transform of the log mel energies" do
      power = spectrum.power(sine(frequency: 1000, length: 512))
      expected = DSP::Dct.two(mfcc.filterbank.log_energies(power), 13)

      mfcc.call(power).each_with_index { |value, index| expect(value).to(be_within(1e-12).of(expected[index])) }
    end

    it "places a silent frame at the log energy floor" do
      floor = Math.log(DSP::MelFilterbank::ENERGY_FLOOR)

      expect(mfcc.call(spectrum.power(silence(512))).first)
        .to(be_within(1e-9).of(floor * DSP::MelFilterbank::DEFAULT_FILTERS))
    end

    it "separates tones of different frequency" do
      low = mfcc.call(spectrum.power(sine(frequency: 300, length: 512)))
      high = mfcc.call(spectrum.power(sine(frequency: 3000, length: 512)))

      expect(low.zip(high).map { |a, b| (a - b).abs }.max).to(be > 1.0)
    end

    it "tracks loudness in the zeroth coefficient" do
      quiet = mfcc.call(spectrum.power(sine(frequency: 1000, length: 512, amplitude: 0.01)))
      loud = mfcc.call(spectrum.power(sine(frequency: 1000, length: 512, amplitude: 1.0)))

      expect(loud.first).to(be > quiet.first)
    end
  end

  describe "#sequence" do
    let(:signal) { tone(frequency: 440, length: sample_rate / 2) }

    it "returns one row per frame" do
      rows = mfcc.sequence(signal)
      expected = DSP::Framing.frame_count(signal.length, window: 400, hop: 160)

      expect(rows.length).to(eq(expected))
    end

    it "returns rows of the configured width" do
      expect(mfcc.sequence(signal).map(&:length).uniq).to(eq([13]))
    end

    it "accepts a different window function" do
      expect(mfcc.sequence(signal, window: :hann)).not_to(eq(mfcc.sequence(signal, window: :hamming)))
    end

    it "can skip preemphasis" do
      expect(mfcc.sequence(signal, preemphasis: nil)).not_to(eq(mfcc.sequence(signal)))
    end

    it "repeats itself when the hop is a whole number of periods" do
      harmonics = [200, 400, 800, 1600, 3200]
      periodic = Array.new(sample_rate / 2) do |index|
        harmonics.sum { |frequency| Math.sin(2.0 * Math::PI * frequency * index / sample_rate) } / harmonics.length
      end

      rows = mfcc.sequence(waveform(periodic)).drop(1)

      rows.each { |row|
        row.each_with_index { |value, index| expect(value).to(be_within(1e-6).of(rows.first[index])) }
      }
    end

    it "rejects a transform shorter than the frame, naming both lengths" do
      short = described_class.for(sample_rate: 22_050, size: 512)

      expect { short.sequence(tone(frequency: 440, length: 4410, sample_rate: 22_050)) }
        .to(raise_error(ArgumentError, /551.*512/))
    end

    it "rejects a waveform recorded at another rate" do
      expect { mfcc.sequence(tone(frequency: 440, length: 8000, sample_rate: 8000)) }
        .to(raise_error(ArgumentError, /sample rate/))
    end
  end

  describe ".size_for" do
    it "rounds a frame length up to a power of two" do
      expect([400, 512, 513, 551].map { |length| described_class.size_for(length) }).to(eq([512, 512, 1024, 1024]))
    end

    it "never goes below the smallest real transform" do
      expect(described_class.size_for(1)).to(eq(DSP::Fourier::Real::MINIMUM_SIZE))
    end
  end

  describe ".for" do
    it "sizes the transform for a 25 ms frame at 16 kHz" do
      expect(mfcc.spectrum.size).to(eq(512))
    end

    it "sizes the transform for a 25 ms frame at 22050 Hz" do
      expect(described_class.for(sample_rate: 22_050).spectrum.size).to(eq(1024))
    end

    it "builds a filterbank at the requested rate" do
      expect(mfcc.filterbank.sample_rate).to(eq(sample_rate.to_f))
    end

    it "forwards filterbank options" do
      expect(described_class.for(sample_rate: sample_rate, filters: 40).filterbank.bands.length).to(eq(40))
    end
  end

  describe "construction" do
    it "rejects a non-positive coefficient count" do
      bank = DSP::MelFilterbank.new(sample_rate: sample_rate, size: 512)

      expect { described_class.new(filterbank: bank, coefficients: 0) }.to(raise_error(ArgumentError, /coefficients/))
    end

    it "is immutable" do
      expect(mfcc).to(be_frozen)
    end
  end
end
