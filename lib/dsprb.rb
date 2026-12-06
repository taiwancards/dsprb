# frozen_string_literal: true

require_relative "dsprb/version"
require_relative "dsprb/errors"
require_relative "dsprb/check"
require_relative "dsprb/prepared"
require_relative "dsprb/resolver"
require_relative "dsprb/parabolic"
require_relative "dsprb/waveform"
require_relative "dsprb/wav"
require_relative "dsprb/window"
require_relative "dsprb/framing"
require_relative "dsprb/fourier"
require_relative "dsprb/spectrum"
require_relative "dsprb/scales"
require_relative "dsprb/mel_filterbank"
require_relative "dsprb/dct"
require_relative "dsprb/mfcc"
require_relative "dsprb/decimator"
require_relative "dsprb/autocorrelation"
require_relative "dsprb/lpc"
require_relative "dsprb/polynomial"
require_relative "dsprb/formants"
require_relative "dsprb/pitch_track"
require_relative "dsprb/yin"
require_relative "dsprb/spectral_moments"
require_relative "dsprb/energy"
require_relative "dsprb/biquad"
require_relative "dsprb/curve"

module DSP
  module_function

  def read(path) = Wav.read(path)

  def decode(bytes) = Wav.decode(bytes)

  def pitch(waveform, **options) = Yin.new(**options).call(waveform)

  def formants(waveform, **options) = Formants.new(**options).call(waveform)

  def mfcc(
    waveform,
    size: nil,
    coefficients: Mfcc::DEFAULT_COEFFICIENTS,
    window_seconds: Mfcc::DEFAULT_WINDOW_SECONDS,
    hop_seconds: Mfcc::DEFAULT_HOP_SECONDS,
    **options
  )
    size ||= Mfcc.size_for(waveform.seconds_to_samples(window_seconds))

    Mfcc
      .for(sample_rate: waveform.sample_rate, size: size, coefficients: coefficients, **options)
      .sequence(waveform, window_seconds: window_seconds, hop_seconds: hop_seconds)
  end

  def decimate(waveform, factor) = Decimator.new(factor).call(waveform)

  def lowpass(waveform, cutoff:, sections: 2)
    filter(waveform, Biquad.lowpass(sample_rate: waveform.sample_rate, cutoff: cutoff), sections)
  end

  def highpass(waveform, cutoff:, sections: 2)
    filter(waveform, Biquad.highpass(sample_rate: waveform.sample_rate, cutoff: cutoff), sections)
  end

  def filter(waveform, biquad, sections)
    waveform.with(samples: biquad.apply(waveform.samples, sections: sections))
  end
end
