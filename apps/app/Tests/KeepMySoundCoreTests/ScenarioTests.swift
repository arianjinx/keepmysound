import Testing
import KeepMySoundCore

/// The maker's own setup, which KeepMySound replaces the maker's old watcher script for: the FIFINE mic as input,
/// the ROBOT speaker as output and alert sound, re-applied whenever a device comes or goes.
@Suite struct Scenario {
  func start() -> (World, Enforcer) {
    var world = World(
      devices: [speakers, mic, robot, fifine, monitor, phone],
      defaults: [.output: "speakers", .input: "phone", .alert: "speakers"])
    var enforcer = Enforcer(settings: .standard)
    world.look(&enforcer)
    return (world, enforcer)
  }

  @Test func `a fresh launch puts output and alert on the robot and input on the fifine`() {
    let (world, _) = start()
    #expect(world.defaults == [.output: "robot", .input: "fifine", .alert: "robot"])
  }

  @Test func `a launch that is already right changes nothing`() {
    var world = World(devices: [robot, fifine], defaults: [.output: "robot", .input: "fifine", .alert: "robot"])
    var enforcer = Enforcer(settings: .standard)
    #expect(world.look(&enforcer).isEmpty)
  }

  @Test func `the robot mic never becomes the input while the fifine is connected`() {
    var (world, enforcer) = start()
    world.plug(airpods)
    world.defaults[.input] = "robot"
    world.look(&enforcer)
    #expect(world.defaults[.input] == "fifine")
  }

  @Test func `when the fifine leaves, the pick macOS makes stays`() {
    var (world, enforcer) = start()
    world.unplug(fifine)
    world.defaults[.input] = "mic"
    #expect(world.look(&enforcer).isEmpty)
    #expect(world.defaults[.input] == "mic")
  }

  @Test func `when the fifine leaves and macOS picks the robot mic, the mac's own mic replaces it`() {
    var (world, enforcer) = start()
    world.unplug(fifine)
    world.defaults[.input] = "robot"
    world.look(&enforcer)
    #expect(world.defaults[.input] == "mic")
  }

  @Test func `the robot mic is the input when it is the only mic besides an iPhone`() {
    var world = World(devices: [robot, phone], defaults: [.input: "phone"])
    var enforcer = Enforcer(settings: .standard)
    world.look(&enforcer)
    #expect(world.defaults[.input] == "robot")
  }

  @Test func `a preferred device that comes back is selected again at the next look`() {
    var (world, enforcer) = start()
    world.unplug(robot)
    world.defaults[.output] = "speakers"
    world.defaults[.alert] = "speakers"
    #expect(world.look(&enforcer).isEmpty)
    world.plug(robot)
    world.look(&enforcer)
    #expect(world.defaults[.output] == "robot")
    #expect(world.defaults[.alert] == "robot")
  }

  @Test func `a monitor that wakes and takes the output is sent back`() {
    var (world, enforcer) = start()
    world.unplug(monitor)
    world.look(&enforcer)
    world.connectAndTakeOver(monitor)
    world.look(&enforcer)
    #expect(world.defaults[.output] == "robot")
    #expect(world.defaults[.alert] == "robot")
  }

  @Test func `a monitor that wakes and takes the output a moment later is sent back`() {
    var (world, enforcer) = start()
    world.unplug(monitor)
    world.look(&enforcer)
    world.plug(monitor)
    world.look(&enforcer)
    world.defaults[.output] = "monitor"
    world.defaults[.alert] = "monitor"
    world.look(&enforcer, after: 0.4)
    #expect(world.defaults[.output] == "robot")
    #expect(world.defaults[.alert] == "robot")
    #expect(enforcer.holds.isEmpty)
  }

  @Test func `when the fifine leaves and macOS moves the input to the robot mic a moment later, the mac's own mic replaces it`() {
    var (world, enforcer) = start()
    world.unplug(fifine)
    world.look(&enforcer)
    world.defaults[.input] = "robot"
    world.look(&enforcer, after: 0.4)
    #expect(world.defaults[.input] == "mic")
    #expect(enforcer.holds.isEmpty)
  }

  @Test func `picking the robot by hand, then macOS moving the input to its mic a moment later, puts the input back on the fifine`() {
    var (world, enforcer) = start()
    world.defaults[.output] = "speakers"
    world.look(&enforcer)
    world.defaults[.output] = "robot"
    world.look(&enforcer)
    world.defaults[.input] = "robot"
    world.look(&enforcer, after: 0.4)
    #expect(world.defaults[.input] == "fifine")
    #expect(enforcer.holds[.input] == nil)
  }

  @Test func `a pick by hand a few seconds after a device connects still holds`() {
    var (world, enforcer) = start()
    world.plug(airpods)
    world.look(&enforcer)
    world.defaults[.output] = "airpods"
    world.look(&enforcer, after: Enforcer.echo + 1)
    #expect(world.defaults[.output] == "airpods")
    #expect(enforcer.holds[.output] == .manual)
  }

