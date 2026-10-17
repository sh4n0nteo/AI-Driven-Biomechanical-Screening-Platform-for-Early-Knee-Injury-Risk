/// The subset of scipy 1.17.1 the Python reference uses, ported with scipy's
/// own operation order so Dart and Python agree to rounding:
/// - scipy.signal: butter (lowpass, digital), lfilter, lfilter_zi, filtfilt
///   (padtype 'odd', method 'pad');
/// - scipy.interpolate.CubicSpline (bc_type 'not-a-knot', 1-D knots, many
///   columns), including scipy's n = 2 and n = 3 special cases.
///
/// Linear solves follow the LAPACK routines scipy calls: gesv (LU with
/// partial pivoting) for lfilter_zi and the n = 3 spline, gtsv (tridiagonal
/// with partial pivoting) for the general spline.
library;

import 'dart:math' as math;
import 'dart:typed_data';

// ---------------------------------------------------------------- complex

/// Minimal complex number for the filter design, with numpy's arithmetic.
class _C {
  const _C(this.re, this.im);

  final double re;
  final double im;

  _C operator +(_C o) => _C(re + o.re, im + o.im);
  _C operator -(_C o) => _C(re - o.re, im - o.im);
  _C operator -() => _C(-re, -im);
  _C operator *(_C o) => _C(re * o.re - im * o.im, re * o.im + im * o.re);

  /// numpy's complex division (Smith's method, npy_cdiv in loops).
  _C operator /(_C o) {
    final in2r = o.re, in2i = o.im;
    if (in2r.abs() >= in2i.abs()) {
      if (in2r == 0 && in2i == 0) return _C(re / in2r.abs(), im / in2r.abs());
      final rat = in2i / in2r;
      final scl = 1.0 / (in2r + in2i * rat);
      return _C((re + im * rat) * scl, (im - re * rat) * scl);
    }
    final rat = in2r / in2i;
    final scl = 1.0 / (in2i + in2r * rat);
    return _C((re * rat + im) * scl, (im * rat - re) * scl);
  }

  static _C real(double x) => _C(x, 0);
}

// ---------------------------------------------------------------- butter

/// scipy.signal.butter(n, wnHz, btype='lowpass', fs=fs) -> (b, a).
/// Path: buttap -> lp2lp_zpk(warped) -> bilinear_zpk(fs=2) -> zpk2tf.
(Float64List, Float64List) butter(int n, double wnHz, double fs) {
  final wn = wnHz / (fs / 2);
  if (!(wn > 0 && wn < 1)) throw ArgumentError('Digital filter critical frequencies must be 0 < Wn < fs/2');
  const fsInternal = 2.0;
  final warped = 2 * fsInternal * math.tan(math.pi * wn / fsInternal);

  // buttap: z = [], p = -exp(1j * pi * m / (2N)), m = -N+1, -N+3, ..., N-1; k = 1.
  final p = <_C>[];
  for (var m = -n + 1; m < n; m += 2) {
    // (1j * pi) * m: (0 + i pi) * (m + 0i), then / (2N + 0i).
    final arg = (const _C(0, math.pi) * _C.real(m.toDouble())) / _C.real((2 * n).toDouble());
    final e = math.exp(arg.re);
    p.add(-_C(e * math.cos(arg.im), e * math.sin(arg.im)));
  }
  var k = 1.0;

  // lp2lp_zpk: p * wo, k * wo ** degree (degree = len(p) - len(z)).
  final degree = p.length;
  final pLp = [for (final x in p) _C.real(warped) * x];
  k = k * math.pow(warped, degree).toDouble();

  // bilinear_zpk(fs = 2): p_z = (fs2 + p) / (fs2 - p); z_z = -1 (degree times);
  // k_z = k * real(prod(fs2 - z) / prod(fs2 - p)), prod over no zeros = 1.
  const fs2 = 2.0 * fsInternal;
  final pZ = [for (final x in pLp) (_C.real(fs2) + x) / (_C.real(fs2) - x)];
  var prodP = _C.real(1);
  for (final x in pLp) {
    prodP = prodP * (_C.real(fs2) - x);
  }
  final kZ = k * (_C.real(1.0) / prodP).re;

  // zpk2tf: b = k * poly(z_z), a = real(poly(p_z)).
  var b = <double>[1];
  for (var i = 0; i < degree; i++) {
    b = _convolveReal(b, [1, 1]); // (1, -z) with z = -1
  }
  var a = <_C>[_C.real(1)];
  for (final z in pZ) {
    a = _convolveComplex(a, [_C.real(1), -z]);
  }
  return (Float64List.fromList([for (final x in b) kZ * x]), Float64List.fromList([for (final x in a) x.re]));
}

