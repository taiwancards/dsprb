import json
import math
import sys
from importlib.metadata import version
from pathlib import Path

if sys.version_info < (3, 14):
    sys.exit("Python 3.14 or later is required")

import numpy as np
import parselmouth
import python_speech_features as psf
import scipy
from scipy import fft, linalg, signal
from scipy.io import wavfile

ROOT = Path(__file__).resolve().parent
EPSILON = float(np.finfo(float).eps)
RNG = np.random.default_rng(20261213)


def floats(values):
    return [float(value) for value in np.asarray(values, dtype=float).ravel()]


def write(name, payload):
    path = ROOT / name
    path.write_text(json.dumps(payload, separators=(",", ":"), allow_nan=False) + "\n")
    print(f"{path.name}: {path.stat().st_size} bytes")


def pcm(values):
    return np.clip(np.round(np.asarray(values) * 32768.0), -32768, 32767).astype(int)


def from_pcm(integers):
    return np.asarray(integers, dtype=float) / 32768.0


class Generator:
    MULTIPLIER = 6364136223846793005
    INCREMENT = 1442695040888963407
    MASK = (1 << 64) - 1

    def __init__(self, seed):
        self.state = seed

    def uniform(self, count):
        out = np.empty(count)
        for index in range(count):
            self.state = (self.state * self.MULTIPLIER + self.INCREMENT) & self.MASK
            out[index] = (self.state >> 11) / float(1 << 52) - 1.0
        return out


def sample_bins(size, count):
    if size <= count:
        return list(range(size))
    chosen = RNG.choice(np.arange(1, size - 1), count - 2, replace=False)
    return sorted({0, size - 1, *chosen.tolist()})


