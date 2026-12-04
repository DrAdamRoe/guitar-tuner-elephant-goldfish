// A radix-2 complex FFT, and the YIN difference function computed with it.

/// An in-place radix-2 complex FFT of a fixed power-of-two size, in Double.
struct FFT: Sendable {
  let size: Int
  /// Twiddles for stages with span ≥ 8, stage by stage: the span-s stage's
  /// `s/2` factors `e^(∓2πik/s)` start at offset `s/2 − 4`. Separate
  /// tables for each direction, so the inner loop has no sign multiply.
  private let forwardRe: [Double]
  private let forwardIm: [Double]
  private let inverseIm: [Double]
  private let bitReversed: [Int]

  init(size: Int) {
    precondition(size >= 4 && size & (size - 1) == 0, "FFT size must be a power of two, ≥ 4")
    self.size = size
    var wr: [Double] = []
    var wi: [Double] = []
    var span = 8
    while span <= size {
      for k in 0..<(span / 2) {
        let angle = 2 * Double.pi * Double(k) / Double(span)
        wr.append(cosd(angle))
        wi.append(sind(angle))
      }
      span *= 2
    }
    forwardRe = wr
    forwardIm = wi.map { -$0 }
    inverseIm = wi
    var bits = 0
    while 1 << bits < size { bits += 1 }
    bitReversed = (0..<size).map { i in
      var r = 0
      for b in 0..<bits where i & (1 << b) != 0 { r |= 1 << (bits - 1 - b) }
      return r
    }
  }

  /// Forward: `X[k] = Σ x[j]·e^(−2πijk/N)`. Inverse uses `+` and does not
  /// divide by N.
  func transform(re: inout [Double], im: inout [Double], inverse: Bool) {
    precondition(re.count == size && im.count == size)
    let n = size
    re.withUnsafeMutableBufferPointer { rb in
      im.withUnsafeMutableBufferPointer { mb in
        let r = rb.baseAddress!
        let m = mb.baseAddress!
        bitReversed.withUnsafeBufferPointer { rev in
          for i in 0..<n {
            let j = rev[i]
            if j > i {
              swap(&r[i], &r[j])
              swap(&m[i], &m[j])
            }
          }
        }
        // Spans 2 and 4 together: their twiddles are 1 and ∓i.
        var a = 0
        while a < n {
          let r0 = r[a] + r[a + 1]
          let m0 = m[a] + m[a + 1]
          let r1 = r[a] - r[a + 1]
          let m1 = m[a] - m[a + 1]
          let r2 = r[a + 2] + r[a + 3]
          let m2 = m[a + 2] + m[a + 3]
          var r3 = r[a + 2] - r[a + 3]
          var m3 = m[a + 2] - m[a + 3]
          // Multiply by −i (forward) or +i (inverse).
          (r3, m3) = inverse ? (-m3, r3) : (m3, -r3)
          r[a] = r0 + r2
          m[a] = m0 + m2
          r[a + 2] = r0 - r2
          m[a + 2] = m0 - m2
          r[a + 1] = r1 + r3
          m[a + 1] = m1 + m3
          r[a + 3] = r1 - r3
          m[a + 3] = m1 - m3
          a += 4
        }
        forwardRe.withUnsafeBufferPointer { twr in
          (inverse ? inverseIm : forwardIm).withUnsafeBufferPointer { twi in
            var span = 8
            while span <= n {
              let half = span / 2
              let offset = half - 4
              var start = 0
              while start < n {
                // Two butterflies at a time (`half` is at least 4, so even),
                // with explicit two-lane vectors: the compiler can't prove
                // the four pointers don't alias, so it won't vectorise this.
                let top = UnsafeMutableRawPointer(r + start)
                let topI = UnsafeMutableRawPointer(m + start)
                let bottom = UnsafeMutableRawPointer(r + start + half)
                let bottomI = UnsafeMutableRawPointer(m + start + half)
                let wrBase = UnsafeRawPointer(twr.baseAddress! + offset)
                let wiBase = UnsafeRawPointer(twi.baseAddress! + offset)
                var k = 0
                while k < half {
                  let byte = k &* 8
                  let wr = wrBase.loadUnaligned(fromByteOffset: byte, as: SIMD2<Double>.self)
                  let wi = wiBase.loadUnaligned(fromByteOffset: byte, as: SIMD2<Double>.self)
                  let br = bottom.loadUnaligned(fromByteOffset: byte, as: SIMD2<Double>.self)
                  let bi = bottomI.loadUnaligned(fromByteOffset: byte, as: SIMD2<Double>.self)
                  let ar = top.loadUnaligned(fromByteOffset: byte, as: SIMD2<Double>.self)
                  let ai = topI.loadUnaligned(fromByteOffset: byte, as: SIMD2<Double>.self)
                  let tr = br * wr - bi * wi
                  let ti = br * wi + bi * wr
                  bottom.storeBytes(of: ar - tr, toByteOffset: byte, as: SIMD2<Double>.self)
                  bottomI.storeBytes(of: ai - ti, toByteOffset: byte, as: SIMD2<Double>.self)
                  top.storeBytes(of: ar + tr, toByteOffset: byte, as: SIMD2<Double>.self)
                  topI.storeBytes(of: ai + ti, toByteOffset: byte, as: SIMD2<Double>.self)
                  k &+= 2
                }
                start += span
              }
              span *= 2
            }
          }
        }
      }
    }
  }
}

