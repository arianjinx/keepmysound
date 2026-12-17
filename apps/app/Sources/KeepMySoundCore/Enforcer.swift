import Foundation

/// Why a side stopped being enforced until the connected devices change or the person says otherwise.
public enum HoldReason: Equatable, Sendable {
  /// The person, or another app, picked a connected device while nothing was plugged in or out.
  case manual
  /// The fight guard saw the default taken back too often.
  case fight
}

/// What the controller must do after a look at the audio system.
public enum Effect: Equatable, Sendable {
  case switchTo(Side, Device)
  /// The fight guard paused this side. Tell the person once, with Undo.
  case paused(Side)
  /// Named devices were seen under new uids; save these lists.
  case learned(Settings)
}

/// All the switching rules in one value type: which device each side should use, when to leave it alone
/// and when to stop. It reads snapshots and a clock and touches nothing, so a test can drive it.
public struct Enforcer: Sendable {
  public private(set) var settings: Settings
  public private(set) var holds: [Side: HoldReason] = [:]
  public var isPaused = false
  /// On only for the bench, which writes a default itself and times how fast it comes back, so a pick is
  /// never held and never counted by the fight guard.
  public var bench = false
  private var devices: Set<String>?
  private var seen: [Side: String] = [:]
  private var fights = FightGuard()
  /// When a device last came or went, and when the output last moved and to which device's name.
  private var deviceChange = -Double.infinity
  private var outputMove: (name: String, at: Double)?

  /// macOS often reports a device coming or going, then moves a default a moment later, and it moves the
  /// input a moment after a hand pick of a headset as output. A default that moves within this many seconds
  /// of its cause is that cause's doing, not a person's pick, whether it arrives in the same look or the next.
  public static let echo = 3.0

  public init(settings: Settings) { self.settings = settings }

  /// Look at the audio system now. Call it after any change, and once at launch.
  public mutating func evaluate(_ snapshot: Snapshot, now: Double) -> [Effect] {
    var effects: [Effect] = []
    let learned = settings.learning(snapshot.devices)
    if learned != settings {
      settings = learned
      effects.append(.learned(learned))
    }
    let present = Set(snapshot.devices.map(\.uid))
    let first = devices == nil
    let changed = present != devices
    devices = present
    if changed { holds.removeAll() }
    if changed, !first { deviceChange = now }
    let caused = now - deviceChange < Self.echo
    var settled = snapshot.defaults[.output]
    if !first, seen[.output] != settled, let moved = snapshot.devices.first(where: { $0.uid == settled }) {
      outputMove = (moved.name, now)
    }
    for side in Side.allCases {
      let current = snapshot.defaults[side]
      let taken = !first && seen[side] != current && snapshot.devices.contains { $0.uid == current }
      let followedOutput = side == .input && taken && outputMove.map { move in
        now - move.at < Self.echo && snapshot.devices.first { $0.uid == current }?.name == move.name
      } == true
      seen[side] = current
      let decision = decision(for: side, snapshot, settled: settled)
      guard !isPaused, holds[side] == nil, case .switchTo(let device) = decision else { continue }
      if taken, !followedOutput, !caused, !bench {
        holds[side] = .manual
        continue
      }
      if taken, !followedOutput, !bench, fights.record(side, at: now) == .pause {
        holds[side] = .fight
        effects.append(.paused(side))
        continue
      }
      seen[side] = device.uid
      if side == .output { settled = device.uid }
      effects.append(.switchTo(side, device))
    }
    return effects
  }

  private func decision(for side: Side, _ snapshot: Snapshot, settled: String?) -> Decision {
    let current = snapshot.defaults[side]
    guard side == .alert, settings.alertFollowsOutput else {
      return decide(settings.ranking(side), side: side, devices: snapshot.devices, current: current)
    }
    let follow = snapshot.devices.first { $0.uid == settled && $0.serves(.alert) }
    guard let follow, follow.uid != current else { return .keep }
    return .switchTo(follow)
  }

  /// Tell the enforcer what a default really is after a write, so a write that did not stick, or a delayed
  /// echo of its own write, is never mistaken for someone else's pick.
  public mutating func noteDefault(_ side: Side, uid: String?) { seen[side] = uid }

  /// Undo: lift the hold on one side, or on every side, and forget its retakes. The next look switches.
  public mutating func resume(_ side: Side? = nil) {
    for each in side.map({ [$0] }) ?? Side.allCases {
      holds[each] = nil
      fights.forget(each)
    }
  }

  /// Saves new lists and lifts every hold, so an edit takes effect at the next look.
  public mutating func update(_ settings: Settings) {
    self.settings = settings
    holds.removeAll()
  }
}
