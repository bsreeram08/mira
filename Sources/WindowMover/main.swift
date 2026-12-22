import AppKit
import ApplicationServices
import Carbon.HIToolbox
import LayoutCore
import ServiceManagement

struct Shortcut {
    let move: WindowMove
    let code: Int
    let label: String
    let title: String
}

let shortcuts = [
    Shortcut(move: .left, code: kVK_LeftArrow, label: "←", title: "Left Half, Then Next Display"),
    Shortcut(move: .right, code: kVK_RightArrow, label: "→", title: "Right Half, Then Next Display"),
    Shortcut(move: .up, code: kVK_UpArrow, label: "↑", title: "Top Half, Then Display Above"),
    Shortcut(move: .down, code: kVK_DownArrow, label: "↓", title: "Bottom Half, Then Display Below"),
    Shortcut(move: .fill, code: kVK_Return, label: "↩", title: "Fill Screen / Restore"),
    Shortcut(move: .leftSide, code: kVK_ANSI_L, label: "L", title: "Left Side of This Screen"),
]

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let mover = Mover()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var registered: [EventHotKeyRef] = []
    private var problem: String?

    private var useCommandShift: Bool {
        get { UserDefaults.standard.bool(forKey: "useCommandShift") }
        set { UserDefaults.standard.set(newValue, forKey: "useCommandShift") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item.button?.image = NSImage(systemSymbolName: "rectangle.lefthalf.filled", accessibilityDescription: "Window Mover")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        item.isVisible = UserDefaults.standard.bool(forKey: "showIcon")

        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            Unmanaged<AppDelegate>.fromOpaque(context!).takeUnretainedValue().pressed(Int(id.id))
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), nil)
        firstRun()
        register()
    }

    /// Runs as a background service: starts at login and has no icon unless asked for.
    private func firstRun() {
        guard !UserDefaults.standard.bool(forKey: "didFirstRun") else { return }
        UserDefaults.standard.set(true, forKey: "didFirstRun")
        do { try SMAppService.mainApp.register() } catch { NSLog("WindowMover: open at login failed: %@", "\(error)") }
        if !AXIsProcessTrusted() { askForAccess() }
    }

    /// Opening the app again while it runs shows the menu bar icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        setIconVisible(true)
        return false
    }

    private func setIconVisible(_ visible: Bool) {
        UserDefaults.standard.set(visible, forKey: "showIcon")
        item.isVisible = visible
    }

    @objc private func hideIcon() { setIconVisible(false) }

    private func register() {
        registered.forEach { UnregisterEventHotKey($0) }
        registered = []
        problem = nil
        let modifiers = useCommandShift ? cmdKey | shiftKey : controlKey | optionKey
        for (index, shortcut) in shortcuts.enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x574D_5652, id: UInt32(index)) // "WMVR"
            let status = RegisterEventHotKey(UInt32(shortcut.code), UInt32(modifiers), id,
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                registered.append(ref)
            } else {
                problem = "The \(shortcut.label) shortcut is taken by another app."
            }
        }
        NSLog("WindowMover: login item %@", SMAppService.mainApp.status == .enabled ? "on" : "off")
        NSLog("WindowMover: %d of %d shortcuts registered, access %@", registered.count, shortcuts.count,
              AXIsProcessTrusted() ? "allowed" : "not allowed")
    }

    private func pressed(_ index: Int) {
        guard shortcuts.indices.contains(index),
              let app = NSWorkspace.shared.frontmostApplication else { return }
        // Try even if the overall check says no: access can be limited to chosen apps.
        problem = mover.perform(shortcuts[index].move, pid: app.processIdentifier)
        NSLog("WindowMover: %@ in %@: %@ (access %@)", shortcuts[index].move.rawValue, app.localizedName ?? "?",
              problem ?? "moved", AXIsProcessTrusted() ? "allowed" : "not allowed")
        if problem != nil {
            NSSound.beep()
            if !AXIsProcessTrusted() { askForAccess() }
        }
    }

    @objc private func askForAccess() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector? = nil, on: Bool = false) {
            let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
            entry.target = self
            entry.state = on ? .on : .off
            menu.addItem(entry)
        }
        if !AXIsProcessTrusted() {
            add("Allow Access to Move Windows…", #selector(askForAccess))
            menu.addItem(.separator())
        }
        if let problem {
            add(problem)
            menu.addItem(.separator())
        }
        let prefix = useCommandShift ? "⇧⌘" : "⌃⌥"
        for shortcut in shortcuts { add("\(prefix)\(shortcut.label)   \(shortcut.title)") }
        menu.addItem(.separator())
        add("Use ⇧⌘ Instead of ⌃⌥", #selector(toggleModifiers), on: useCommandShift)
        add("Open at Login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        add("Hide This Icon", #selector(hideIcon))
        add("Quit Window Mover", #selector(quit))
    }

    @objc private func toggleModifiers() {
        useCommandShift.toggle()
        register()
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            problem = "Couldn't change Open at Login: \(error.localizedDescription)"
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

/// For testing without the shortcuts: WindowMover --pid <pid> left left fill
func runMoves(_ args: [String]) -> Int32 {
    guard args.count >= 3, let pid = pid_t(args[1]) else {
        print("Usage: WindowMover --pid <pid> \(WindowMove.allCases.map(\.rawValue).joined(separator: "|")) ...")
        return 1
    }
    guard AXIsProcessTrusted() else {
        print("The app running this command isn't allowed to move windows.")
        return 2
    }
    let mover = Mover()
    for name in args.dropFirst(2) {
        guard let move = WindowMove(rawValue: name) else {
            print("Unknown move: \(name)")
            return 1
        }
        if let problem = mover.perform(move, pid: pid) {
            print("\(name): \(problem)")
            return 1
        }
        usleep(400_000)
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        let bounds = windows.first {
            $0[kCGWindowOwnerPID as String] as? pid_t == pid && $0[kCGWindowLayer as String] as? Int == 0
        }?[kCGWindowBounds as String] as? NSDictionary
        print("\(name): \(bounds.flatMap { CGRect(dictionaryRepresentation: $0) }.map { "\($0)" } ?? "no window")")
    }
    return 0
}

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.first == "--pid" { exit(runMoves(arguments)) }

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
