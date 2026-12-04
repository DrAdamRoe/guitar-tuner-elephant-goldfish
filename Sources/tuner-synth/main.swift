// tuner-synth: writes test-tone and synthetic WAVs (design doc, entry 24).
import Foundation
import TunerCore
import TunerTestSupport

let sampleRate = 48_000.0

func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data("tuner-synth: \(message)\n".utf8))
  exit(1)
}

let usage = """
  usage:
    tuner-synth tones <outdir>
    tuner-synth pluck --f0 <hz> [--fund-db <db>] [--out <file>]
    tuner-synth ui-audio <outdir>
  """

func directory(_ path: String) -> URL {
  let url = URL(fileURLWithPath: path, isDirectory: true)
  do {
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  } catch {
    fail("cannot create \(path): \(error)")
  }
  return url
}

func write(_ samples: [Float], to url: URL, format: WAVFormat) {
  do {
    try writeWAV(url: url, samples: samples, sampleRate: sampleRate, format: format)
  } catch {
    fail("cannot write \(url.path): \(error)")
  }
  print(url.path)
}

/// A `phoneLike` pluck of string `index`, `cents` from its target.
func pluck(
  _ index: Int, cents: Double = 0, duration: Double, configure: (inout Pluck) -> Void = { _ in }
) -> [Float] {
  var p = Pluck.phoneLike(f0: frequency(from: Tuning.standard[index].hz, offsetCents: cents))
  p.sampleRate = sampleRate
  p.duration = duration
  configure(&p)
  return render(p)
}

/// G2's playback tones: a sine and a `phoneLike` pluck per target, 4 s each.
func tones(_ outdir: String) {
  let dir = directory(outdir)
  for (index, string) in Tuning.standard.enumerated() {
    write(
      sine(f0: string.hz, sampleRate: sampleRate, duration: 4),
      to: dir.appendingPathComponent("sine-\(string.name).wav"), format: .float32)
    write(
      pluck(index, duration: 4),
      to: dir.appendingPathComponent("pluck-\(string.name).wav"), format: .float32)
  }
}

/// One custom pluck.
func customPluck(_ args: ArraySlice<String>) {
  var f0: Double?
  var fundDB: Double?
  var out = "pluck.wav"
  var rest = args
  while let flag = rest.popFirst() {
    guard let value = rest.popFirst() else { fail("\(flag) needs a value\n\(usage)") }
    switch flag {
    case "--f0": f0 = Double(value)
    case "--fund-db": fundDB = Double(value)
    case "--out": out = value
    default: fail("unknown option \(flag)\n\(usage)")
    }
    if (flag == "--f0" && f0 == nil) || (flag == "--fund-db" && fundDB == nil) {
      fail("\(flag): not a number: \(value)")
    }
  }
  guard let f0, f0 > 0 else { fail("--f0 <hz> is required\n\(usage)") }
  var p = Pluck.phoneLike(f0: f0)
  p.sampleRate = sampleRate
  if let fundDB { p.harmonics[0] = fundDB }
  write(render(p), to: URL(fileURLWithPath: out), format: .float32)
}

/// The clips for the Mac UI tests and the stream test. Each UI clip starts
/// with 1 s of silence and holds each expected state for at least 2 s.
/// 16-bit PCM, not float32: the same clips as float32 would be about 6 MB,
/// over the 3 MB limit.
func uiAudio(_ outdir: String) {
  let dir = directory(outdir)
  let lead = silence(seconds: 1, sampleRate: sampleRate)
  let clips: [(String, [Float])] = [
    ("silence-2s", silence(seconds: 2, sampleRate: sampleRate)),
    // Each needle shows from about 0.4 s after its pluck to the next pluck.
    ("cuj2-low-e-then-a", lead + pluck(0, duration: 3) + pluck(1, cents: 20, duration: 3)),
    // Auto mode: G 400 cents flat is nearest D3, 100 cents sharp of it.
    ("cuj3-slack-g-auto", lead + pluck(3, cents: -400, duration: 3)),
    // Manual mode on G: 0.5 s at −400, a rise of 50 cents a second for 8 s,
    // then 2 s in tune. "Far below" lasts about 4 s, "tune up" about 3 s.
    (
      "cuj3-slack-g-manual",
      lead
        + pluck(3, cents: -400, duration: 10.5) {
          $0.decaySeconds = 8
          $0.pitchRamp = [RampPoint(t: 0.5, cents: 0), RampPoint(t: 8.5, cents: 400)]
        }
    ),
    ("cuj5-high-e", lead + pluck(5, duration: 3)),
    // Read straight through by the stream test: no leading silence.
    ("stream-test", pluck(1, duration: 2)),
  ]
  for (name, samples) in clips {
    write(samples, to: dir.appendingPathComponent("\(name).wav"), format: .pcm16)
  }
}

let args = CommandLine.arguments.dropFirst()
switch args.first {
case "tones" where args.count == 2: tones(args[args.startIndex + 1])
case "pluck": customPluck(args.dropFirst())
case "ui-audio" where args.count == 2: uiAudio(args[args.startIndex + 1])
default: fail(usage)
}
