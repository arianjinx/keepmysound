import KeepMySoundCore

extension Side {
  var title: String {
    switch self {
    case .output: localized("Output")
    case .input: localized("Input")
    case .alert: localized("Alert Sound")
    }
  }
}

extension Rank {
  func title(connected: Bool) -> String {
    switch self {
    case .device(_, let name): connected ? name : String(format: localized("%@ (not connected)"), name)
    case .others: localized("Any other device")
    case .continuity: localized("iPhone or iPad microphone")
    }
  }
}