def fourier():
    complex_cases = []
    for exponent in range(0, 14):
        size = 1 << exponent
        seed = int(RNG.integers(1 << 62))
        stream = Generator(seed)
        real = stream.uniform(size)
        imaginary = stream.uniform(size)
        spectrum = np.fft.fft(real + 1j * imaginary)
        bins = sample_bins(size, 96)
        complex_cases.append(
            {
                "size": size,
                "seed": seed,
                "bins": bins,
                "spectrum_real": floats(spectrum.real[bins]),
                "spectrum_imaginary": floats(spectrum.imag[bins]),
            }
        )

    real_cases = []
    for exponent in range(2, 14):
        size = 1 << exponent
        length = size if exponent % 2 == 0 else size - size // 3
        seed = int(RNG.integers(1 << 62))
        frame = Generator(seed).uniform(length)
        spectrum = np.fft.rfft(frame, n=size)
        bins = sample_bins(size // 2 + 1, 96)
        real_cases.append(
            {
                "size": size,
                "length": length,
                "seed": seed,
                "bins": bins,
                "spectrum_real": floats(spectrum.real[bins]),
                "spectrum_imaginary": floats(spectrum.imag[bins]),
                "power": floats(np.abs(spectrum[bins]) ** 2),
            }
        )

    write("fourier.json", {"epsilon": EPSILON, "complex": complex_cases, "real": real_cases})


def dct():
    cases = []
    for length in (1, 2, 3, 5, 8, 13, 20, 26, 40, 64, 100):
        values = RNG.normal(0, 3, length)
        reference = fft.dct(values, type=2, norm=None) / 2.0
        ortho = fft.dct(values, type=2, norm="ortho")
        cases.append(
            {
                "length": length,
                "values": floats(values),
                "coefficients": floats(reference),
                "ortho": floats(ortho),
            }
        )
    write("dct.json", {"cases": cases})


def windows():
    cases = []
    for length in (1, 2, 3, 4, 5, 8, 31, 64, 400, 551, 1024):
        indices = sample_bins(length, 64)
        entry = {"length": length, "indices": indices}
        for name, maker in (("hamming", np.hamming), ("hann", np.hanning), ("blackman", np.blackman)):
            reference = maker(length)
            via_scipy = signal.get_window(name, length, fftbins=False) if length > 1 else np.ones(1)
            assert np.max(np.abs(reference - via_scipy)) < 4 * EPSILON
            entry[name] = floats(reference[indices])
        cases.append(entry)
    write("window.json", {"cases": cases})


def autocorrelation(frame, order):
    return np.array([np.dot(frame[: len(frame) - lag], frame[lag:]) for lag in range(order + 1)])


def root_condition(coefficients, root):
    degree = len(coefficients) - 1
    magnitude = abs(root)
    derivative = np.polyval(np.polyder(coefficients), root)
    scale = sum(abs(value) * magnitude ** (degree - index) for index, value in enumerate(coefficients))
    return float(scale / (magnitude * abs(derivative)))


def roots_entry(coefficients, origin):
    found = np.roots(coefficients)
    return {
        "origin": origin,
        "coefficients": floats(coefficients),
        "roots": [[float(root.real), float(root.imag)] for root in found],
        "condition": [root_condition(np.asarray(coefficients), root) for root in found],
    }


def lpc():
    cases = []
    for index in range(14):
        length = int(RNG.integers(64, 320))
        order = int(RNG.integers(2, 21))
        poles = []
        for _ in range(int(RNG.integers(1, 5))):
            radius = RNG.uniform(0.7, 0.98)
            angle = RNG.uniform(0.1, 3.0)
            poles += [radius * np.exp(1j * angle), radius * np.exp(-1j * angle)]
        denominator = np.real(np.poly(poles))
        shaped = signal.lfilter([1.0], denominator, RNG.normal(0, 1, length))
        frame_pcm = pcm(0.5 * shaped / np.max(np.abs(shaped)))
        frame = from_pcm(frame_pcm)
        correlation = autocorrelation(frame, order)
        matrix = linalg.toeplitz(correlation[:order])
        solved = np.linalg.solve(matrix, -correlation[1 : order + 1])
        via_levinson = linalg.solve_toeplitz(correlation[:order], -correlation[1 : order + 1])
        assert np.max(np.abs(solved - via_levinson)) < 1e-9 * max(1.0, np.max(np.abs(solved)))
        coefficients = np.concatenate([[1.0], solved])
        cases.append(
            {
                "frame": frame_pcm.tolist(),
                "order": order,
                "autocorrelation": floats(correlation),
                "coefficients": floats(coefficients),
                "error": float(correlation[0] + np.dot(solved, correlation[1 : order + 1])),
                "condition": float(np.linalg.cond(matrix)),
            }
        )

    polynomials = [roots_entry(case["coefficients"], "lpc") for case in cases]
    for degree in list(range(1, 31)) + [40, 60]:
        polynomials.append(roots_entry(RNG.normal(0, 1, degree + 1), "normal"))
    for degree in (5, 12, 25):
        polynomials.append(roots_entry(RNG.uniform(-1, 1, degree + 1) * 10.0 ** RNG.uniform(-3, 3, degree + 1), "scaled"))

    write("lpc.json", {"epsilon": EPSILON, "lpc": cases, "roots": polynomials})


def decimate_reference(samples, factor, taps):
    kernel = signal.firwin(taps, 2 * 0.45 / factor, window="hamming")
    middle = (taps - 1) // 2
    full = signal.upfirdn(kernel, samples, up=1, down=1)
    count = (len(samples) + factor - 1) // factor
    return kernel, full[middle::factor][:count]


def response_summary(kernel, factor):
    frequencies, response = signal.freqz(kernel, worN=1 << 16, fs=1.0)
    gain = 20 * np.log10(np.maximum(np.abs(response), 1e-300))
    nyquist = 0.5 / factor
    passband = frequencies <= 0.5 * nyquist
    stopband = frequencies >= 1.5 * nyquist
    return {
        "passband_max_db": float(np.max(gain[passband])),
        "passband_min_db": float(np.min(gain[passband])),
        "at_half_nyquist_db": float(20 * np.log10(abs(signal.freqz(kernel, worN=[0.5 * nyquist], fs=1.0)[1][0]))),
        "at_nyquist_db": float(20 * np.log10(abs(signal.freqz(kernel, worN=[nyquist], fs=1.0)[1][0]))),
        "stopband_max_db": float(np.max(gain[stopband])),
    }


def filters():
    samples_pcm = pcm(RNG.uniform(-1, 1, 700))
    samples = from_pcm(samples_pcm)
    decimators = []
    for factor in range(2, 13):
        taps = max(31, 8 * factor - 1)
        kernel, output = decimate_reference(samples, factor, taps)
        decimators.append(
            {
                "factor": factor,
                "taps": taps,
                "kernel": floats(kernel),
                "output": floats(output),
                "response": response_summary(kernel, factor),
            }
        )

    biquads = []
    burst_pcm = pcm(RNG.uniform(-1, 1, 400))
    burst = from_pcm(burst_pcm)
    for rate, cutoff in ((16000, 1000.0), (22050, 80.0), (44100, 15000.0), (8000, 3000.0), (22050, 800.0)):
        entry = {"sample_rate": rate, "cutoff": cutoff}
        for kind in ("lowpass", "highpass"):
            numerator, denominator = signal.butter(2, cutoff, btype=kind[:-4], fs=rate)
            once = signal.lfilter(numerator, denominator, burst)
            twice = signal.lfilter(numerator, denominator, once)
            entry[kind] = {
                "numerator": floats(numerator),
                "denominator": floats(denominator),
                "once": floats(once[::7]),
                "twice": floats(twice[::7]),
            }
        biquads.append(entry)

    curves = []
    for source, target in ((1, 5), (2, 7), (5, 16), (37, 16), (16, 16), (100, 3), (9, 1)):
        values = RNG.normal(0, 10, source)
        grid = np.linspace(0, source - 1, target)
        curves.append({"values": floats(values), "length": target, "resampled": floats(np.interp(grid, np.arange(source), values))})

    write("filters.json", {"input": samples_pcm.tolist(), "burst": burst_pcm.tolist(), "decimators": decimators, "biquads": biquads, "curves": curves})


def dense_filterbank(sample_rate, size, filters, low, high):
    return psf.get_filterbanks(nfilt=filters, nfft=size, samplerate=sample_rate, lowfreq=low, highfreq=high)


def mfcc_in_dsprb_convention(samples, sample_rate, size, filters, coefficients):
    length = math.floor(0.025 * sample_rate + 0.5)
    hop = math.floor(0.01 * sample_rate + 0.5)
    count = 1 + (len(samples) - length) // hop
    emphasized = psf.sigproc.preemphasis(samples, 0.97)
    frames = psf.sigproc.framesig(emphasized, length, hop, winfunc=np.hamming)[:count]
    bank = dense_filterbank(sample_rate, size, filters, 50, None)
    energies = (psf.sigproc.powspec(frames, size) @ bank.T) * size
    log_mel = np.log(np.maximum(energies, 1e-12))
    cepstra = fft.dct(log_mel, type=2, axis=1, norm=None)[:, :coefficients] / 2.0

    reference = psf.mfcc(
        samples,
        samplerate=sample_rate,
        winlen=0.025,
        winstep=0.01,
        numcep=coefficients,
        nfilt=filters,
        nfft=size,
        lowfreq=50,
        highfreq=None,
        preemph=0.97,
        ceplifter=0,
        appendEnergy=False,
        winfunc=np.hamming,
    )[:count]
    mapped = reference.copy()
    mapped[:, 0] = mapped[:, 0] * math.sqrt(filters) + filters * math.log(size)
    mapped[:, 1:] *= math.sqrt(filters / 2.0)
    clear = np.min(energies, axis=1) / size > 1e3 * EPSILON
    assert clear.sum() > 0
    assert np.max(np.abs(mapped[clear] - cepstra[clear])) < 1e-9
    return cepstra, log_mel, int(clear.sum())


def mel():
    banks = []
    for sample_rate, size, filters, low, high in (
        (16000, 512, 26, 50.0, None),
        (22050, 1024, 26, 50.0, None),
        (22050, 1024, 40, 50.0, None),
        (16000, 512, 26, 0.0, 8000.0),
        (8000, 256, 20, 300.0, 3400.0),
        (44100, 2048, 40, 133.33, 6855.5),
    ):
        dense = dense_filterbank(sample_rate, size, filters, low, high)
        top = high if high is not None else sample_rate / 2
        points = np.linspace(psf.base.hz2mel(low), psf.base.hz2mel(top), filters + 2)
        rows = []
        for row in dense:
            nonzero = np.nonzero(row)[0]
            rows.append({"first": int(nonzero[0]), "weights": floats(row[nonzero[0] : nonzero[-1] + 1])})
        banks.append(
            {
                "sample_rate": sample_rate,
                "size": size,
                "filters": filters,
                "low": low,
                "high": high,
                "centers": floats(psf.base.mel2hz(points[1:-1])),
                "rows": rows,
            }
        )

    rate = 16000
    time = np.arange(4000) / rate
    samples_pcm = pcm(
        0.6 * np.sin(2 * np.pi * 220 * time)
        + 0.3 * np.sin(2 * np.pi * 1250 * time + 0.3)
        + 0.1 * np.sin(2 * np.pi * 3100 * time + 1.1)
        + 0.05 * RNG.uniform(-1, 1, len(time))
    )
    samples = from_pcm(samples_pcm)
    mfcc, log_mel, verified = mfcc_in_dsprb_convention(samples, rate, 512, 26, 13)
    print(f"mel: {verified} of {len(mfcc)} frames checked against python_speech_features.mfcc")
    write(
        "mel.json",
        {
            "filterbanks": banks,
            "mfcc": {"sample_rate": rate, "samples": samples_pcm.tolist(), "coefficients": [floats(row) for row in mfcc], "log_mel": [floats(row) for row in log_mel]},
        },
    )


def formant_reference(frame, sample_rate, ceiling=5500.0, count=4, edge=50.0, widest=1000.0):
    factor = max(int(math.floor(sample_rate / (2 * ceiling))), 1)
    if factor > 1:
        _, frame = decimate_reference(np.asarray(frame), factor, max(31, 8 * factor - 1))
    rate = sample_rate / factor
    windowed = np.asarray(frame) * np.hamming(len(frame))
    emphasized = np.concatenate([[windowed[0]], windowed[1:] - 0.97 * windowed[:-1]])
    order = 2 * count + 2
    correlation = autocorrelation(emphasized, order)
    solved = linalg.solve(linalg.toeplitz(correlation[:order]), -correlation[1 : order + 1])
    coefficients = np.concatenate([[1.0], solved])
    nyquist = rate / 2
    peaks = []
    margins = []
    for root in np.roots(coefficients):
        if root.imag <= EPSILON * abs(root):
            continue
        frequency = np.angle(root) * nyquist / np.pi
        bandwidth = -np.log(abs(root)) * rate / np.pi
        margins += [abs(frequency - edge), abs(frequency - (nyquist - edge)), abs(bandwidth - widest)]
        if edge < frequency < nyquist - edge and bandwidth < widest:
            angle = np.angle(root)
            response = np.sum(coefficients * np.exp(-1j * angle * np.arange(len(coefficients))))
            peaks.append((float(frequency), float(bandwidth), float(np.log(1.0 / abs(response) ** 2 + 1e-18))))
    peaks.sort()
    assert min(margins) > 1.0
    return peaks[:count]


def synthetic_vowel(f0, formants, rate, length):
    period = int(round(rate / f0))
    pulses = np.zeros(length)
    pulses[::period] = 1.0
    shaped = pulses
    for frequency, bandwidth in [(0.0, 100.0)] + formants:
        radius = math.exp(-math.pi * bandwidth / rate)
        shaped = signal.lfilter([1.0], [1.0, -2 * radius * math.cos(2 * math.pi * frequency / rate), radius * radius], shaped)
    return np.diff(shaped)


def praat_formants(path, time, ceiling):
    sound = parselmouth.Sound(str(path))
    burg = sound.to_formant_burg(time_step=0.005, max_number_of_formants=5, maximum_formant=ceiling, window_length=0.025, pre_emphasis_from=50.0)
    return [float(burg.get_value_at_time(index, time)) for index in (1, 2, 3)]


def speech():
    synthetic = []
    for f0, formants in (
        (120.0, [(300, 60), (2300, 100), (3000, 170), (3700, 250)]),
        (180.0, [(750, 90), (1250, 100), (2600, 160), (3600, 250)]),
        (220.0, [(350, 60), (650, 80), (2400, 150), (3400, 250)]),
    ):
        raw = synthetic_vowel(f0, formants, 22050, 4410)[2000:2551]
        frame_pcm = pcm(0.5 * raw / np.max(np.abs(raw)))
        frame = from_pcm(frame_pcm)
        synthetic.append({"f0": f0, "formants": formants, "frame": frame_pcm.tolist(), "peaks": formant_reference(frame, 22050)})

    recordings = []
    for path in sorted((ROOT / "speech").glob("*.wav")):
        rate, raw = wavfile.read(path)
        assert raw.dtype == np.int16 and raw.ndim == 1
        samples = raw.astype(float) / 32768.0
        length = math.floor(0.025 * rate + 0.5)
        hop = 64
        energy = [np.sum(samples[start : start + length] ** 2) for start in range(0, len(samples) - length, hop)]
        loud = np.flatnonzero(np.asarray(energy) >= 0.5 * max(energy))
        start = int(loud[len(loud) // 2] * hop)
        frame = samples[start : start + length]
        ceiling = 5000.0 if "_male_" in path.name else 5500.0
        mfcc, _, verified = mfcc_in_dsprb_convention(samples, rate, 1024, 26, 13)
        print(f"{path.name}: {verified} of {len(mfcc)} frames checked against python_speech_features.mfcc")
        recordings.append(
            {
                "file": path.name,
                "sample_rate": rate,
                "length": len(samples),
                "checksum": float(np.sum(samples)),
                "sum_of_squares": float(np.sum(samples**2)),
                "frame_start": start,
                "frame_length": length,
                "peaks": formant_reference(frame, rate),
                "praat_burg": {"ceiling": ceiling, "formants": praat_formants(path, (start + length / 2) / rate, ceiling)},
                "mfcc": [floats(row) for row in mfcc],
            }
        )

    write("speech.json", {"synthetic": synthetic, "recordings": recordings})


def moments():
    cases = []
    for rate, size, low, high in ((16000, 1024, 500.0, None), (22050, 512, 1000.0, 9000.0), (44100, 2048, 2000.0, None)):
        power = RNG.uniform(0, 3, size // 2 + 1) * np.linspace(1, 0.2, size // 2 + 1)
        top = high if high is not None else rate / 2 - 200
        frequencies = np.arange(size // 2 + 1) * rate / size
        band = (frequencies >= low) & (frequencies <= top)
        weights = power[band]
        values = frequencies[band]
        centroid = np.sum(values * weights) / np.sum(weights)
        variance = np.sum(weights * (values - centroid) ** 2) / np.sum(weights)
        cases.append(
            {
                "sample_rate": rate,
                "size": size,
                "low": low,
                "high": high,
                "power": floats(power),
                "centroid": float(centroid),
                "spread": float(np.sqrt(variance)),
                "skewness": float(np.sum(weights * (values - centroid) ** 3) / np.sum(weights) / variance**1.5),
                "kurtosis": float(np.sum(weights * (values - centroid) ** 4) / np.sum(weights) / variance**2 - 3),
            }
        )
    write("moments.json", {"cases": cases})


if __name__ == "__main__":
    print(
        "python",
        sys.version.split()[0],
        "numpy",
        np.__version__,
        "scipy",
        scipy.__version__,
        "python_speech_features",
        version("python_speech_features"),
        "praat-parselmouth",
        parselmouth.__version__,
        "praat",
        parselmouth.PRAAT_VERSION,
    )
    fourier()
    dct()
    windows()
    lpc()
    filters()
    mel()
    speech()
    moments()
