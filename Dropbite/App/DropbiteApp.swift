import AppKit

/// The entry point. Dropbite is a menu bar app: it has no Dock icon and no main window.
@main
enum DropbiteApp {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        // When the unit tests use Dropbite as their host, none of the services start,
        // so tests never touch the real clipboard, screenshot folder or database.
        let delegate: NSApplicationDelegate = isRunningTests ? TestHostDelegate() : AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) {
            application.run()
        }
    }

    static var isRunningTests: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCTestConfigurationFilePath"] != nil
            || environment["XCTestBundlePath"] != nil
            || environment["XCTestSessionIdentifier"] != nil
            || NSClassFromString("XCTestCase") != nil
    }
}

/// The delegate used while the app only hosts the unit tests.
final class TestHostDelegate: NSObject, NSApplicationDelegate {}
