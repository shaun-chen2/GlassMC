import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: MainWindowController?
    func applicationDidFinishLaunching(_ notification: Notification) {
        controller = MainWindowController()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
