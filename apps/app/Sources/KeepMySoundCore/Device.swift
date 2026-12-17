import Foundation

/// The three defaults macOS keeps: where sound plays, where it is recorded, and where alert sounds play.
public enum Side: String, CaseIterable, Codable, Sendable {
  case output, input, alert
}

/// How a device reaches the Mac. Only the classes that change a rule are told apart.
public enum Transport: String, Codable, Sendable {
  case builtIn, usb, bluetooth, display, continuity, virtual, other
}

/// One audio device as Core Audio lists it. Core Audio's own object id changes after a restart of the
/// audio service, so only `uid` names a device across time, and the app never keeps the id.
public struct Device: Hashable, Sendable {
  public let uid: String
  public let name: String
  public let transport: Transport
  public let hasOutput: Bool
  public let hasInput: Bool

  public init(uid: String, name: String, transport: Transport, hasOutput: Bool, hasInput: Bool) {
    self.uid = uid
    self.name = name
    self.transport = transport
    self.hasOutput = hasOutput
    self.hasInput = hasInput
  }

  public func serves(_ side: Side) -> Bool {
    switch side {
    case .input: hasInput
    case .output, .alert: hasOutput
    }
  }
}

/// Every device that is connected now, in Core Audio's order, and the uid each default points at.
public struct Snapshot: Sendable {
  public var devices: [Device]
  public var defaults: [Side: String]

  public init(devices: [Device], defaults: [Side: String]) {
    self.devices = devices
    self.defaults = defaults
  }
}
