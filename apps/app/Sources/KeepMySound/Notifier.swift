import Foundation
import KeepMySoundCore
import os
import UserNotifications

/// The one notification the app posts: a side was paused because something keeps taking it back. It carries
/// Undo. Only the packaged app has a bundle id, and only it may use Notification Center. Nothing here runs
/// until the first pause, so launch pays nothing for it.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
  private static let log = Logger(subsystem: Signature.bundlePrefix + Signature.appID, category: "notifications")
  private nonisolated static let category = "paused"
  private nonisolated static let undo = "undo"

  var onUndo: ((Side) -> Void)?

  func paused(_ side: Side) {
    guard Signature.isPackaged else { return }
    Task {
      let center = UNUserNotificationCenter.current()
      center.delegate = self
      let action = UNNotificationAction(identifier: Self.undo, title: localized("Undo"), options: [])
      center.setNotificationCategories([
        UNNotificationCategory(identifier: Self.category, actions: [action], intentIdentifiers: [], options: [])
      ])
      do {
        guard try await center.requestAuthorization(options: [.alert]) else { return }
        let content = UNMutableNotificationContent()
        content.title = String(format: localized("%@ is paused"), side.title)
        content.body = localized("Something keeps changing it. Undo takes the sound back again.")
        content.categoryIdentifier = Self.category
        content.userInfo = ["side": side.rawValue]
        try await center.add(UNNotificationRequest(identifier: "paused-\(side.rawValue)", content: content, trigger: nil))
      } catch {
        Self.log.error("notification failed: \(error.localizedDescription, privacy: .public)")
      }
    }
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    [.banner]
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
  ) async {
    let action = response.actionIdentifier
    let raw = response.notification.request.content.userInfo["side"] as? String
    guard action == Self.undo, let raw, let side = Side(rawValue: raw) else { return }
    await MainActor.run { onUndo?(side) }
  }
}
