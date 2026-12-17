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
