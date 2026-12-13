# frozen_string_literal: true

RSpec.describe "Cosine transforms and windows against scipy and numpy" do
  describe DSP::Dct::Two do
    let(:cases) { fixture("dct")["cases"] }

    it "is half of scipy.fft.dct(type=2, norm=None) at every length" do
      cases.each do |entry|
        values = entry["values"]
        tolerance = 2.0 * values.length * Fixtures::EPSILON * values.sum(&:abs)

        expect(max_abs_difference(DSP::Dct.two(values, values.length), entry["coefficients"])).to(be <= tolerance)
      end
    end

    it "keeps the leading coefficients when fewer are requested" do
      cases.select { |entry| entry["length"] > 13 }.each do |entry|
        values = entry["values"]
        tolerance = 2.0 * values.length * Fixtures::EPSILON * values.sum(&:abs)

        expect(max_abs_difference(DSP::Dct.two(values, 13), entry["coefficients"].first(13))).to(be <= tolerance)
      end
    end

    it "relates to the orthonormal transform by sqrt(N) for the first coefficient and sqrt(N / 2) for the rest" do
      cases.each do |entry|
        values = entry["values"]
        length = values.length
        rescaled = entry["ortho"].each_with_index.map do |value, index|
          value * Math.sqrt(index.zero? ? length : length / 2.0)
        end

        tolerance = 4.0 * length * Fixtures::EPSILON * values.sum(&:abs)

        expect(max_abs_difference(DSP::Dct.two(values, length), rescaled)).to(be <= tolerance)
      end
    end
  end

  describe DSP::Window do
    {hamming: "hamming", hann: "hann", blackman: "blackman"}.each do |name, key|
      it "builds the symmetric #{name} window of numpy and of scipy.signal.get_window(fftbins=False)" do
        fixture("window")["cases"].each do |entry|
          window = described_class.public_send(name, entry["length"])

          expect(max_abs_difference(window.values_at(*entry["indices"]), entry[key])).to(be <= 4.0 * Fixtures::EPSILON)
        end
      end
    end
  end
end
