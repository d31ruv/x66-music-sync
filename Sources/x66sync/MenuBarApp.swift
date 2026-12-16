import AppKit
import SwiftUI

final class MenuBarApp: NSObject, NSApplicationDelegate {
    private let model = SyncModel()
    private var statusItem: NSStatusItem!
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "keyboard.badge.waveform", accessibilityDescription: "X66 Music Sync")
            ?? NSImage(systemSymbolName: "waveform", accessibilityDescription: "X66 Music Sync")
        let menu = NSMenu()
        menu.addItem(item("Open X66 Music Sync…", #selector(showWindow), key: ","))
        menu.addItem(item("Start / Stop Sync", #selector(toggle)))
        menu.addItem(.separator())
        menu.addItem(item("Quit", #selector(quit), key: "q"))
        statusItem.menu = menu

        model.start()
        showWindow()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return true
    }

    @objc private func showWindow() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
            window.title = "X66 Music Sync"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func toggle() {
        model.toggle()
    }

    @objc private func quit() {
        model.stop()
        NSApp.terminate(nil)
    }
}