List<double> _convolveReal(List<double> a, List<double> v) {
  final out = List<double>.filled(a.length + v.length - 1, 0);
  for (var i = 0; i < a.length; i++) {
    for (var j = 0; j < v.length; j++) {
      out[i + j] += a[i] * v[j];
    }
  }
  return out;
}

List<_C> _convolveComplex(List<_C> a, List<_C> v) {
  final out = List<_C>.filled(a.length + v.length - 1, _C.real(0));
  for (var i = 0; i < a.length; i++) {
    for (var j = 0; j < v.length; j++) {
      out[i + j] = out[i + j] + a[i] * v[j];
    }
  }
  return out;
}

// ---------------------------------------------------------------- lfilter

/// scipy.signal.lfilter(b, a, x, zi=zi): direct form II transposed, as
/// scipy's C loop: y = Z[0] + b[0] x; Z[k] = Z[k+1] + x b[k+1] - y a[k+1].
/// Returns (y, zf). a is normalised by a[0] first if a[0] != 1.
(Float64List, Float64List) lfilter(Float64List b, Float64List a, Float64List x, Float64List zi) {
  var bb = b, aa = a;
  if (a[0] != 1.0) {
    bb = Float64List.fromList([for (final v in b) v / a[0]]);
    aa = Float64List.fromList([for (final v in a) v / a[0]]);
  }
  final n = math.max(bb.length, aa.length);
  final bp = Float64List(n)..setAll(0, bb);
  final ap = Float64List(n)..setAll(0, aa);
  final z = Float64List.fromList(zi);
  final y = Float64List(x.length);
  for (var i = 0; i < x.length; i++) {
    final xn = x[i];
    final yn = z[0] + bp[0] * xn;
    for (var k = 0; k < n - 2; k++) {
      z[k] = z[k + 1] + xn * bp[k + 1] - yn * ap[k + 1];
    }
    z[n - 2] = xn * bp[n - 1] - yn * ap[n - 1];
    y[i] = yn;
  }
  return (y, z);
}

/// scipy.signal.lfilter_zi: steady-state initial conditions for a unit step,
/// zi = solve(I - companion(a).T, b[1:] - a[1:] * b[0]).
Float64List lfilterZi(Float64List b, Float64List a) {
  var bb = b, aa = a;
  if (a[0] != 1.0) {
    bb = Float64List.fromList([for (final v in b) v / a[0]]);
    aa = Float64List.fromList([for (final v in a) v / a[0]]);
  }
  final n = math.max(aa.length, bb.length);
  final ap = Float64List(n)..setAll(0, aa);
  final bp = Float64List(n)..setAll(0, bb);
  final m = n - 1;
  // companion(a): row 0 = -a[1:] / a[0], ones on the subdiagonal. Its
  // transpose has column 0 = -a[1:] / a[0] and ones on the superdiagonal.
  final iMinusA = List.generate(m, (_) => Float64List(m));
  for (var i = 0; i < m; i++) {
    for (var j = 0; j < m; j++) {
      final cT = j == 0 ? -ap[i + 1] / ap[0] : (j == i + 1 ? 1.0 : 0.0);
      iMinusA[i][j] = (i == j ? 1.0 : 0.0) - cT;
    }
  }
  final rhs = Float64List.fromList([for (var i = 1; i < n; i++) bp[i] - ap[i] * bp[0]]);
  return _solveDense(iMinusA, [rhs])[0];
}

