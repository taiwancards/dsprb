# Test fixtures

Reference values for `spec/oracle`, computed by independent implementations and compared with
this library at tolerances derived from float64 rounding. The fixtures are not part of the gem.

## Generation

```sh
uv run --python 3.14 --no-project \
  --with numpy==2.5.5 --with scipy==1.18.1 \
  --with python_speech_features==0.6 --with praat-parselmouth==0.4.7 \
  python -I spec/fixtures/generate.py
```

Python 3.14.10, numpy 2.5.5, scipy 1.18.1, python_speech_features 0.6, praat-parselmouth 0.4.7
(Praat 6.1.38). The random generator is `numpy.random.default_rng(20261213)`, so a second run
writes the same files. Python runs only here; the specs read the JSON and need nothing but Ruby.

Inputs are stored exactly: PCM integers divided by 32768, or, for the Fourier transforms, a seed
of a 64-bit linear congruential generator (multiplier 6364136223846793005, increment
1442695040888963407, value `(state >> 11) / 2^52 − 1`), which `spec/support/fixtures.rb` replays
bit for bit.

| File           | Reference                                                                                                                                               | Cases                                                                                     |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- |
| `fourier.json` | `numpy.fft.fft`, `numpy.fft.rfft`                                                                                                                       | complex sizes 1–8192, real sizes 4–8192 with short frames zero padded; up to 96 bins each |
| `dct.json`     | `scipy.fft.dct(type=2, norm=None) / 2` and `norm="ortho"`                                                                                               | lengths 1–100                                                                             |
| `window.json`  | `numpy.hamming`, `numpy.hanning`, `numpy.blackman`, checked equal to `scipy.signal.get_window(name, n, fftbins=False)`                                  | lengths 1–1024                                                                            |
| `lpc.json`     | autocorrelation by `numpy.dot`, predictor by `numpy.linalg.solve` on the Toeplitz matrix (checked against `scipy.linalg.solve_toeplitz`), `numpy.roots` | 14 frames, orders 2–20; 49 polynomials, degrees 1–30, 40, 60                              |
| `filters.json` | `scipy.signal.firwin`, `scipy.signal.upfirdn`, `scipy.signal.freqz`, `scipy.signal.butter`, `scipy.signal.lfilter`, `numpy.interp`                      | decimation factors 2–12, five Butterworth designs, seven contours                         |
| `mel.json`     | `python_speech_features.get_filterbanks`, `sigproc`, `mfcc`                                                                                             | six filterbanks, 23 MFCC frames                                                           |
| `speech.json`  | the same, `scipy.io.wavfile`, and the formant pipeline rebuilt from `scipy.signal`, `scipy.linalg` and `numpy.roots`; Praat Burg values for comparison  | six recordings, three synthetic vowels                                                    |
| `moments.json` | weighted moments in numpy                                                                                                                               | three spectra                                                                             |

`python_speech_features.mfcc` scales differently from `DSP::Mfcc`: its power spectrum is divided
by the FFT size and its DCT is orthonormal. With N filters and an FFT of size n, this library's
c0 is `psf_c0 · √N + N · ln n` and its ck is `psf_ck · √(N / 2)`. `generate.py` computes the
reference in this library's scaling from the building blocks of python_speech_features and checks
it against `python_speech_features.mfcc` to 1e-9 on every frame whose band energies all exceed
1000 machine epsilons (23 of 23 synthetic frames, 541 of 545 recorded frames; the other four
contain digital silence, where the two energy floors differ).

## Recordings

`speech/` holds six vowels of the CNS11643 syllable recordings: 啊 [a], 衣 [i] and 烏 [u], read by
the female and the male voice.

Source: 數位發展部，CNS11643 中文標準交換碼全字庫，字音檔（`Voice.zip`,
<https://www.cns11643.gov.tw/opendata/Voice.zip>）, retrieved 2026, licensed under the
[政府資料開放授權條款－第1版](https://data.gov.tw/license) (Open Government Data License, Taiwan,
version 1.0), which is compatible with CC BY 4.0.

Changes: decoded from MP3 (44100 Hz stereo, 128 kbit/s), mixed to mono and resampled to 22050 Hz
16-bit PCM:

```sh
ffmpeg -i F_a.mp3 -map_metadata -1 -fflags +bitexact -flags:a +bitexact \
  -ac 1 -ar 22050 -c:a pcm_s16le cns_female_a.wav
```

FFmpeg 9.1. SHA-256 of the sources and of the results:

| Source     | SHA-256                                                            | Fixture             | SHA-256                                                            |
| ---------- | ------------------------------------------------------------------ | ------------------- | ------------------------------------------------------------------ |
| `F_a.mp3`  | `0b1f71cb6dfd07d811a5c802dde7e028289077d7d29a05a0d7d7ec43b71ec408` | `cns_female_a.wav`  | `372dea9df219c05f7a5e73496008d8c23eaaaa08ad36b8f18638cc571bf2e7af` |
| `F_yi.mp3` | `4ebaa98d542a5ea632c54ee38c8fda2cf22c3f655561dc5a1f9945b97494c68f` | `cns_female_yi.wav` | `8c3642b0380dca09bdc1d4924ad7bfe957ce015d8d6d3565d20a96cfaa03b1b8` |
| `F_wu.mp3` | `f30826e7615e1443a078a29f6065019ead409a7585375be4c1c978f0cc69fea3` | `cns_female_wu.wav` | `49a681187c3975d02379cae4fc96dddbcfc3e993518bfb49a3dd70821735560b` |
| `M_a.mp3`  | `fc3558308a672079015ac758c67ca1e0dec92c46c27798c1260d19a6465d90b8` | `cns_male_a.wav`    | `41510b49b7fb67a13663c2e9c40acdd4fd51b02c41373921414ddf4f64585796` |
| `M_yi.mp3` | `3edbac644df2389594feda56317cd5c82ea32596bab307af0c784ad67c208ebe` | `cns_male_yi.wav`   | `8f99d3751a3bf2bc8f2221008bc925726ba1d0c2a5bb352ef9f733913f36575e` |
| `M_wu.mp3` | `111ed0b8ffb0e3d49d44c59a7de544f28c7183ef91ae34ccfbf4c70bd5b63c84` | `cns_male_wu.wav`   | `714d3fa4f1b619737cc9e360abbc03116e3c2f94a23f1f83fade471b7ba686a2` |

## Licences

The recordings in `speech/` stay under the Open Government Data License, version 1.0, with the
attribution above. The JSON files and `generate.py` are part of this repository and under its MIT
licence.
