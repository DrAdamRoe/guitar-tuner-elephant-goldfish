import Foundation
import TunerCore

/// A point of a piecewise-linear pitch offset, for peg turns.
public struct RampPoint: Codable, Sendable, Equatable {
  /// Time from the start of the pluck, in seconds.
  public var t: Double
  /// Pitch offset in cents at that time.
  public var cents: Double

  public init(t: Double, cents: Double) {
    self.t = t
    self.cents = cents
  }
}

/// A noise burst at the start of a pluck, like the pick hitting the string.
public struct Transient: Codable, Sendable, Equatable {
  public var ms: Double
  /// Level relative to the note, in dB.
  public var levelDB: Double

  public init(ms: Double, levelDB: Double) {
    self.ms = ms
    self.levelDB = levelDB
  }
}

/// Another string ringing quietly along with the plucked one.
public struct BackgroundString: Codable, Sendable, Equatable {
  public var f0: Double
  /// Level relative to the plucked note, in dB.
  public var levelDB: Double

  public init(f0: Double, levelDB: Double) {
    self.f0 = f0
    self.levelDB = levelDB
  }
}

/// A synthetic plucked string.
public struct Pluck: Codable, Sendable, Equatable {
  /// Fundamental frequency (before glide and ramp), in Hz.
  public var f0: Double
  public var sampleRate: Double = 48_000
  /// Length in seconds.
  public var duration: Double = 2.5
  /// RMS level at the start of the note, in dBFS.
  public var levelDBFS: Double = -20
  /// Level in dB of each harmonic relative to the loudest; index 0 is the
  /// fundamental; `nil` leaves a harmonic out.
  public var harmonics: [Double?] = [0, 0, 0, -20, -20, -20, -20, -20]
  /// Inharmonicity: partial n sits at `n · f0 · √(1 + B·n²)`.
  public var inharmonicityB: Double = 0
  /// Amplitude time constant of the exponential decay, in seconds.
  public var decaySeconds: Double = 2
  /// The pitch starts this many cents away and decays exponentially to 0.
  public var attackGlideCents: Double = 0
  /// Time constant of the glide, in seconds.
  public var attackGlideSeconds: Double = 0.1
  /// A piecewise-linear pitch offset added on top (empty: none).
  public var pitchRamp: [RampPoint] = []
  public var transient: Transient? = nil
  /// Steady white noise, in dBFS RMS (`nil`: none).
  public var noiseDBFS: Double? = nil
  public var background: [BackgroundString] = []
  /// Seeds harmonic phases and noise.
  public var seed: UInt64 = 1

  public init(f0: Double) { self.f0 = f0 }

  /// A plucked string as the phone's microphone hears it: a fundamental
  /// 15 dB below harmonics 2 and 3, slightly sharp overtones, a 5 ms pick
  /// transient, and a 5-cent attack glide.
  public static func phoneLike(f0: Double) -> Pluck {
    var p = Pluck(f0: f0)
    p.harmonics = [-15, 0, 0, -20, -20, -20, -20, -20]
    p.inharmonicityB = 5e-5
    p.decaySeconds = 2
    p.transient = Transient(ms: 5, levelDB: -6)
    p.attackGlideCents = 5
    p.attackGlideSeconds = 0.1
    p.noiseDBFS = -70
    return p
  }

  /// `phoneLike` with no inharmonicity and no glide: its pitch is exactly
  /// `f0`, for accuracy checks.
  public static func clean(f0: Double) -> Pluck {
    var p = phoneLike(f0: f0)
    p.inharmonicityB = 0
    p.attackGlideCents = 0
    return p
  }

  /// The pitch offset in cents at time `t`.
  func offsetCents(at t: Double) -> Double {
    var c = 0.0
    if attackGlideCents != 0 {
      c += attackGlideCents * Foundation.exp(-t / attackGlideSeconds)
    }
    if let first = pitchRamp.first {
      if t <= first.t {
        c += first.cents
      } else if let last = pitchRamp.last, t >= last.t {
        c += last.cents
      } else {
        for (a, b) in zip(pitchRamp, pitchRamp.dropFirst()) where t >= a.t && t <= b.t {
          let f = b.t > a.t ? (t - a.t) / (b.t - a.t) : 0
          c += a.cents + f * (b.cents - a.cents)
          break
        }
      }
    }
    return c
  }
}

