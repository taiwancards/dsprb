# dsprb · 純 Ruby 語音訊號分析

Speech signal analysis in pure Ruby: WAV decoding, power spectra, MFCC, YIN pitch tracking,
formant frequencies and bandwidths by linear prediction, spectral moments, energy measures,
biquad filters and decimation. No dependencies, no native extensions, deterministic output.

用純 Ruby 做語音訊號分析：讀 WAV 檔、算功率頻譜跟 MFCC、用 YIN 追基頻、用線性預測求共振峰的頻率跟頻寬，
還有頻譜動差、能量、雙二階濾波器跟降取樣。沒有相依套件，不用編譯原生擴充，同樣的輸入一定得到同樣的結果。

**English** · [中文](#中文)

## English

Two recordings of the same syllable differ in amplitude, microphone, speaking rate and every sample
value, yet agree on what a listener hears: the pitch contour, the resonances of the vocal tract,
the noise spectrum of the fricatives. This library measures those quantities with the classical
algorithms of acoustic phonetics. [taiwancards](https://github.com/taiwancards/taiwancards) uses
it to score learners' pronunciation of Taiwanese Mandarin.

### Install

Ruby 3.4 or later.

```ruby
gem "dsprb"
```

```sh
gem install dsprb
```

The gem is `dsprb`; the module is `DSP`. An invalid size, rate or range raises `ArgumentError`
naming the argument and the value; an unknown window name raises `DSP::UnknownStrategyError`.

### Waveforms

`DSP::Wav` decodes 8, 16, 24 and 32 bit PCM and 32 and 64 bit IEEE float, including
`WAVE_FORMAT_EXTENSIBLE`, and averages multi-channel streams to mono. Anything else raises
`DSP::FormatError`. Every analysis takes a `DSP::Waveform`, which carries the sample rate with the
samples.

```ruby
require "dsprb"

signal = DSP.read("utterance.wav")   # or DSP.decode(bytes)

signal.length       # => 16000
signal.sample_rate  # => 16000.0
signal.duration     # => 1.0
signal.nyquist      # => 8000.0

DSP::Waveform.new(samples: samples, sample_rate: 16_000)   # from an array of numbers
```

### Pitch

`DSP::Yin` implements the YIN estimator: squared difference over lag, cumulative mean
normalization, absolute-threshold period selection and parabolic refinement. The signal is first
decimated to a working rate, which keeps the O(window × lag) search affordable in Ruby.

```ruby
track = DSP.pitch(signal)

track.length        # => 120
track.hop_seconds   # => 0.008
track.voiced_ratio  # => 1.0
track.voiced_f0     # => [196.04, ...]
track.times         # frame start times, in seconds
track.confidence    # 1 - d'(τ), the depth of the chosen dip, 0.0 when unvoiced

track.each_voiced { |frequency, time, confidence| ... }
```

Unvoiced frames report `0.0`, so `track.f0` is always a dense numeric sequence. Options of
`DSP.pitch` and `DSP::Yin.new`:

| Option               | Default  | Meaning                                                         |
| -------------------- | -------- | --------------------------------------------------------------- |
| `minimum_frequency:` | `70.0`   | lowest f0 searched, Hz                                          |
| `maximum_frequency:` | `500.0`  | highest f0 searched, Hz                                         |
| `hop_seconds:`       | `0.008`  | frame step                                                      |
| `threshold:`         | `0.15`   | the first dip below it is taken as the period                   |
| `voiced_threshold:`  | `0.35`   | a frame whose deepest dip stays above it is unvoiced            |
| `working_rate:`      | `5512.5` | integer decimation toward this rate before the search, Hz       |
| `minimum_rms:`       | `0.0`    | frames quieter than this are reported unvoiced without a search |

Silence carries no pitch and is most of a short recording; a gate such as `minimum_rms: 0.01`
skips the search there.

### Cepstral features

`DSP::Mfcc` chains a power spectrum, a mel filterbank and a DCT-II.

```ruby
frames = DSP.mfcc(signal)

frames.length        # => 98
frames.first.length  # => 13

DSP.mfcc(signal, coefficients: 20, filters: 40, warp: 1.1)
```

`DSP.mfcc` takes `coefficients:` (13), `window_seconds:` (0.025), `hop_seconds:` (0.010) and
`size:`, the FFT size. The size defaults to the smallest power of two that holds a frame: 512 at
16 kHz, 1024 at 22050 Hz; a size shorter than the frame raises `ArgumentError`. Filterbank options
pass through: `filters:` (26), `low:` (50.0 Hz), `high:` (Nyquist) and `warp:` (1.0), the vocal
tract length factor that scales the band centers; above 1 the bank moves up, which suits shorter
vocal tracts. Frames are Hamming-windowed after a 0.97 preemphasis; `DSP::Mfcc#sequence` changes
either:

```ruby
mfcc = DSP::Mfcc.for(sample_rate: 16_000, coefficients: 20, filters: 40)
mfcc.sequence(signal, window: :hann, preemphasis: nil)
```

The stages work on their own, for example a log-mel spectrogram:

```ruby
spectrum = DSP::Spectrum.new(512)              # FFT size, a power of two
filterbank = DSP::MelFilterbank.new(sample_rate: 16_000, size: 512, filters: 26, warp: 1.05)
window = DSP::Window.hamming(400)              # also hann, blackman, rectangular

log_mel = signal.frames(window: 400, hop: 160).map do |frame|
  filterbank.log_energies(spectrum.power(DSP::Window.apply(frame, window)))
end
```

`Spectrum#power` returns `size / 2 + 1` bins. A frame shorter than the size is zero padded; samples
past the size are ignored. `#magnitude`, `#frequencies(sample_rate)` and
`#bin_of(frequency, sample_rate)` complete it.

### Formants

`DSP::Formants` Hamming-windows and pre-emphasizes a frame, fits an all-pole model to it by the
Levinson-Durbin recursion and reads the formants from the roots of the predictor polynomial, which
`DSP::Polynomial.roots` finds by the Aberth-Ehrlich iteration. A root r e^{iω} above the real axis
is a resonance at ω fs / 2π with bandwidth −ln(r) fs / π. Roots within 50 Hz of 0 or Nyquist and
roots wider than 1000 Hz are discarded, the rest are sorted by frequency. Two formants 300 Hz
apart, as F1 and F2 of [u], stay two formants.

The whole waveform is one analysis frame: pass 20 to 30 ms of a vowel, not a recording.

```ruby
DSP.formants(vowel)     # => [F1, F2, F3, F4] in Hz, fewer if fewer roots qualify

peak = DSP::Formants.new.peaks(vowel).first
peak.frequency          # Hz
peak.bandwidth          # Hz, below 1000
peak.amplitude          # natural log of the all-pole envelope at that frequency
```

Options of `DSP.formants` and `DSP::Formants.new`: `maximum_frequency:` (5500.0 Hz), the analysis
ceiling; `count:` (4), the number of formants, which sets the model order to 2 × count + 2;
`edge_margin:` (50.0 Hz). The ceiling is reached by decimating by an integer factor, the largest
that keeps the rate at or above twice the ceiling: 22050 and 44100 Hz input are analysed at
11025 Hz, 48000 Hz at 12000 Hz, but 16000 Hz input is not decimated and is analysed up to 8000 Hz.
Lower the ceiling to 5000 Hz for adult male voices.

On the vowels of 1047 recorded syllables from three voices, the median difference from Praat's
Burg analysis is 7 Hz for F1 and 11 Hz for F2; the
[CHANGELOG](CHANGELOG.md#210--2026-12-06) breaks this down by vowel for one of the voices.

The predictor and the root finder are public:

```ruby
model = DSP::Lpc.solve(frame, order: 10)

model.order                   # => 10
model.coefficients            # [1.0, a1, ..., a10]
model.error                   # residual energy of the prediction
model.envelope(points: 512)   # 1 / |A(e^{iω})|² from 0 to Nyquist

DSP::Polynomial.roots([1.0, -3.0, 2.0])   # => the roots 2 and 1, as Complex
```

### Spectral moments

Centroid, spread, skewness and excess kurtosis of a power spectrum over a band, the standard
descriptors of fricative noise. The band defaults to 500 Hz up to 200 Hz below Nyquist.

```ruby
power = DSP::Spectrum.new(1024).power(frame)
moments = DSP::SpectralMoments.of(power, sample_rate: 16_000, size: 1024, low: 500.0)

moments.centroid  # => 4904.8
moments.spread    # => 1064.8
moments.skewness  # => 0.742
moments.kurtosis  # => -0.708
```

### Energy, filters, resampling

```ruby
DSP::Energy.frame_db(frame)                              # mean power, in decibels
DSP::Energy.zero_crossing_rate(frame)                    # crossings per sample interval
DSP::Energy.envelope_db(samples, window: 400, hop: 160)  # sliding energy, one value per hop

DSP.highpass(signal, cutoff: 60.0)                       # removes rumble and DC offset
DSP.lowpass(signal, cutoff: 4000.0, sections: 2)         # two Q = 0.707 biquads, -6 dB at cutoff
DSP::Biquad.lowpass(sample_rate: 16_000, cutoff: 1000.0, q: 2.0).apply(samples)
DSP.decimate(signal, 4)                                  # windowed-sinc low-pass, every 4th sample

DSP::Framing.preemphasis(samples, coefficient: 0.97)
DSP::Curve.resample(contour, 16)                         # contours onto a common grid
DSP::Scales.hz_to_semitones(392.0, reference: 196.0)     # => 12.0
DSP::Scales.hz_to_mel(1000.0)                            # => 999.99
```

### Limits

- Speed is that of Ruby. On Ruby 4.0 with YJIT and 22050 Hz input, `Formants#call` takes about
  0.3 ms per 25 ms frame and `Yin#call` about 26 ms for 2 s of a vowel at 120 to 180 Hz, 40 ms for
  2 s of noise.
- WAV is the only file format. Rates change only by integer decimation.
- FFT sizes are powers of two, at least 4.
- An f0 within about 0.5 % of `maximum_frequency` can come out unvoiced: parabolic refinement may
  place it just above the maximum. Set the maximum a little above the highest f0 you expect.

### Used in taiwancards

[taiwancards](https://github.com/taiwancards/taiwancards) teaches Taiwanese Mandarin and scores
learner recordings against native templates with this library.

- **Conditioning.** The recording is decimated by an integer factor toward 22050 Hz. The energy
  envelope and zero crossing rate find the speech; the energy envelopes of a copy low-passed at
  800 Hz and a copy high-passed at 1200 Hz separate the onset of voicing from the release burst.
- **Tone.** Mandarin lexical tone is carried by the f0 contour. The track from `DSP.pitch` is
  cleaned of octave errors, converted to semitones and resampled to 16 points with
  `DSP::Curve.resample`, where the four tones become comparable shapes.
- **Timbre.** Thirteen MFCC per frame, with the warp set per speaker so that a child and an adult
  saying the same vowel land close together.
- **Vowel quality.** F1 and F2 place a vowel on the vowel plane, where ㄧ, ㄩ and ㄨ differ.
- **Fricatives.** Spectral moments separate ㄕ from ㄙ by centroid and skewness.

The sequences differ in length because speaking rate differs, so they are aligned and averaged
with [dtwrb](https://github.com/taiwancards/dtwrb), the companion library for dynamic time warping
and barycenter averaging.

### Design

Every stage is an object that precomputes what it can and then freezes: `DSP::Fourier::Radix2`
its twiddle factors, `DSP::MelFilterbank` its bands, `DSP::Decimator` its kernel,
`DSP::Lpc::Envelope` its cosine grid, `DSP::Dct::Two` its basis. They hold no mutable state and
are safe to share across threads; build them once, outside the loop. `DSP::Window.hamming` and its
siblings, `DSP::Decimator.for`, `DSP::Dct::Two.for` and `DSP::Lpc::Envelope.for` return one shared
frozen instance per parameter set.

`DSP::Spectrum` uses `DSP::Fourier::Real` by default. Any object with `#power(frame)` can replace
it, or a complex transform with `#call(real, imaginary)` and `#size`, such as
`DSP::Fourier::Radix2`. `DSP::Mfcc#sequence` takes any window function that answers
`#call(length)`.

`DSP::Waveform`, `DSP::PitchTrack`, `DSP::SpectralMoments`, `DSP::Biquad`, `DSP::Lpc::Model` and
`DSP::Formants::Peak` are `Data` value objects: frozen, compared by value, copied with `#with`.

Developed and maintained in Taipei, Taiwan by Den Patin 丁丹旭 (<hi@dpat.in>), independent
researcher, linguist and software engineer.

### License

MIT — see [LICENSE](LICENSE).

## 中文

同一個音節錄兩次，音量、麥克風、說話速度跟每一個取樣值都不一樣，可是聽的人聽到的東西是一樣的：音高的走勢、
聲道的共振，還有擦音的噪音頻譜。這個函式庫用聲學語音學的經典演算法把這些量算出來。
[taiwancards](https://github.com/taiwancards/taiwancards) 用它幫學習者的臺灣華語發音打分數。

### 安裝

需要 Ruby 3.4 以上。

```ruby
gem "dsprb"
```

```sh
gem install dsprb
```

套件叫 `dsprb`，模組叫 `DSP`。大小、取樣率或範圍不對的時候會丟出 `ArgumentError`，訊息裡會寫出是哪個
參數、收到什麼值；窗函數的名字打錯會丟出 `DSP::UnknownStrategyError`。

### 波形

`DSP::Wav` 可以讀 8、16、24、32 位元的 PCM 跟 32、64 位元的 IEEE 浮點數，`WAVE_FORMAT_EXTENSIBLE`
也可以；多聲道會平均成單聲道。其他格式會丟出 `DSP::FormatError`。所有分析都吃 `DSP::Waveform`，取樣率
跟取樣值放在同一個物件裡，不會配錯。

```ruby
require "dsprb"

signal = DSP.read("utterance.wav")   # 或 DSP.decode(bytes)

signal.length       # => 16000
signal.sample_rate  # => 16000.0
signal.duration     # => 1.0
signal.nyquist      # => 8000.0

DSP::Waveform.new(samples: samples, sample_rate: 16_000)   # 直接用數字陣列建立
```

### 基頻

`DSP::Yin` 實作 YIN：算每個延遲的平方差、做累積平均正規化、取第一個低過門檻的谷當週期，再用拋物線內插
微調。分析前會先把訊號降取樣到工作取樣率，O(窗長 × 延遲) 的搜尋在 Ruby 裡才跑得動。

```ruby
track = DSP.pitch(signal)

track.length        # => 120
track.hop_seconds   # => 0.008
track.voiced_ratio  # => 1.0
track.voiced_f0     # => [196.04, ...]
track.times         # 每個音框的起點，單位是秒
track.confidence    # 1 - d'(τ)，選到的谷有多深；無聲是 0.0

track.each_voiced { |frequency, time, confidence| ... }
```

無聲的音框回傳 `0.0`，不是 `nil`，所以 `track.f0` 一定是連續的數字陣列。`DSP.pitch` 跟 `DSP::Yin.new`
的參數：

- `minimum_frequency:`，預設 `70.0`：搜尋的最低基頻（Hz）。
- `maximum_frequency:`，預設 `500.0`：搜尋的最高基頻（Hz）。
- `hop_seconds:`，預設 `0.008`：音框間隔。
- `threshold:`，預設 `0.15`：第一個低過這個值的谷就當成週期。
- `voiced_threshold:`，預設 `0.35`：最深的谷還高過這個值，這個音框就算無聲。
- `working_rate:`，預設 `5512.5`：用整數倍降取樣，取最大的倍數，但取樣率不會低過這個值。
- `minimum_rms:`，預設 `0.0`：比這個還小聲的音框直接當無聲，不做搜尋。

靜音沒有音高，而且常常佔了短錄音的大半；設個門檻，像是 `minimum_rms: 0.01`，靜音的部分就不用搜尋。

### 倒頻譜特徵

`DSP::Mfcc` 把功率頻譜、梅爾濾波器組跟 DCT-II 串在一起。

```ruby
frames = DSP.mfcc(signal)

frames.length        # => 98
frames.first.length  # => 13

DSP.mfcc(signal, coefficients: 20, filters: 40, warp: 1.1)
```

`DSP.mfcc` 的參數有 `coefficients:`（13）、`window_seconds:`（0.025）、`hop_seconds:`（0.010）跟
FFT 大小 `size:`。`size:` 預設是裝得下一個音框的最小 2 的次方：16 kHz 是 512，22050 Hz 是 1024；給的
大小比音框短會丟出 `ArgumentError`。濾波器組的參數會直接傳下去：`filters:`（26）、`low:`（50.0 Hz）、
`high:`（奈奎斯特頻率）跟 `warp:`（1.0）。`warp:` 是聲道長度正規化的係數，會等比例移動每個頻帶的中心；
比 1 大的話整組往高頻移，適合聲道比較短的人。每個音框先做 0.97 的預強調，再乘 Hamming 窗；要換的話用
`DSP::Mfcc#sequence`：

```ruby
mfcc = DSP::Mfcc.for(sample_rate: 16_000, coefficients: 20, filters: 40)
mfcc.sequence(signal, window: :hann, preemphasis: nil)
```

每個步驟也可以單獨用，像是算對數梅爾頻譜圖：

```ruby
spectrum = DSP::Spectrum.new(512)              # FFT 大小，要是 2 的次方
filterbank = DSP::MelFilterbank.new(sample_rate: 16_000, size: 512, filters: 26, warp: 1.05)
window = DSP::Window.hamming(400)              # 另外還有 hann、blackman、rectangular

log_mel = signal.frames(window: 400, hop: 160).map do |frame|
  filterbank.log_energies(spectrum.power(DSP::Window.apply(frame, window)))
end
```

`Spectrum#power` 回傳 `size / 2 + 1` 個頻率點。音框比 FFT 大小短的話後面補零，超過的部分直接忽略。
另外還有 `#magnitude`、`#frequencies(sample_rate)` 跟 `#bin_of(frequency, sample_rate)`。

### 共振峰

`DSP::Formants` 先把音框乘上 Hamming 窗、做預強調，用 Levinson-Durbin 遞迴求全極點模型，再從預測多項式的
根讀出共振峰；根是 `DSP::Polynomial.roots` 用 Aberth-Ehrlich 迭代法求的。實軸上方的根 r e^{iω} 就是
一個共振，頻率是 ω fs / 2π，頻寬是 −ln(r) fs / π。離 0 Hz 或奈奎斯特頻率不到 50 Hz 的根、頻寬超過
1000 Hz 的根都會丟掉，剩下的照頻率排好。像 [u] 的 F1 跟 F2 只差 300 Hz，也會分成兩個共振峰。

整段波形就是一個分析音框，所以要傳 20 到 30 ms 的母音進去，不要傳整段錄音。

```ruby
DSP.formants(vowel)     # => [F1, F2, F3, F4]，單位 Hz；符合條件的根不夠的話會比較少

peak = DSP::Formants.new.peaks(vowel).first
peak.frequency          # Hz
peak.bandwidth          # Hz，一定不到 1000
peak.amplitude          # 全極點包絡在這個頻率的自然對數
```

`DSP.formants` 跟 `DSP::Formants.new` 的參數：`maximum_frequency:`（5500.0 Hz）是分析的上限；
`count:`（4）是要幾個共振峰，模型的階數是 2 × count + 2；`edge_margin:`（50.0 Hz）。上限是靠整數倍
降取樣做到的，取最大的倍數，但取樣率不會低過上限的兩倍：22050 跟 44100 Hz 的輸入會在 11025 Hz 分析，
48000 Hz 在 12000 Hz，可是 16000 Hz 的輸入不會降取樣，會分析到 8000 Hz。成年男性的聲音可以把上限調到
5000 Hz。

在三個發音人、1047 個錄音音節的母音上，跟 Praat 的 Burg 分析比，F1 的差距中位數是 7 Hz，F2 是 11 Hz；
其中一個發音人每個母音的數字列在 [CHANGELOG](CHANGELOG.md#210--2026-12-06) 的表裡。

預測器跟求根的函式也可以直接用：

```ruby
model = DSP::Lpc.solve(frame, order: 10)

model.order                   # => 10
model.coefficients            # [1.0, a1, ..., a10]
model.error                   # 預測的殘差能量
model.envelope(points: 512)   # 1 / |A(e^{iω})|²，從 0 到奈奎斯特頻率

DSP::Polynomial.roots([1.0, -3.0, 2.0])   # => 兩個根 2 跟 1，型別是 Complex
```

### 頻譜動差

在一段頻帶裡算功率頻譜的質心、展度、偏態跟超額峰態，是描述擦音噪音最常用的量。頻帶預設從 500 Hz 到
奈奎斯特頻率減 200 Hz。

```ruby
power = DSP::Spectrum.new(1024).power(frame)
moments = DSP::SpectralMoments.of(power, sample_rate: 16_000, size: 1024, low: 500.0)

moments.centroid  # => 4904.8
moments.spread    # => 1064.8
moments.skewness  # => 0.742
moments.kurtosis  # => -0.708
```

### 能量、濾波、重新取樣

```ruby
DSP::Energy.frame_db(frame)                              # 平均功率，單位 dB
DSP::Energy.zero_crossing_rate(frame)                    # 每個取樣間隔的過零次數
DSP::Energy.envelope_db(samples, window: 400, hop: 160)  # 滑動能量，每個間隔一個值

DSP.highpass(signal, cutoff: 60.0)                       # 去掉低頻雜音跟直流偏移
DSP.lowpass(signal, cutoff: 4000.0, sections: 2)         # 兩個 Q = 0.707 的雙二階，截止頻率 -6 dB
DSP::Biquad.lowpass(sample_rate: 16_000, cutoff: 1000.0, q: 2.0).apply(samples)
DSP.decimate(signal, 4)                                  # 先用加窗 sinc 低通，再每 4 點取 1 點

DSP::Framing.preemphasis(samples, coefficient: 0.97)
DSP::Curve.resample(contour, 16)                         # 把曲線對到同一組格點
DSP::Scales.hz_to_semitones(392.0, reference: 196.0)     # => 12.0
DSP::Scales.hz_to_mel(1000.0)                            # => 999.99
```

### 限制

- 速度就是 Ruby 的速度。在 Ruby 4.0 開 YJIT、輸入 22050 Hz 的情況下，`Formants#call` 一個 25 ms
  的音框大約 0.3 ms；`Yin#call` 跑 2 秒 120 到 180 Hz 的母音大約 26 ms，2 秒的噪音大約 40 ms。
- 檔案格式只支援 WAV。取樣率只能用整數倍降取樣來改。
- FFT 大小要是 2 的次方，最小是 4。
- 基頻離 `maximum_frequency` 不到 0.5 % 左右的時候，拋物線內插可能把它推到上限外面，結果變成無聲。
  上限請設得比預期的最高基頻再高一點。

### 在 taiwancards 裡怎麼用

[taiwancards](https://github.com/taiwancards/taiwancards) 是教臺灣華語的網站，用這個函式庫把學習者的
錄音跟母語者的範本比較、打分數。

- **前處理。** 錄音先用整數倍降取樣到接近 22050 Hz。能量包絡跟過零率找出說話的範圍；再把一份低通到
  800 Hz、一份高通到 1200 Hz，比較兩份的能量包絡，分出聲帶開始振動的時間點跟除阻的爆破。
- **聲調。** 華語的字調就在基頻曲線上。`DSP.pitch` 的結果先修掉八度錯誤、換成半音，再用
  `DSP::Curve.resample` 取樣成 16 個點，四個聲調就變成可以直接比較的形狀。
- **音色。** 每個音框 13 個 MFCC，`warp:` 依每個人設定，小孩跟大人唸同一個母音會落在差不多的位置。
- **母音。** F1 跟 F2 決定母音在母音圖上的位置，ㄧ、ㄩ、ㄨ 的差別就在這裡。
- **擦音。** 頻譜動差的質心跟偏態可以分出 ㄕ 跟 ㄙ。

說話速度不一樣，序列的長度也不一樣，所以再用姊妹函式庫 [dtwrb](https://github.com/taiwancards/dtwrb)
做動態時間扭曲跟重心平均。

### 設計

每個步驟都是一個物件，能先算的先算好，然後凍結：`DSP::Fourier::Radix2` 存旋轉因子，
`DSP::MelFilterbank` 存頻帶，`DSP::Decimator` 存濾波器係數，`DSP::Lpc::Envelope` 存餘弦表，
`DSP::Dct::Two` 存基底。這些物件沒有可變的狀態，可以在多個執行緒裡共用；建一次就好，不要放在迴圈裡建。
`DSP::Window.hamming` 這類窗函數、`DSP::Decimator.for`、`DSP::Dct::Two.for` 跟
`DSP::Lpc::Envelope.for` 同樣的參數只會建一個共用的凍結物件。

`DSP::Spectrum` 預設用 `DSP::Fourier::Real`。可以換成任何有 `#power(frame)` 的物件，或是有
`#call(real, imaginary)` 跟 `#size` 的複數轉換，像 `DSP::Fourier::Radix2`。`DSP::Mfcc#sequence`
的 `window:` 可以是任何有 `#call(length)` 的窗函數。

`DSP::Waveform`、`DSP::PitchTrack`、`DSP::SpectralMoments`、`DSP::Biquad`、`DSP::Lpc::Model` 跟
`DSP::Formants::Peak` 都是 `Data` 值物件：凍結、用值比較、用 `#with` 複製。

由 Den Patin 丁丹旭（<hi@dpat.in>）在臺灣臺北開發與維護。獨立研究者，做語言學跟軟體工程。

### 授權條款

MIT，詳見 [LICENSE](LICENSE)。