/// LU with partial pivoting (LAPACK getrf/getrs order), several right-hand
/// sides given as columns: rhs[c][row].
List<Float64List> _solveDense(List<Float64List> aIn, List<Float64List> rhs) {
  final n = aIn.length;
  final a = [for (final r in aIn) Float64List.fromList(r)];
  final bs = [for (final r in rhs) Float64List.fromList(r)];
  final piv = List<int>.generate(n, (i) => i);
  for (var k = 0; k < n; k++) {
    var p = k;
    for (var i = k + 1; i < n; i++) {
      if (a[i][k].abs() > a[p][k].abs()) p = i;
    }
    if (a[p][k] == 0) throw ArgumentError('Singular matrix');
    if (p != k) {
      final t = a[p];
      a[p] = a[k];
      a[k] = t;
      final tp = piv[p];
      piv[p] = piv[k];
      piv[k] = tp;
      for (final b in bs) {
        final tb = b[p];
        b[p] = b[k];
        b[k] = tb;
      }
    }
    final rk = 1.0 / a[k][k];
    for (var i = k + 1; i < n; i++) {
      a[i][k] *= rk;
    }
    for (var i = k + 1; i < n; i++) {
      for (var j = k + 1; j < n; j++) {
        a[i][j] -= a[i][k] * a[k][j];
      }
    }
  }
  for (final b in bs) {
    // dtrsm (lower, unit): eliminate column k downward.
    for (var k = 0; k < n; k++) {
      for (var i = k + 1; i < n; i++) {
        b[i] -= b[k] * a[i][k];
      }
    }
    // dtrsm (upper, non-unit): divide, then eliminate column k upward.
    for (var k = n - 1; k >= 0; k--) {
      b[k] /= a[k][k];
      for (var i = 0; i < k; i++) {
        b[i] -= b[k] * a[i][k];
      }
    }
  }
  return bs;
}

// ---------------------------------------------------------------- filtfilt

/// scipy.signal.filtfilt(b, a, x, padtype='odd', padlen=padlen, method='pad').
Float64List filtfilt(Float64List b, Float64List a, Float64List x, int padlen) {
  if (x.length <= padlen) {
    throw ArgumentError('The length of the input vector x must be greater than padlen, which is $padlen.');
  }
  final ext = _oddExt(x, padlen);
  final zi = lfilterZi(b, a);
  final (y1, _) = lfilter(b, a, ext, Float64List.fromList([for (final z in zi) z * ext[0]]));
  final rev = Float64List.fromList(y1.reversed.toList());
  final (y2, _) = lfilter(b, a, rev, Float64List.fromList([for (final z in zi) z * rev[0]]));
  final y = y2.reversed.toList();
  return Float64List.fromList(padlen > 0 ? y.sublist(padlen, y.length - padlen) : y);
}

/// scipy's odd_ext: 2 * x[0] - x[n:0:-1], x, 2 * x[-1] - x[-2:-(n+2):-1].
Float64List _oddExt(Float64List x, int n) {
  if (n < 1) return x;
  final len = x.length;
  final out = Float64List(len + 2 * n);
  for (var k = 0; k < n; k++) {
    out[k] = 2 * x[0] - x[n - k];
  }
  out.setAll(n, x);
  for (var k = 0; k < n; k++) {
    out[n + len + k] = 2 * x[len - 1] - x[len - 2 - k];
  }
  return out;
}

// ---------------------------------------------------------------- CubicSpline

