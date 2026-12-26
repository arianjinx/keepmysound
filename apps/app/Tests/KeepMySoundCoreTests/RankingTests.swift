import Testing
import KeepMySoundCore

@Suite struct Rankings {
  let outputs = Ranking([.device(uid: nil, name: "ROBOT RB220"), .others])

  @Test func `names match without case, accents or spacing`() {
    #expect(Ranking.sameName("robot  rb220", "ROBOT RB220"))
    #expect(Ranking.sameName("Café Mic", "cafe mic"))
  }

  @Test func `a listed name matches a longer device name only after a space`() {
    #expect(Ranking.sameName("ROBOT RB220 (Bluetooth)", "ROBOT RB220"))
    #expect(!Ranking.sameName("ROBOT RB2200", "ROBOT RB220"))
    #expect(!Ranking.sameName("ROBOT", "ROBOT RB220"))
    #expect(!Ranking.sameName("anything", ""))
  }

  @Test func `a device on the best line wins and the others lose`() {
    #expect(decide(outputs, side: .output, devices: [speakers, robot, airpods], current: "speakers") == .switchTo(robot))
  }

  @Test func `the current default stays when it already sits on the best line`() {
    #expect(decide(outputs, side: .output, devices: [speakers, airpods], current: "airpods") == .keep)
    #expect(decide(outputs, side: .output, devices: [speakers, airpods], current: nil) == .switchTo(speakers))
  }

  @Test func `a tie goes to the built-in device`() {
    #expect(decide(outputs, side: .output, devices: [airpods, speakers], current: nil) == .switchTo(speakers))
  }

  @Test func `a missing preferred device leaves the default alone`() {
    let only = Ranking([.device(uid: nil, name: "ROBOT RB220")])
    #expect(decide(only, side: .output, devices: [speakers], current: "speakers") == .keep)
    #expect(decide(only, side: .output, devices: [speakers], current: nil) == .keep)
  }

  @Test func `HDMI and DisplayPort outputs never win unless they are ranked`() {
    #expect(decide(outputs, side: .output, devices: [monitor, speakers], current: "monitor") == .switchTo(speakers))
    #expect(decide(outputs, side: .output, devices: [monitor], current: "monitor") == .keep)
    let ranked = Ranking([.device(uid: nil, name: "LG UltraGear"), .others])
    #expect(decide(ranked, side: .output, devices: [speakers, monitor], current: "speakers") == .switchTo(monitor))
  }

  @Test func `a device with a listed uid beats another device with the same name`() {
    let twin = Device(uid: "twin", name: "ROBOT RB220", transport: .bluetooth, hasOutput: true, hasInput: false)
    let ranking = Ranking([.device(uid: "twin", name: "ROBOT RB220"), .others])
    #expect(decide(ranking, side: .output, devices: [robot, twin], current: nil) == .switchTo(twin))
  }

  @Test func `a side only offers devices that serve it`() {
    let ranking = Ranking([.device(uid: nil, name: "FIFINE K678 Microphone"), .others])
    #expect(decide(ranking, side: .output, devices: [fifine, speakers], current: nil) == .switchTo(speakers))
  }

  @Test func `the standard input list puts the robot mic above only the iPhone`() {
    let input = Settings.standard.input
    let present = [fifine, mic, robot, phone]
    let lines = present.map { input.line(of: $0, among: present) }
    #expect(lines == [0, 1, 2, 3])
  }

  @Test func `a device that returns under a new uid is pointed at its new uid`() {
    let ranking = Ranking([.device(uid: "old", name: "FIFINE K678 Microphone"), .others])
    let reborn = Device(uid: "new", name: "FIFINE K678 Microphone", transport: .usb, hasOutput: false, hasInput: true)
    #expect(ranking.learning([reborn, mic]).items.first == .device(uid: "new", name: "FIFINE K678 Microphone"))
  }

  @Test func `two devices with one name leave the list untouched`() {
    let a = Device(uid: "a", name: "USB Mic", transport: .usb, hasOutput: false, hasInput: true)
    let b = Device(uid: "b", name: "USB Mic", transport: .usb, hasOutput: false, hasInput: true)
    let ranking = Ranking([.device(uid: nil, name: "USB Mic")])
    #expect(ranking.learning([a, b]) == ranking)
  }

  @Test func `editing keeps the list sane`() {
    var ranking = Ranking([.device(uid: nil, name: "A"), .others])
    let added = Rank.device(uid: airpods.uid, name: airpods.name)
    ranking.add(added)
    #expect(ranking.items == [.device(uid: nil, name: "A"), .device(uid: "airpods", name: "AirPods Pro"), .others])
    ranking.add(added)
    #expect(ranking.items.count == 3)
    ranking.move(1, by: -1)
    #expect(ranking.items.first == .device(uid: "airpods", name: "AirPods Pro"))
    ranking.move(0, by: -1)
    ranking.remove(at: 9)
    #expect(ranking.items.count == 3)
    ranking.remove(at: 0)
    #expect(ranking.items.count == 2)
  }
}
