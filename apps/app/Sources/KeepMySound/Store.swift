import Foundation
import KeepMySoundCore

/// UserDefaults boundary. Launch arguments such as `-paused YES` override any key, which the bench uses.
enum Store {
  private static let defaults = UserDefaults.standard

  private enum Key {
    static let settings = "settings"
    static let paused = "paused"
    static let bench = "bench"
    static let benchOutput = "benchOutput"
  }

  static var settings: Settings {
    get {
      if let uid = defaults.string(forKey: Key.benchOutput) { return .pinned(output: uid) }
      return Settings.decode(defaults.string(forKey: Key.settings))
    }
    set { defaults.set(newValue.json(), forKey: Key.settings) }
  }

  static var paused: Bool {
    get { defaults.bool(forKey: Key.paused) }
    set { defaults.set(newValue, forKey: Key.paused) }
  }

  /// Makes the app retake a default at once with no hold and no fight count, so the bench can time it.
  static var bench: Bool { defaults.bool(forKey: Key.bench) }
}
