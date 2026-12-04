import Foundation
import Testing
import TunerTestSupport

@Suite struct WAVTests {
  let samples: [Float] = [0, 0.5, -0.5, 0.25, -1, 0.999]

  @Test func float32RoundTripIsExact() throws {
    let data = wavData(samples: samples, sampleRate: 48_000, format: .float32)
    let (back, rate) = try readWAV(data: data)
    #expect(rate == 48_000)
    #expect(back == samples)
  }

  @Test func pcm16RoundTripIsWithinOneStep() throws {
    let data = wavData(samples: samples, sampleRate: 44_100, format: .pcm16)
    let (back, rate) = try readWAV(data: data)
    #expect(rate == 44_100)
    #expect(back.count == samples.count)
    for (a, b) in zip(back, samples) { #expect(abs(a - b) <= 1.0 / 32_768) }
  }

  @Test func fileRoundTrip() throws {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("wavtest-\(UInt64.random(in: 0...UInt64.max)).wav")
    defer { try? FileManager.default.removeItem(at: url) }
    try writeWAV(url: url, samples: samples, sampleRate: 48_000)
    #expect(try readWAV(url: url).samples == samples)
  }

  @Test func skipsUnknownChunksAndTakesChannelZero() throws {
    // A stereo PCM16 file with a "LIST" chunk (odd length, padded) before
    // the data.
    var b = [UInt8]()
    func s(_ x: String) { b += Array(x.utf8) }
    func u16(_ v: UInt16) { b += [UInt8(v & 0xFF), UInt8(v >> 8)] }
    func u32(_ v: UInt32) { for i in 0..<4 { b.append(UInt8((v >> UInt32(8 * i)) & 0xFF)) } }
    s("RIFF")
    u32(0)
    s("WAVE")
    s("fmt ")
    u32(16)
    u16(1)
    u16(2)
    u32(8000)
    u32(32000)
    u16(4)
    u16(16)
    s("LIST")
    u32(3)
    b += [1, 2, 3, 0]
    s("data")
    u32(8)
    u16(UInt16(bitPattern: 16384))
    u16(UInt16(bitPattern: -1))  // frame 0: L, R
    u16(UInt16(bitPattern: -16384))
    u16(0)  // frame 1
    let (back, rate) = try readWAV(data: Data(b))
    #expect(rate == 8000)
    #expect(back == [0.5, -0.5])
  }

  @Test func rejectsNonWAV() {
    #expect(throws: WAVError.notRIFFWAVE) { try readWAV(data: Data("hello world!".utf8)) }
  }
}