/// scipy.interpolate.CubicSpline(x, y, axis=0, bc_type='not-a-knot',
/// extrapolate=False), y = rows (one per knot) x columns. Evaluated as scipy's
/// PPoly: on interval i, c3 + c2 s + c1 s^2 + c0 s^3 with s = t - x[i],
/// summed in that order (evaluate_poly1).
class CubicSpline {
  factory CubicSpline(List<double> x, List<Float64List> y) {
    final n = x.length;
    if (n < 2) throw ArgumentError('`x` must contain at least 2 elements.');
    final dx = Float64List.fromList([for (var i = 0; i < n - 1; i++) x[i + 1] - x[i]]);
    for (final d in dx) {
      if (!(d > 0)) throw ArgumentError('`x` must be strictly increasing sequence.');
    }
    final cols = y[0].length;
    // slope[i][col] = (y[i+1] - y[i]) / dx[i]
    final slope = [
      for (var i = 0; i < n - 1; i++)
        Float64List.fromList([for (var c = 0; c < cols; c++) (y[i + 1][c] - y[i][c]) / dx[i]]),
    ];
    late List<Float64List> s; // s[i][col]
    if (n == 2) {
      // bc becomes first derivative = slope[0] at both ends.
      s = [Float64List.fromList(slope[0]), Float64List.fromList(slope[0])];
    } else if (n == 3) {
      final a = [
        Float64List.fromList([1, 1, 0]),
        Float64List.fromList([dx[1], 2 * (dx[0] + dx[1]), dx[0]]),
        Float64List.fromList([0, 1, 1]),
      ];
      final rhs = [
        for (var c = 0; c < cols; c++)
          Float64List.fromList([
            2 * slope[0][c],
            3 * (dx[0] * slope[1][c] + dx[1] * slope[0][c]),
            2 * slope[1][c],
          ]),
      ];
      final sol = _solveDense(a, rhs); // sol[c][row]
      s = [
        for (var i = 0; i < 3; i++) Float64List.fromList([for (var c = 0; c < cols; c++) sol[c][i]]),
      ];
    } else {
      // Banded rows: du (upper, A[0, 1:]), d (A[1, :]), dl (lower, A[2, :-1]).
      final d = Float64List(n), du = Float64List(n - 1), dl = Float64List(n - 1);
      for (var i = 1; i < n - 1; i++) {
        d[i] = 2 * (dx[i - 1] + dx[i]);
      }
      for (var i = 1; i < n - 1; i++) {
        du[i] = dx[i - 1]; // A[0, 2:] = dx[:-1] -> du[1:] = dx[:-1]
      }
      for (var i = 0; i < n - 2; i++) {
        dl[i] = dx[i + 1]; // A[-1, :-2] = dx[1:]
      }
      final b = List.generate(n, (_) => Float64List(cols));
      for (var i = 1; i < n - 1; i++) {
        for (var c = 0; c < cols; c++) {
          b[i][c] = 3 * (dx[i] * slope[i - 1][c] + dx[i - 1] * slope[i][c]);
        }
      }
      // not-a-knot at the start
      d[0] = dx[1];
      du[0] = x[2] - x[0];
      final d0 = x[2] - x[0];
      for (var c = 0; c < cols; c++) {
        b[0][c] = ((dx[0] + 2 * d0) * dx[1] * slope[0][c] + (dx[0] * dx[0]) * slope[1][c]) / d0;
      }
      // not-a-knot at the end
      d[n - 1] = dx[n - 3];
      dl[n - 2] = x[n - 1] - x[n - 3];
      final d1 = x[n - 1] - x[n - 3];
      for (var c = 0; c < cols; c++) {
        b[n - 1][c] =
            ((dx[n - 2] * dx[n - 2]) * slope[n - 3][c] + (2 * d1 + dx[n - 2]) * dx[n - 3] * slope[n - 2][c]) /
            d1;
      }
      s = _gtsv(dl, d, du, b);
    }
    // CubicHermiteSpline coefficients.
    final c = List.generate(4, (_) => List.generate(n - 1, (_) => Float64List(cols)));
    for (var i = 0; i < n - 1; i++) {
      for (var k = 0; k < cols; k++) {
        final t = (s[i][k] + s[i + 1][k] - 2 * slope[i][k]) / dx[i];
        c[0][i][k] = t / dx[i];
        c[1][i][k] = (slope[i][k] - s[i][k]) / dx[i] - t;
        c[2][i][k] = s[i][k];
        c[3][i][k] = y[i][k];
      }
    }
    return CubicSpline._(List<double>.of(x), c, cols);
  }

