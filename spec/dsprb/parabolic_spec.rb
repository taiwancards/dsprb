# frozen_string_literal: true

RSpec.describe DSP::Parabolic do
  describe ".vertex_offset" do
    it "reports no offset for a symmetric extremum" do
      expect(described_class.vertex_offset(1.0, 0.0, 1.0)).to(eq(0.0))
    end

    it "locates the vertex of a known parabola" do
      curve = -> (x) { ((x - 0.25) ** 2) + 1.0 }

      expect(described_class.vertex_offset(curve.call(-1.0), curve.call(0.0), curve.call(1.0)))
        .to(be_within(1e-12).of(0.25))
    end

    it "leans towards the lower neighbour of a minimum" do
      expect(described_class.vertex_offset(0.5, 0.0, 2.0)).to(be < 0.0)
    end

    it "leans towards the higher neighbour of a maximum" do
      expect(described_class.vertex_offset(0.5, 2.0, 1.0)).to(be > 0.0)
    end

    it "reports no offset for three collinear points" do
      expect(described_class.vertex_offset(1.0, 2.0, 3.0)).to(eq(0.0))
    end

    it "reports no offset for three equal points" do
      expect(described_class.vertex_offset(1.0, 1.0, 1.0)).to(eq(0.0))
    end
  end
end
