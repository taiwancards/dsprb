# Changelog

## 2.0.0 — 2026-08-21

Performance release. Every value the library produces is unchanged: across a battery of 34
outputs measured against 1.0.0, twenty are bit-identical and the largest relative deviation
anywhere is 1.7e-12, in the all-pole envelope.

Median of three runs on Ruby 4.0 with YJIT, over a 400 sample frame at 16 kHz and a two
second waveform:

| Operation                         | 1.0.0    | 2.0.0    | Speedup |
| --------------------------------- | -------- | -------- | ------- |
| `Window.hamming(400)`             | 113.3 us | 0.4 us   | 266x    |
| `Lpc::Envelope` over 512 points   | 216.3 us | 67.4 us  | 3.21x   |
| `Dct.two(26 -> 13)`               | 9.7 us   | 3.3 us   | 2.98x   |
| `Formants#call`                   | 411.2 us | 137.9 us | 2.98x   |
| `Mfcc#call`                       | 176.1 us | 98.9 us  | 1.78x   |
| `Spectrum#power`, size 512        | 164.9 us | 95.8 us  | 1.72x   |
| `Spectrum#power`, size 1024       | 379.8 us | 238.1 us | 1.60x   |
| `Decimator#call` over 32k samples | 7.1 ms   | 5.3 ms   | 1.35x   |
| `Yin#call` over 2 s               | 63.8 ms  | 47.2 ms  | 1.35x   |

### Breaking

- `Window.hamming` and its siblings memoize by length and coefficients and return a **frozen**
  array. Code that modified a window in place must copy it first.
- `Spectrum` builds a `Fourier::Real` rather than a `Fourier::Radix2`, so `#transform` no longer
  answers to a complex transform's interface. Injecting a `Radix2` explicitly still works.

### Added

- `DSP::Fourier::Real`, a transform for real-valued input. It packs the even and odd samples
  into one complex sequence of half the length, so a real frame costs about half of the complex
  transform. Returns the non-redundant bins `0..size/2`.
- `DSP::Lpc::Envelope`, the all-pole spectral envelope on a fixed grid. Squaring the polynomial
  first turns the sum over coefficients into a sum over their autocorrelation, which is real and
  even, so only cosines remain and the grid precomputes once.
- `DSP::Dct::Two`, the DCT-II on a fixed pair of lengths with a precomputed basis.
- `DSP::Prepared`, the shared memoization used by `DSP::Window`, `DSP::Decimator.for`,
  `DSP::Dct::Two.for` and `DSP::Lpc::Envelope.for` to hold one instance per parameter set.
- `DSP::Check`, the argument validation the stages now share, so a rejected argument reports the
  same way wherever it comes from.
- `DSP::Decimator.to(waveform, target)`, which selects the factor and filters in one step.
- `DSP::Yin.new(minimum_rms:)` reports frames quieter than the threshold as unvoiced without
  running the lag search. Silence carries no pitch, and it is most of a short recording. The
  default of zero leaves behavior unchanged.

### Changed

- `Formants` holds its envelope grid and reuses prepared decimators and windows instead of
  rebuilding them on every frame, which is where most of its 2.98x comes from.
- `Mfcc` holds its DCT basis.
- `Decimator#filter` hoists the bounds test out of the interior of the convolution; only the
  few output samples that reach past the signal pay for it. Output is bit-identical.
- `Yin` accumulates lags in order and stops at the first dip that satisfies the absolute
  threshold, rather than filling the whole difference function first. Output is bit-identical.
- The radix-2 butterfly is inlined into the transform loop.
- `Lpc::Envelope` computes the coefficient autocorrelation through `DSP::Autocorrelation` rather
  than repeating it.

## 1.0.0 — 2026-08-01

Initial public release.

- WAV decoding for 8, 16, 24 and 32 bit PCM and 32 and 64 bit IEEE float, including
  WAVE_FORMAT_EXTENSIBLE, with channel downmixing (`DSP::Wav`, `DSP::Waveform`)
- Radix-2 FFT with precomputed twiddle factors and power spectra (`DSP::Fourier`, `DSP::Spectrum`)
- Generalized cosine windows: Hamming, Hann, Blackman, rectangular (`DSP::Window`)
- Framing and first-order preemphasis (`DSP::Framing`)
- Mel and semitone scales, mel filterbanks with vocal tract length warping, DCT-II and MFCC
  (`DSP::Scales`, `DSP::MelFilterbank`, `DSP::Dct`, `DSP::Mfcc`)
- YIN fundamental frequency estimation with parabolic period refinement (`DSP::Yin`,
  `DSP::PitchTrack`)
- Linear predictive coding by the Levinson-Durbin recursion, with the all-pole spectral envelope
  and formant extraction (`DSP::Autocorrelation`, `DSP::Lpc`, `DSP::Formants`)
- Spectral moments, short-term energy, zero crossing rate and decibel envelopes
  (`DSP::SpectralMoments`, `DSP::Energy`)
- Butterworth biquads and windowed-sinc decimation (`DSP::Biquad`, `DSP::Decimator`)
- Linear contour resampling (`DSP::Curve`)
- RBS signatures under `sig/`
