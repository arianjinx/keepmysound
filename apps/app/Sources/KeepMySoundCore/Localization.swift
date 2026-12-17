import Foundation

/// Looks a visible string up in the app bundle's Localizable.strings; a key with no translation shows as written.
public func localized(_ key: String) -> String { Bundle.main.localizedString(forKey: key, value: nil, table: nil) }
