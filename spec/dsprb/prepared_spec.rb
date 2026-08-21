# frozen_string_literal: true

RSpec.describe DSP::Prepared do
  let(:factory) do
    Class.new do
      extend(DSP::Prepared)

      class << self
        attr_reader :builds

        def build(*key)
          @builds = builds.to_i + 1
          prepared(key) { Object.new }
        end
      end
    end
  end

  it "builds once per key" do
    first = factory.build(:a, 1)
    second = factory.build(:a, 1)

    expect(second).to(be(first))
  end

  it "keeps distinct keys apart" do
    expect(factory.build(:a, 1)).not_to(be(factory.build(:a, 2)))
  end

  it "reports how many it holds" do
    factory.build(:a, 1)
    factory.build(:a, 1)
    factory.build(:b, 1)

    expect(factory.prepared_count).to(eq(2))
  end

  it "gives each extending class its own store" do
    other = Class.new do
      extend(DSP::Prepared)

      def self.build(*key) = prepared(key) { Object.new }
    end

    expect(other.build(:a, 1)).not_to(be(factory.build(:a, 1)))
  end

  # Two threads racing on a cold key must still see one shared instance.
  it "hands every thread the same instance under contention" do
    barrier = Queue.new
    results = 8.times.map do
      Thread.new do
        barrier.pop
        factory.build(:shared, 1)
      end
    end

    8.times { barrier << :go }

    expect(results.map(&:value).uniq.length).to(eq(1))
  end
end
