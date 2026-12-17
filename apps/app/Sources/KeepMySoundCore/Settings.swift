import Foundation

/// The three ranked lists and the one switch between them. Saved as JSON in one UserDefaults key.
public struct Settings: Codable, Equatable, Sendable {
  public var output: Ranking
  public var input: Ranking
  public var alert: Ranking
  public var alertFollowsOutput: Bool

  public init(output: Ranking, input: Ranking, alert: Ranking, alertFollowsOutput: Bool) {
    self.output = output
    self.input = input
    self.alert = alert
    self.alertFollowsOutput = alertFollowsOutput
  }

  public static let robot = "ROBOT RB220"
  public static let fifine = "FIFINE K678 Microphone"

  /// Out of the box: the ROBOT speaker for output, the FIFINE mic for input, and alert sounds on the output.
  /// The ROBOT speaker also has a mic. Letting it become the input drops the speaker into its 8 kHz headset
  /// mode, so its mic sits below every other input, with only an iPhone or iPad mic under it.
  public static let standard = Settings(
    output: Ranking([.device(uid: nil, name: robot), .others]),
    input: Ranking([.device(uid: nil, name: fifine), .others, .device(uid: nil, name: robot), .continuity]),
    alert: Ranking([.device(uid: nil, name: robot), .others]),
    alertFollowsOutput: true)

  /// One output device first and nothing else, for the bench, which names the device it expects to win.
  public static func pinned(output uid: String) -> Settings {
    Settings(output: Ranking([.device(uid: uid, name: uid)]), input: Ranking([]), alert: Ranking([]), alertFollowsOutput: true)
  }

  public func ranking(_ side: Side) -> Ranking {
    switch side {
    case .output: output
    case .input: input
    case .alert: alert
    }
  }

  public mutating func setRanking(_ ranking: Ranking, for side: Side) {
    switch side {
    case .output: output = ranking
    case .input: input = ranking
    case .alert: alert = ranking
    }
  }

  public func learning(_ present: [Device]) -> Settings {
    var learned = self
    for side in Side.allCases { learned.setRanking(ranking(side).learning(present.filter { $0.serves(side) }), for: side) }
    return learned
  }

  public func json() -> String {
    let data = (try? JSONEncoder().encode(self)) ?? Data()
    return String(decoding: data, as: UTF8.self)
  }

  /// Anything missing or unreadable is the standard lists, so a bad launch argument never leaves the app with none.
  public static func decode(_ json: String?) -> Settings {
    guard let json, let settings = try? JSONDecoder().decode(Settings.self, from: Data(json.utf8)) else { return .standard }
    return settings
  }
}
