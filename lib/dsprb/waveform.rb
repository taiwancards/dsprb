# frozen_string_literal: true

module DSP
  Waveform = Data.define(:samples, :sample_rate) do
    def initialize(samples:, sample_rate:)
      super(samples: samples, sample_rate: Check.positive!(Float(sample_rate), "sample rate"))
    end

    def length = samples.length

    def duration = samples.length / sample_rate

    def nyquist = sample_rate / 2.0

    def empty? = samples.empty?

    def frames(window:, hop:) = Framing.frames(samples, window: window, hop: hop)

    def seconds_to_samples(seconds) = (seconds * sample_rate).round
  end
end