/// Step 2 of YIN, computed through the autocorrelation:
/// `d[τ] = E₀ + E(τ) − 2·r(τ)`, where `E₀` and `E(τ)` are the energies of
/// `x[0..<W]` and `x[τ..<τ+W]` (from prefix sums) and
/// `r(τ) = Σ_{j<W} x[j]·x[j+τ]` comes from one forward and one inverse FFT.
/// This gives the same values as the direct sum (in Double, so more
/// precisely) for about a tenth of the work. Holds its buffers, so the
/// detector allocates nothing per hop.
/// How the detector computes YIN's difference function. Both give the same
/// values; they differ in speed. `fft` is the default.
public enum DifferenceMethod: String, Sendable, Equatable, CaseIterable {
  /// Through the autocorrelation, with an FFT: about a tenth of the work.
  case fft
  /// The direct sum, with `SIMD8` loops: simpler, and exact in Float.
  case direct
}

struct DifferenceFunction: Sendable {
  let count: Int
  let maxLag: Int
  let method: DifferenceMethod
  private let fft: FFT
  private var re: [Double]
  private var im: [Double]
  private var prefix: [Double]

  /// For inputs of `count` samples: a window of `count − maxLag`, then
  /// `maxLag` more.
  init(count: Int, maxLag: Int, method: DifferenceMethod = .fft) {
    precondition(count - maxLag > 0 && maxLag >= 0, "difference needs window + maxLag samples")
    self.count = count
    self.maxLag = maxLag
    self.method = method
    // No circular wrap-around: every index j + τ used is below `count`.
    var n = 2
    while n < count { n *= 2 }
    fft = FFT(size: n)
    re = [Double](repeating: 0, count: n)
    im = re
    prefix = [Double](repeating: 0, count: count + 1)
  }

  /// `d[τ]` for τ in `0...maxLag`; `d[0] = 0`.
  mutating func compute(_ x: [Float]) -> [Float] {
    precondition(x.count == count)
    if method == .direct { return directDifference(x, maxLag: maxLag) }
    let n = fft.size
    let w = count - maxLag

    // Pack the window (zero-padded) as the real part and the whole input
    // as the imaginary part, so one forward FFT gives both spectra.
    re.withUnsafeMutableBufferPointer { r in
      im.withUnsafeMutableBufferPointer { m in
        x.withUnsafeBufferPointer { xs in
          for j in 0..<w { r[j] = Double(xs[j]) }
          for j in w..<n { r[j] = 0 }
          for j in 0..<count { m[j] = Double(xs[j]) }
          for j in count..<n { m[j] = 0 }
        }
      }
    }
    fft.transform(re: &re, im: &im, inverse: false)

    // Separate A (window) and B (input), and form conj(A)·B in place.
    // Pairs (k, N−k) are handled together, since each needs the other.
    re.withUnsafeMutableBufferPointer { r in
      im.withUnsafeMutableBufferPointer { m in
        for k in 0...(n / 2) {
          let j = (n - k) & (n - 1)
          let zr = r[k]
          let zi = m[k]
          let mr = r[j]
          let mi = m[j]
          // A_k = (Z_k + conj Z_j)/2, B_k = (Z_k − conj Z_j)/2i.
          let ar = (zr + mr) * 0.5
          let ai = (zi - mi) * 0.5
          let br = (zi + mi) * 0.5
          let bi = (mr - zr) * 0.5
          let pr = ar * br + ai * bi
          let pi = ar * bi - ai * br
          r[k] = pr
          m[k] = pi
          // A_j = conj A_k and B_j = conj B_k, so the product is conjugated.
          r[j] = pr
          m[j] = -pi
        }
      }
    }
    fft.transform(re: &re, im: &im, inverse: true)

    var d = [Float](repeating: 0, count: maxLag + 1)
    prefix.withUnsafeMutableBufferPointer { pre in
      re.withUnsafeBufferPointer { r in
        x.withUnsafeBufferPointer { xs in
          d.withUnsafeMutableBufferPointer { ds in
            pre[0] = 0
            for j in 0..<count {
              let v = Double(xs[j])
              pre[j + 1] = pre[j] + v * v
            }
            let e0 = pre[w]
            // Where the direct sum is exactly 0 (silent stretches, such as a
            // pluck only just entering the input), the FFT leaves rounding
            // noise around 1e-16 of the energy. Normalising that noise in
            // step 3 can make a false dip, so values this far below the
            // input's energy count as 0.
            let noiseFloor = 1e-9 * pre[count]
            let scale = 1 / Double(n)
            if maxLag >= 1 {
              for tau in 1...maxLag {
                let value = e0 + (pre[tau + w] - pre[tau]) - 2 * r[tau] * scale
                ds[tau] = value > noiseFloor ? Float(value) : 0
              }
            }
          }
        }
      }
    }
    return d
  }
}
