import Foundation

/// How the app reads and writes a default. The app's Core Audio code fills it in, off the main thread; tests use fakes.
/// `write` returns false when it did not write: the device's uid no longer matches, or Core Audio refused.
public struct DefaultsIO: Sendable {
  public var write: @Sendable (Side, Device) async -> Bool
  public var read: @Sendable (Side) async -> String?

  public init(write: @escaping @Sendable (Side, Device) async -> Bool, read: @escaping @Sendable (Side) async -> String?) {
    self.write = write
    self.read = read
  }
}

public enum Retry {
  public static let delay = Duration.milliseconds(500)
}

/// Writes one default and reads it back. When the read does not show the device, it waits about half a second,
/// which a Bluetooth device may need to come up, and writes once more. Returns the uid the default has at the end.
public func switchCarefully(
  _ side: Side, to device: Device, using io: DefaultsIO, pause: @Sendable (Duration) async -> Void
) async -> String? {
  for attempt in 0..<2 {
    if attempt > 0 { await pause(Retry.delay) }
    if await io.write(side, device), await io.read(side) == device.uid { return device.uid }
  }
  return await io.read(side)
}
