// The YIN pitch estimator (de Cheveigné and Kawahara, 2002), steps 2–5,
// as separate pure functions so each can be tested on its own.

/// One analysed window.
struct Frame: Equatable, Sendable {
  /// Estimated pitch.
  var hz: Double
  /// `1 − cmnd[lag]`.
  var confidence: Double
  /// The chosen whole-sample lag.
  var lag: Int
  /// The total multiple applied by the subharmonic check (1 if none).
  var subharmonicK: Int
}

/// Lag bounds for the pitch search range at `sampleRate`.
func lagRange(sampleRate: Double) -> (minLag: Int, maxLag: Int) {
  let minLag = Int((sampleRate / TunerConstants.maxHz).rounded(.down))
  let maxLag = Int((sampleRate / TunerConstants.minHz).rounded(.up))
  return (minLag, maxLag)
}

/// Step 2: the difference function. `x` holds a window of `W` samples
/// followed by `maxLag` more, so `x.count == W + maxLag`. For each lag τ in
/// `0...maxLag`, `d[τ] = Σ_{j<W} (x[j] − x[j+τ])²`.
func difference(_ x: [Float], maxLag: Int, method: DifferenceMethod = .fft) -> [Float] {
  var f = DifferenceFunction(count: x.count, maxLag: maxLag, method: method)
  return f.compute(x)
}

/// Step 2 as the direct sum: about 1.5 million multiply-adds per hop at
/// 48 kHz. Kept alongside the FFT version so the two can be timed against
/// each other on the Mac and the phone.
func directDifference(_ x: [Float], maxLag: Int) -> [Float] {
  let w = x.count - maxLag
  precondition(w > 0 && maxLag >= 0, "difference needs window + maxLag samples")
  var d = [Float](repeating: 0, count: maxLag + 1)
  guard maxLag >= 1 else { return d }
  // Four independent accumulators of 8 lanes each, so successive adds don't
  // wait on each other.
  let blocks = w / 32
  let tail = blocks * 32
  x.withUnsafeBufferPointer { xp in
    d.withUnsafeMutableBufferPointer { dp in
      let base = UnsafeRawPointer(xp.baseAddress!)
      let stride = MemoryLayout<Float>.stride
      for tau in 1...maxLag {
        @inline(__always) func diff(_ offset: Int) -> SIMD8<Float> {
          let a = base.loadUnaligned(fromByteOffset: offset * stride, as: SIMD8<Float>.self)
          let b = base.loadUnaligned(
            fromByteOffset: (offset + tau) * stride, as: SIMD8<Float>.self)
          return a - b
        }
        var acc0 = SIMD8<Float>(repeating: 0)
        var acc1 = acc0
        var acc2 = acc0
        var acc3 = acc0
        var j = 0
        for _ in 0..<blocks {
          let d0 = diff(j)
          let d1 = diff(j + 8)
          let d2 = diff(j + 16)
          let d3 = diff(j + 24)
          acc0 += d0 * d0
          acc1 += d1 * d1
          acc2 += d2 * d2
          acc3 += d3 * d3
          j += 32
        }
        var sum = ((acc0 + acc1) + (acc2 + acc3)).sum()
        var k = tail
        while k < w {
          let e = xp[k] - xp[k + tau]
          sum += e * e
          k += 1
        }
        dp[tau] = sum
      }
    }
  }
  return d
}

/// Step 3: the cumulative-mean-normalised difference. `cmnd[0] = 1`, and
/// `cmnd[τ] = d[τ] · τ / Σ_{1...τ} d`. Where that sum is 0 (silence), 1.
func cumulativeMeanNormalized(_ d: [Float]) -> [Float] {
  var out = [Float](repeating: 1, count: d.count)
  var running: Float = 0
  for tau in 1..<max(1, d.count) {
    running += d[tau]
    out[tau] = running > 0 ? d[tau] * Float(tau) / running : 1
  }
  return out
}

/// Step 4a: the first lag in `minLag...maxLag` whose normalised value is
/// below `threshold`, followed down to that dip's local minimum. `nil` if
/// no lag is below the threshold.
func firstDip(_ cmnd: [Float], minLag: Int, maxLag: Int, threshold: Double) -> Int? {
  let t = Float(threshold)
  var tau = max(1, minLag)
  let last = min(maxLag, cmnd.count - 1)
  while tau <= last {
    if cmnd[tau] < t {
      while tau + 1 <= last && cmnd[tau + 1] < cmnd[tau] { tau += 1 }
      return tau
    }
    tau += 1
  }
  return nil
}

