import Testing
import KeepMySoundCore

let pool = [robot, fifine, speakers, mic, monitor, phone, airpods]

extension SplitMix64 {
  mutating func devices() -> [Device] { pool.filter { _ in Bool.random(using: &self) } }

  mutating func defaults(_ devices: [Device]) -> [Side: String] {
    var picked: [Side: String] = [:]
    for side in Side.allCases {
      let options = devices.filter { $0.serves(side) }
      if !options.isEmpty, Int.random(in: 0..<4, using: &self) > 0 { picked[side] = options[Int.random(in: options.indices, using: &self)].uid }
    }
    return picked
  }

  /// Something that happens to the Mac, and what macOS does about it a moment later: a device connects and
  /// takes a default, a device leaves and macOS picks another, or the output is picked by hand and macOS
  /// moves the input to the same device.
  mutating func causeAndEcho(_ world: World) -> (cause: (inout World) -> Void, echo: (inout World) -> Void) {
    let absent = pool.filter { !world.devices.contains($0) }
    switch Int.random(in: 0..<3, using: &self) {
    case 0 where !absent.isEmpty:
      let device = absent[Int.random(in: absent.indices, using: &self)]
      let sides = Side.allCases.filter { device.serves($0) && Bool.random(using: &self) }
      return ({ $0.plug(device) }, { world in for side in sides { world.defaults[side] = device.uid } })
    case 1 where !world.devices.isEmpty:
      let device = world.devices[Int.random(in: world.devices.indices, using: &self)]
      let left = world.devices.filter { $0 != device }
      var picks: [Side: String] = [:]
      for side in Side.allCases where world.defaults[side] == device.uid {
        let options = left.filter { $0.serves(side) }
        if !options.isEmpty { picks[side] = options[Int.random(in: options.indices, using: &self)].uid }
      }
      return ({ $0.unplug(device) }, { world in for (side, uid) in picks { world.defaults[side] = uid } })
    default:
      let both = world.devices.filter { $0.hasInput && $0.hasOutput }
      guard !both.isEmpty else { return ({ _ in }, { _ in }) }
      let device = both[Int.random(in: both.indices, using: &self)]
      return ({ $0.defaults[.output] = device.uid }, { $0.defaults[.input] = device.uid })
    }
  }
}

@Suite struct Properties {
  static let cases = 5_000

  @Test func `a switch always lands on a connected device that serves the side`() {
    var rng = SplitMix64(state: 0xA11CE)
    for _ in 0..<Self.cases {
      let devices = rng.devices()
      let defaults = rng.defaults(devices)
      for side in Side.allCases {
        if case .switchTo(let device) = decide(Settings.standard.ranking(side), side: side, devices: devices, current: defaults[side]) {
          #expect(devices.contains(device))
          #expect(device.serves(side))
        }
      }
    }
  }

  @Test func `an unranked HDMI or DisplayPort output never wins`() {
    var rng = SplitMix64(state: 0xD15B)
    for _ in 0..<Self.cases {
      let devices = rng.devices()
      let current = rng.defaults(devices)[.output]
      if case .switchTo(let device) = decide(Settings.standard.output, side: .output, devices: devices, current: current) {
        #expect(device.transport != .display)
      }
    }
  }

  @Test func `the fifine is the input whenever it is connected and nothing was picked by hand`() {
    var rng = SplitMix64(state: 0xF1F1)
    for _ in 0..<Self.cases {
      let devices = rng.devices()
      guard devices.contains(fifine) else { continue }
      var world = World(devices: devices, defaults: rng.defaults(devices))
      var enforcer = Enforcer(settings: .standard)
      world.look(&enforcer)
      #expect(world.defaults[.input] == "fifine")
    }
  }

  @Test func `the robot mic is the input only when nothing but an iPhone is below it`() {
    var rng = SplitMix64(state: 0xB0B)
    for _ in 0..<Self.cases {
      let devices = rng.devices()
      var world = World(devices: devices, defaults: rng.defaults(devices))
      var enforcer = Enforcer(settings: .standard)
      world.look(&enforcer)
      guard world.defaults[.input] == "robot" else { continue }
      #expect(!devices.contains(fifine))
      #expect(!devices.contains(mic))
      #expect(!devices.contains(airpods))
    }
  }

  @Test func `one look settles everything, and a second look has nothing to do`() {
    var rng = SplitMix64(state: 0x5E771E)
    for _ in 0..<Self.cases {
      let devices = rng.devices()
      var world = World(devices: devices, defaults: rng.defaults(devices))
      var enforcer = Enforcer(settings: .standard)
      world.look(&enforcer)
      #expect(world.look(&enforcer).isEmpty)
    }
  }

  /// macOS often reports a device coming or going, then moves a default a moment later, and it may move the
  /// input a moment after the output. Each pair can reach the app in one look or in two.
  @Test func `a default that moves a moment after its cause is judged as if both came at once`() {
    var rng = SplitMix64(state: 0x5_1017)
    for _ in 0..<Self.cases {
      let devices = rng.devices()
      var start = World(devices: devices, defaults: rng.defaults(devices))
      var settled = Enforcer(settings: .standard)
      start.look(&settled)
      start.look(&settled, after: 10)
      let (cause, echo) = rng.causeAndEcho(start)
      var (whole, wholeEnforcer) = (start, settled)
      cause(&whole)
      echo(&whole)
      whole.look(&wholeEnforcer, after: 10)
      var (split, splitEnforcer) = (start, settled)
      cause(&split)
      split.look(&splitEnforcer, after: 10)
      echo(&split)
      split.look(&splitEnforcer, after: 0.5)
      #expect(split.defaults == whole.defaults)
      #expect(splitEnforcer.holds == wholeEnforcer.holds)
    }
  }

  @Test func `a pause never writes anything`() {
    var rng = SplitMix64(state: 0x401D)
    for _ in 0..<Self.cases {
      let devices = rng.devices()
      var world = World(devices: devices, defaults: rng.defaults(devices))
      var enforcer = Enforcer(settings: .standard)
      enforcer.isPaused = true
      #expect(world.look(&enforcer).isEmpty)
    }
  }
}
