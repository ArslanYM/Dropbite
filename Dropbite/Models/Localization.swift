import Foundation

/// Looks up a user-facing string in `Localizable.strings`. English text is the key.
///
/// Every string shown to the user goes through this function so that
/// `Scripts/update-strings.sh` can collect them into the base localization.
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

/// Looks up a format string and fills in its arguments.
func L(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), locale: Locale.current, arguments: arguments)
}
