import Foundation

/// Sample format for `writeWAV`.
public enum WAVFormat: Sendable {
  /// 16-bit signed integer PCM.
  case pcm16
  /// 32-bit IEEE float.
  case float32
}

public enum WAVError: Error, Equatable {
  case notRIFFWAVE
  case missingChunk(String)
  case unsupportedFormat(formatTag: UInt16, bitsPerSample: UInt16)
  case truncated
}

/// Reads a RIFF/WAVE file: 16-bit PCM, 32-bit float, or either of those
/// inside WAVE_FORMAT_EXTENSIBLE. Takes channel 0 if there are several.
/// Unknown chunks are skipped.
public func readWAV(url: URL) throws -> (samples: [Float], sampleRate: Double) {
  let data = try Data(contentsOf: url)
  return try readWAV(data: data)
}

/// Same as `readWAV(url:)`, from bytes in memory.
public func readWAV(data: Data) throws -> (samples: [Float], sampleRate: Double) {
  let bytes = [UInt8](data)
  guard bytes.count >= 12, ascii(bytes, 0, 4) == "RIFF", ascii(bytes, 8, 4) == "WAVE"
  else { throw WAVError.notRIFFWAVE }

  var formatTag: UInt16?
  var channels = 0
  var sampleRate = 0.0
  var bitsPerSample: UInt16 = 0
  var dataRange: Range<Int>?

  var offset = 12
  while offset + 8 <= bytes.count {
    let id = ascii(bytes, offset, 4)
    let size = Int(le32(bytes, offset + 4))
    let body = offset + 8
    guard body + size <= bytes.count else {
      // A truncated data chunk at the end: take what is there.
      if id == "data" { dataRange = body..<bytes.count }
      break
    }
    switch id {
    case "fmt ":
      guard size >= 16 else { throw WAVError.truncated }
      var tag = le16(bytes, body)
      channels = Int(le16(bytes, body + 2))
      sampleRate = Double(le32(bytes, body + 4))
      bitsPerSample = le16(bytes, body + 14)
      if tag == 0xFFFE, size >= 40 {
        // WAVE_FORMAT_EXTENSIBLE: the real format is the first two bytes
        // of the sub-format GUID.
        tag = le16(bytes, body + 24)
      }
      formatTag = tag
    case "data":
      dataRange = body..<(body + size)
    default:
      break
    }
    // Chunks are padded to an even length.
    offset = body + size + (size & 1)
  }

  guard let tag = formatTag else { throw WAVError.missingChunk("fmt ") }
  guard let range = dataRange else { throw WAVError.missingChunk("data") }
  guard channels > 0 else { throw WAVError.truncated }

  let bytesPerSample: Int
  switch (tag, bitsPerSample) {
  case (1, 16): bytesPerSample = 2
  case (3, 32): bytesPerSample = 4
  default: throw WAVError.unsupportedFormat(formatTag: tag, bitsPerSample: bitsPerSample)
  }
  let frameBytes = bytesPerSample * channels
  let frames = range.count / frameBytes
  var samples = [Float]()
  samples.reserveCapacity(frames)
  for i in 0..<frames {
    let p = range.lowerBound + i * frameBytes  // channel 0
    if bytesPerSample == 2 {
      samples.append(Float(Int16(bitPattern: le16(bytes, p))) / 32768)
    } else {
      samples.append(Float(bitPattern: le32(bytes, p)))
    }
  }
  return (samples, sampleRate)
}

/// Writes a mono WAV file.
public func writeWAV(
  url: URL, samples: [Float], sampleRate: Double, format: WAVFormat = .float32
) throws {
  try wavData(samples: samples, sampleRate: sampleRate, format: format)
    .write(to: url)
}

/// The bytes of a mono WAV file.
public func wavData(
  samples: [Float], sampleRate: Double, format: WAVFormat = .float32
) -> Data {
  let (tag, bits): (UInt16, UInt16) = format == .pcm16 ? (1, 16) : (3, 32)
  let bytesPerSample = Int(bits / 8)
  let dataSize = samples.count * bytesPerSample
  let rate = UInt32(sampleRate.rounded())

  var out = [UInt8]()
  out.reserveCapacity(44 + dataSize)
  out += Array("RIFF".utf8)
  put32(&out, UInt32(36 + dataSize))
  out += Array("WAVE".utf8)
  out += Array("fmt ".utf8)
  put32(&out, 16)
  put16(&out, tag)
  put16(&out, 1)  // channels
  put32(&out, rate)
  put32(&out, rate * UInt32(bytesPerSample))  // byte rate
  put16(&out, UInt16(bytesPerSample))  // block align
  put16(&out, bits)
  out += Array("data".utf8)
  put32(&out, UInt32(dataSize))
  for s in samples {
    if format == .pcm16 {
      // Same scale as the reader (÷ 32768); +1.0 clips to 32767.
      let scaled = (Double(s) * 32_768).rounded()
      put16(&out, UInt16(bitPattern: Int16(max(-32_768, min(32_767, scaled)))))
    } else {
      put32(&out, s.bitPattern)
    }
  }
  return Data(out)
}

// MARK: Little-endian helpers

private func ascii(_ b: [UInt8], _ at: Int, _ n: Int) -> String {
  String(decoding: b[at..<(at + n)], as: UTF8.self)
}

private func le16(_ b: [UInt8], _ at: Int) -> UInt16 {
  UInt16(b[at]) | UInt16(b[at + 1]) << 8
}

private func le32(_ b: [UInt8], _ at: Int) -> UInt32 {
  UInt32(b[at]) | UInt32(b[at + 1]) << 8 | UInt32(b[at + 2]) << 16
    | UInt32(b[at + 3]) << 24
}

private func put16(_ out: inout [UInt8], _ v: UInt16) {
  out.append(UInt8(v & 0xFF))
  out.append(UInt8(v >> 8))
}

private func put32(_ out: inout [UInt8], _ v: UInt32) {
  for shift in stride(from: 0, to: 32, by: 8) { out.append(UInt8((v >> UInt32(shift)) & 0xFF)) }
}
