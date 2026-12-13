import json
import math
import os
import sys
import time
from importlib.metadata import version

for name in ("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS", "VECLIB_MAXIMUM_THREADS", "NUMBA_NUM_THREADS"):
    os.environ[name] = "1"

if sys.version_info < (3, 14):
    sys.exit("Python 3.14 or later is required")

import librosa
import numpy as np
import python_speech_features as psf
from scipy import fft, linalg, signal

PACKAGES = ["numpy", "scipy", "python_speech_features", "librosa", "numba"]
EPSILON = float(np.finfo(float).eps)


def decimation_kernel(factor):
    taps = max(31, 8 * factor - 1)
    return signal.firwin(taps, 2 * 0.45 / factor, window="hamming")


def decimate(samples, factor, kernel):
    middle = (len(kernel) - 1) // 2
    lead = (-middle) % factor
    padded = np.concatenate([np.zeros(lead), samples])
    kept = signal.upfirdn(kernel, padded, up=1, down=factor)
    count = (len(samples) + factor - 1) // factor
    return kept[(middle + lead) // factor :][:count]


def prepare_formant_frame(samples, rate, ceiling=5500.0):
    factor = max(math.floor(rate / (2 * ceiling)), 1)
    frame = decimate(samples, factor, decimation_kernel(factor)) if factor > 1 else samples
    windowed = frame * np.hamming(len(frame))
    emphasized = np.concatenate([[windowed[0]], windowed[1:] - 0.97 * windowed[:-1]])
    return emphasized, rate / factor


def resonances(coefficients, rate, count=4, edge=50.0, widest=1000.0):
    nyquist = rate / 2
    found = []
    for root in np.roots(coefficients):
        if root.imag <= EPSILON * abs(root):
            continue
        frequency = float(np.angle(root) * nyquist / np.pi)
        bandwidth = float(-np.log(abs(root)) * rate / np.pi)
        if edge < frequency < nyquist - edge and bandwidth < widest:
            found.append(frequency)
    return sorted(found)[:count]


def formants_scipy(samples, rate, order=10):
    emphasized, reduced = prepare_formant_frame(samples, rate)
    correlation = np.array([np.dot(emphasized[: len(emphasized) - lag], emphasized[lag:]) for lag in range(order + 1)])
    solved = linalg.solve_toeplitz(correlation[:order], -correlation[1 : order + 1])
    return resonances(np.concatenate([[1.0], solved]), reduced)


def formants_librosa(samples, rate, order=10):
    emphasized, reduced = prepare_formant_frame(samples, rate)
    return resonances(librosa.lpc(emphasized, order=order), reduced)


def mfcc_psf(samples, rate):
    filters = 26
    size = 512
    raw = psf.mfcc(
        samples,
        samplerate=rate,
        winlen=0.025,
        winstep=0.01,
        numcep=13,
        nfilt=filters,
        nfft=size,
        lowfreq=50,
        highfreq=None,
        preemph=0.97,
        ceplifter=0,
        appendEnergy=False,
        winfunc=np.hamming,
    )
    return raw, filters, size


def to_dsprb_scaling(raw, filters, size):
    mapped = raw.copy()
    mapped[:, 0] = mapped[:, 0] * math.sqrt(filters) + filters * math.log(size)
    mapped[:, 1:] *= math.sqrt(filters / 2.0)
    return mapped


def mfcc_librosa(samples, rate):
    return librosa.feature.mfcc(
        y=samples,
        sr=rate,
        n_mfcc=13,
        n_fft=512,
        hop_length=160,
        win_length=400,
        window="hamming",
        center=False,
        n_mels=26,
        fmin=50.0,
        htk=True,
    )


def yin_librosa(case, samples):
    rate = case["rate"]
    frame = case["frame"]
    hop = case["hop"]
    f0 = librosa.yin(samples, fmin=case["minimum"], fmax=case["maximum"], sr=rate, frame_length=frame, hop_length=hop, center=True)
    return f0, rate, frame, hop


def yin_result(f0, rate, frame, hop):
    window = frame // 2
    centers = [(index * hop - frame / 2 + (window + rate / value) / 2) / rate for index, value in enumerate(f0)]
    return {"f0": [float(value) for value in f0], "centers": centers}


def run(case, tool, samples, context):
    name = case["name"]
    if name == "fft":
        transform = np.fft.rfft if tool == "numpy" else fft.rfft
        return lambda: [transform(samples).real.tolist(), transform(samples).imag.tolist()], lambda: transform(samples)
    if name == "mfcc" and tool == "python_speech_features":
        compute = lambda: mfcc_psf(samples, case["rate"])
        return lambda: to_dsprb_scaling(*compute()).tolist(), compute
    if name == "mfcc" and tool == "librosa":
        compute = lambda: mfcc_librosa(samples, case["rate"])
        return lambda: compute().T.tolist(), compute
    if name == "decimate":
        kernel = context.setdefault("kernel", decimation_kernel(case["factor"]))
        compute = lambda: decimate(samples, case["factor"], kernel)
        return lambda: compute().tolist(), compute
    if name == "formants":
        method = formants_scipy if tool == "scipy" else formants_librosa
        compute = lambda: method(samples, case["rate"])
        return compute, compute
    if name == "yin":
        compute = lambda: yin_librosa(case, samples)
        return lambda: yin_result(*compute()), compute
    raise ValueError(f"no {tool} for {name}")


def emit(payload):
    sys.stdout.write(json.dumps(payload) + "\n")
    sys.stdout.flush()


def main():
    with open(sys.argv[1], encoding="utf-8") as file:
        cases = json.load(file)
    arrays = [np.asarray(case["samples"], dtype=np.float64) for case in cases]
    contexts = [{} for _ in cases]
    emit({"python": sys.version.split()[0], "packages": {name: version(name) for name in PACKAGES}})
    for line in sys.stdin:
        request = json.loads(line)
        if request.get("quit"):
            break
        index = request["case"]
        describe, compute = run(cases[index], request["tool"], arrays[index], contexts[index])
        iterations = request["iterations"]
        started = time.perf_counter()
        for _ in range(iterations):
            compute()
        reply = {"seconds": time.perf_counter() - started}
        if request.get("result"):
            reply["result"] = describe()
        emit(reply)


main()