/// Renders a pluck to samples.
public func render(_ pluck: Pluck) -> [Float] {
  let sr = pluck.sampleRate
  let n = Int((pluck.duration * sr).rounded())
  var rng = SplitMix64(seed: pluck.seed)
  var out = [Double](repeating: 0, count: n)

  let amplitudes = pluck.harmonics.map { $0.map { Foundation.pow(10, $0 / 20) } ?? 0 }
  // Scale so the RMS at the start is `levelDBFS`.
  let power = amplitudes.reduce(0) { $0 + $1 * $1 / 2 }
  let gain = power > 0 ? Foundation.pow(10, pluck.levelDBFS / 20) / power.squareRoot() : 0

  // The pitch factor of the main tone at each sample (glide and ramp).
  let hasGlide = pluck.attackGlideCents != 0 || !pluck.pitchRamp.isEmpty
  let glideFactor: [Double] =
    hasGlide
    ? (0..<n).map { Foundation.pow(2, pluck.offsetCents(at: Double($0) / sr) / 1200) }
    : []

  func addTone(f0: Double, relativeDB: Double, glide: Bool) {
    let g = gain * Foundation.pow(10, relativeDB / 20)
    for (index, a) in amplitudes.enumerated() where a > 0 {
      let h = Double(index + 1)
      let partial = h * f0 * (1 + pluck.inharmonicityB * h * h).squareRoot()
      if partial >= sr / 2 { continue }
      var phase = Double.random(in: 0..<(2 * .pi), using: &rng)
      let amp = g * a
      let step = 2 * .pi * partial / sr
      let useGlide = glide && hasGlide
      for i in 0..<n {
        out[i] += amp * Foundation.sin(phase)
        phase += useGlide ? step * glideFactor[i] : step
        if phase > 2 * .pi { phase -= 2 * .pi }
      }
    }
  }

  addTone(f0: pluck.f0, relativeDB: 0, glide: true)
  for b in pluck.background {
    addTone(f0: b.f0, relativeDB: b.levelDB, glide: false)
  }

  // Exponential decay, with a 1 ms rise so the start is not a click.
  let rise = max(1, Int(0.001 * sr))
  for i in 0..<n {
    let t = Double(i) / sr
    out[i] *= Foundation.exp(-t / pluck.decaySeconds) * min(1, Double(i + 1) / Double(rise))
  }

  if let transient = pluck.transient {
    let level = Foundation.pow(10, (pluck.levelDBFS + transient.levelDB) / 20)
    let length = min(n, Int(transient.ms / 1000 * sr))
    for i in 0..<length {
      out[i] += level * uniformNoise(&rng) * 3.0.squareRoot()
    }
  }
  if let noise = pluck.noiseDBFS {
    let level = Foundation.pow(10, noise / 20) * 3.0.squareRoot()
    for i in 0..<n { out[i] += level * uniformNoise(&rng) }
  }
  return out.map { Float($0) }
}

/// A pure sine at `f0` with RMS `levelDBFS`.
public func sine(
  f0: Double, sampleRate: Double = 48_000, duration: Double, levelDBFS: Double = -20
) -> [Float] {
  let amp = Foundation.pow(10, levelDBFS / 20) * 2.0.squareRoot()
  let n = Int((duration * sampleRate).rounded())
  return (0..<n).map { i in
    Float(amp * Foundation.sin(2 * .pi * f0 * Double(i) / sampleRate))
  }
}

/// Peg-turning noise: short band-limited clicks with no pitch, about 20 per
/// second, at `levelDB` dBFS peak RMS.
public func pegNoise(
  duration: Double, levelDB: Double, seed: UInt64, sampleRate: Double = 48_000
) -> [Float] {
  var rng = SplitMix64(seed: seed)
  let n = Int((duration * sampleRate).rounded())
  var out = [Float](repeating: 0, count: n)
  let clickLength = Int(0.002 * sampleRate)
  let amp = Foundation.pow(10, levelDB / 20) * 3.0.squareRoot()
  var i = Int(Double.random(in: 0..<0.05, using: &rng) * sampleRate)
  while i < n {
    var previous = 0.0
    for j in 0..<clickLength where i + j < n {
      // A crude low-pass: average with the previous sample.
      let x = uniformNoise(&rng)
      out[i + j] += Float(amp * (x + previous) / 2)
      previous = x
    }
    i += Int(Double.random(in: 0.03..<0.07, using: &rng) * sampleRate)
  }
  return out
}

/// Silence of `seconds` at `sampleRate`.
public func silence(seconds: Double, sampleRate: Double = 48_000) -> [Float] {
  [Float](repeating: 0, count: Int((seconds * sampleRate).rounded()))
}

/// Uniform noise in −1..<1.
private func uniformNoise(_ rng: inout SplitMix64) -> Double {
  Double.random(in: -1..<1, using: &rng)
}
