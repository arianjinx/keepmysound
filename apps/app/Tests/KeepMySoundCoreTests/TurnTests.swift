import Testing
import KeepMySoundCore

@Suite struct Turns {
  let before = Snapshot(devices: [robot, airpods, mic], defaults: [.output: "airpods", .input: "airpods", .alert: "airpods"])

  /// The output is being moved to the robot, and `asks` arrive before that write ends. Returns whether the
  /// app looks again once the write ends and the audio system is `after`.
  func looksAgain(_ asks: [Ask], landed: Bool, after: Snapshot) -> Bool {
    var turn = Turn()
    turn.begin(.output, robot, from: before)
    for ask in asks {
      let now = turn.ask(ask)
      #expect(!now)
    }
    return turn.finish(.output, landed: landed) { after }
  }

  @Test func `with no write running, every ask looks at once`() {
    var turn = Turn()
    let asks = [turn.ask(.audio), turn.ask(.person)]
    #expect(asks == [true, true])
  }

  @Test func `a write that ends with nothing waiting needs no look, and the next ask looks at once`() {
    var turn = Turn()
    turn.begin(.output, robot, from: before)
    let again = turn.finish(.output, landed: true) { before }
    let next = turn.ask(.audio)
    #expect(!again)
    #expect(next)
  }

  @Test func `a change during a write that lands gets its look`() {
    #expect(looksAgain([.audio], landed: true, after: before))
  }

  @Test func `Apply Now or a list edit during a write that fails still gets its look`() {
    #expect(looksAgain([.person, .audio], landed: false, after: before))
  }

  @Test func `a device that connects during a write that fails still gets its look`() {
    var after = before
    after.devices.append(fifine)
    #expect(looksAgain([.audio], landed: false, after: after))
  }

  @Test func `another side that moves during a write that fails still gets its look`() {
    var after = before
    after.defaults[.input] = "mic"
    #expect(looksAgain([.audio], landed: false, after: after))
  }

  @Test func `a device that refuses the default is not asked again for its own echo`() {
    var after = before
    after.defaults[.output] = "mic"
    #expect(!looksAgain([.audio], landed: false, after: before))
    #expect(!looksAgain([.audio], landed: false, after: after))
  }

  @Test(arguments: [[Side.output, .input], [.input, .output]], [true, false])
  func `the order two writes end in does not decide whether a change gets its look`(order: [Side], changed: Bool) {
    var after = before
    after.defaults[.input] = "mic"
    if changed { after.devices.append(fifine) }
    var turn = Turn()
    turn.begin(.output, robot, from: before)
    turn.begin(.input, mic, from: before)
    _ = turn.ask(.audio)
    let first = turn.finish(order[0], landed: order[0] == .input) { after }
    let last = turn.finish(order[1], landed: order[1] == .input) { after }
    #expect(!first)
    #expect(last == changed)
  }
}
