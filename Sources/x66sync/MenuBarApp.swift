import AppKit
import SwiftUI

final class MenuBarApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = SyncModel()
    private lazy var lighting = LightingModel(sync: model)
    private var statusItem: NSStatusItem!
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "keyboard.badge.waveform", accessibilityDescription: "X66 Music Sync")
            ?? NSImage(systemSymbolName: "waveform", accessibilityDescription: "X66 Music Sync")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        let startSync = { [model] in if model.wasRunningAtQuit { model.start() } }
        if lighting.userColors.isEmpty {
            lighting.readFromKeyboard(then: startSync)
        } else {
            startSync()
        }
        showWindow()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle: model.status, action: nil, keyEquivalent: "")
        menu.addItem(item(model.isRunning ? "Stop Sync" : "Start Sync", #selector(toggle)))
        menu.addItem(.separator())
        menu.addItem(choices("Colors", Rhythm.allCases.map { ($0.title, $0.rawValue) }, selected: model.rhythm.rawValue, #selector(pickRhythm)))
        menu.addItem(choices("Background", SyncModel.backgrounds.map { ($0.capitalized, $0) }, selected: model.background, #selector(pickBackground)))
        menu.addItem(choices("Connection", Connection.allCases.map { ($0.title, $0.rawValue) }, selected: model.connection.rawValue, #selector(pickConnection)))
        menu.addItem(.separator())
        menu.addItem(item("Open X66 Music Sync…", #selector(showWindow), key: ","))
        menu.addItem(item("Quit", #selector(quit), key: "q"))
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return true
    }

    @objc private func showWindow() {
        if window == nil {
            let host = NSHostingController(rootView: MainView(sync: model, lighting: lighting))
            host.sizingOptions = [.minSize]
            let window = NSWindow(contentViewController: host)
            window.title = "X66 Music Sync"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.setContentSize(NSSize(width: 860, height: 640))
            window.setFrameAutosaveName("MainWindow")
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

    private func choices(_ title: String, _ options: [(title: String, value: String)], selected: String, _ action: Selector) -> NSMenuItem {
        let submenu = NSMenu()
        for option in options {
            let choice = item(option.title, action)
            choice.representedObject = option.value
            choice.state = option.value == selected ? .on : .off
            submenu.addItem(choice)
        }
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        parent.submenu = submenu
        return parent
    }

    @objc private func pickRhythm(_ sender: NSMenuItem) {
        model.rhythm = Rhythm(rawValue: sender.representedObject as! String)!
    }

    @objc private func pickBackground(_ sender: NSMenuItem) {
        model.background = sender.representedObject as! String
    }

    @objc private func pickConnection(_ sender: NSMenuItem) {
        model.connection = Connection(rawValue: sender.representedObject as! String)!
    }

    @objc private func toggle() {
        model.toggle()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
