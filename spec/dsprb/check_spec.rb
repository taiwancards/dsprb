# frozen_string_literal: true

RSpec.describe DSP::Check do
  describe ".positive!" do
    it "returns the value it accepts" do
      expect(described_class.positive!(3, "count")).to(eq(3))
    end

    it "names the argument in the message" do
      expect { described_class.positive!(0, "count") }.to(
        raise_error(ArgumentError, "count must be positive, got 0")
      )
    end

    it "rejects a negative value" do
      expect { described_class.positive!(-2, "hop") }.to(raise_error(ArgumentError, /hop/))
    end
  end

  describe ".non_negative!" do
    it "accepts zero" do
      expect(described_class.non_negative!(0, "order")).to(eq(0))
    end

    it "rejects a negative value" do
      expect { described_class.non_negative!(-1, "order") }.to(
        raise_error(ArgumentError, "order must be non-negative, got -1")
      )
    end
  end

  describe ".at_least!" do
    it "accepts the boundary" do
      expect(described_class.at_least!(2, 2, "points")).to(eq(2))
    end

    it "reports the boundary it wanted" do
      expect { described_class.at_least!(1, 2, "points") }.to(
        raise_error(ArgumentError, "points must be at least 2, got 1")
      )
    end
  end

  describe ".power_of_two!" do
    it "accepts a power of two" do
      expect(described_class.power_of_two!(1024, "FFT size")).to(eq(1024))
    end

    it "rejects a value between powers" do
      expect { described_class.power_of_two!(12, "FFT size") }.to(
        raise_error(ArgumentError, /power of two/)
      )
    end

    it "rejects zero and negatives" do
      expect { described_class.power_of_two!(0, "size") }.to(raise_error(ArgumentError))
      expect { described_class.power_of_two!(-8, "size") }.to(raise_error(ArgumentError))
    end
  end

  describe ".below!" do
    it "accepts a value under the limit" do
      expect(described_class.below!(50.0, 8000.0, "low", "high")).to(eq(50.0))
    end

    it "rejects a value at the limit" do
      expect { described_class.below!(8000.0, 8000.0, "low", "high") }.to(
        raise_error(ArgumentError, /low must be below high/)
      )
    end
  end

  describe ".present!" do
    it "returns a non-empty collection" do
      expect(described_class.present!([1.0], "frame")).to(eq([1.0]))
    end

    it "rejects an empty one" do
      expect { described_class.present!([], "frame") }.to(
        raise_error(ArgumentError, "frame must not be empty")
      )
    end
  end
end
