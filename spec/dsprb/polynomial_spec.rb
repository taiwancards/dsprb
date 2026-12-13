# frozen_string_literal: true

RSpec.describe DSP::Polynomial do
  def expand(roots)
    roots.reduce([Complex(1.0, 0.0)]) do |coefficients, root|
      shifted = coefficients + [Complex(0.0, 0.0)]
      shifted.each_with_index.map { |value, index| index.zero? ? value : value - (root * coefficients[index - 1]) }
    end
  end

  def sorted(roots) = roots.sort_by { |root| [root.real.round(9), root.imaginary.round(9)] }

  describe ".roots" do
    it "finds distinct real roots" do
      found = described_class.roots([1.0, -6.0, 11.0, -6.0]).map(&:real).sort

      found.zip([1.0, 2.0, 3.0]).each { |value, expected| expect(value).to(be_within(1e-10).of(expected)) }
    end

    it "finds a conjugate pair on the imaginary axis" do
      found = sorted(described_class.roots([1.0, 0.0, 1.0]))

      expect(found[0]).to(be_within(1e-12).of(Complex(0.0, -1.0)))
      expect(found[1]).to(be_within(1e-12).of(Complex(0.0, 1.0)))
    end

    # Five conjugate pairs inside the unit circle, the shape of a tenth-order
    # predictor polynomial.
    it "recovers the poles of a tenth-order all-pole model" do
      poles = [[0.97, 0.15], [0.95, 0.5], [0.9, 1.3], [0.85, 2.0], [0.8, 2.8]]
      roots = poles.flat_map { |radius, angle| [Complex.polar(radius, angle), Complex.polar(radius, -angle)] }
      coefficients = expand(roots).map(&:real)

      found = described_class.roots(coefficients).select { |root| root.imaginary.positive? }.sort_by(&:arg)

      found.zip(poles).each do |root, (radius, angle)|
        expect(root.abs).to(be_within(1e-9).of(radius))
        expect(root.arg).to(be_within(1e-9).of(angle))
      end
    end

    it "finds a repeated root to the accuracy its multiplicity allows" do
      found = described_class.roots(expand([0.5, 0.5, 0.2, -0.3].map { |root| Complex(root, 0.0) }).map(&:real))
      nearest = found.min_by(2) { |root| (root - 0.5).abs }

      nearest.each { |root| expect(root).to(be_within(1e-6).of(Complex(0.5, 0.0))) }
    end

    it "reports a zero root for each trailing zero coefficient" do
      found = described_class.roots([1.0, -1.0, 0.0, 0.0])

      expect(found.count(&:zero?)).to(eq(2))
      expect(found.reject(&:zero?).first).to(be_within(1e-12).of(Complex(1.0, 0.0)))
    end

    it "ignores leading zero coefficients" do
      expect(described_class.roots([0.0, 2.0, -4.0]).first).to(be_within(1e-12).of(Complex(2.0, 0.0)))
    end

    it "returns no roots for a constant" do
      expect(described_class.roots([3.0])).to(eq([]))
      expect(described_class.roots([0.0, 0.0])).to(eq([]))
    end

    it "accepts Integer coefficients" do
      found = sorted(described_class.roots([2, 3, 1]))

      expect(found[0]).to(be_within(1e-12).of(Complex(-1.0, 0.0)))
      expect(found[1]).to(be_within(1e-12).of(Complex(-0.5, 0.0)))
    end

    it "returns every root, zero roots included, as a Complex with Float parts" do
      found = described_class.roots([1.0, -1.0, 0.0, 0.0])

      expect(found.flat_map(&:rect)).to(all(be_a(Float)))
    end

    it "finds the roots of z^8 - 1e-12 on the circle of radius 10^-1.5" do
      found = described_class.roots([1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -1e-12])

      expect(found.map(&:abs)).to(all(be_within(1e-14).of(10.0 ** -1.5)))
      expect(found.map { |root| (root ** 8).real }).to(all(be_within(1e-24).of(1e-12)))
    end

    context("when counting corrections") do
      before { allow(described_class).to(receive(:correct).and_call_original) }

      {
        "z^8 - 1e-12" => [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -1e-12],
        "a tenth-order predictor" => [1.0, -1.2, 0.9, -0.4, 0.2, -0.05, 0.01, 0.3, -0.2, 0.1, 0.05]
      }.each do |name, coefficients|
        it "stops within ten sweeps on #{name}" do
          described_class.roots(coefficients)

          expect(described_class).to(have_received(:correct).at_most(10 * (coefficients.length - 1)).times)
        end
      end
    end

    it "is deterministic" do
      coefficients = [1.0, -1.2, 0.9, -0.4, 0.2, -0.05]

      expect(described_class.roots(coefficients)).to(eq(described_class.roots(coefficients)))
    end
  end
end
