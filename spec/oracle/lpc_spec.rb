# frozen_string_literal: true

RSpec.describe "Linear prediction and polynomial roots against numpy and scipy" do
  let(:data) { fixture("lpc") }

  describe DSP::Autocorrelation do
    it "matches numpy dot products of the frame with its shifts" do
      data["lpc"].each do |entry|
        frame = from_pcm(entry["frame"])
        correlation = DSP::Autocorrelation.call(frame, entry["order"])
        tolerance = frame.length * Fixtures::EPSILON * correlation.first

        expect(max_abs_difference(correlation, entry["autocorrelation"])).to(be <= tolerance)
      end
    end
  end

  describe DSP::Lpc do
    it "solves the autocorrelation normal equations as numpy.linalg.solve does" do
      data["lpc"].each do |entry|
        model = DSP::Lpc.solve(from_pcm(entry["frame"]), order: entry["order"])
        scale = entry["coefficients"].map(&:abs).max
        tolerance = 8.0 * Fixtures::EPSILON * entry["condition"] * scale

        expect(model.order).to(eq(entry["order"]))
        expect(max_abs_difference(model.coefficients, entry["coefficients"])).to(be <= tolerance)
      end
    end

    it "reports the residual energy r0 + a . r" do
      data["lpc"].each do |entry|
        model = DSP::Lpc.solve(from_pcm(entry["frame"]), order: entry["order"])
        tolerance = 8.0 * Fixtures::EPSILON * entry["condition"] * entry["autocorrelation"].first

        expect(model.error).to(be_within(tolerance).of(entry["error"]))
      end
    end
  end

  describe DSP::Polynomial do
    def pair_off(found, expected)
      remaining = found.dup

      expected.map do |root|
        nearest = remaining.each_index.min_by { |index| (remaining[index] - root).abs }
        remaining.delete_at(nearest)
      end
    end

    it "finds the roots numpy.roots finds, each within its condition number" do
      data["roots"].each do |entry|
        degree = entry["coefficients"].length - 1
        expected = entry["roots"].map { |real, imaginary| Complex(real, imaginary) }
        found = DSP::Polynomial.roots(entry["coefficients"])

        expect(found.length).to(eq(degree))
        pair_off(found, expected).zip(expected, entry["condition"]).each do |root, reference, condition|
          tolerance = 16.0 * degree * Fixtures::EPSILON * [condition, 1.0].max * reference.abs

          expect((root - reference).abs).to(be <= tolerance)
        end
      end
    end

    it "covers every degree from 1 to 30 and two beyond" do
      degrees = data["roots"].map { |entry| entry["coefficients"].length - 1 }

      expect(degrees).to(include(*(1..30), 40, 60))
    end
  end
end
