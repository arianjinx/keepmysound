import AppKit
import Carbon.HIToolbox
import KeepMySoundCore

/// An accessory app has no main menu, so nothing maps Escape or ⌘W to Close unless the window does.
final class ClosableWindow: NSWindow {
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    let commandW = flags == .command && event.charactersIgnoringModifiers == "w"
    let escape = flags.isEmpty && Int(event.keyCode) == kVK_Escape
    guard commandW || escape else { return super.performKeyEquivalent(with: event) }
    performClose(nil)
    return true
  }
}

/// The three ranked lists. Built on first open only, so an app that is never configured never pays for it.
/// A row's buttons carry their place in `tag`: the side's index times 100 plus the row.
final class SettingsWindow: NSObject, NSWindowDelegate {
  private static let width: CGFloat = 440

  private let window: NSWindow
  private unowned let controller: Controller
  private let content = NSStackView()
  private let follow = NSButton(checkboxWithTitle: "", target: nil, action: nil)
  private var sections: [Side: NSStackView] = [:]
  private var choices: [Side: [Rank]] = [:]

  init(controller: Controller) {
    self.controller = controller
    window = ClosableWindow(
      contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 400), styleMask: [.titled, .closable],
      backing: .buffered, defer: true)
    super.init()
    window.title = localized("KeepMySound Settings")
    window.isReleasedWhenClosed = false
    window.delegate = self
    follow.title = localized("Alert sounds follow the output")
    follow.target = self
    follow.action = #selector(followChanged)
    content.orientation = .vertical
    content.alignment = .leading
    content.spacing = 12
    content.edgeInsets = NSEdgeInsets(top: 24, left: 24, bottom: 20, right: 24)
    for side in Side.allCases {
      let list = NSStackView()
      list.orientation = .vertical
      list.alignment = .leading
      list.spacing = 4
      sections[side] = list
    }
    window.contentView = content
    window.center()
    window.setFrameAutosaveName("Settings")
    rebuild()
  }

  func show() {
    rebuild()
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
    window.orderFrontRegardless()
  }

  private func rebuild() {
    controller.refresh()
    content.arrangedSubviews.forEach { $0.removeFromSuperview() }
    let settings = controller.settings
    follow.state = settings.alertFollowsOutput ? .on : .off
    for side in Side.allCases {
      if side == .alert { content.addArrangedSubview(follow) }
      if side == .alert && settings.alertFollowsOutput { continue }
      content.addArrangedSubview(header(side))
      fill(side, settings.ranking(side))
      if let list = sections[side] { content.addArrangedSubview(list) }
      content.addArrangedSubview(addPopup(side, settings.ranking(side)))
    }
    content.addArrangedSubview(footer())
    fitToContent(animate: window.isVisible)
  }

  private func header(_ side: Side) -> NSTextField {
    let label = NSTextField(labelWithString: side.title)
    label.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
    return label
  }

  private func fill(_ side: Side, _ ranking: Ranking) {
    guard let list = sections[side] else { return }
    list.arrangedSubviews.forEach { $0.removeFromSuperview() }
    let present = controller.snapshot.devices.filter { $0.serves(side) }
    let base = (Side.allCases.firstIndex(of: side) ?? 0) * 100
    for (index, rank) in ranking.items.enumerated() {
      list.addArrangedSubview(row(rank, index: index, tag: base + index, last: index == ranking.items.count - 1, present: present, ranking: ranking))
    }
  }

  private func row(_ rank: Rank, index: Int, tag: Int, last: Bool, present: [Device], ranking: Ranking) -> NSView {
    let connected = present.contains { ranking.line(of: $0, among: present) == index }
    let label = NSTextField(labelWithString: "\(index + 1). " + rank.title(connected: connected || !rank.isDevice))
    label.lineBreakMode = .byTruncatingTail
    label.textColor = connected || !rank.isDevice ? .labelColor : .secondaryLabelColor
    label.widthAnchor.constraint(equalToConstant: 270).isActive = true
    let up = button("▲", localized("Move up"), #selector(moveUp(_:)), tag)
    let down = button("▼", localized("Move down"), #selector(moveDown(_:)), tag)
    up.isEnabled = index > 0
    down.isEnabled = !last
    let remove = NSButton(image: Glyph.close.image(16, filled: true), target: self, action: #selector(remove(_:)))
    remove.isBordered = false
    remove.contentTintColor = .tertiaryLabelColor
    remove.tag = tag
    remove.setAccessibilityLabel(localized("Remove from the list"))
    let row = NSStackView(views: [label, up, down, remove])
    row.spacing = 6
    return row
  }

  private func button(_ title: String, _ label: String, _ action: Selector, _ tag: Int) -> NSButton {
    let button = NSButton(title: title, target: self, action: action)
    button.bezelStyle = .smallSquare
    button.tag = tag
    button.setAccessibilityLabel(label)
    return button
  }

  private func addPopup(_ side: Side, _ ranking: Ranking) -> NSView {
    let popup = NSPopUpButton(frame: .zero, pullsDown: true)
    popup.addItem(withTitle: localized("Add…"))
    var options: [Rank] = []
    for device in controller.snapshot.devices where device.serves(side) {
      let rank = Rank.device(uid: device.uid, name: device.name)
      guard !ranking.items.contains(where: { $0.uid == device.uid }) else { continue }
      options.append(rank)
    }
    if !ranking.items.contains(.others) { options.append(.others) }
    if side == .input, !ranking.items.contains(.continuity) { options.append(.continuity) }
    for option in options { popup.addItem(withTitle: option.title(connected: true)) }
    choices[side] = options
    popup.isEnabled = !options.isEmpty
    popup.tag = Side.allCases.firstIndex(of: side) ?? 0
    popup.target = self
    popup.action = #selector(added(_:))
    popup.setAccessibilityLabel(String(format: localized("Add to %@"), side.title))
    return popup
  }

  private func footer() -> NSView {
    let separator = NSBox()
    separator.boxType = .separator
    let reset = NSButton(title: localized("Reset to Defaults…"), target: self, action: #selector(confirmReset))
    let stack = NSStackView(views: [separator, reset, Signature.shared.creditButton()])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 10
    separator.widthAnchor.constraint(equalToConstant: Self.width - 48).isActive = true
    return stack
  }

  private func edit(_ side: Side, _ change: (inout Ranking) -> Void) {
    var settings = controller.settings
    var ranking = settings.ranking(side)
    change(&ranking)
    settings.setRanking(ranking, for: side)
    controller.update(settings)
    rebuild()
  }

  private func place(_ tag: Int) -> (side: Side, index: Int) { (Side.allCases[tag / 100], tag % 100) }

  @objc private func moveUp(_ sender: NSButton) {
    let (side, index) = place(sender.tag)
    edit(side) { $0.move(index, by: -1) }
  }

  @objc private func moveDown(_ sender: NSButton) {
    let (side, index) = place(sender.tag)
    edit(side) { $0.move(index, by: 1) }
  }

  @objc private func remove(_ sender: NSButton) {
    let (side, index) = place(sender.tag)
    edit(side) { $0.remove(at: index) }
  }

  @objc private func added(_ sender: NSPopUpButton) {
    let side = Side.allCases[sender.tag]
    let chosen = sender.indexOfSelectedItem - 1
    guard let options = choices[side], options.indices.contains(chosen) else { return }
    edit(side) { $0.add(options[chosen]) }
  }

  @objc private func followChanged() {
    var settings = controller.settings
    settings.alertFollowsOutput = follow.state == .on
    controller.update(settings)
    rebuild()
  }

  @objc private func confirmReset() {
    Self.resetAlert().beginSheetModal(for: window) { [unowned self] response in
      guard response == .alertFirstButtonReturn else { return }
      controller.resetToDefaults()
      rebuild()
    }
  }

  static func resetAlert() -> NSAlert {
    let alert = NSAlert()
    alert.messageText = localized("Reset KeepMySound to its defaults?")
    alert.informativeText = localized("The three lists return to their defaults and the pause ends. Start at Login and the icon's place in the menu bar don't change.")
    alert.addButton(withTitle: localized("Reset")).hasDestructiveAction = true
    alert.addButton(withTitle: localized("Cancel"))
    return alert
  }

  /// Resizes to the content with the title bar held still, so controls never jump under the pointer.
  private func fitToContent(animate: Bool) {
    var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: content.fittingSize))
    frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
    window.setFrame(frame, display: true, animate: animate)
  }
}