  CubicSpline._(this._x, this._c, this._cols);

  final List<double> _x;
  final List<List<Float64List>> _c;
  final int _cols;

  /// Values at t (one row of columns). NaN outside [x0, x_last] (extrapolate=False).
  Float64List call(double t) {
    final out = Float64List(_cols);
    final n = _x.length;
    if (!(t >= _x[0] && t <= _x[n - 1])) {
      out.fillRange(0, _cols, double.nan);
      return out;
    }
    // scipy find_interval: x[i] <= t < x[i+1]; the last knot belongs to the last interval.
    var i = 0;
    while (i < n - 2 && t >= _x[i + 1]) {
      i++;
    }
    final s = t - _x[i];
    for (var k = 0; k < _cols; k++) {
      var res = 0.0;
      var z = 1.0;
      for (var kp = 0; kp < 4; kp++) {
        res = res + _c[3 - kp][i][k] * z * 1.0;
        if (kp < 3) z *= s;
      }
      out[k] = res;
    }
    return out;
  }
}

/// LAPACK dgtsv: tridiagonal solve with partial pivoting (row interchanges),
/// all right-hand sides at once. b[row][col]; returns the solution rows.
List<Float64List> _gtsv(Float64List dlIn, Float64List dIn, Float64List duIn, List<Float64List> bIn) {
  final n = dIn.length;
  final dl = Float64List.fromList(dlIn), d = Float64List.fromList(dIn), du = Float64List.fromList(duIn);
  final b = [for (final r in bIn) Float64List.fromList(r)];
  final cols = b[0].length;
  for (var i = 0; i < n - 2; i++) {
    if (d[i].abs() >= dl[i].abs()) {
      // No row interchange required.
      if (d[i] == 0) throw ArgumentError('singular matrix');
      final fact = dl[i] / d[i];
      d[i + 1] = d[i + 1] - fact * du[i];
      for (var j = 0; j < cols; j++) {
        b[i + 1][j] = b[i + 1][j] - fact * b[i][j];
      }
      dl[i] = 0;
    } else {
      // Interchange rows i and i+1.
      final fact = d[i] / dl[i];
      d[i] = dl[i];
      final temp = d[i + 1];
      d[i + 1] = du[i] - fact * temp;
      dl[i] = du[i + 1];
      du[i + 1] = -fact * dl[i];
      du[i] = temp;
      for (var j = 0; j < cols; j++) {
        final tb = b[i][j];
        b[i][j] = b[i + 1][j];
        b[i + 1][j] = tb - fact * b[i + 1][j];
      }
    }
  }
  if (n > 1) {
    final i = n - 2;
    if (d[i].abs() >= dl[i].abs()) {
      if (d[i] == 0) throw ArgumentError('singular matrix');
      final fact = dl[i] / d[i];
      d[i + 1] = d[i + 1] - fact * du[i];
      for (var j = 0; j < cols; j++) {
        b[i + 1][j] = b[i + 1][j] - fact * b[i][j];
      }
    } else {
      final fact = d[i] / dl[i];
      d[i] = dl[i];
      final temp = d[i + 1];
      d[i + 1] = du[i] - fact * temp;
      du[i] = temp;
      for (var j = 0; j < cols; j++) {
        final tb = b[i][j];
        b[i][j] = b[i + 1][j];
        b[i + 1][j] = tb - fact * b[i + 1][j];
      }
    }
  }
  if (d[n - 1] == 0) throw ArgumentError('singular matrix');
  // Back substitution.
  for (var j = 0; j < cols; j++) {
    b[n - 1][j] = b[n - 1][j] / d[n - 1];
    if (n > 1) b[n - 2][j] = (b[n - 2][j] - du[n - 2] * b[n - 1][j]) / d[n - 2];
    for (var i = n - 3; i >= 0; i--) {
      b[i][j] = (b[i][j] - du[i] * b[i + 1][j] - dl[i] * b[i + 2][j]) / d[i];
    }
  }
  return b;
}
