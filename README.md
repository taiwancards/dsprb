# dsprb · 純 Ruby 語音訊號分析

[![DOI](https://zenodo.org/badge/1319103901.svg)](https://doi.org/10.5281/zenodo.25157819)

Acoustic analysis of speech in pure Ruby: WAV decoding, radix-2 FFT, generalized cosine windows,
mel filterbanks and MFCC, YIN fundamental frequency tracking, linear prediction by the
Levinson–Durbin recursion, formant frequencies and bandwidths from the roots of the predictor
polynomial, spectral moments, Butterworth biquads, windowed-sinc decimation and short-term energy.
No runtime dependencies, no native extensions, deterministic output. Every stage is checked against
numpy, scipy, python_speech_features or Praat on fixtures kept in the repository.

用純 Ruby 做語音的聲學分析：讀 WAV 檔、基數 2 FFT、廣義餘弦窗、梅爾濾波器組跟 MFCC、用 YIN 追蹤基頻、用 Levinson–Durbin 遞迴做線性預測、從預測多項式的根求共振峰的頻率跟頻寬，還有頻譜動差、Butterworth 雙二階濾波器、加窗 sinc 降取樣跟短時能量。執行時不需要任何相依套件，也沒有原生擴充，同樣的輸入一定得到同樣的結果。每個步驟都用儲存庫裡的測試資料，跟 numpy、scipy、python_speech_features 或 Praat 比對過。

**English** · [中文](#中文)

## English

### Methods

| Class                              | Method                                                                                                                                                                         | Primary source                                                      |
| ---------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------- |
| `Fourier::Radix2`, `Fourier::Real` | iterative radix-2 decimation-in-time FFT; a real frame of n samples runs as one complex transform of n / 2                                                                     | Cooley and Tukey 1965                                               |
| `Window`                           | symmetric generalized cosine windows: Hamming, Hann, Blackman                                                                                                                  | Harris 1978                                                         |
| `MelFilterbank`, `Mfcc`            | triangular filters evenly spaced in mel, log band energies, DCT-II                                                                                                             | Davis and Mermelstein 1980; the mel formula from O'Shaughnessy 1987 |
| `Yin`                              | steps 1–5 of YIN: difference function, cumulative mean normalized difference, absolute threshold, parabolic interpolation. Step 6, the best local estimate, is not implemented | de Cheveigné and Kawahara 2002                                      |
| `Lpc`                              | autocorrelation method, Levinson–Durbin recursion                                                                                                                              | Durbin 1960; Markel and Gray 1976                                   |
| `Formants`                         | frequency and bandwidth of each complex root of the predictor polynomial                                                                                                       | Atal and Hanauer 1971                                               |
| `Polynomial`                       | all roots at once by the Aberth–Ehrlich iteration                                                                                                                              | Aberth 1973; Ehrlich 1967                                           |
| `SpectralMoments`                  | centroid, spread, skewness and excess kurtosis of a power spectrum over a band                                                                                                 | Forrest et al. 1988                                                 |
| `Biquad`                           | second-order low-pass and high-pass sections; Butterworth at Q = 1/√2                                                                                                          | Bristow-Johnson                                                     |
| `Decimator`                        | Hamming-windowed sinc low-pass, then every factor-th sample                                                                                                                    |                                                                     |

### Install

```sh
gem install dsprb
```

Requires Ruby 3.4 or later. The gem is `dsprb`, the module `DSP`. An invalid size, rate or range
raises `ArgumentError` naming the argument and the value; an unknown window name raises
`DSP::UnknownStrategyError`, an unsupported WAV file `DSP::FormatError`.

### Waveforms

`DSP::Wav` decodes 8-, 16-, 24- and 32-bit PCM and 32- and 64-bit IEEE float, including
`WAVE_FORMAT_EXTENSIBLE`, and averages channels to mono. Every analysis takes a `DSP::Waveform`,
which carries the sample rate with the samples.

```ruby
require "dsprb"

signal = DSP.read("utterance.wav")   # or DSP.decode(bytes)
signal.sample_rate                   # => 16000.0
signal.duration                      # => 1.0

DSP::Waveform.new(samples: samples, sample_rate: 16_000)
```

### Pitch

The signal is decimated by an integer factor toward `working_rate:` before the search. Unvoiced
frames report `0.0`, so `track.f0` is a dense numeric array.

```ruby
track = DSP.pitch(signal, minimum_rms: 0.01)

track.hop_seconds   # => 0.008
track.voiced_f0     # => [196.04, ...]
track.times         # frame start times, s
track.confidence    # 1 − d′(τ) at the chosen dip, 0.0 when unvoiced
```

| Option of `DSP.pitch`, `Yin.new` | Default  | Meaning                                                  |
| -------------------------------- | -------- | -------------------------------------------------------- |
| `minimum_frequency:`             | `70.0`   | lowest f0 searched, Hz                                   |
| `maximum_frequency:`             | `500.0`  | highest f0 searched, Hz                                  |
| `hop_seconds:`                   | `0.008`  | frame step, s                                            |
| `threshold:`                     | `0.15`   | absolute threshold: the first dip below it is the period |
| `voiced_threshold:`              | `0.35`   | a frame whose deepest dip stays above it is unvoiced     |
| `working_rate:`                  | `5512.5` | the rate decimation approaches from above, Hz            |
| `minimum_rms:`                   | `0.0`    | frames quieter than this are unvoiced without a search   |

### Cepstral features

```ruby
frames = DSP.mfcc(signal)                                  # 98 frames × 13 coefficients for 1 s at 16 kHz
DSP.mfcc(signal, coefficients: 20, filters: 40, warp: 1.1)

DSP::Mfcc.for(sample_rate: 16_000).sequence(signal, window: :hann, preemphasis: nil)
```

`DSP.mfcc` takes `coefficients:` (13), `window_seconds:` (0.025), `hop_seconds:` (0.010) and
`size:`, the FFT size, by default the smallest power of two that holds a frame (512 at 16 kHz,
1024 at 22050 Hz). Filterbank options pass through: `filters:` (26), `low:` (50.0 Hz), `high:`
(Nyquist) and `warp:` (1.0), a vocal tract length factor that multiplies the band edges. Frames
are pre-emphasized by 0.97 and Hamming-windowed. Each stage also works on its own:

```ruby
spectrum = DSP::Spectrum.new(512)
filterbank = DSP::MelFilterbank.new(sample_rate: 16_000, size: 512, filters: 26)
window = DSP::Window.hamming(400)

log_mel = signal.frames(window: 400, hop: 160).map do |frame|
  filterbank.log_energies(spectrum.power(DSP::Window.apply(frame, window)))
end
```

`Spectrum#power` returns `size / 2 + 1` bins; a shorter frame is zero padded at the end, a longer
one truncated. `#magnitude`, `#frequencies(sample_rate)` and `#bin_of(frequency, sample_rate)` are
also available.

### Formants

The whole waveform is one analysis frame: pass 20 to 30 ms of a vowel. The frame is decimated by
the largest integer factor that keeps the rate at or above twice `maximum_frequency:`,
Hamming-windowed, pre-emphasized and fitted with an all-pole model of order 2 × `count:` + 2. A
root r e^{iω} above the real axis is a resonance at ω fs / 2π with bandwidth −ln(r) fs / π; roots
within `edge_margin:` of 0 Hz or Nyquist and roots wider than 1000 Hz are discarded.

```ruby
DSP.formants(vowel)                      # => [F1, F2, F3, F4] in Hz, fewer if fewer roots qualify

peak = DSP::Formants.new.peaks(vowel).first
peak.bandwidth                           # Hz, below 1000
peak.amplitude                           # ln of the all-pole envelope at the peak

model = DSP::Lpc.solve(frame, order: 10)
model.coefficients                       # [1.0, a1, ..., a10]
model.envelope(points: 512)              # 1 / |A(e^{iω})|² from 0 to Nyquist
DSP::Polynomial.roots([1.0, -3.0, 2.0])  # => roots 2 and 1, as Complex
```

Options: `maximum_frequency:` (5500.0 Hz), `count:` (4), `edge_margin:` (50.0 Hz). 22050 and
44100 Hz input is analyzed at 11025 Hz, 48000 Hz at 12000 Hz; 16000 Hz input is not decimated and
is analyzed up to 8000 Hz. The ceiling only selects the decimation factor, so at these rates
5000 and 5500 Hz give the same analysis.

### Spectral moments, energy, filters

```ruby
power = DSP::Spectrum.new(1024).power(frame)
moments = DSP::SpectralMoments.of(power, sample_rate: 16_000, size: 1024, low: 500.0)
moments.centroid                                         # => 4904.8
moments.kurtosis                                         # => -0.708

DSP::Energy.frame_db(frame)                              # mean power, dB
DSP::Energy.zero_crossing_rate(frame)                    # crossings per sample interval
DSP::Energy.envelope_db(samples, window: 400, hop: 160)

DSP.highpass(signal, cutoff: 60.0)                       # two Butterworth sections
DSP.lowpass(signal, cutoff: 4000.0, sections: 2)
DSP::Biquad.lowpass(sample_rate: 16_000, cutoff: 1000.0, q: 2.0).apply(samples)
DSP.decimate(signal, 4)

DSP::Curve.resample(contour, 16)
DSP::Scales.hz_to_semitones(392.0, reference: 196.0)     # => 12.0
```

By default the moments cover the band from 500 Hz to 200 Hz below Nyquist. The decimator kernel has
31 taps for factors up to 4 and 8 × factor − 1 taps beyond, with the cutoff at 0.45 of the reduced
rate.

### Conventions

| Quantity          | Definition                                                                                                                                                                                                                            |
| ----------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Windows           | symmetric, w[i] = Σₖ (−1)ᵏ aₖ cos(2πki / (N − 1)): Hamming 0.54, 0.46; Hann 0.5, 0.5; Blackman 0.42, 0.5, 0.08. Equal to `numpy.hamming`, `numpy.hanning`, `numpy.blackman`, not to the periodic default of `scipy.signal.get_window` |
| Power spectrum    | \|X[k]\|², k = 0 … n / 2, without a 1 / n factor                                                                                                                                                                                      |
| Mel scale         | m = 2595 log₁₀(1 + f / 700)                                                                                                                                                                                                           |
| Mel filterbank    | triangles with a peak of 1, not area-normalized; band edges evenly spaced in mel from `low` to `high`, placed on bin ⌊(n + 1) f / fs⌋ as in python_speech_features; `warp` multiplies the edge frequencies                            |
| Log energy        | natural logarithm, band energy floored at 10⁻¹²                                                                                                                                                                                       |
| DCT-II            | X[k] = Σᵢ x[i] cos(πk(i + ½) / N), unnormalized: half of `scipy.fft.dct(type=2)`. The orthonormal transform is X[0] / √N and X[k] √(2 / N)                                                                                            |
| MFCC              | `python_speech_features.mfcc(ceplifter=0, appendEnergy=False, winfunc=numpy.hamming)` rescaled: c₀ = c₀′ √N + N ln n, cₖ = cₖ′ √(N / 2), for N filters and transform size n. No liftering, no padded last frame                       |
| Pre-emphasis      | y[0] = x[0], y[i] = x[i] − α x[i − 1]                                                                                                                                                                                                 |
| Linear prediction | autocorrelation method, r[k] = Σᵢ x[i] x[i + k] without normalization; A(z) = 1 + Σₖ aₖ z⁻ᵏ; residual energy r[0] + Σₖ aₖ r[k]                                                                                                        |
| Decimation        | kernel `scipy.signal.firwin(taps, 0.9 / factor, window="hamming")`, centered: output k is input k × factor, zeros beyond both ends                                                                                                    |
| Biquads           | Bristow-Johnson's cookbook; at Q = 1/√2 equal to `scipy.signal.butter(2, cutoff, fs=rate)`                                                                                                                                            |

### Verification

The suite has 449 examples and needs only Ruby. It covers 1036 of 1038 lines and 213 of 219
branches of `lib` (Ruby's `Coverage`). Mutation testing with mutant 0.17.1 (light operators, 120 s
timeout per mutation) over the 128 subjects of `DSP*` kills 9449 of 10,367 mutations, 91.14 %.

`spec/oracle` compares every stage with an independent implementation: numpy 2.5.5, scipy 1.18.1
and python_speech_features 0.6, on fixtures documented in
[spec/fixtures](spec/fixtures/README.md). Tolerances follow from float64 rounding,
ε = 2.2 × 10⁻¹⁶.

| Stage                  | Reference                                      | Range                                | Tolerance             | Largest error / tolerance |
| ---------------------- | ---------------------------------------------- | ------------------------------------ | --------------------- | ------------------------- |
| FFT, complex           | `numpy.fft.fft`                                | n = 1–8192                           | 2ε log₂n √n ‖x‖       | 0.06                      |
| FFT, real              | `numpy.fft.rfft`                               | n = 4–8192, short frames zero padded | 2ε log₂n √n ‖x‖       | 0.06                      |
| DCT-II                 | `scipy.fft.dct`                                | N = 1–100                            | 2Nε Σ\|x\|            | 0.13                      |
| Windows                | `numpy.hamming`, `hanning`, `blackman`         | N = 1–1024                           | 4ε                    | 0.5                       |
| Levinson–Durbin        | `numpy.linalg.solve`                           | orders 2–20                          | 8ε κ(R) max\|a\|      | 0.03                      |
| Polynomial roots       | `numpy.roots`                                  | degrees 1–30, 40, 60                 | 16 dε max(κ, 1) \|z\| | 0.06                      |
| Mel filterbank         | `python_speech_features.get_filterbanks`       | 6 banks, 20–40 filters               | exact                 | 0                         |
| MFCC, log mel energies | `python_speech_features.mfcc`, `fbank`         | 23 synthetic, 545 recorded frames    | 10⁻¹¹                 | 0.03                      |
| Decimator              | `scipy.signal.firwin`, `upfirdn`               | factors 2–12                         | taps × ε              | 0.05                      |
| Biquads                | `scipy.signal.butter`, `lfilter`               | 5 designs, 1 and 2 sections          | 10⁻¹²                 | 0.04                      |
| Formants               | the same pipeline from scipy and `numpy.roots` | 6 recorded, 3 synthetic frames       | 10⁻⁶ Hz               | 0.004                     |
| Spectral moments       | numpy                                          | 3 spectra                            | 10⁻¹² relative        | 0.008                     |

κ(R) is the condition number of the autocorrelation matrix, κ that of a root, d the degree. The
recorded frames are [a], [i] and [u] from the female and the male voice of the CNS11643 syllable
recordings, in `spec/fixtures/speech`.

Decimator magnitude response, from `scipy.signal.freqz` on 65,536 points, in units of the new
Nyquist frequency; the suite asserts the values for factors 2–4:

| Factor | Taps  | Ripple up to 0.5× | At 1×             | Worst from 1.5× up |
| ------ | ----- | ----------------- | ----------------- | ------------------ |
| 2      | 31    | +0.00 / −0.04 dB  | −16.6 dB          | −64.1 dB           |
| 3      | 31    | +0.01 / −0.03 dB  | −12.2 dB          | −53.3 dB           |
| 4      | 31    | +0.04 / −0.08 dB  | −10.3 dB          | −52.7 dB           |
| 5–12   | 39–95 | +0.04 / −0.07 dB  | −10.4 to −10.6 dB | −53.1 to −54.0 dB  |

Formant error on synthetic vowels: F1 250–900 Hz in steps of 50, F2 800–2600 Hz in steps of 200
and at least 300 Hz above F1, F3 = max(2500, F2 + 400), F4 = F3 + 900, bandwidths 50 + 0.06 F; the
source is a pulse train passed through a glottal pole, four resonators and lip radiation.
128 vowels × five f0 × three 25 ms frames at 22050 Hz = 1920 frames, default options. Absolute
error of the first and second reported formant:

| f0 (Hz) | F1 median | F1 p90 | F1 max | F2 median | F2 p90 | F2 max | F2 off by > 20 % |
| ------- | --------- | ------ | ------ | --------- | ------ | ------ | ---------------- |
| 100     | 1.1 %     | 3.1 %  | 6.0 %  | 0.7 %     | 1.4 %  | 2.2 %  | 0.0 %            |
| 150     | 2.1 %     | 6.5 %  | 14.6 % | 0.7 %     | 1.8 %  | 3.3 %  | 0.0 %            |
| 200     | 3.4 %     | 8.1 %  | 14.0 % | 0.5 %     | 1.2 %  | 51.2 % | 1.6 %            |
| 250     | 4.6 %     | 9.1 %  | 15.8 % | 1.5 %     | 3.0 %  | 52.0 % | 0.5 %            |
| 300     | 6.4 %     | 13.8 % | 25.3 % | 1.5 %     | 5.4 %  | 50.2 % | 3.6 %            |
| all     | 2.7 %     | 8.9 %  | 25.3 % | 0.8 %     | 2.8 %  | 52.0 % | 1.1 %            |

The largest F1 errors occur where F1 lies below f0 (F1 250 Hz at f0 300 Hz is read as 313 Hz). An
F2 off by more than 20 % is a pole 800–1000 Hz wide between F1 and F2, reported as F2.
Pre-emphasis of 0.9 or 0.99 instead of 0.97 moves the F1 and F2 medians and 90th percentiles by at
most 0.3 points; 0.5 raises the F1 90th percentile to 16.6 %, no pre-emphasis to 46.4 %;
`count: 3` and `count: 5` raise the F2 90th percentile to 6.2 %.

The recorded frames, 25 ms at the loudest part of each vowel, against Praat 6.1.38 Burg (five
formants, ceiling 5500 Hz for the female and 5000 Hz for the male voice):

| Recording  | F1 / F2 / F3 here  | Praat              |
| ---------- | ------------------ | ------------------ |
| female [a] | 1186 / 1656 / 2464 | 1195 / 1663 / 2536 |
| female [i] | 317 / 3157 / 4245  | 313 / 2522 / 3161  |
| female [u] | 406 / 1140 / 3459  | 406 / 1143 / 3122  |
| male [a]   | 1002 / 1321 / 3022 | 988 / 1313 / 3007  |
| male [i]   | 317 / 2643 / 3406  | 317 / 2688 / 3415  |
| male [u]   | 436 / 3042 / 3635  | 356 / 511 / 3064   |

In female [i] the F2 pole is 2172 Hz wide and in male [u] the F1 pole is 1005 Hz wide; both exceed
the 1000 Hz limit. On the vowels of 1047 recorded syllables from three voices, the median
difference from Praat's Burg analysis is 7 Hz for F1 and 11 Hz for F2
([CHANGELOG 2.1.0](CHANGELOG.md#210--2026-12-06)).

To reproduce:

```sh
bundle exec rspec

uv run --python 3.14 --no-project \
  --with numpy==2.5.5 --with scipy==1.18.1 \
  --with python_speech_features==0.6 --with praat-parselmouth==0.4.7 \
  python -I spec/fixtures/generate.py

bundle exec mutant run --usage opensource --integration rspec \
  --include lib --require dsprb --jobs 4 -- 'DSP*'
```

The second command regenerates the fixtures byte for byte (seed 20261213). The third needs
`mutant` and `mutant-rspec` 0.17.1 in a local Gemfile and `mutation: {timeout: 120.0}` in
`mutant.yml`; on macOS, set `OBJC_DISABLE_INITIALIZE_FORK_SAFETY=YES`.

### Performance

| Operation                       | Cost                                                                                                              |
| ------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| `Fourier::Radix2`, n points     | O(n log n); `Fourier::Real` runs it at n / 2                                                                      |
| `Mfcc#sequence`, M frames       | M × (O(n log n) + O(n) filterbank + O(N × C) DCT)                                                                 |
| `Yin#call`, M frames            | M × O(W × L) at the working rate, W = 2 × the longest lag, L the lags scanned up to the first dip below threshold |
| `Lpc.solve`, N samples, order p | O(N p) autocorrelation + O(p²) recursion                                                                          |
| `Polynomial.roots`, degree d    | O(d²) per sweep, at most 100 sweeps                                                                               |
| `Decimator#call`, N samples     | O(N × taps / factor): only the kept samples are computed                                                          |

Apple M5 Max (18 cores), 128 GB, macOS 27.2.1. Ruby 4.0.10 with YJIT off and on; Python 3.14.10
with numpy 2.5.5, scipy 1.18.1, python_speech_features 0.6 and librosa 1.0.1 (numba 0.68.1), BLAS
and numba limited to one thread. Each implementation runs in its own warm process; a timing is the
duration of a batch of at least 50 ms divided by its call count; 21 rounds interleave the
implementations in rotating order, and the table gives the median. With a 1-minute load average of
21.7–28.0 during the run, absolute times carry noise from other jobs; each ratio compares timings
from the same rounds. Agreement is measured on the outputs of the timed calls.

| Operation                        | dsprb   | dsprb, YJIT | Reference                                    | Reference time | dsprb YJIT / reference | Agreement                                                                                         |
| -------------------------------- | ------- | ----------- | -------------------------------------------- | -------------- | ---------------------- | ------------------------------------------------------------------------------------------------- |
| real FFT, n = 512                | 234 µs  | 92.3 µs     | `numpy.fft.rfft`                             | 2.8 µs         | 33×                    | max \|ΔX\| / max \|X\| = 3.3 × 10⁻¹⁶                                                              |
|                                  |         |             | `scipy.fft.rfft`                             | 2.6 µs         | 35×                    | 3.3 × 10⁻¹⁶                                                                                       |
| real FFT, n = 1024               | 498 µs  | 195 µs      | `numpy.fft.rfft`                             | 3.8 µs         | 52×                    | 5.6 × 10⁻¹⁶                                                                                       |
|                                  |         |             | `scipy.fft.rfft`                             | 3.2 µs         | 60×                    | 6.7 × 10⁻¹⁶                                                                                       |
| real FFT, n = 4096               | 2.27 ms | 901 µs      | `numpy.fft.rfft`                             | 11.0 µs        | 82×                    | 6.2 × 10⁻¹⁶                                                                                       |
|                                  |         |             | `scipy.fft.rfft`                             | 9.8 µs         | 92×                    | 5.7 × 10⁻¹⁶                                                                                       |
| MFCC, 3 s at 16 kHz              | 85.3 ms | 35.3 ms     | `python_speech_features.mfcc`                | 849 µs         | 42×                    | max \|Δc\| = 3.6 × 10⁻¹⁴ over 298 frames, after the scaling under Conventions                     |
|                                  |         |             | `librosa.feature.mfcc`                       | 626 µs         | 56×                    | not compared: other filter shapes, no pre-emphasis, dB scale                                      |
| decimation by 4, 3 s at 22050 Hz | 16.0 ms | 4.94 ms     | `scipy.signal.upfirdn`, same kernel          | 204 µs         | 24×                    | max \|Δy\| = 3.3 × 10⁻¹⁶                                                                          |
| LPC formants, 25 ms at 22050 Hz  | 547 µs  | 198 µs      | `scipy.linalg.solve_toeplitz`, `numpy.roots` | 88.8 µs        | 2.2×                   | max \|ΔF1…F4\| = 8.2 × 10⁻¹² Hz                                                                   |
|                                  |         |             | `librosa.lpc` (Burg), `numpy.roots`          | 74.6 µs        | 2.7×                   | max \|ΔF1…F4\| = 0.11 Hz                                                                          |
| YIN, 2 s at 22050 Hz             | 62.3 ms | 17.3 ms     | `librosa.yin`                                | 3.94 ms        | 4.4×                   | median error from the true f0: 1.05 cents here, 3.20 cents in librosa; every frame voiced in both |

Inputs: uniform random frames for the FFT; a harmonic tone with f0 gliding from 120 to 180 Hz plus
low-level white noise for MFCC, decimation and YIN; the loudest 25 ms of the female [a] fixture for
formants. The FFT plan is built once outside the loop, as in `Spectrum`. dsprb's YIN searches at
5512.5 Hz after decimation by 4, `librosa.yin` at 22050 Hz with 1024-sample frames. The Python
pipelines mirror this library's steps: python_speech_features with `winfunc=numpy.hamming`,
`ceplifter=0`, `lowfreq=50`, `nfft=512`; the formant pipelines decimate, window and pre-emphasize as
`Formants` does.

```sh
ruby benchmark/run.rb   # ROUNDS=21 by default
```

`benchmark/` is not part of the gem. The script needs [uv](https://docs.astral.sh/uv/) and starts
the Python side itself with `uv run --no-project --python 3.14 --with numpy==2.5.5
--with scipy==1.18.1 --with python_speech_features==0.6 --with librosa==1.0.1`.

### Limitations

- Pure Ruby is slower than the numpy, scipy and librosa calls in the benchmark: with YJIT, by 2.2×
  (LPC formants) to 92× (real FFT, n = 4096); without YJIT, by a further 2.4–3.6×. Run with
  `--yjit`.
- WAV is the only file format. The sample rate changes only by integer decimation.
- `Spectrum` and `Fourier::Real` take powers of two from 4 up, `Fourier::Radix2` from 1 up.
- `Formants` analyzes one frame per call and does no tracking. The F1 error grows with f0
  (median 6.4 % at 300 Hz), and a formant whose pole is wider than 1000 Hz is not reported.
  `resolution:` and `separation:` are accepted and ignored.
- `Yin` does not correct octave errors. An f0 within about 0.5 % of `maximum_frequency` can come
  out unvoiced, as parabolic interpolation may place it just above the maximum.
- `Mfcc` has no liftering, no energy coefficient and no deltas, and drops a last partial frame.

### Design

Every stage precomputes what it can and freezes: `Fourier::Radix2` its twiddle factors,
`MelFilterbank` its bands, `Decimator` its kernel, `Lpc::Envelope` its cosine grid, `Dct::Two` its
basis. These objects hold no mutable state and can be shared across threads. `Window.hamming` and
its siblings, `Decimator.for`, `Dct::Two.for` and `Lpc::Envelope.for` return one shared instance per
parameter set. `Spectrum` accepts any object with `#power(frame)`, or a complex transform with
`#call(real, imaginary)` and `#size`; `Mfcc#sequence` accepts any window that answers
`#call(length)`. `Waveform`, `PitchTrack`, `SpectralMoments`, `Biquad`, `Lpc::Model` and
`Formants::Peak` are `Data` value objects.

[taiwancards](https://github.com/taiwancards/taiwancards) scores learners' Taiwanese Mandarin
pronunciation with this library: f0 tracks in semitones resampled to 16 points for tone, 13 MFCC
with a per-speaker `warp:` for timbre, F1 and F2 for vowel quality, spectral moments for ㄕ against
ㄙ, aligned with [dtwrb](https://github.com/taiwancards/dtwrb).

### References

- Aberth, O. (1973). Iteration methods for finding all zeros of a polynomial simultaneously.
  _Mathematics of Computation_, 27(122), 339–344. https://doi.org/10.1090/S0025-5718-1973-0329236-7
- Atal, B. S., and Hanauer, S. L. (1971). Speech analysis and synthesis by linear prediction of the
  speech wave. _Journal of the Acoustical Society of America_, 50(2B), 637–655.
  https://doi.org/10.1121/1.1912679
- Bristow-Johnson, R. Cookbook formulae for audio equalizer biquad filter coefficients. W3C Audio
  EQ Cookbook. https://www.w3.org/TR/audio-eq-cookbook/
- Cooley, J. W., and Tukey, J. W. (1965). An algorithm for the machine calculation of complex
  Fourier series. _Mathematics of Computation_, 19(90), 297–301.
  https://doi.org/10.1090/S0025-5718-1965-0178586-1
- Davis, S. B., and Mermelstein, P. (1980). Comparison of parametric representations for
  monosyllabic word recognition in continuously spoken sentences. _IEEE Transactions on Acoustics,
  Speech, and Signal Processing_, 28(4), 357–366. https://doi.org/10.1109/TASSP.1980.1163420
- de Cheveigné, A., and Kawahara, H. (2002). YIN, a fundamental frequency estimator for speech and
  music. _Journal of the Acoustical Society of America_, 111(4), 1917–1930.
  https://doi.org/10.1121/1.1458024
- Durbin, J. (1960). The fitting of time-series models. _Revue de l'Institut International de
  Statistique_, 28(3), 233–244. https://doi.org/10.2307/1401322
- Ehrlich, L. W. (1967). A modified Newton method for polynomials. _Communications of the ACM_,
  10(2), 107–108. https://doi.org/10.1145/363067.363115
- Forrest, K., Weismer, G., Milenkovic, P., and Dougall, R. N. (1988). Statistical analysis of
  word-initial voiceless obstruents: Preliminary data. _Journal of the Acoustical Society of
  America_, 84(1), 115–123. https://doi.org/10.1121/1.396977
- Harris, F. J. (1978). On the use of windows for harmonic analysis with the discrete Fourier
  transform. _Proceedings of the IEEE_, 66(1), 51–83. https://doi.org/10.1109/PROC.1978.10837
- Markel, J. D., and Gray, A. H. (1976). _Linear Prediction of Speech_. Springer.
  https://doi.org/10.1007/978-3-642-66286-7
- O'Shaughnessy, D. (1987). _Speech Communication: Human and Machine_. Addison-Wesley.

Citation metadata for this library: [CITATION.cff](CITATION.cff).

### License

MIT, see [LICENSE](LICENSE). The gem contains only `lib`, `sig`, this README, the CHANGELOG,
LICENSE and CITATION.cff. The repository also holds six recordings in `spec/fixtures/speech`,
excerpts of the CNS11643 syllable recordings (數位發展部，CNS11643 中文標準交換碼全字庫，字音檔),
used under the Open Government Data License, Taiwan, version 1.0; source, changes and checksums
are in [spec/fixtures/README.md](spec/fixtures/README.md). They are not part of the gem.

Developed and maintained in Taipei, Taiwan by Den Patin 丁丹旭 (<hi@dpat.in>), independent
researcher, linguist and software engineer.

## 中文

### 方法

| 類別                               | 方法                                                                                                      | 原始文獻                                                   |
| ---------------------------------- | --------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------- |
| `Fourier::Radix2`、`Fourier::Real` | 迭代式基數 2 時間抽取 FFT；n 點的實數音框當成一個 n / 2 點的複數轉換來算                                  | Cooley 跟 Tukey 1965                                       |
| `Window`                           | 對稱的廣義餘弦窗：Hamming、Hann、Blackman                                                                 | Harris 1978                                                |
| `MelFilterbank`、`Mfcc`            | 在梅爾刻度上等距的三角濾波器、頻帶能量取對數、DCT-II                                                      | Davis 跟 Mermelstein 1980；梅爾公式出自 O'Shaughnessy 1987 |
| `Yin`                              | YIN 的第 1 到 5 步：差分函數、累積平均正規化差分、絕對門檻、拋物線內插。第 6 步（取鄰近最佳估計）沒有實作 | de Cheveigné 跟 Kawahara 2002                              |
| `Lpc`                              | 自相關法、Levinson–Durbin 遞迴                                                                            | Durbin 1960；Markel 跟 Gray 1976                           |
| `Formants`                         | 預測多項式每個複數根的共振頻率跟頻寬                                                                      | Atal 跟 Hanauer 1971                                       |
| `Polynomial`                       | 用 Aberth–Ehrlich 迭代法一次求出所有的根                                                                  | Aberth 1973；Ehrlich 1967                                  |
| `SpectralMoments`                  | 功率頻譜在一段頻帶裡的質心、展度、偏態跟超額峰態                                                          | Forrest 等 1988                                            |
| `Biquad`                           | 二階低通跟高通；Q = 1/√2 時是 Butterworth                                                                 | Bristow-Johnson                                            |
| `Decimator`                        | Hamming 窗 sinc 低通，再每 factor 個點留 1 個                                                             |                                                            |

### 安裝

```sh
gem install dsprb
```

需要 Ruby 3.4 以上。套件叫 `dsprb`，模組叫 `DSP`。大小、取樣率或範圍不對會丟出 `ArgumentError`，訊息裡會寫出是哪個參數、收到什麼值；窗函數名稱不存在會丟出 `DSP::UnknownStrategyError`；不支援的 WAV 檔會丟出 `DSP::FormatError`。

### 波形

`DSP::Wav` 可以讀 8、16、24、32 位元 PCM 跟 32、64 位元 IEEE 浮點數，包含 `WAVE_FORMAT_EXTENSIBLE`；多聲道會平均成單聲道。所有分析的輸入都是 `DSP::Waveform`，取樣率跟取樣值放在同一個物件裡。

```ruby
require "dsprb"

signal = DSP.read("utterance.wav")   # 或 DSP.decode(bytes)
signal.sample_rate                   # => 16000.0
signal.duration                      # => 1.0

DSP::Waveform.new(samples: samples, sample_rate: 16_000)
```

### 基頻

搜尋前會先用整數倍把訊號降取樣到接近 `working_rate:`。無聲的音框回傳 `0.0`，所以 `track.f0` 是沒有空缺的數值陣列。

```ruby
track = DSP.pitch(signal, minimum_rms: 0.01)

track.hop_seconds   # => 0.008
track.voiced_f0     # => [196.04, ...]
track.times         # 每個音框的起點，單位秒
track.confidence    # 選到的谷的 1 − d′(τ)；無聲是 0.0
```

| `DSP.pitch`、`Yin.new` 的參數 | 預設     | 說明                               |
| ----------------------------- | -------- | ---------------------------------- |
| `minimum_frequency:`          | `70.0`   | 搜尋的最低基頻，Hz                 |
| `maximum_frequency:`          | `500.0`  | 搜尋的最高基頻，Hz                 |
| `hop_seconds:`                | `0.008`  | 音框間隔，秒                       |
| `threshold:`                  | `0.15`   | 絕對門檻：第一個低過它的谷就是週期 |
| `voiced_threshold:`           | `0.35`   | 最深的谷還高過它，這個音框就算無聲 |
| `working_rate:`               | `5512.5` | 降取樣從上方逼近的取樣率，Hz       |
| `minimum_rms:`                | `0.0`    | 比它小聲的音框直接當無聲，不做搜尋 |

### 倒頻譜特徵

```ruby
frames = DSP.mfcc(signal)                                  # 16 kHz 的 1 秒：98 個音框 × 13 個係數
DSP.mfcc(signal, coefficients: 20, filters: 40, warp: 1.1)

DSP::Mfcc.for(sample_rate: 16_000).sequence(signal, window: :hann, preemphasis: nil)
```

`DSP.mfcc` 的參數有 `coefficients:`（13）、`window_seconds:`（0.025）、`hop_seconds:`（0.010）跟 FFT 大小 `size:`；`size:` 預設是裝得下一個音框的最小 2 的次方（16 kHz 是 512，22050 Hz 是 1024）。濾波器組的參數會直接傳下去：`filters:`（26）、`low:`（50.0 Hz）、`high:`（奈奎斯特頻率）跟 `warp:`（1.0），`warp:` 是聲道長度係數，會乘在頻帶邊界上。音框先做 0.97 的預強調，再乘 Hamming 窗。每個步驟也可以單獨用：

```ruby
spectrum = DSP::Spectrum.new(512)
filterbank = DSP::MelFilterbank.new(sample_rate: 16_000, size: 512, filters: 26)
window = DSP::Window.hamming(400)

log_mel = signal.frames(window: 400, hop: 160).map do |frame|
  filterbank.log_energies(spectrum.power(DSP::Window.apply(frame, window)))
end
```

`Spectrum#power` 回傳 `size / 2 + 1` 個頻率點；音框比 FFT 大小短就在後面補零，比較長就截掉超過的部分。另外還有 `#magnitude`、`#frequencies(sample_rate)` 跟 `#bin_of(frequency, sample_rate)`。

### 共振峰

整段波形就是一個分析音框，所以要傳 20 到 30 ms 的母音進去。音框先用最大的整數倍降取樣，但取樣率不會低過 `maximum_frequency:` 的兩倍；再乘 Hamming 窗、做預強調，用 2 × `count:` + 2 階的全極點模型去擬合。實軸上方的根 r e^{iω} 對應一個共振，頻率 ω fs / 2π，頻寬 −ln(r) fs / π；離 0 Hz 或奈奎斯特頻率不到 `edge_margin:` 的根、頻寬超過 1000 Hz 的根都會丟掉。

```ruby
DSP.formants(vowel)                      # => [F1, F2, F3, F4]，單位 Hz；符合條件的根不夠就比較少

peak = DSP::Formants.new.peaks(vowel).first
peak.bandwidth                           # Hz，一定不到 1000
peak.amplitude                           # 全極點包絡在峰值的自然對數

model = DSP::Lpc.solve(frame, order: 10)
model.coefficients                       # [1.0, a1, ..., a10]
model.envelope(points: 512)              # 1 / |A(e^{iω})|²，從 0 到奈奎斯特頻率
DSP::Polynomial.roots([1.0, -3.0, 2.0])  # => 兩個根 2 跟 1，型別是 Complex
```

參數：`maximum_frequency:`（5500.0 Hz）、`count:`（4）、`edge_margin:`（50.0 Hz）。22050 跟 44100 Hz 的輸入會降到 11025 Hz 再分析，48000 Hz 降到 12000 Hz；16000 Hz 不降取樣，會分析到 8000 Hz。上限只用來決定降取樣的倍數，所以在這幾個取樣率，5000 Hz 跟 5500 Hz 的分析結果完全一樣。

### 頻譜動差、能量、濾波

```ruby
power = DSP::Spectrum.new(1024).power(frame)
moments = DSP::SpectralMoments.of(power, sample_rate: 16_000, size: 1024, low: 500.0)
moments.centroid                                         # => 4904.8
moments.kurtosis                                         # => -0.708

DSP::Energy.frame_db(frame)                              # 平均功率，dB
DSP::Energy.zero_crossing_rate(frame)                    # 每個取樣間隔的過零次數
DSP::Energy.envelope_db(samples, window: 400, hop: 160)

DSP.highpass(signal, cutoff: 60.0)                       # 兩段 Butterworth
DSP.lowpass(signal, cutoff: 4000.0, sections: 2)
DSP::Biquad.lowpass(sample_rate: 16_000, cutoff: 1000.0, q: 2.0).apply(samples)
DSP.decimate(signal, 4)

DSP::Curve.resample(contour, 16)
DSP::Scales.hz_to_semitones(392.0, reference: 196.0)     # => 12.0
```

頻譜動差的頻帶預設從 500 Hz 到奈奎斯特頻率減 200 Hz。降取樣濾波器在 4 倍以內有 31 個係數，超過 4 倍用 8 × 倍數 − 1 個，截止頻率是降取樣後取樣率的 0.45 倍。

### 慣例

| 項目         | 定義                                                                                                                                                                                                                 |
| ------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 窗函數       | 對稱窗，w[i] = Σₖ (−1)ᵏ aₖ cos(2πki / (N − 1))：Hamming 0.54、0.46；Hann 0.5、0.5；Blackman 0.42、0.5、0.08。跟 `numpy.hamming`、`numpy.hanning`、`numpy.blackman` 一樣，不是 `scipy.signal.get_window` 預設的週期窗 |
| 功率頻譜     | \|X[k]\|²，k = 0 … n / 2，不除以 n                                                                                                                                                                                   |
| 梅爾刻度     | m = 2595 log₁₀(1 + f / 700)                                                                                                                                                                                          |
| 梅爾濾波器組 | 三角形，頂點是 1，不做面積正規化；頻帶邊界在梅爾刻度上從 `low` 到 `high` 等距，放在第 ⌊(n + 1) f / fs⌋ 個頻率點，跟 python_speech_features 一樣；`warp` 乘在邊界頻率上                                               |
| 對數能量     | 自然對數，頻帶能量最低取 10⁻¹²                                                                                                                                                                                       |
| DCT-II       | X[k] = Σᵢ x[i] cos(πk(i + ½) / N)，不正規化，是 `scipy.fft.dct(type=2)` 的一半。正交版本是 X[0] / √N 跟 X[k] √(2 / N)                                                                                                |
| MFCC         | 等於 `python_speech_features.mfcc(ceplifter=0, appendEnergy=False, winfunc=numpy.hamming)` 換算過的值：N 個濾波器、FFT 大小 n 時，c₀ = c₀′ √N + N ln n，cₖ = cₖ′ √(N / 2)。不做倒頻譜加權，最後不補音框              |
| 預強調       | y[0] = x[0]，y[i] = x[i] − α x[i − 1]                                                                                                                                                                                |
| 線性預測     | 自相關法，r[k] = Σᵢ x[i] x[i + k]，不正規化；A(z) = 1 + Σₖ aₖ z⁻ᵏ；殘差能量 r[0] + Σₖ aₖ r[k]                                                                                                                        |
| 降取樣       | 濾波器係數是 `scipy.signal.firwin(taps, 0.9 / factor, window="hamming")`，置中：第 k 個輸出對到第 k × factor 個輸入，兩端外面當成 0                                                                                  |
| 雙二階       | Bristow-Johnson 的 cookbook 公式；Q = 1/√2 時跟 `scipy.signal.butter(2, cutoff, fs=rate)` 一樣                                                                                                                       |

### 驗證

測試套件有 449 個例子，只需要 Ruby 就能跑。`lib` 的 1038 行裡涵蓋了 1036 行、219 個分支裡涵蓋了 213 個（用 Ruby 的 `Coverage` 量）。變異測試用 mutant 0.17.1、light 運算子、每個變異體逾時 120 秒，跑 `DSP*` 底下的 128 個測試對象：10,367 個變異體殺掉 9449 個，91.14 %。

`spec/oracle` 把每個步驟跟獨立的實作比對：numpy 2.5.5、scipy 1.18.1 跟 python_speech_features 0.6，測試資料的說明在 [spec/fixtures](spec/fixtures/README.md)。容許誤差從 float64 的捨入誤差推出來，ε = 2.2 × 10⁻¹⁶。

| 步驟               | 參考實作                                   | 範圍                          | 容許誤差              | 最大誤差 / 容許誤差 |
| ------------------ | ------------------------------------------ | ----------------------------- | --------------------- | ------------------- |
| 複數 FFT           | `numpy.fft.fft`                            | n = 1–8192                    | 2ε log₂n √n ‖x‖       | 0.06                |
| 實數 FFT           | `numpy.fft.rfft`                           | n = 4–8192，短音框補零        | 2ε log₂n √n ‖x‖       | 0.06                |
| DCT-II             | `scipy.fft.dct`                            | N = 1–100                     | 2Nε Σ\|x\|            | 0.13                |
| 窗函數             | `numpy.hamming`、`hanning`、`blackman`     | N = 1–1024                    | 4ε                    | 0.5                 |
| Levinson–Durbin    | `numpy.linalg.solve`                       | 2–20 階                       | 8ε κ(R) max\|a\|      | 0.03                |
| 多項式的根         | `numpy.roots`                              | 1–30、40、60 次               | 16 dε max(κ, 1) \|z\| | 0.06                |
| 梅爾濾波器組       | `python_speech_features.get_filterbanks`   | 6 組，20–40 個濾波器          | 完全相同              | 0                   |
| MFCC、對數梅爾能量 | `python_speech_features.mfcc`、`fbank`     | 23 個合成音框、545 個錄音音框 | 10⁻¹¹                 | 0.03                |
| 降取樣             | `scipy.signal.firwin`、`upfirdn`           | 2–12 倍                       | 係數個數 × ε          | 0.05                |
| 雙二階             | `scipy.signal.butter`、`lfilter`           | 5 種設計，1 跟 2 段           | 10⁻¹²                 | 0.04                |
| 共振峰             | 用 scipy 跟 `numpy.roots` 重做的同一套流程 | 6 個錄音音框、3 個合成音框    | 10⁻⁶ Hz               | 0.004               |
| 頻譜動差           | numpy                                      | 3 個頻譜                      | 相對 10⁻¹²            | 0.008               |

κ(R) 是自相關矩陣的條件數，κ 是根的條件數，d 是次數。錄音音框是 CNS11643 字音檔女聲跟男聲的 [a]、[i]、[u]，放在 `spec/fixtures/speech`。

降取樣濾波器的振幅響應，用 `scipy.signal.freqz` 在 65,536 個點上量，頻率以新的奈奎斯特頻率為單位；測試會檢查 2 到 4 倍的數值：

| 倍數 | 係數  | 0.5 倍以下的漣波 | 1 倍處            | 1.5 倍以上最高    |
| ---- | ----- | ---------------- | ----------------- | ----------------- |
| 2    | 31    | +0.00 / −0.04 dB | −16.6 dB          | −64.1 dB          |
| 3    | 31    | +0.01 / −0.03 dB | −12.2 dB          | −53.3 dB          |
| 4    | 31    | +0.04 / −0.08 dB | −10.3 dB          | −52.7 dB          |
| 5–12 | 39–95 | +0.04 / −0.07 dB | −10.4 到 −10.6 dB | −53.1 到 −54.0 dB |

合成母音上的共振峰誤差：F1 從 250 到 900 Hz，每 50 Hz 一格；F2 從 800 到 2600 Hz，每 200 Hz 一格，而且至少比 F1 高 300 Hz；F3 = max(2500, F2 + 400)，F4 = F3 + 900，頻寬 50 + 0.06 F；聲源是脈衝串，經過聲門極點、四個共振器跟唇部輻射。128 個母音 × 五個基頻 × 三個 25 ms 音框，22050 Hz，共 1920 個音框，全部用預設值。回報的第一跟第二個共振峰的絕對誤差：

| 基頻 (Hz) | F1 中位數 | F1 p90 | F1 最大 | F2 中位數 | F2 p90 | F2 最大 | F2 差超過 20 % |
| --------- | --------- | ------ | ------- | --------- | ------ | ------- | -------------- |
| 100       | 1.1 %     | 3.1 %  | 6.0 %   | 0.7 %     | 1.4 %  | 2.2 %   | 0.0 %          |
| 150       | 2.1 %     | 6.5 %  | 14.6 %  | 0.7 %     | 1.8 %  | 3.3 %   | 0.0 %          |
| 200       | 3.4 %     | 8.1 %  | 14.0 %  | 0.5 %     | 1.2 %  | 51.2 %  | 1.6 %          |
| 250       | 4.6 %     | 9.1 %  | 15.8 %  | 1.5 %     | 3.0 %  | 52.0 %  | 0.5 %          |
| 300       | 6.4 %     | 13.8 % | 25.3 %  | 1.5 %     | 5.4 %  | 50.2 %  | 3.6 %          |
| 全部      | 2.7 %     | 8.9 %  | 25.3 %  | 0.8 %     | 2.8 %  | 52.0 %  | 1.1 %          |

F1 最大的誤差出現在 F1 比基頻低的時候（基頻 300 Hz、F1 250 Hz，量到 313 Hz）。F2 差超過 20 % 的情況，是 F1 跟 F2 中間一個 800–1000 Hz 寬的極點被當成 F2。預強調係數從 0.97 換成 0.9 或 0.99，F1 跟 F2 的中位數跟第 90 百分位數最多差 0.3 個百分點；換成 0.5，F1 的第 90 百分位數升到 16.6 %，不做預強調升到 46.4 %；`count: 3` 跟 `count: 5` 讓 F2 的第 90 百分位數升到 6.2 %。

錄音音框取每個母音最大聲的 25 ms，跟 Praat 6.1.38 的 Burg 分析比較（五個共振峰，女聲上限 5500 Hz，男聲 5000 Hz）：

| 錄音     | 這裡的 F1 / F2 / F3 | Praat              |
| -------- | ------------------- | ------------------ |
| 女聲 [a] | 1186 / 1656 / 2464  | 1195 / 1663 / 2536 |
| 女聲 [i] | 317 / 3157 / 4245   | 313 / 2522 / 3161  |
| 女聲 [u] | 406 / 1140 / 3459   | 406 / 1143 / 3122  |
| 男聲 [a] | 1002 / 1321 / 3022  | 988 / 1313 / 3007  |
| 男聲 [i] | 317 / 2643 / 3406   | 317 / 2688 / 3415  |
| 男聲 [u] | 436 / 3042 / 3635   | 356 / 511 / 3064   |

女聲 [i] 的 F2 極點寬 2172 Hz，男聲 [u] 的 F1 極點寬 1005 Hz，都超過 1000 Hz 的上限。在三個發音人、1047 個錄音音節的母音上，跟 Praat 的 Burg 分析比，F1 的差距中位數是 7 Hz，F2 是 11 Hz（[CHANGELOG 2.1.0](CHANGELOG.md#210--2026-12-06)）。

重現方式：

```sh
bundle exec rspec

uv run --python 3.14 --no-project \
  --with numpy==2.5.5 --with scipy==1.18.1 \
  --with python_speech_features==0.6 --with praat-parselmouth==0.4.7 \
  python -I spec/fixtures/generate.py

bundle exec mutant run --usage opensource --integration rspec \
  --include lib --require dsprb --jobs 4 -- 'DSP*'
```

第二個指令會重新產生測試資料，每個位元組都相同（亂數種子 20261213）。第三個指令需要在本機的 Gemfile 加上 `mutant` 跟 `mutant-rspec` 0.17.1，並在 `mutant.yml` 設 `mutation: {timeout: 120.0}`；在 macOS 上要設 `OBJC_DISABLE_INITIALIZE_FORK_SAFETY=YES`。

### 效能

| 運算                        | 成本                                                                                     |
| --------------------------- | ---------------------------------------------------------------------------------------- |
| `Fourier::Radix2`，n 點     | O(n log n)；`Fourier::Real` 用 n / 2 點來算                                              |
| `Mfcc#sequence`，M 個音框   | M × (O(n log n) + O(n) 濾波器組 + O(N × C) DCT)                                          |
| `Yin#call`，M 個音框        | 在工作取樣率上 M × O(W × L)，W = 最長延遲的 2 倍，L 是掃到第一個低過門檻的谷為止的延遲數 |
| `Lpc.solve`，N 個取樣、p 階 | O(N p) 自相關 + O(p²) 遞迴                                                               |
| `Polynomial.roots`，d 次    | 每輪 O(d²)，最多 100 輪                                                                  |
| `Decimator#call`，N 個取樣  | O(N × 係數個數 / 倍數)：只算留下來的點                                                   |

Apple M5 Max（18 核心）、128 GB、macOS 27.2.1。Ruby 4.0.10，YJIT 關閉跟開啟各跑一次；Python 3.14.10，搭配 numpy 2.5.5、scipy 1.18.1、python_speech_features 0.6 跟 librosa 1.0.1（numba 0.68.1），BLAS 跟 numba 都限制在單一執行緒。每個實作各自跑在已經暖機的行程裡；每個計時值是一批至少 50 ms 的呼叫所花的時間除以呼叫次數；一共 21 輪，各實作每輪換順序交錯執行，表裡是中位數。量測期間 1 分鐘的系統平均負載是 21.7–28.0，所以絕對時間會受其他工作干擾；每個倍數比的都是同一輪裡的計時。一致性用計時那些呼叫的輸出來算。

| 運算                          | dsprb   | dsprb，YJIT | 參考實作                                     | 參考實作時間 | dsprb YJIT / 參考實作 | 一致性                                                                            |
| ----------------------------- | ------- | ----------- | -------------------------------------------- | ------------ | --------------------- | --------------------------------------------------------------------------------- |
| 實數 FFT，n = 512             | 234 µs  | 92.3 µs     | `numpy.fft.rfft`                             | 2.8 µs       | 33×                   | max \|ΔX\| / max \|X\| = 3.3 × 10⁻¹⁶                                              |
|                               |         |             | `scipy.fft.rfft`                             | 2.6 µs       | 35×                   | 3.3 × 10⁻¹⁶                                                                       |
| 實數 FFT，n = 1024            | 498 µs  | 195 µs      | `numpy.fft.rfft`                             | 3.8 µs       | 52×                   | 5.6 × 10⁻¹⁶                                                                       |
|                               |         |             | `scipy.fft.rfft`                             | 3.2 µs       | 60×                   | 6.7 × 10⁻¹⁶                                                                       |
| 實數 FFT，n = 4096            | 2.27 ms | 901 µs      | `numpy.fft.rfft`                             | 11.0 µs      | 82×                   | 6.2 × 10⁻¹⁶                                                                       |
|                               |         |             | `scipy.fft.rfft`                             | 9.8 µs       | 92×                   | 5.7 × 10⁻¹⁶                                                                       |
| MFCC，16 kHz 的 3 秒          | 85.3 ms | 35.3 ms     | `python_speech_features.mfcc`                | 849 µs       | 42×                   | 照「慣例」換算後，298 個音框的 max \|Δc\| = 3.6 × 10⁻¹⁴                           |
|                               |         |             | `librosa.feature.mfcc`                       | 626 µs       | 56×                   | 不比較：濾波器形狀不同、沒有預強調、用 dB                                         |
| 4 倍降取樣，22050 Hz 的 3 秒  | 16.0 ms | 4.94 ms     | `scipy.signal.upfirdn`，同一組係數           | 204 µs       | 24×                   | max \|Δy\| = 3.3 × 10⁻¹⁶                                                          |
| LPC 共振峰，22050 Hz 的 25 ms | 547 µs  | 198 µs      | `scipy.linalg.solve_toeplitz`、`numpy.roots` | 88.8 µs      | 2.2×                  | max \|ΔF1…F4\| = 8.2 × 10⁻¹² Hz                                                   |
|                               |         |             | `librosa.lpc`（Burg）、`numpy.roots`         | 74.6 µs      | 2.7×                  | max \|ΔF1…F4\| = 0.11 Hz                                                          |
| YIN，22050 Hz 的 2 秒         | 62.3 ms | 17.3 ms     | `librosa.yin`                                | 3.94 ms      | 4.4×                  | 跟真實基頻的誤差中位數：這裡 1.05 音分，librosa 3.20 音分；兩邊每個音框都判成有聲 |

輸入：FFT 用均勻分布的亂數音框；MFCC、降取樣跟 YIN 用一個基頻從 120 滑到 180 Hz 的諧波音，加上很小的白雜訊；共振峰用女聲 [a] 測試錄音最大聲的 25 ms。FFT plan 在迴圈外只建一次，跟 `Spectrum` 的做法一樣。dsprb 的 YIN 先 4 倍降取樣，在 5512.5 Hz 上搜尋；`librosa.yin` 在 22050 Hz 上用 1024 點的音框。Python 那邊照這個函式庫的步驟做：python_speech_features 用 `winfunc=numpy.hamming`、`ceplifter=0`、`lowfreq=50`、`nfft=512`；兩條共振峰流程都跟 `Formants` 一樣先降取樣、加窗、預強調。

```sh
ruby benchmark/run.rb   # 預設 ROUNDS=21
```

`benchmark/` 不在 gem 裡。這個腳本需要 [uv](https://docs.astral.sh/uv/)，Python 那邊由它自己用 `uv run --no-project --python 3.14 --with numpy==2.5.5 --with scipy==1.18.1 --with python_speech_features==0.6 --with librosa==1.0.1` 啟動。

### 限制

- 純 Ruby 比效能比較裡 numpy、scipy 跟 librosa 的呼叫慢：開 YJIT 時，耗時是它們的 2.2 倍（LPC 共振峰）到 92 倍（實數 FFT，n = 4096）；不開 YJIT 還要再乘上 2.4 到 3.6 倍。請用 `--yjit` 執行。
- 檔案格式只支援 WAV。取樣率只能用整數倍降取樣來改。
- `Spectrum` 跟 `Fourier::Real` 的大小要是 4 以上的 2 的次方，`Fourier::Radix2` 從 1 開始。
- `Formants` 一次只分析一個音框，不做追蹤。F1 的誤差隨基頻變大（基頻 300 Hz 時中位數 6.4 %），極點寬過 1000 Hz 的共振峰不會回報。`resolution:` 跟 `separation:` 可以傳，但會被忽略。
- `Yin` 不修正八度錯誤。基頻離 `maximum_frequency` 不到 0.5 % 左右時，拋物線內插可能把它推到上限外面，結果變成無聲。
- `Mfcc` 不做倒頻譜加權，沒有能量係數跟差分係數，最後不滿一個音框的部分會丟掉。

### 設計

每個步驟能先算的先算好，然後凍結：`Fourier::Radix2` 存旋轉因子，`MelFilterbank` 存頻帶，`Decimator` 存濾波器係數，`Lpc::Envelope` 存餘弦表，`Dct::Two` 存基底。這些物件沒有可變的狀態，可以在多個執行緒之間共用。`Window.hamming` 這類窗函數、`Decimator.for`、`Dct::Two.for` 跟 `Lpc::Envelope.for`，同一組參數只回傳同一個共用物件。`Spectrum` 接受任何有 `#power(frame)` 的物件，或有 `#call(real, imaginary)` 跟 `#size` 的複數轉換；`Mfcc#sequence` 的窗可以是任何有 `#call(length)` 的物件。`Waveform`、`PitchTrack`、`SpectralMoments`、`Biquad`、`Lpc::Model` 跟 `Formants::Peak` 都是 `Data` 值物件。

[taiwancards](https://github.com/taiwancards/taiwancards) 用這個函式庫幫學習者的臺灣華語發音打分數：基頻曲線換成半音、重新取樣成 16 個點來比聲調，13 個 MFCC 配上每個發音人自己的 `warp:` 來比音色，F1 跟 F2 看母音音值，頻譜動差分 ㄕ 跟 ㄙ，序列再用 [dtwrb](https://github.com/taiwancards/dtwrb) 對齊。

### 參考文獻

- Aberth, O. (1973). Iteration methods for finding all zeros of a polynomial simultaneously.
  _Mathematics of Computation_, 27(122), 339–344. https://doi.org/10.1090/S0025-5718-1973-0329236-7
- Atal, B. S., and Hanauer, S. L. (1971). Speech analysis and synthesis by linear prediction of the
  speech wave. _Journal of the Acoustical Society of America_, 50(2B), 637–655.
  https://doi.org/10.1121/1.1912679
- Bristow-Johnson, R. Cookbook formulae for audio equalizer biquad filter coefficients. W3C Audio
  EQ Cookbook. https://www.w3.org/TR/audio-eq-cookbook/
- Cooley, J. W., and Tukey, J. W. (1965). An algorithm for the machine calculation of complex
  Fourier series. _Mathematics of Computation_, 19(90), 297–301.
  https://doi.org/10.1090/S0025-5718-1965-0178586-1
- Davis, S. B., and Mermelstein, P. (1980). Comparison of parametric representations for
  monosyllabic word recognition in continuously spoken sentences. _IEEE Transactions on Acoustics,
  Speech, and Signal Processing_, 28(4), 357–366. https://doi.org/10.1109/TASSP.1980.1163420
- de Cheveigné, A., and Kawahara, H. (2002). YIN, a fundamental frequency estimator for speech and
  music. _Journal of the Acoustical Society of America_, 111(4), 1917–1930.
  https://doi.org/10.1121/1.1458024
- Durbin, J. (1960). The fitting of time-series models. _Revue de l'Institut International de
  Statistique_, 28(3), 233–244. https://doi.org/10.2307/1401322
- Ehrlich, L. W. (1967). A modified Newton method for polynomials. _Communications of the ACM_,
  10(2), 107–108. https://doi.org/10.1145/363067.363115
- Forrest, K., Weismer, G., Milenkovic, P., and Dougall, R. N. (1988). Statistical analysis of
  word-initial voiceless obstruents: Preliminary data. _Journal of the Acoustical Society of
  America_, 84(1), 115–123. https://doi.org/10.1121/1.396977
- Harris, F. J. (1978). On the use of windows for harmonic analysis with the discrete Fourier
  transform. _Proceedings of the IEEE_, 66(1), 51–83. https://doi.org/10.1109/PROC.1978.10837
- Markel, J. D., and Gray, A. H. (1976). _Linear Prediction of Speech_. Springer.
  https://doi.org/10.1007/978-3-642-66286-7
- O'Shaughnessy, D. (1987). _Speech Communication: Human and Machine_. Addison-Wesley.

引用這個函式庫要用的資訊在 [CITATION.cff](CITATION.cff)。

### 授權條款

MIT，詳見 [LICENSE](LICENSE)。gem 裡只有 `lib`、`sig`、這份 README、CHANGELOG、LICENSE 跟 CITATION.cff。儲存庫另外在 `spec/fixtures/speech` 放了六個錄音，取自數位發展部「CNS11643 中文標準交換碼全字庫」的字音檔，依政府資料開放授權條款第 1 版使用；來源、修改方式跟雜湊值寫在 [spec/fixtures/README.md](spec/fixtures/README.md)。這些錄音不在 gem 裡。

Den Patin 丁丹旭（<hi@dpat.in>）在臺灣臺北開發跟維護，他是獨立研究者、語言學家跟軟體工程師。
