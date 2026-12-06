# Changelog

## 2.1.1 — 2026-12-07

- `Formants` no longer takes a real root of the predictor polynomial for a resonance. The root
  finder leaves a real root with an imaginary part near 1e-38 on some platforms and exactly zero
  on others, so with `edge_margin: 0.0` a formant at 0 Hz was reported on one and not on the
  other. Results with the default margin are unchanged.

## 2.1.0 — 2026-12-06

Accuracy release. Formant frequencies and pitch estimates change; feature values computed with
2.0.0 are not comparable with those of this release. Reference measurements below use Praat
6.1.38 through Parselmouth 0.4.7 on citation-form syllables at 22050 Hz from three voices: the
Ministry of Education dictionary voice and the female and male CNS11643 voices. This library
was run at a 5512.5 Hz ceiling, Praat's Burg analysis at 5500 Hz for the first two voices and
5000 Hz for the male voice.

### Fixed

- The constants of `Biquad` and `SpectralMoments` are defined on those classes, as the signatures
  declare: `DSP::Biquad::BUTTERWORTH_Q`, `DSP::SpectralMoments::DEFAULT_LOW_HZ` and the rest. They
  were defined on `DSP` itself.
- `Formants` reports formants from the roots of the predictor polynomial instead of the maxima
  of the all-pole envelope. The envelope of a back rounded vowel often has one maximum for F1
  and F2, and the 250 Hz merge then dropped the weaker one, so F3 was reported as F2. A root
  r e^{iω} above the real axis gives a resonance at ω fs / 2π with bandwidth −ln(r) fs / π.
  Roots within 50 Hz of 0 or Nyquist are discarded, as Praat's Burg analysis does. Roots wider
  than 1000 Hz are discarded too; Praat applies no bandwidth limit, but our Hamming-window
  autocorrelation fit places its spare pole pair, typically 1100–3500 Hz wide, in the F1–F2
  gap of [i]. Of the roots matching a Praat formant with a Praat bandwidth under 600 Hz, 99 %
  are narrower than 595 Hz (F1), 651 Hz (F2) and 1052 Hz (F3).

  Absolute F1 and F2 difference from Praat (Burg, 5 formants, ceiling 5500 Hz), median and
  90th percentile of per-token medians over 30–70 % of the voiced span, Ministry voice:

  | Vowel | n   | F1 2.0.0 | F1 2.1.0 | F2 2.0.0    | F2 2.1.0  |
  | ----- | --- | -------- | -------- | ----------- | --------- |
  | [i]   | 80  | 6 / 23   | 3 / 14   | 89 / 2004   | 74 / 1809 |
  | [e]   | 80  | 6 / 20   | 6 / 20   | 6 / 21      | 4 / 11    |
  | [a]   | 80  | 25 / 612 | 29 / 88  | 23 / 1400   | 12 / 79   |
  | [o]   | 77  | 35 / 134 | 9 / 28   | 1617 / 2849 | 7 / 95    |
  | [u]   | 80  | 7 / 31   | 5 / 18   | 116 / 2556  | 6 / 35    |
  | [y]   | 80  | 3 / 7    | 3 / 8    | 27 / 104    | 12 / 36   |

  Over all 1047 tokens of the three voices, the median difference falls from 11 to 7 Hz for F1
  and from 42 to 11 Hz for F2, the 90th percentile from 111 to 41 Hz and from 2313 to 155 Hz.
  The share of [u] tokens with F2 above 1600 Hz falls from 50 % to 6 % for the Ministry voice
  (Praat 5 %), from 62 % to 12 % for the female CNS voice (Praat 10 %) and from 93 % to 34 % for
  the male CNS voice, for which Praat gives 11 % at 5000 Hz and 23 % at 5500 Hz. The median [u]
  F2 of the Ministry voice moves from 1594 to 813 Hz; Praat gives 818 Hz. The remaining [i] F2
  differences are mostly Praat's: in 25 of 80 Ministry [i] tokens Praat reports a pole wider
  than 1 kHz between F1 and F2 as F2, against 2 of 80 here.

