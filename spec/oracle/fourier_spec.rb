# frozen_string_literal: true

RSpec.describe "Fourier transforms against numpy.fft" do
  def bound(size, norm) = 2.0 * Fixtures::EPSILON * [Math.log2(size), 1.0].max * Math.sqrt(size) * norm

  def worst_error(real, imaginary, entry)
    entry["bins"]
      .each_with_index
      .map do |bin, index|
        Math.hypot(real[bin] - entry["spectrum_real"][index], imaginary[bin] - entry["spectrum_imaginary"][index])
      end
      .max
  end

  describe DSP::Fourier::Radix2 do
    it "matches numpy.fft.fft at every power of two from 1 to 8192" do
      fixture("fourier")["complex"].each do |entry|
        size = entry["size"]
        stream = lcg_uniform(entry["seed"], 2 * size)
        real = stream.first(size)
        imaginary = stream.last(size)
        norm = Math.hypot(euclidean_norm(real), euclidean_norm(imaginary))

        out_real, out_imaginary = described_class.new(size).call(real.dup, imaginary.dup)

        expect(worst_error(out_real, out_imaginary, entry)).to(be <= bound(size, norm))
      end
    end
  end

  describe DSP::Fourier::Real do
    let(:cases) { fixture("fourier")["real"] }

    it "matches numpy.fft.rfft at every power of two from 4 to 8192, zero padding short frames" do
      cases.each do |entry|
        frame = lcg_uniform(entry["seed"], entry["length"])
        real, imaginary = described_class.new(entry["size"]).call(frame)

        expect(worst_error(real, imaginary, entry)).to(be <= bound(entry["size"], euclidean_norm(frame)))
      end
    end

    it "matches the squared magnitude of numpy.fft.rfft" do
      cases.each do |entry|
        frame = lcg_uniform(entry["seed"], entry["length"])
        power = described_class.new(entry["size"]).power(frame)
        tolerance = bound(entry["size"], euclidean_norm(frame))

        entry["bins"].each_with_index do |bin, index|
          expected = entry["power"][index]

          expect(power[bin]).to(be_within(tolerance * ((2.0 * Math.sqrt(expected)) + tolerance)).of(expected))
        end
      end
    end
  end
end