/// Step 4b: the subharmonic check. YIN can stop on the period of a strong
/// harmonic, so the true period may be k·lag. For k = 2, 3, 4 (smallest
/// first), it looks for the deepest dip within ±2 samples of k·lag; if that
/// dip is lower than the dip at `lag` by more than `margin`, it moves there
/// and starts again. Returns the final lag and the total multiple.
func subharmonicCheck(
  _ cmnd: [Float], lag startLag: Int, maxLag: Int, margin: Double
) -> (lag: Int, k: Int) {
  let m = Float(margin)
  let last = min(maxLag, cmnd.count - 1)
  var lag = startLag
  var total = 1
  search: while true {
    for k in 2...4 {
      let center = k * lag
      if center > last { continue }
      var best = center
      for candidate in max(1, center - 2)...min(last, center + 2)
      where cmnd[candidate] < cmnd[best] {
        best = candidate
      }
      if cmnd[best] < cmnd[lag] - m {
        lag = best
        total *= k
        continue search
      }
    }
    break
  }
  return (lag, total)
}

/// Step 5: refines `lag` to a fraction of a sample with a parabola through
/// the raw difference values at lag − 1, lag and lag + 1. At either end of
/// `d`, or if the three points don't form a minimum, it returns the whole
/// lag.
func parabolicLag(_ d: [Float], lag: Int) -> Double {
  guard lag > 0, lag + 1 < d.count else { return Double(lag) }
  let a = Double(d[lag - 1])
  let b = Double(d[lag])
  let c = Double(d[lag + 1])
  let denominator = a - 2 * b + c
  guard denominator > 0 else { return Double(lag) }
  let offset = 0.5 * (a - c) / denominator
  return Double(lag) + max(-1, min(1, offset))
}

/// Loudness of `samples` in dBFS: `20 × log10(rms)`, or −160 for silence.
/// Not generic: the Debug build optimises `TunerCore` file by file, and a
/// generic here can't be specialised for its caller in `Detector.swift`.
func rmsDBFS(_ samples: ArraySlice<Float>) -> Double {
  guard !samples.isEmpty else { return -160 }
  let sum = samples.withUnsafeBufferPointer { p in
    var sum = 0.0
    for s in p { sum += Double(s) * Double(s) }
    return sum
  }
  let rms = (sum / Double(samples.count)).squareRoot()
  return rms > 1e-8 ? max(-160, 20 * log10d(rms)) : -160
}

/// `rmsDBFS` of a whole array.
func rmsDBFS(_ samples: [Float]) -> Double { rmsDBFS(samples[...]) }

/// Steps 2–5 on `x` (a window followed by `maxLag` samples). `nil` if no
/// lag dips below the YIN threshold.
func analyze(_ x: [Float], sampleRate: Double) -> Frame? {
  let maxLag = lagRange(sampleRate: sampleRate).maxLag
  var f = DifferenceFunction(count: x.count, maxLag: maxLag)
  return analyze(x, sampleRate: sampleRate, difference: &f)
}

/// `analyze`, reusing `difference`'s buffers (the detector's path).
func analyze(_ x: [Float], sampleRate: Double, difference f: inout DifferenceFunction) -> Frame? {
  let (minLag, maxLag) = lagRange(sampleRate: sampleRate)
  precondition(f.maxLag == maxLag && f.count == x.count)
  let d = f.compute(x)
  let cmnd = cumulativeMeanNormalized(d)
  guard
    let dip = firstDip(
      cmnd, minLag: minLag, maxLag: maxLag, threshold: TunerConstants.yinThreshold)
  else { return nil }
  let (lag, k) = subharmonicCheck(
    cmnd, lag: dip, maxLag: maxLag, margin: TunerConstants.octaveCheckMargin)
  let refined = parabolicLag(d, lag: lag)
  return Frame(
    hz: sampleRate / refined, confidence: 1 - Double(cmnd[lag]), lag: lag,
    subharmonicK: k)
}
