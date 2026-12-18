import AppKit
import KeepMySoundCore

/// Owns the one `Enforcer` and the audio system. Core Audio calls wake it; it waits a moment for a burst of
/// changes to end, reads the devices and defaults once, asks the enforcer what to do and does it.
final class Controller {
  private var enforcer: Enforcer
  private(set) var snapshot = Snapshot(devices: [], defaults: [:])
  private let wake = Wake()
  private let notifier = Notifier()
  private var menu: StatusMenu?
  private lazy var settingsWindow = SettingsWindow(controller: self)
  private var pending: Task<Void, Never>?
  private var switching = 0
  private var lookAgain = false

  /// A burst of Core Audio calls, such as AirPods connecting, settles into one look.
  private static let debounce = Duration.milliseconds(30)

  private static let io = DefaultsIO(
    write: { side, device in await HAL.write(side, device) },
    read: { side in HAL.read(side) })

  init() {
    var enforcer = Enforcer(settings: Store.settings)
    enforcer.isPaused = Store.paused
    enforcer.bench = Store.bench
    self.enforcer = enforcer
  }

  var settings: Settings { enforcer.settings }
  var holds: [Side: HoldReason] { enforcer.holds }
  var isPaused: Bool { enforcer.isPaused }

  func start() {
    notifier.onUndo = { [unowned self] side in resume(side) }
    HAL.listen(wake)
    look(atLaunch: true)
    menu = StatusMenu(controller: self)
    Task {
      for await restarted in wake.changes {
        if restarted { HAL.listen(wake) }
        schedule()
      }
    }
  }

  func refresh() { snapshot = HAL.snapshot() }

  func togglePause() {
    enforcer.isPaused.toggle()
    Store.paused = enforcer.isPaused
    look()
  }

  /// Lifts every hold and applies the lists now.
  func applyNow() {
    enforcer.resume()
    look()
  }

  func resume(_ side: Side) {
    enforcer.resume(side)
    look()
  }

  func update(_ settings: Settings) {
    Store.settings = settings
    enforcer.update(settings)
    look()
  }

  func resetToDefaults() {
    ResetToDefaults.run()
    enforcer.isPaused = Store.paused
    update(Store.settings)
  }

  func openSettings() { settingsWindow.show() }

  private func schedule() {
    pending?.cancel()
    pending = Task {
      guard (try? await Task.sleep(for: Self.debounce)) != nil else { return }
      look()
    }
  }

  private func look(atLaunch: Bool = false) {
    guard switching == 0 else {
      lookAgain = true
      return
    }
    snapshot = HAL.snapshot()
    for effect in enforcer.evaluate(snapshot, now: ProcessInfo.processInfo.systemUptime) {
      switch effect {
      case .switchTo(let side, let device): if !(atLaunch && takeNow(side, device)) { switchTo(side, device) }
      case .paused(let side): notifier.paused(side)
      case .learned(let learned): if !Store.bench { Store.settings = learned }
      }
    }
    menu?.show()
  }

  /// At launch the main thread writes and reads back itself, before the status item: Core Audio answers a
  /// call from another thread only once AppKit's launch work ends, about 20 ms later.
  private func takeNow(_ side: Side, _ device: Device) -> Bool {
    guard HAL.set(side, device), HAL.read(side) == device.uid else { return false }
    enforcer.noteDefault(side, uid: device.uid)
    return true
  }

  /// Writes off the main actor, reads back, retries once, then tells the enforcer what the default really is.
  /// A change that arrived meanwhile gets its look after the write ends, unless the write failed: a device
  /// that refuses the default is not asked again until something else changes.
  private func switchTo(_ side: Side, _ device: Device) {
    switching += 1
    Task {
      let landed = await switchCarefully(side, to: device, using: Self.io) { duration in
        _ = try? await Task.sleep(for: duration)
      }
      enforcer.noteDefault(side, uid: landed)
      switching -= 1
      guard switching == 0 else { return }
      let again = lookAgain && landed == device.uid
      lookAgain = false
      if again { look() } else { menu?.show() }
    }
  }
}