  @Test func `a monitor is never chosen when the robot is away`() {
    var world = World(devices: [speakers, monitor], defaults: [.output: "monitor", .alert: "monitor"])
    var enforcer = Enforcer(settings: .standard)
    world.look(&enforcer)
    #expect(world.defaults[.output] == "speakers")
  }

  @Test func `a manual pick holds until a device comes or goes`() {
    var (world, enforcer) = start()
    world.defaults[.output] = "speakers"
    world.look(&enforcer)
    #expect(world.look(&enforcer).isEmpty)
    #expect(world.defaults[.output] == "speakers")
    #expect(enforcer.holds[.output] == .manual)
    world.plug(airpods)
    world.look(&enforcer)
    #expect(world.defaults[.output] == "robot")
    #expect(enforcer.holds.isEmpty)
  }

  @Test func `picking the robot as output by hand puts the input back on the fifine when macOS flips it`() {
    var (world, enforcer) = start()
    world.defaults[.output] = "speakers"
    world.look(&enforcer)
    world.defaults[.output] = "robot"
    world.defaults[.input] = "robot"
    world.look(&enforcer)
    #expect(world.defaults[.input] == "fifine")
    #expect(enforcer.holds[.input] == nil)
  }

  @Test func `a flip that follows an output pick is not counted by the fight guard`() {
    var (world, enforcer) = start()
    for _ in 0..<5 {
      world.defaults[.output] = "speakers"
      world.look(&enforcer)
      world.defaults[.output] = "robot"
      world.defaults[.input] = "robot"
      world.look(&enforcer)
      #expect(world.defaults[.input] == "fifine")
    }
    #expect(enforcer.holds[.input] == nil)
  }

  @Test func `an input picked by hand alone holds, even to the robot mic`() {
    var (world, enforcer) = start()
    world.defaults[.input] = "robot"
    #expect(world.look(&enforcer).isEmpty)
    #expect(world.defaults[.input] == "robot")
    #expect(enforcer.holds[.input] == .manual)
  }

  @Test func `an input picked by hand while the output moves to another device holds`() {
    var (world, enforcer) = start()
    world.defaults[.output] = "speakers"
    world.look(&enforcer)
    world.defaults[.output] = "robot"
    world.defaults[.input] = "mic"
    world.look(&enforcer)
    #expect(world.defaults[.input] == "mic")
    #expect(enforcer.holds[.input] == .manual)
  }

  @Test func `pause stops every switch and resume applies them`() {
    var (world, enforcer) = start()
    enforcer.isPaused = true
    world.connectAndTakeOver(airpods)
    #expect(world.look(&enforcer).isEmpty)
    enforcer.isPaused = false
    world.look(&enforcer)
    #expect(world.defaults[.output] == "robot")
  }

  @Test func `a device that keeps taking the output is retaken three times, then paused with one notice`() {
    var (world, enforcer) = start()
    for round in 1...3 {
      world.connectAndTakeOver(airpods)
      let effects = world.look(&enforcer, after: 2)
      #expect(effects.contains(.switchTo(.output, robot)), "retake \(round)")
      world.unplug(airpods)
      world.look(&enforcer, after: 2)
    }
    world.connectAndTakeOver(airpods)
    let effects = world.look(&enforcer, after: 2)
    #expect(effects == [.paused(.output)])
    #expect(world.defaults[.output] == "airpods")
    #expect(world.look(&enforcer).isEmpty)
    enforcer.resume(.output)
    world.look(&enforcer)
    #expect(world.defaults[.output] == "robot")
  }

  @Test func `a device that leaves by itself is not a retake`() {
    var (world, enforcer) = start()
    for _ in 1...6 {
      world.connectAndTakeOver(airpods)
      world.look(&enforcer, after: 40)
      world.unplug(airpods)
      world.look(&enforcer, after: 40)
    }
    #expect(world.defaults[.output] == "robot")
    #expect(enforcer.holds.isEmpty)
  }

  @Test func `retakes spread over more than 30 seconds never pause`() {
    var (world, enforcer) = start()
    for _ in 1...8 {
      world.connectAndTakeOver(airpods)
      world.look(&enforcer, after: 11)
      world.unplug(airpods)
      world.look(&enforcer, after: 11)
    }
    #expect(world.defaults[.output] == "robot")
    #expect(enforcer.holds.isEmpty)
  }

  @Test func `a device that comes back under a new uid keeps its place by name`() {
    var (world, enforcer) = start()
    let reborn = Device(uid: "fifine-2", name: "FIFINE K678 Microphone", transport: .usb, hasOutput: false, hasInput: true)
    world.unplug(fifine)
    world.defaults[.input] = "mic"
    world.look(&enforcer)
    world.plug(reborn)
    world.look(&enforcer)
    #expect(world.defaults[.input] == "fifine-2")
    #expect(enforcer.settings.input.items.first == .device(uid: "fifine-2", name: "FIFINE K678 Microphone"))
  }
}
