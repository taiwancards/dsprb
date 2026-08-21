# frozen_string_literal: true

RSpec.describe DSP::Dct::Two do
  subject(:transform) { described_class.new(26, 13) }

  let(:values) { Array.new(26) { |index| Math.log(1.0 + (index * 0.37)) } }

  def naive(values, count)
    length = values.length

    Array.new(count) do |coefficient|
      values.each_with_index.sum { |value, index| value * Math.cos(Math::PI * coefficient * (index + 0.5) / length) }
    end
  end

  describe "#call" do
    it "matches a direct evaluation of the DCT-II" do
      expected = naive(values, 13)

      transform.call(values).each_with_index { |value, index| expect(value).to(be_within(1e-12).of(expected[index])) }
    end

    it "returns the requested number of coefficients" do
      expect(described_class.new(26, 5).call(values).length).to(eq(5))
    end

    it "puts the sum of the input in the zeroth coefficient" do
      expect(transform.call(values).first).to(be_within(1e-12).of(values.sum))
    end

    it "is linear" do
      doubled = described_class.new(26, 13).call(values.map { |value| value * 2.0 })

      transform.call(values).each_with_index { |value, index|
        expect(doubled[index]).to(be_within(1e-12).of(value * 2.0))
      }
    end

    it "sends a constant input to a single coefficient" do
      result = transform.call(Array.new(26, 1.0))

      expect(result.first).to(be_within(1e-12).of(26.0))
      expect(result.drop(1)).to(all(be_within(1e-9).of(0.0)))
    end
  end

  describe ".for" do
    it "shares one basis between callers asking for the same sizes" do
      expect(described_class.for(26, 13)).to(be(described_class.for(26, 13)))
    end

    it "keeps different sizes apart" do
      expect(described_class.for(26, 13)).not_to(be(described_class.for(26, 12)))
    end
  end

  describe "construction" do
    it "rejects a non-positive length" do
      expect { described_class.new(0, 4) }.to(raise_error(ArgumentError, /length/))
    end

    it "rejects a non-positive count" do
      expect { described_class.new(8, 0) }.to(raise_error(ArgumentError, /count/))
    end

    it "is immutable" do
      expect(transform).to(be_frozen)
    end
  end
end
