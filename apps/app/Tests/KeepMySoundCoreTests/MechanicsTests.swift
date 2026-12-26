import Foundation
import Testing
import KeepMySoundCore

@Suite struct FightGuards {
  @Test func `three retakes pass and the fourth takeover in 30 seconds pauses`() {
    var guardrail = FightGuard()
    #expect(guardrail.record(.output, at: 0) == .retake)
    #expect(guardrail.record(.output, at: 5) == .retake)
    #expect(guardrail.record(.output, at: 10) == .retake)
    #expect(guardrail.record(.output, at: 29) == .pause)
  }

  @Test func `retakes older than 30 seconds do not count`() {
    var guardrail = FightGuard()
    for time in [0.0, 10, 20] { _ = guardrail.record(.input, at: time) }
    #expect(guardrail.record(.input, at: 30.5) == .retake)
  }

  @Test func `each side counts on its own`() {
    var guardrail = FightGuard()
    for time in [0.0, 1, 2] { _ = guardrail.record(.output, at: time) }
    #expect(guardrail.record(.input, at: 3) == .retake)
  }

  @Test func `a pause forgets the count so Undo starts fresh`() {
    var guardrail = FightGuard()
    for time in [0.0, 1, 2, 3] { _ = guardrail.record(.output, at: time) }
    #expect(guardrail.record(.output, at: 4) == .retake)
  }

  @Test func `between pauses, no 30 second window holds more than three retakes`() {
    var rng = SplitMix64(state: 0xFEED)
    for _ in 0..<500 {
      var guardrail = FightGuard()
      var time = 0.0
      var retakes: [Double] = []
      for _ in 0..<60 {
        time += Double.random(in: 0...12, using: &rng)
        switch guardrail.record(.output, at: time) {
        case .retake: retakes.append(time)
        case .pause: retakes.removeAll()
        }
        #expect(retakes.filter { time - $0 < FightGuard.window }.count <= FightGuard.limit)
      }
    }
  }
}

actor Calls {
  private(set) var writes = 0
  private(set) var pauses: [Duration] = []
  private var results: [Bool]
  private var reads: [String?]

  init(writes results: [Bool], reads: [String?]) {
    self.results = results
    self.reads = reads
  }

  func write() -> Bool {
    writes += 1
    return results.isEmpty ? true : results.removeFirst()
  }

  func read() -> String? { reads.isEmpty ? nil : reads.removeFirst() }
  func pause(_ duration: Duration) { pauses.append(duration) }
}

@Suite struct CarefulSwitching {
  func run(_ calls: Calls) async -> String? {
    let io = DefaultsIO(write: { _, _ in await calls.write() }, read: { _ in await calls.read() })
    return await switchCarefully(.output, to: robot, using: io, pause: { await calls.pause($0) })
  }

  @Test func `a write that reads back is done at once`() async {
    let calls = Calls(writes: [true], reads: ["robot"])
    #expect(await run(calls) == "robot")
    #expect(await calls.writes == 1)
    #expect(await calls.pauses.isEmpty)
  }

  @Test func `a write that does not read back is retried once after half a second`() async {
    let calls = Calls(writes: [true, true], reads: ["airpods", "robot"])
    #expect(await run(calls) == "robot")
    #expect(await calls.writes == 2)
    #expect(await calls.pauses == [.milliseconds(500)])
  }

  @Test func `a refused write is retried once and then given up`() async {
    let calls = Calls(writes: [false, false], reads: ["airpods"])
    #expect(await run(calls) == "airpods")
    #expect(await calls.writes == 2)
  }
}

@Suite struct Persistence {
  @Test func `settings survive a round trip through JSON`() {
    var settings = Settings.standard
    settings.alertFollowsOutput = false
    settings.input.add(.device(uid: airpods.uid, name: airpods.name))
    #expect(Settings.decode(settings.json()) == settings)
  }

  @Test func `missing or broken JSON gives the standard lists`() {
    #expect(Settings.decode(nil) == .standard)
    #expect(Settings.decode("{not json") == .standard)
  }

  @Test func `the standard lists put the robot first for output and alert and the fifine first for input`() {
    #expect(Settings.standard.output.items.first == .device(uid: nil, name: "ROBOT RB220"))
    #expect(Settings.standard.alert.items.first == .device(uid: nil, name: "ROBOT RB220"))
    #expect(Settings.standard.input.items.first == .device(uid: nil, name: "FIFINE K678 Microphone"))
    #expect(Settings.standard.alertFollowsOutput)
  }

  @Test func `the bench's pinned output wins and leaves input and the alert follow alone`() {
    var world = World(devices: [speakers, robot, mic], defaults: [.output: "robot", .input: "mic", .alert: "robot"])
    var enforcer = Enforcer(settings: .pinned(output: "speakers"))
    world.look(&enforcer)
    #expect(world.defaults == [.output: "speakers", .input: "mic", .alert: "speakers"])
  }

  @Test func `a reset leaves only the menu bar spot and the login record`() throws {
    let domain = "me.arianpradana.keepmysound.reset-test"
    let defaults = try #require(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    defaults.setPersistentDomain([
      "settings": "{}", "NSWindow Frame KeepMySound Settings": "10 10 420 270",
      "NSStatusItem Preferred Position keepmysound": 330.0, "loginItemConfigured": true,
    ], forName: domain)

    ResetToDefaults.run(defaults, domain: domain)

    let left = try #require(defaults.persistentDomain(forName: domain))
    #expect(left.keys.sorted() == ["NSStatusItem Preferred Position keepmysound", "loginItemConfigured"])
  }
}
