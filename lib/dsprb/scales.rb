# frozen_string_literal: true

module DSP
  module Scales
    # O'Shaughnessy's mel scale, m = 2595 log10(1 + f / 700).
    MEL_SCALE = 2595.0
    MEL_BREAK_HZ = 700.0

    SEMITONES_PER_OCTAVE = 12.0

    module_function

    def hz_to_mel(hz) = MEL_SCALE * Math.log10(1.0 + (hz / MEL_BREAK_HZ))

    def mel_to_hz(mel) = MEL_BREAK_HZ * ((10.0 ** (mel / MEL_SCALE)) - 1.0)

    def hz_to_semitones(hz, reference:) = SEMITONES_PER_OCTAVE * Math.log2(hz / reference)

    def semitones_to_hz(semitones, reference:) = reference * (2.0 ** (semitones / SEMITONES_PER_OCTAVE))
  end
end
