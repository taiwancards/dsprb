# frozen_string_literal: true

module Fixtures
  DIRECTORY = File.expand_path("../fixtures", __dir__)
  PCM_SCALE = 32_768.0
  LCG_MULTIPLIER = 6_364_136_223_846_793_005
  LCG_INCREMENT = 1_442_695_040_888_963_407
  LCG_MASK = (1 << 64) - 1
  EPSILON = Float::EPSILON

  CACHE = {}
  LOCK = Mutex.new

  def fixture(name) = LOCK.synchronize { CACHE[name] ||= JSON.parse(File.read(File.join(DIRECTORY, "#{name}.json"))) }

  def fixture_path(*parts) = File.join(DIRECTORY, *parts)

  def from_pcm(integers) = integers.map { |value| value / PCM_SCALE }

  def lcg_uniform(seed, count)
    state = seed
    Array.new(count) do
      state = ((state * LCG_MULTIPLIER) + LCG_INCREMENT) & LCG_MASK
      ((state >> 11).to_f / (1 << 52)) - 1.0
    end
  end

  def euclidean_norm(values) = Math.sqrt(values.sum { |value| value * value })

  def max_abs_difference(left, right)
    expect(left.length).to(eq(right.length))

    left.zip(right).map { |a, b| (a - b).abs }.max || 0.0
  end
end
