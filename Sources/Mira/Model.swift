import AppKit
import ApplicationServices
import LayoutCore
import ServiceManagement

@MainActor
final class Model: ObservableObject {
    @Published var hasAccess = AXIsProcessTrusted()
    @Published var windowMessage: String?
    @Published var displayMessage: String?
    @Published var layouts: [String] = []
    @Published var busy = false
    @Published var opensAtLogin = false
    @Published var commandShift = UserDefaults.standard.bool(forKey: "useCommandShift") {
        didSet {
            UserDefaults.standard.set(commandShift, forKey: "useCommandShift")
            registerShortcuts()
        }
    }

    private let store = Store()
    private let mover = Mover()
    private lazy var shortcuts = ShortcutCenter { [weak self] shortcut in
        MainActor.assumeIsolated { self?.pressed(shortcut) }
    }

    var modifiers: String { commandShift ? "⇧⌘" : "⌃⌥" }

    func start() {
        registerShortcuts()
        if !UserDefaults.standard.bool(forKey: "didFirstRun") {
            UserDefaults.standard.set(true, forKey: "didFirstRun")
            setOpensAtLogin(true)
        }
        refresh()
        log("started, access \(hasAccess ? "allowed" : "not allowed"), opens at login \(opensAtLogin ? "yes" : "no")")
    }

    func refresh() {
        let access = AXIsProcessTrusted()
        if access != hasAccess {
            hasAccess = access
            log("access \(access ? "allowed" : "not allowed")")
        }
        let login = SMAppService.mainApp.status == .enabled
        if login != opensAtLogin { opensAtLogin = login }
        let names = store.names()
        if names != layouts { layouts = names }
    }

    func askForAccess() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }

    func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            log("couldn't change open at login: \(error)")
        }
        refresh()
    }

    // MARK: Windows

    private func registerShortcuts() {
        let failed = shortcuts.register(commandShift: commandShift)
        windowMessage = failed.isEmpty ? nil
            : "Taken by another app: " + failed.map { modifiers + $0.label }.joined(separator: ", ")
        log("\(Shortcut.all.count - failed.count) of \(Shortcut.all.count) shortcuts registered")
    }

    private func pressed(_ shortcut: Shortcut) {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        // Try even if the overall check says no: access can be limited to chosen apps.
        windowMessage = mover.perform(shortcut.move, pid: app.processIdentifier)
        log("\(shortcut.move.rawValue) in \(app.localizedName ?? "?"): \(windowMessage ?? "moved")")
        if windowMessage != nil {
            NSSound.beep()
            if !AXIsProcessTrusted() { askForAccess() }
        }
    }

    // MARK: Displays

    func place(_ side: Side) { change("External display: \(side.rawValue)") { try LayoutCore.place(Self.current(), side) } }
    func makeMain(_ which: Which) { change("Main display: \(which.rawValue)") { try LayoutCore.makeMain(Self.current(), which) } }
    func apply(_ name: String) { change("Applied \(name)") { [store] in try store.load(name) } }

    func save(_ text: String) -> Bool {
        report {
            let name = try slug(text), screens = try Self.current()
            try check(screens, against: screens)
            try store.save(screens, as: name)
            return "Saved \(name)"
        }
    }

    func delete(_ name: String) {
        _ = report {
            try store.delete(name)
            return "Deleted \(name)"
        }
    }

    private func report(_ work: () throws -> String) -> Bool {
        defer { refresh() }
        do {
            displayMessage = try work()
            return true
        } catch {
            displayMessage = "\(error)"
            return false
        }
    }

    nonisolated private static func current() throws -> [Screen] { try connectedDisplays().map(\.screen) }

    /// Changing displays can take a couple of seconds, so it runs off the main thread.
    private func change(_ done: String, _ layout: @escaping () throws -> [Screen]) {
        guard !busy else { return }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let message: String
            do {
                try applyLayout(layout())
                message = done
            } catch {
                message = "\(error)"
            }
            DispatchQueue.main.async {
                self.displayMessage = message
                log("displays: \(message)")
                self.busy = false
            }
        }
    }
}
