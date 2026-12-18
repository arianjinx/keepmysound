import CoreAudio
import Foundation
import KeepMySoundCore

/// Carries Core Audio's change calls from its own thread to the main actor. The callback below cannot
/// capture anything, so it finds this object through the pointer it was registered with.
nonisolated final class Wake: Sendable {
  let changes: AsyncStream<Bool>
  private let sink: AsyncStream<Bool>.Continuation

  init() {
    let stream = AsyncStream.makeStream(of: Bool.self, bufferingPolicy: .bufferingNewest(8))
    changes = stream.stream
    sink = stream.continuation
  }

  /// `restart` is true when the audio service itself restarted.
  func signal(restart: Bool) { sink.yield(restart) }
}

private nonisolated func audioChanged(
  _ object: AudioObjectID, _ count: UInt32, _ addresses: UnsafePointer<AudioObjectPropertyAddress>,
  _ context: UnsafeMutableRawPointer?
) -> OSStatus {
  guard let context else { return noErr }
  let restarted = UnsafeBufferPointer(start: addresses, count: Int(count))
    .contains { $0.mSelector == kAudioHardwarePropertyServiceRestarted }
  Unmanaged<Wake>.fromOpaque(context).takeUnretainedValue().signal(restart: restarted)
  return noErr
}

/// Everything KeepMySound says to Core Audio. It listens on the system object only: the device list, the
/// three defaults and the service restart. No device gets a listener, so playing audio never wakes the app.
nonisolated enum HAL {
  private static let system = AudioObjectID(kAudioObjectSystemObject)

  private static let watched: [AudioObjectPropertySelector] = [
    kAudioHardwarePropertyDevices,
    kAudioHardwarePropertyDefaultOutputDevice,
    kAudioHardwarePropertyDefaultInputDevice,
    kAudioHardwarePropertyDefaultSystemOutputDevice,
    kAudioHardwarePropertyServiceRestarted,
  ]

  private static func property(
    _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
  ) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
  }

  private static func defaultSelector(_ side: Side) -> AudioObjectPropertySelector {
    switch side {
    case .output: kAudioHardwarePropertyDefaultOutputDevice
    case .input: kAudioHardwarePropertyDefaultInputDevice
    case .alert: kAudioHardwarePropertyDefaultSystemOutputDevice
    }
  }

  /// The first Core Audio call starts the audio system in this process, about 60 ms on an M4. Launch makes it
  /// here, off the main thread, while AppKit starts.
  @concurrent static func start() async { _ = read(.output) }

  /// Registers the callback for every watched property. Safe to call again after a service restart.
  static func listen(_ wake: Wake) {
    let context = Unmanaged.passUnretained(wake).toOpaque()
    for selector in watched {
      var address = property(selector)
      AudioObjectRemovePropertyListener(system, &address, audioChanged, context)
      AudioObjectAddPropertyListener(system, &address, audioChanged, context)
    }
  }

  static func snapshot() -> Snapshot {
    var defaults: [Side: String] = [:]
    for side in Side.allCases {
      if let id = defaultID(side), let uid = string(id, kAudioDevicePropertyDeviceUID) { defaults[side] = uid }
    }
    return Snapshot(devices: deviceIDs().compactMap(device), defaults: defaults)
  }

  static func read(_ side: Side) -> String? {
    defaultID(side).flatMap { string($0, kAudioDevicePropertyDeviceUID) }
  }

  /// Sets one default off the main actor.
  @concurrent static func write(_ side: Side, _ device: Device) async -> Bool { set(side, device) }

  /// Sets one default. It looks the device up by uid at the moment of the write and refuses when the id it
  /// finds does not report that uid, so a stale device never gets the default.
  static func set(_ side: Side, _ device: Device) -> Bool {
    guard let id = deviceID(forUID: device.uid), string(id, kAudioDevicePropertyDeviceUID) == device.uid else {
      return false
    }
    var address = property(defaultSelector(side))
    var value = id
    let size = UInt32(MemoryLayout<AudioObjectID>.size)
    return AudioObjectSetPropertyData(system, &address, 0, nil, size, &value) == noErr
  }

  private static func defaultID(_ side: Side) -> AudioObjectID? {
    var address = property(defaultSelector(side))
    var id = AudioObjectID(kAudioObjectUnknown)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    let status = AudioObjectGetPropertyData(system, &address, 0, nil, &size, &id)
    return status == noErr && id != AudioObjectID(kAudioObjectUnknown) ? id : nil
  }

  private static func deviceID(forUID uid: String) -> AudioObjectID? {
    var address = property(kAudioHardwarePropertyTranslateUIDToDevice)
    var qualifier = uid as CFString
    var id = AudioObjectID(kAudioObjectUnknown)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    let status = withUnsafeMutablePointer(to: &qualifier) { pointer in
      AudioObjectGetPropertyData(system, &address, UInt32(MemoryLayout<CFString>.size), pointer, &size, &id)
    }
    return status == noErr && id != AudioObjectID(kAudioObjectUnknown) ? id : nil
  }

  private static func deviceIDs() -> [AudioObjectID] {
    var address = property(kAudioHardwarePropertyDevices)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
    var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
    return ids
  }

  private static func device(_ id: AudioObjectID) -> Device? {
    guard let uid = string(id, kAudioDevicePropertyDeviceUID), !isHidden(id) else { return nil }
    let hasOutput = hasStreams(id, scope: kAudioObjectPropertyScopeOutput)
    let hasInput = hasStreams(id, scope: kAudioObjectPropertyScopeInput)
    guard hasOutput || hasInput else { return nil }
    return Device(
      uid: uid, name: string(id, kAudioObjectPropertyName) ?? uid, transport: transport(id),
      hasOutput: hasOutput, hasInput: hasInput)
  }

  private static func hasStreams(_ id: AudioObjectID, scope: AudioObjectPropertyScope) -> Bool {
    var address = property(kAudioDevicePropertyStreams, scope: scope)
    var size: UInt32 = 0
    return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
  }

  private static func isHidden(_ id: AudioObjectID) -> Bool {
    var address = property(kAudioDevicePropertyIsHidden)
    var hidden: UInt32 = 0
    var size = UInt32(MemoryLayout<UInt32>.size)
    return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &hidden) == noErr && hidden != 0
  }

  /// Core Audio hands back a retained CFString, which `takeRetainedValue` balances.
  private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
    var address = property(selector)
    var value: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
    return value.map { $0.takeRetainedValue() as String }
  }

  private static func transport(_ id: AudioObjectID) -> Transport {
    var address = property(kAudioDevicePropertyTransportType)
    var raw: UInt32 = 0
    var size = UInt32(MemoryLayout<UInt32>.size)
    guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &raw) == noErr else { return .other }
    switch raw {
    case UInt32(kAudioDeviceTransportTypeBuiltIn): return .builtIn
    case UInt32(kAudioDeviceTransportTypeUSB): return .usb
    case UInt32(kAudioDeviceTransportTypeBluetooth), UInt32(kAudioDeviceTransportTypeBluetoothLE): return .bluetooth
    case UInt32(kAudioDeviceTransportTypeHDMI), UInt32(kAudioDeviceTransportTypeDisplayPort): return .display
    case UInt32(kAudioDeviceTransportTypeContinuityCaptureWired),
      UInt32(kAudioDeviceTransportTypeContinuityCaptureWireless):
      return .continuity
    case UInt32(kAudioDeviceTransportTypeVirtual), UInt32(kAudioDeviceTransportTypeAggregate): return .virtual
    default: return .other
    }
  }
}
