/// A fixed-capacity buffer of the most recent samples. Appending past the
/// capacity overwrites the oldest samples.
public struct RingBuffer: Sendable {
  public let capacity: Int
  private var storage: [Float]
  /// Index where the next sample is written.
  private var head = 0
  /// Number of valid samples, never more than `capacity`.
  public private(set) var count = 0

  public init(capacity: Int) {
    precondition(capacity > 0, "RingBuffer capacity must be positive")
    self.capacity = capacity
    self.storage = [Float](repeating: 0, count: capacity)
  }

  public var isFull: Bool { count == capacity }

  public mutating func append(contentsOf samples: [Float]) {
    append(contentsOf: samples[...])
  }

  public mutating func append(contentsOf samples: ArraySlice<Float>) {
    // Only the last `capacity` samples can survive.
    let kept = samples.suffix(capacity)
    for s in kept {
      storage[head] = s
      head += 1
      if head == capacity { head = 0 }
    }
    count = min(capacity, count + kept.count)
  }

  /// Replaces the contents of `into` with the newest `n` samples, oldest
  /// first. Requires `n <= count`.
  public func copyLatest(_ n: Int, into out: inout [Float]) {
    precondition(n >= 0 && n <= count, "copyLatest(\(n)) with only \(count) samples")
    out.removeAll(keepingCapacity: true)
    out.reserveCapacity(n)
    var start = head - n
    if start < 0 { start += capacity }
    let firstPart = min(n, capacity - start)
    out.append(contentsOf: storage[start..<(start + firstPart)])
    if firstPart < n {
      out.append(contentsOf: storage[0..<(n - firstPart)])
    }
  }

  public mutating func removeAll() {
    head = 0
    count = 0
  }
}
