# frozen_string_literal: true

RSpec.describe DSP::Dct do
  def naive_dct_two(values, count)
    length = values.length

    Array.new(count) do |coefficient|
      values.each_with_index.sum do |value, index|
        value * Math.cos(Math::PI * coefficient * (index + 0.5) / length)
      end
    end
  end

  describe ".two" do
    it "matches the defining sum" do
      values = [3.0, -1.0, 4.0, 1.0, -5.0, 9.0]

      described_class.two(values, 4).each_with_index do |value, index|
        expect(value).to(be_within(1e-12).of(naive_dct_two(values, 4)[index]))
      end
    end

    it "places a constant signal entirely in the zeroth coefficient" do
      coefficients = described_class.two(Array.new(8, 2.0), 5)

      expect(coefficients.first).to(be_within(1e-12).of(16.0))
      expect(coefficients.drop(1)).to(all(be_within(1e-12).of(0.0)))
    end

    it "returns the requested number of coefficients" do
      expect(described_class.two([1.0, 2.0, 3.0], 7).length).to(eq(7))
    end

    it "is linear" do
      first = [1.0, 2.0, 3.0, 4.0]
      second = [4.0, 3.0, 2.0, 1.0]
      combined = first.each_with_index.map { |value, index| value + second[index] }

      described_class.two(combined, 4).each_with_index do |value, index|
        expect(value).to(
          be_within(1e-12).of(described_class.two(first, 4)[index] + described_class.two(second, 4)[index])
        )
      end
    end

    it "reports the sum of the input as its zeroth coefficient" do
      values = [1.5, -2.5, 3.0]

      expect(described_class.two(values, 1).first).to(be_within(1e-12).of(values.sum))
    end

    it "rejects a non-positive count" do
      expect { described_class.two([1.0], 0) }.to(raise_error(ArgumentError, /count/))
    end
  end
end
