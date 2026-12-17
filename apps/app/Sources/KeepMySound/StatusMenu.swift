import AppKit
import KeepMySoundCore

/// The status item and its menu. The menu fills on its first open, so launch pays for the icon only.
final class StatusMenu: NSObject, NSMenuDelegate {
  private let item = Signature.shared.statusItem(length: NSStatusItem.squareLength)
  private let menu = NSMenu()
  private unowned let controller: Controller
  private lazy var stateItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
  private lazy var lines = Side.allCases.map { _ in NSMenuItem(title: "", action: nil, keyEquivalent: "") }
  private lazy var pauseItem = NSMenuItem(title: "", action: #selector(togglePause), keyEquivalent: "")
  private lazy var applyItem = NSMenuItem(title: localized("Apply Now"), action: #selector(applyNow), keyEquivalent: "")
  private static let active = Glyph.speakerWave.menuBarImage(label: "KeepMySound")
  private static let paused = Glyph.pauseCircle.menuBarImage(label: localized("KeepMySound, paused"))

  init(controller: Controller) {
    self.controller = controller
    super.init()
    menu.delegate = self
    item.menu = menu
    show()
  }

  /// Keeps the icon in step with the pause; the menu itself refreshes only when it opens.
  func show() {
    item.button?.image = controller.isPaused ? Self.paused : Self.active
    item.button?.setAccessibilityValue(controller.isPaused ? localized("Paused") : localized("Keeping your sound"))
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    guard menu.items.isEmpty else { return }
    stateItem.isEnabled = false
    menu.addItem(stateItem)
    for line in lines {
      line.isEnabled = false
      menu.addItem(line)
    }
    menu.addItem(.separator())
    for entry in [pauseItem, applyItem] {
      entry.target = self
      menu.addItem(entry)
    }
    let settings = NSMenuItem(title: localized("Settings…"), action: #selector(openSettings), keyEquivalent: ",")
    settings.target = self
    Signature.shared.menuFooter(settings: settings).forEach(menu.addItem)
  }

  func menuWillOpen(_ menu: NSMenu) {
    Signature.shared.refresh()
    controller.refresh()
    stateItem.title = stateText()
    for (side, line) in zip(Side.allCases, lines) {
      let uid = controller.snapshot.defaults[side]
      let name = controller.snapshot.devices.first { $0.uid == uid }?.name ?? localized("None")
      line.title = String(format: localized("%@: %@"), side.title, name)
    }
    pauseItem.title = controller.isPaused ? localized("Resume KeepMySound") : localized("Pause KeepMySound")
    applyItem.isHidden = controller.holds.isEmpty
  }

  private func stateText() -> String {
    if controller.isPaused { return localized("Paused") }
    if let side = Side.allCases.first(where: { controller.holds[$0] == .fight }) {
      return String(format: localized("%@ is paused"), side.title)
    }
    return controller.holds.isEmpty ? localized("Keeping your sound") : localized("Holding your pick until a device changes")
  }

  @objc private func togglePause() { controller.togglePause() }
  @objc private func applyNow() { controller.applyNow() }
  @objc private func openSettings() { controller.openSettings() }
}
