import AppKit
import Combine
import SwiftUI

/// Mira runs in the background with a menu bar icon that can be hidden. Opening the app shows its window.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model = Model()
    private var window: NSWindow?
    private lazy var menuBar = MenuBar(model: model) { [weak self] in self?.showWindow() }
    private var iconSetting: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = event?.eventID == AEEventID(kAEOpenApplication)
            && event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
                == OSType(keyAELaunchedAsLogInItem)
        model.start()
        iconSetting = model.$showsMenuBarIcon.combineLatest(model.$showsDashboard).sink { [weak self] visible, dashboard in
            self?.menuBar.show(visible, dashboard: dashboard)
            self?.model.menuApps.start(enabled: visible && dashboard)
        }
        if !atLogin { showWindow() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.menuApps.stop(quitting: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return false
    }

    private func showWindow() {
        if window == nil {
            let new = NSWindow(contentViewController: NSHostingController(rootView: MainView(model: model)))
            new.title = "Mira"
            new.styleMask = [.titled, .closable, .miniaturizable]
            new.isReleasedWhenClosed = false
            new.delegate = self
            new.center()
            window = new
        }
        model.readBattery()
        model.readBrightness()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    // Dropping the window stops its refresh timer while Mira is in the background.
    func windowWillClose(_ notification: Notification) { window = nil }
}

/// Text fields need an Edit menu for copy and paste, even though the menu bar only shows with the window.
@MainActor
func makeMenu() -> NSMenu {
    let main = NSMenu()
    func add(_ title: String, _ entries: [(String, Selector, String)]) {
        let menu = NSMenu(title: title)
        for (name, action, shortcut) in entries { menu.addItem(withTitle: name, action: action, keyEquivalent: shortcut) }
        let item = NSMenuItem()
        item.submenu = menu
        main.addItem(item)
    }
    add("Mira", [("Close Window", #selector(NSWindow.performClose(_:)), "w"),
                 ("Quit Mira", #selector(NSApplication.terminate(_:)), "q")])
    add("Edit", [("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
                 ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")])
    return main
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.mainMenu = makeMenu()
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
