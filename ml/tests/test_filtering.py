"""Analytic tests for the zero-lag Butterworth (known inputs, known outputs)."""

import numpy as np
import pytest
from scipy import signal

from aclscreen.config import PIPELINE
from aclscreen.kinematics.filtering import butterworth_coefficients, lowpass_filtfilt

FS = 60.0


def sine(freq_hz: float, n: int = 600, fs: float = FS) -> np.ndarray:
    t = np.arange(n) / fs
    return np.sin(2 * np.pi * freq_hz * t)


def fit_sine(y: np.ndarray, freq_hz: float, margin: int = 120) -> tuple[float, float]:
    """Least-squares amplitude and phase (rad) of a known-frequency sine in y.

    Fitted, not read off the largest sample: at 60 fps the samples rarely land on
    the true peak (12 Hz has only 5 samples per cycle). Both ends are skipped so
    edge transients do not affect the steady-state estimate.
    """
    t = np.arange(len(y))[margin:-margin] / FS
    basis = np.column_stack([np.sin(2 * np.pi * freq_hz * t), np.cos(2 * np.pi * freq_hz * t)])
    (s, c), *_ = np.linalg.lstsq(basis, y[margin:-margin], rcond=None)
    return float(np.hypot(s, c)), float(np.arctan2(c, s))


def test_padlen_is_three_times_coefficient_count():
    b, a = butterworth_coefficients(FS)
    assert PIPELINE.butterworth_padlen == 3 * max(len(a), len(b)) == 9


def test_explicit_spec_equals_current_scipy_default():
    # If a scipy upgrade changes filtfilt's defaults, this fails loudly instead of
    # the Python output silently drifting away from the Dart port.
    x = sine(3.0) + 0.3 * sine(20.0)
    b, a = butterworth_coefficients(FS)
    np.testing.assert_array_equal(lowpass_filtfilt(x, FS), signal.filtfilt(b, a, x))


def test_constant_signal_is_unchanged():
    x = np.full(200, 0.42)
    np.testing.assert_allclose(lowpass_filtfilt(x, FS), x, atol=1e-12)


def test_low_frequency_passes_high_frequency_is_removed():
    gain_low, _ = fit_sine(lowpass_filtfilt(sine(2.0), FS), 2.0)
    gain_high, _ = fit_sine(lowpass_filtfilt(sine(25.0), FS), 25.0)
    assert gain_low == pytest.approx(1.0, abs=1e-3)
    assert gain_high < 0.05


def test_gain_at_effective_cutoff_is_minus_3db():
    cutoff = PIPELINE.butterworth_cutoff_hz
    gain, _ = fit_sine(lowpass_filtfilt(sine(cutoff, n=1200), FS), cutoff, margin=240)
    assert gain == pytest.approx(1 / np.sqrt(2), abs=1e-3)


@pytest.mark.parametrize("freq_hz", [2.0, 8.0, 12.0])
def test_zero_phase(freq_hz):
    # A one-pass Butterworth delays the signal; forward-backward cancels it.
    _, phase_in = fit_sine(sine(freq_hz), freq_hz)
    _, phase_out = fit_sine(lowpass_filtfilt(sine(freq_hz), FS), freq_hz)
    assert phase_out == pytest.approx(phase_in, abs=1e-3)


def test_filters_along_time_axis_of_2d_input():
    # frames x coordinates: each column filtered independently.
    x = np.column_stack([sine(2.0), np.full(600, 1.5)])
    y = lowpass_filtfilt(x, FS, axis=0)
    np.testing.assert_allclose(y[:, 0], lowpass_filtfilt(x[:, 0], FS))
    np.testing.assert_allclose(y[:, 1], 1.5, atol=1e-12)


def test_nan_input_is_rejected():
    x = sine(2.0)
    x[100] = np.nan
    with pytest.raises(ValueError, match="NaN"):
        lowpass_filtfilt(x, FS)


def test_signal_not_longer_than_padlen_is_rejected():
    with pytest.raises(ValueError, match="padlen"):
        lowpass_filtfilt(np.zeros(PIPELINE.butterworth_padlen), FS)
    lowpass_filtfilt(np.zeros(PIPELINE.butterworth_padlen + 1), FS)
