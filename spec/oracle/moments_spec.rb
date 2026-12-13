# frozen_string_literal: true

RSpec.describe DSP::SpectralMoments do
  it "computes the weighted moments numpy computes over the same band" do
    fixture("moments")["cases"].each do |entry|
      moments = described_class.of(
        entry["power"],
        sample_rate: entry["sample_rate"],
        size: entry["size"],
        low: entry["low"],
        high: entry["high"]
      )

      %w[centroid spread skewness kurtosis].each do |name|
        expected = entry[name]

        expect(moments.public_send(name)).to(be_within(1e-12 * expected.abs).of(expected))
      end
    end
  end
end
