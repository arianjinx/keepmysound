import Foundation

/// One line of a ranked list.
public enum Rank: Codable, Hashable, Sendable {
  /// A device the person picked. `uid` is nil until the device is first seen, as in the lists the app starts with.
  case device(uid: String?, name: String)
  /// Every connected device the list does not name, except HDMI and DisplayPort outputs.
  case others
  /// An iPhone or iPad offering its camera and mic through Continuity.
  case continuity
}

/// A list of devices, best first, for one side.
public struct Ranking: Codable, Hashable, Sendable {
  public var items: [Rank]

  public init(_ items: [Rank]) { self.items = items }

  /// The line a device sits on, or nil when the list never lets it win. A device that holds a line by uid
  /// matches only through that uid. A line whose uid is not connected matches by name, so a device that
  /// comes back under a new uid keeps its place.
  public func line(of device: Device, among present: [Device]) -> Int? {
    if let specific = items.indices.first(where: { matches(items[$0], device, present) }) { return specific }
    guard device.transport != .display else { return nil }
    return items.firstIndex(of: .others)
  }

  private func matches(_ rank: Rank, _ device: Device, _ present: [Device]) -> Bool {
    switch rank {
    case .device(let uid, let name):
      if let uid, present.contains(where: { $0.uid == uid }) { return device.uid == uid }
      return Self.sameName(device.name, name)
    case .continuity: return device.transport == .continuity
    case .others: return false
    }
  }

  /// Names match without case, accents or extra spaces, and a listed name also matches a longer device name
  /// that continues after a space, such as "ROBOT RB220" and "ROBOT RB220 (Bluetooth)".
  public static func sameName(_ device: String, _ listed: String) -> Bool {
    let a = fold(device)
    let b = fold(listed)
    guard !b.isEmpty else { return false }
    return a == b || a.hasPrefix(b + " ")
  }

  private static func fold(_ name: String) -> String {
    name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
      .split(whereSeparator: \.isWhitespace).joined(separator: " ")
  }

  /// The list with every named device that is connected under a new uid pointed at that uid, so the next
  /// match runs on the uid. A name that two connected devices share is left alone.
  public func learning(_ present: [Device]) -> Ranking {
    var claimed = Set(items.compactMap { rank -> String? in
      if case .device(let uid?, _) = rank, present.contains(where: { $0.uid == uid }) { return uid }
      return nil
    })
    var learned = self
    for (index, rank) in items.enumerated() {
      guard case .device(let uid, let name) = rank else { continue }
      if let uid, present.contains(where: { $0.uid == uid }) { continue }
      let found = present.filter { Self.sameName($0.name, name) && !claimed.contains($0.uid) }
      guard found.count == 1, let device = found.first else { continue }
      claimed.insert(device.uid)
      learned.items[index] = .device(uid: device.uid, name: device.name)
    }
    return learned
  }

  public mutating func move(_ index: Int, by offset: Int) {
    let target = index + offset
    guard items.indices.contains(index), items.indices.contains(target) else { return }
    items.swapAt(index, target)
  }

  public mutating func remove(at index: Int) {
    guard items.indices.contains(index) else { return }
    items.remove(at: index)
  }

  /// Adds a line unless the list has it: a device goes just before the "any other device" line, or last when
  /// the list has none, and the two catch-all lines go last.
  public mutating func add(_ rank: Rank) {
    guard !items.contains(rank) else { return }
    guard case .device = rank else {
      items.append(rank)
      return
    }
    items.insert(rank, at: items.firstIndex(of: .others) ?? items.endIndex)
  }

  public mutating func add(_ device: Device) {
    let listed = items.contains { if case .device(let uid, _) = $0 { uid == device.uid } else { false } }
    guard !listed else { return }
    add(.device(uid: device.uid, name: device.name))
  }
}

public enum Decision: Equatable, Sendable {
  case keep
  case switchTo(Device)
}

/// What one side's default should be. The connected device on the best line wins. When the current default
/// already sits on that line it stays, so macOS's own pick is never fought without a better device to go to.
/// With no connected device on any line the default is left alone. Ties go to the built-in device, then to
/// Core Audio's order.
public func decide(_ ranking: Ranking, side: Side, devices: [Device], current: String?) -> Decision {
  let present = devices.filter { $0.serves(side) }
  let lines = present.map { ranking.line(of: $0, among: present) }
  guard let best = lines.compactMap({ $0 }).min() else { return .keep }
  let winners = zip(present, lines).filter { $0.1 == best }.map(\.0)
  if let current, winners.contains(where: { $0.uid == current }) { return .keep }
  guard let pick = winners.first(where: { $0.transport == .builtIn }) ?? winners.first else { return .keep }
  return .switchTo(pick)
}

extension Rank {
  /// The uid a device line names, or nil for the catch-all lines and a device not yet seen.
  public var uid: String? {
    if case .device(let uid, _) = self { uid } else { nil }
  }

  public var isDevice: Bool {
    if case .device = self { true } else { false }
  }
}
