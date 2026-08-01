# Changelog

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
