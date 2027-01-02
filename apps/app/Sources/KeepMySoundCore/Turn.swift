import Foundation

/// Who wants a look at the audio system: Core Audio reported a change, or the person changed a setting,
/// lifted a hold or pressed Apply Now.
public enum Ask: Equatable, Sendable {
  case audio, person
}

/// Whether the app may look now or is still writing defaults, and what it owes once the writes end.
/// A look during a write would read a default halfway through a switch, so it waits for the last write.
public struct Turn: Sendable {
  private struct Writes {
    var left: Set<Side> = []
    var failed: Set<Side> = []
    /// The audio system as it should be when every write lands.
    var expected: Snapshot
    var waiting: Ask?

    /// Something other than a failed side differs from what the writes should have left behind.
    func missedChange(in now: Snapshot) -> Bool {
      Set(now.devices.map(\.uid)) != Set(expected.devices.map(\.uid))
        || Side.allCases.contains { !failed.contains($0) && now.defaults[$0] != expected.defaults[$0] }
    }
  }

  /// Nil while nothing is being written.
  private var writes: Writes?

  public init() {}

  /// True when the look may run now. During a write the ask is kept for `finish`.
  public mutating func ask(_ ask: Ask) -> Bool {
    guard writes != nil else { return true }
    if writes?.waiting != .person { writes?.waiting = ask }
    return false
  }

  /// A look at `snapshot` decided to move this side to this device.
  public mutating func begin(_ side: Side, _ device: Device, from snapshot: Snapshot) {
    var open = writes ?? Writes(expected: snapshot)
    open.left.insert(side)
    open.expected.defaults[side] = device.uid
    writes = open
  }

  /// A write ended. True when the app must look again now: every write has ended and an ask waited. After a
  /// failed write, an ask from Core Audio counts only when `now` shows a change, since the failed write itself
  /// makes Core Audio call. Otherwise a device that refuses the default would be asked again forever.
  public mutating func finish(_ side: Side, landed: Bool, now: () -> Snapshot) -> Bool {
    guard var open = writes else { return false }
    open.left.remove(side)
    if !landed { open.failed.insert(side) }
    guard open.left.isEmpty else {
      writes = open
      return false
    }
    writes = nil
    switch open.waiting {
    case nil: return false
    case .person: return true
    case .audio: return open.failed.isEmpty || open.missedChange(in: now())
    }
  }
}
