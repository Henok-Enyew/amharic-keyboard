// Entry point. Run by macOS as an input method, or by install.sh and
// uninstall.sh with --install / --uninstall to turn it on and off.

import Carbon
import Cocoa
import InputMethodKit

enum InputSources {
    static func ours() -> [TISInputSource] {
        guard let id = Bundle.main.bundleIdentifier else { return [] }
        let filter = [kTISPropertyBundleID as String: id] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() else { return [] }
        return (list as NSArray) as? [TISInputSource] ?? []
    }

    static func flag(_ source: TISInputSource, _ key: CFString) -> Bool {
        guard let raw = TISGetInputSourceProperty(source, key) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(raw).takeUnretainedValue())
    }

    /// Registers the app with macOS and adds it to the input menu.
    static func install() -> Bool {
        let status = TISRegisterInputSource(Bundle.main.bundleURL as CFURL)
        if status != 0 { print("Registering returned \(status); trying to enable anyway.") }

        var sources: [TISInputSource] = []
        for _ in 0..<30 {
            sources = ours().filter { flag($0, kTISPropertyInputSourceIsEnableCapable) }
            if !sources.isEmpty { break }
            usleep(100_000)
        }
        for source in sources where !flag(source, kTISPropertyInputSourceIsEnabled) {
            TISEnableInputSource(source)
        }
        return ours().contains { flag($0, kTISPropertyInputSourceIsEnabled) }
    }

    static func disable() {
        for source in ours() where flag(source, kTISPropertyInputSourceIsEnabled) {
            TISDisableInputSource(source)
        }
    }
}

switch CommandLine.arguments.dropFirst().first {
case "--install":
    exit(InputSources.install() ? 0 : 1)
case "--uninstall":
    InputSources.disable()
    exit(0)
default:
    break
}

guard let connection = Bundle.main.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String,
      let server = IMKServer(name: connection, bundleIdentifier: Bundle.main.bundleIdentifier) else {
    NSLog("Amharic Phonetic: could not start the input method server")
    exit(1)
}
withExtendedLifetime(server) {
    NSApplication.shared.run()
}
