# frozen_string_literal: true

module DSP
  PitchTrack = Data.define(:f0, :confidence, :times, :hop_seconds) do
    def length = f0.length

    def empty? = f0.empty?

    def voiced_frames = f0.count(&:positive?)

    def voiced_ratio = f0.empty? ? 0.0 : voiced_frames.to_f / f0.length

    def voiced_f0 = f0.select(&:positive?)

    def each_voiced
      return enum_for(:each_voiced) unless block_given?

      f0.each_with_index do |frequency, index|
        yield(frequency, times[index], confidence[index]) if frequency.positive?
      end
    end
  end
end
