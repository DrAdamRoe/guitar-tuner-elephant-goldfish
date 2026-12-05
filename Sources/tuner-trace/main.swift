// tuner-trace: replays a WAV through the detector and state logic, or
// measures harmonic levels (design doc, entry 25).
import Foundation
import TunerCore
import TunerTestSupport

func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data("tuner-trace: \(message)\n".utf8))
  exit(1)
}

let usage = """
  usage:
    tuner-trace <file.wav> [--chunk N]
    tuner-trace --level <Hz> <file.wav>
    tuner-trace --bench
  """

func load(_ path: String) -> (samples: [Float], sampleRate: Double) {
  do {
    return try readWAV(url: URL(fileURLWithPath: path))
  } catch {
    fail("cannot read \(path): \(error)")
  }
}

func fmt(_ x: Double, _ digits: Int = 2) -> String { String(format: "%.\(digits)f", x) }

/// One tab-separated line per reading, then the final display.
func trace(path: String, chunk: Int) {
  let (samples, sampleRate) = load(path)
  var runner = PipelineRunner(sampleRate: sampleRate)
  print("time\thz\tcents\tstring\tconfidence\tphase\tpluckID\tlag\tk\trmsDBFS")
  var start = 0
  while start < samples.count {
    let end = min(start + chunk, samples.count)
    if let r = runner.feed(Array(samples[start..<end])) {
      var hz = "-"
      var centsText = "-"
      var name = "-"
      if let f = r.hz, let match = matchString(hz: f, limit: .infinity) {
        hz = fmt(f, 3)
        centsText = fmt(match.cents)
        name = match.string.name
      }
      let phase = r.phase == .settled ? "settled" : "rough"
      let fields = [
        fmt(Double(end) / sampleRate, 3), hz, centsText, name, fmt(r.confidence, 3), phase,
        String(r.pluckID), String(r.debug.lag), String(r.debug.subharmonicK),
        fmt(r.debug.rmsDBFS, 1),
      ]
      print(fields.joined(separator: "\t"))
    }
    start = end
  }
  print("final display: \(runner.state.display)")
}

/// The amplitude in dB of the component at `hz`, from a Hann-windowed
/// single-frequency DFT over the whole signal.
func levelDB(_ x: [Float], hz: Double, sampleRate: Double) -> Double {
  let n = x.count
  guard n > 1 else { return -200 }
  let step = 2 * Double.pi * hz / sampleRate
  // Rotate a phasor instead of calling sin and cos per sample; renormalise
  // now and then so rounding doesn't change its length.
  var c = 1.0
  var s = 0.0
  let dc = cos(step)
  let ds = sin(step)
  var re = 0.0
  var im = 0.0
  var windowSum = 0.0
  for i in 0..<n {
    let w = 0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(n - 1))
    let v = Double(x[i]) * w
    re += v * c
    im -= v * s
    windowSum += w
    (c, s) = (c * dc - s * ds, s * dc + c * ds)
    if i % 4096 == 0 {
      let len = (c * c + s * s).squareRoot()
      c /= len
      s /= len
    }
  }
  let amplitude = 2 * (re * re + im * im).squareRoot() / windowSum
  return 20 * log10(max(amplitude, 1e-10))
}

/// G2's playback check: is any of the first three harmonics of `hz` at
/// least 20 dB above the noise floor near them?
func level(hz: Double, path: String) {
  let (samples, sampleRate) = load(path)
  let harmonics = (1...3).map { Double($0) * hz }
  let levels = harmonics.map { levelDB(samples, hz: $0, sampleRate: sampleRate) }
  let noiseFrequencies = stride(from: hz + 15, through: hz + 105, by: 10).filter { f in
    harmonics.allSatisfy { abs(f - $0) > 5 }
  }
  guard !noiseFrequencies.isEmpty else { fail("no noise frequencies left for \(hz) Hz") }
  let noise = noiseFrequencies.map { levelDB(samples, hz: $0, sampleRate: sampleRate) }.sorted()
  let mid = noise.count / 2
  let floor = noise.count % 2 == 1 ? noise[mid] : (noise[mid - 1] + noise[mid]) / 2
  print("noise floor: \(fmt(floor, 1)) dB (median of \(noise.count) frequencies)")
  for (index, (f, l)) in zip(harmonics, levels).enumerated() {
    print(
      "harmonic \(index + 1) (\(fmt(f, 1)) Hz): \(fmt(l, 1)) dB, \(fmt(l - floor, 1)) dB above floor"
    )
  }
  let best = levels.max()! - floor
  print(
    best >= 20
      ? "PASS: at least one harmonic is 20 dB above the floor"
      : "NOT TESTED: no harmonic is 20 dB above the floor")
}

/// Times the detector with each difference method on 10 s of a
/// `phoneLike` low E, 5 runs each, and prints the median and fastest run.
func bench() {
  var p = Pluck.phoneLike(f0: Tuning.standard[0].hz)
  p.duration = 10
  let audio = render(p)
  let chunks = stride(from: 0, to: audio.count, by: 1024).map {
    Array(audio[$0..<min(audio.count, $0 + 1024)])
  }
  print("10 s of audio at 48 kHz, 1024-sample chunks, 5 runs per method")
  for method in DifferenceMethod.allCases {
    var times: [Double] = []
    for _ in 0..<5 {
      var detector = Detector(sampleRate: 48_000, differenceMethod: method)
      let elapsed = ContinuousClock().measure {
        for chunk in chunks { _ = detector.process(chunk: chunk) }
      }
      times.append(
        Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18)
    }
    times.sort()
    print(
      "\(method.rawValue):\tmedian \(fmt(times[2], 3)) s (\(fmt(times[2] * 10, 1)) % of real time), fastest \(fmt(times[0], 3)) s"
    )
  }
}

let args = Array(CommandLine.arguments.dropFirst())
if args == ["--bench"] {
  bench()
} else if args.first == "--level" {
  guard args.count == 3, let hz = Double(args[1]), hz > 0 else { fail(usage) }
  level(hz: hz, path: args[2])
} else if let path = args.first, !path.hasPrefix("-") {
  var chunk = 1024
  if args.count == 3, args[1] == "--chunk", let n = Int(args[2]), n > 0 {
    chunk = n
  } else if args.count != 1 {
    fail(usage)
  }
  trace(path: path, chunk: chunk)
} else {
  fail(usage)
}
