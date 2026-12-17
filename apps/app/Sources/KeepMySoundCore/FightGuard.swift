import Foundation

/// Counts how often something takes a side's default back, so two apps never fight over it forever.
/// Three retakes in 30 seconds are allowed; the next takeover pauses the side instead of a fourth retake.
public struct FightGuard: Equatable, Sendable {
  public static let limit = 3
  public static let window = 30.0

  public enum Verdict: Equatable, Sendable {
    case retake
    case pause
  }

  private var retakes: [Side: [Double]] = [:]

  public init() {}

  /// Call once per takeover, with a clock that only moves forward, in seconds.
  public mutating func record(_ side: Side, at now: Double) -> Verdict {
    let recent = (retakes[side] ?? []).filter { now - $0 < Self.window }
    guard recent.count < Self.limit else {
      retakes[side] = nil
      return .pause
    }
    retakes[side] = recent + [now]
    return .retake
  }

  public mutating func forget(_ side: Side) { retakes[side] = nil }
}
