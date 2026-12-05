// The only file in TunerCore that imports anything: the platform C math
// library, for log2, exp2, log10, cos and sin, which Swift's standard
// library lacks.
#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#else
  #error("TunerCore needs Darwin or Glibc for its math functions.")
#endif

/// Base-2 logarithm. Calls the C library by its full name, so it can never
/// call itself by accident.
@inline(__always)
func log2d(_ x: Double) -> Double {
  #if canImport(Darwin)
    Darwin.log2(x)
  #else
    Glibc.log2(x)
  #endif
}

/// 2 raised to the power `x`.
@inline(__always)
func exp2d(_ x: Double) -> Double {
  #if canImport(Darwin)
    Darwin.exp2(x)
  #else
    Glibc.exp2(x)
  #endif
}

/// Cosine, for the FFT's twiddle factors.
@inline(__always)
func cosd(_ x: Double) -> Double {
  #if canImport(Darwin)
    Darwin.cos(x)
  #else
    Glibc.cos(x)
  #endif
}

/// Sine, for the FFT's twiddle factors.
@inline(__always)
func sind(_ x: Double) -> Double {
  #if canImport(Darwin)
    Darwin.sin(x)
  #else
    Glibc.sin(x)
  #endif
}

/// Base-10 logarithm, used for dBFS.
@inline(__always)
func log10d(_ x: Double) -> Double {
  #if canImport(Darwin)
    Darwin.log10(x)
  #else
    Glibc.log10(x)
  #endif
}

/// The interval from `ref` to `hz`, in cents: `1200 × log2(hz / ref)`.
/// Positive when `hz` is above `ref`.
public func cents(_ hz: Double, relativeTo ref: Double) -> Double {
  1200 * log2d(hz / ref)
}

/// The frequency `offsetCents` away from `ref`: `ref × 2^(offsetCents / 1200)`.
public func frequency(from ref: Double, offsetCents: Double) -> Double {
  ref * exp2d(offsetCents / 1200)
}