- `Yin` accumulates the cumulative mean normalized difference from lag 1, as the YIN paper
  defines it, instead of from the shortest lag searched, and a dip at the shortest lag can be
  chosen. Harmonic signals between about 440 Hz and the 500 Hz default maximum were reported an
  octave low (470 Hz as 235 Hz). The lags below the search range enter the normalization only
  as their sum, which one pass over the window computes from running sums, so the early stop at
  the first qualifying dip is kept.

  Synthetic vowels, f0 80–500 Hz in 10 Hz steps, 22050 Hz input, 1978 frames per row:

  | Working rate | Vowel | Gross 2.0.0 | Gross 2.1.0 | Octave 2.0.0 | Octave 2.1.0 | Median 2.0.0 | Median 2.1.0 |
  | ------------ | ----- | ----------- | ----------- | ------------ | ------------ | ------------ | ------------ |
  | 5512.5 Hz    | [a]   | 12.2 %      | 2.8 %       | 228          | 6            | 0.17 %       | 0.10 %       |
  | 5512.5 Hz    | [i]   | 12.5 %      | 3.2 %       | 232          | 6            | 0.24 %       | 0.10 %       |
  | 11025 Hz     | [a]   | 7.3 %       | 2.4 %       | 144          | 3            | 0.07 %       | 0.04 %       |
  | 11025 Hz     | [i]   | 11.0 %      | 3.2 %       | 203          | 6            | 0.07 %       | 0.04 %       |

  Gross errors count frames more than 20 % off or unvoiced, octave errors frames at half or twice
  the true f0, and the median is the relative error of voiced frames. Most remaining gross errors
  are the frames at exactly 500 Hz: parabolic refinement on the normalized difference places them
  0.1–0.4 % above the maximum, and they are reported unvoiced. White, red, brown and low-passed
  noise, 60 Hz hum, digital silence and dither stay unvoiced.

  Against Praat's autocorrelation pitch on 60 recordings, frames an octave apart fall from 42 to
  22 for 25 high level-tone syllables of the female CNS voice and from 57 to 8 for 15 of its
  falling-tone syllables; 10 male CNS syllables go from 14 to 16 and 10 Ministry syllables stay
  at 0.

- `DSP.mfcc` defaults its transform size to the smallest power of two that holds a frame. A
  25 ms frame at 22050 Hz is 551 samples, and the former 512 point default read only the first
  512 of them. At 16 kHz the default stays 512.

### Changed

- Requires Ruby 3.4 or later.
- `Mfcc#sequence` raises `ArgumentError` when the spectrum is shorter than a frame, with both
  lengths in the message: `FFT size must be at least 551, got 512`.
- `Spectrum.new` and `Fourier::Real.new` reject a size that is not a power of two.
  `Spectrum.new(1025)` used to construct, then compute a 1024 point transform of frames up to
  1024 samples and raise on longer ones.
- `Formants::Peak` gains `bandwidth`, in Hz. `Peak#amplitude` is the log envelope level at the
  root frequency rather than at the nearest grid point.
- `Formants::DEFAULT_EDGE_MARGIN_HZ` is 50 Hz, as in Praat, instead of 150 Hz. On the reference
  recordings the two values give the same formants.
- `Mfcc.for` without `size:` sizes the transform for a 25 ms frame at the given rate.
- Relicensed from WTFPL to MIT.

### Added

- `DSP::Polynomial.roots`, the roots of a real polynomial by the Aberth-Ehrlich iteration from a
  fixed starting circle, with at most 100 sweeps.
- `DSP::Mfcc.size_for(length)`, the transform size for a frame of `length` samples.
- `Formants::MAXIMUM_BANDWIDTH_HZ`.
- `CITATION.cff`.

### Deprecated

- `Formants.new(separation:)` and `Formants.new(resolution:)` are ignored, along with
  `DEFAULT_SEPARATION_HZ` and `DEFAULT_RESOLUTION`; `resolution:` must still be at least 2. The
  envelope grid and the peak merging they tuned are gone.
- `Mfcc::DEFAULT_SIZE` is no longer the default.

### Performance

Ruby 4.0 with YJIT, 22050 Hz input, best of 5 to 15 runs; the `Yin` rows are medians over four
interleaved rounds:

| Operation                                     | 2.0.0   | 2.1.0   |
| --------------------------------------------- | ------- | ------- |
| `Formants#call` per 25 ms frame, 2228 frames  | 307 us  | 289 us  |
| `Yin#call` over 60 corpus recordings          | 627 ms  | 636 ms  |
| `Yin#call`, 2 s synthetic vowel at 120–180 Hz | 24.5 ms | 25.9 ms |
| `Yin#call`, 2 s synthetic vowel at 300–400 Hz | 9.3 ms  | 9.0 ms  |
| `Yin#call`, 2 s white noise                   | 38.9 ms | 40.0 ms |

The extra pass over each frame costs about one lag of the difference function: 1.4 % on the
corpus recordings, up to 6 % where the period is long and the search runs far. A whole
pronunciation grade, formants included, takes 2–5 % less time than with 2.0.0.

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
