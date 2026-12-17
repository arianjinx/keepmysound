import KeepMySoundCore

let robot = Device(uid: "robot", name: "ROBOT RB220", transport: .bluetooth, hasOutput: true, hasInput: true)
let fifine = Device(uid: "fifine", name: "FIFINE K678 Microphone", transport: .usb, hasOutput: false, hasInput: true)
let speakers = Device(uid: "speakers", name: "MacBook Pro Speakers", transport: .builtIn, hasOutput: true, hasInput: false)
let mic = Device(uid: "mic", name: "MacBook Pro Microphone", transport: .builtIn, hasOutput: false, hasInput: true)
let monitor = Device(uid: "monitor", name: "LG UltraGear", transport: .display, hasOutput: true, hasInput: false)
let phone = Device(uid: "phone", name: "Arian's iPhone Microphone", transport: .continuity, hasOutput: false, hasInput: true)
let airpods = Device(uid: "airpods", name: "AirPods Pro", transport: .bluetooth, hasOutput: true, hasInput: true)

/// A Mac with its devices and defaults, which applies what an `Enforcer` asks for, as the real app does.
struct World {
  var devices: [Device]
  var defaults: [Side: String]
  var clock = 100.0

  var snapshot: Snapshot { Snapshot(devices: devices, defaults: defaults) }

  /// One look at the audio system, then the writes it asked for. Returns the switches and pauses it asked for.
  @discardableResult
  mutating func look(_ enforcer: inout Enforcer, after seconds: Double = 1) -> [Effect] {
    clock += seconds
    let effects = enforcer.evaluate(snapshot, now: clock)
    for case .switchTo(let side, let device) in effects {
      defaults[side] = device.uid
      enforcer.noteDefault(side, uid: device.uid)
    }
    return effects.filter { if case .learned = $0 { false } else { true } }
  }

  /// A device that connects and takes both the output and the alert sound, as AirPods do.
  mutating func connectAndTakeOver(_ device: Device) {
    plug(device)
    defaults[.output] = device.uid
    defaults[.alert] = device.uid
  }

  mutating func plug(_ device: Device) { devices.append(device) }

  mutating func unplug(_ device: Device) {
    devices.removeAll { $0 == device }
    for (side, uid) in defaults where uid == device.uid { defaults[side] = nil }
  }
}

struct SplitMix64: RandomNumberGenerator {
  var state: UInt64
  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
}
