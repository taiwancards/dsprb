# frozen_string_literal: true

RSpec.describe "Filters and resampling against scipy.signal and numpy" do
  let(:data) { fixture("filters") }

  describe DSP::Decimator do
    let(:input) { from_pcm(data["input"]) }

    it "builds the kernel of scipy.signal.firwin(taps, 0.9 / factor, window='hamming')" do
      data["decimators"].each do |entry|
        decimator = described_class.new(entry["factor"])

        expect(decimator.taps).to(eq(entry["taps"]))
        expect(max_abs_difference(decimator.kernel, entry["kernel"])).to(be <= 4.0 * Fixtures::EPSILON)
      end
    end

    it "keeps the centered samples of scipy.signal.upfirdn with that kernel" do
      data["decimators"].each do |entry|
        reduced = described_class.new(entry["factor"]).call(waveform(input, sample_rate: 1000 * entry["factor"]))
        tolerance = entry["taps"] * Fixtures::EPSILON

        expect(max_abs_difference(reduced.samples, entry["output"])).to(be <= tolerance)
      end
    end

    context("with the 31 tap kernel of factors 2 to 4") do
      let(:passband_ripple_db) { 0.08 }
      let(:stopband_db) { {2 => -64.0, 3 => -53.2, 4 => -52.6} }

      def grid(low, high, points) = (0..points).map { |step| low + ((high - low) * step / points.to_f) }

      def tone_gain_db(decimator, frequency, rate)
        tone = tone(frequency: frequency, length: 2048 * decimator.factor, sample_rate: rate)
        interior = decimator.call(tone).samples[64...-64]

        20.0 * Math.log10(Math.sqrt(2.0 * interior.sum { |value| value * value } / interior.length))
      end

      it "stays within the passband ripple up to half the new Nyquist frequency" do
        (2..4).each do |factor|
          kernel = described_class.new(factor).kernel
          gains = grid(0.0, 0.25 / factor, 400).map { |frequency| response_db(kernel, frequency) }

          expect(gains.map(&:abs).max).to(be <= passband_ripple_db)
        end
      end

      it "attenuates everything from one and a half times the new Nyquist frequency up" do
        (2..4).each do |factor|
          kernel = described_class.new(factor).kernel
          worst = grid(0.75 / factor, 0.5, 2000).map { |frequency| response_db(kernel, frequency) }.max

          expect(worst).to(be <= stopband_db.fetch(factor))
        end
      end

      it "agrees with the response scipy.signal.freqz reports on a 65536 point grid" do
        data["decimators"].select { |entry| entry["factor"] <= 4 }.each do |entry|
          response = entry["response"]

          expect(response["stopband_max_db"]).to(be <= stopband_db.fetch(entry["factor"]))
          expect([response["passband_max_db"], -response["passband_min_db"]].max).to(be <= passband_ripple_db)
          expect(response_db(entry["kernel"], 0.25 / entry["factor"])).to(
            be_within(1e-9).of(response["at_half_nyquist_db"])
          )
        end
      end

      it "suppresses tones in the stopband and passes tones in the passband once decimated" do
        (2..4).each do |factor|
          decimator = described_class.new(factor)
          rate = 8000.0 * factor

          nyquist = rate / 2.0 / factor

          [1.5, 1.55, 1.7, 1.9, 2.3, 2.7, 3.3, 3.7]
            .map { |ratio| ratio * nyquist }
            .select { |frequency| frequency < rate / 2.0 }
            .each { |frequency|
              expect(tone_gain_db(decimator, frequency, rate)).to(be <= stopband_db.fetch(factor) + 0.5)
            }
          [0.1, 0.25, 0.5].map { |ratio| ratio * nyquist }.each do |frequency|
            expect(tone_gain_db(decimator, frequency, rate)).to(be_within(passband_ripple_db + 0.02).of(0.0))
          end
        end
      end
    end
  end

  describe DSP::Biquad do
    let(:burst) { from_pcm(data["burst"]) }

    it "designs the second-order Butterworth sections of scipy.signal.butter" do
      data["biquads"].each do |entry|
        %w[lowpass highpass].each do |kind|
          biquad = described_class.public_send(kind, sample_rate: entry["sample_rate"], cutoff: entry["cutoff"])
          numerator = entry[kind]["numerator"]
          denominator = entry[kind]["denominator"]

          expect(max_abs_difference([biquad.b0, biquad.b1, biquad.b2], numerator)).to(be <= 4.0 * Fixtures::EPSILON)
          expect(max_abs_difference([1.0, biquad.a1, biquad.a2], denominator)).to(be <= 4.0 * Fixtures::EPSILON)
        end
      end
    end

    it "filters as scipy.signal.lfilter does, once and cascaded twice" do
      data["biquads"].each do |entry|
        %w[lowpass highpass].each do |kind|
          biquad = described_class.public_send(kind, sample_rate: entry["sample_rate"], cutoff: entry["cutoff"])
          once = biquad.apply(burst).each_slice(7).map(&:first)
          twice = biquad.apply(burst, sections: 2).each_slice(7).map(&:first)

          expect(max_abs_difference(once, entry[kind]["once"])).to(be <= 1e-12)
          expect(max_abs_difference(twice, entry[kind]["twice"])).to(be <= 1e-12)
        end
      end
    end
  end

  describe DSP::Curve do
    it "interpolates as numpy.interp onto numpy.linspace(0, n - 1, length)" do
      data["curves"].each do |entry|
        tolerance = 64.0 * Fixtures::EPSILON * entry["values"].map(&:abs).max
        resampled = described_class.resample(entry["values"], entry["length"])

        expect(max_abs_difference(resampled, entry["resampled"])).to(be <= tolerance)
      end
    end
  end
end
