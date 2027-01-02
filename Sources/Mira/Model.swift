import AppKit
import ApplicationServices
import Carbon.HIToolbox
import CoreAudio
import IOKit.pwr_mgt
import LayoutCore
import ServiceManagement

@MainActor
final class Model: ObservableObject {
    @Published var section = SettingsSection.windows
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

    /// On unless it has been turned off.
    @Published var showsMenuBarIcon = UserDefaults.standard.object(forKey: "showsMenuBarIcon") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showsMenuBarIcon, forKey: "showsMenuBarIcon") }
    }
    @Published var showsDashboard = UserDefaults.standard.bool(forKey: "showsDashboard") {
        didSet { UserDefaults.standard.set(showsDashboard, forKey: "showsDashboard") }
    }
    let menuApps = MenuApps()

    @Published var mouse = Model.savedMouse() {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(mouse), forKey: "mouse")
            mouseControl.update(mouse)
            logitechControl.update(mouse)
        }
    }
    @Published var logitech: LogitechState?
    @Published var lastButton: Int?
    @Published var outputs: [AudioOutput] = []
    @Published var output: AudioDeviceID = 0
    @Published var micMuted: Bool?
    @Published var soundMessage: String?
    @Published var keepsAwake = false

    private lazy var mouseControl = Mouse(act: { [weak self] action in
        MainActor.assumeIsolated { self?.act(action) }
    }, turn: { turnThumbWheel($0, forward: $1) })
    private lazy var logitechControl = Logitech { [weak self] event in
        DispatchQueue.main.async { self?.handle(event) }
    }
    private var accessTimer: Timer?
    private var askedFromShortcut = false
    private var awake: IOPMAssertionID = 0
    private let store = Store()
    private let mover = Mover()
    private lazy var shortcuts = HotKeys(signature: 0x4D49_5241) { [weak self] index in // "MIRA"
        MainActor.assumeIsolated {
            if Shortcut.all.indices.contains(index) { self?.move(Shortcut.all[index].move) } else { self?.shelf.toggle() }
        }
    }
    let shelf = Shelf()
    let dictation = Dictation()
    private let cleaning = Cleaning()
    private let finderCut = FinderCut()
    private let brightnessQueue = DispatchQueue(label: "in.sreerams.mira.brightness")

    @Published var cutsFiles = UserDefaults.standard.object(forKey: "cutsFiles") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(cutsFiles, forKey: "cutsFiles")
            finderCut.enable(cutsFiles)
        }
    }
    @Published var shelfOnDrag = UserDefaults.standard.object(forKey: "shelfOnDrag") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(shelfOnDrag, forKey: "shelfOnDrag")
            shelf.watchDrags(shelfOnDrag)
        }
    }
    /// nil while unknown, or if the display can't be controlled.
    @Published var builtinBrightness: Double?
    @Published var externalBrightness: Double?
    @Published var generalMessage: String?

    var modifiers: String { commandShift ? "⇧⌘" : "⌃⌥" }

    func start() {
        registerShortcuts()
        startMouse()
        finderCut.enable(cutsFiles)
        shelf.watchDrags(shelfOnDrag)
        dictation.update()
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
        let devices = Sound.outputs(), current = Sound.currentOutput(), muted = Sound.microphoneMuted()
        if devices != outputs { outputs = devices }
        if current != output { output = current }
        if muted != micMuted { micMuted = muted }
        let names = store.names()
        if names != layouts { layouts = names }
    }

    func askForAccess() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        // macOS often shows nothing after the first request, so open the right settings page as well.
        let page = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        let opened = NSWorkspace.shared.open(URL(string: page)!)
        log("asked for access, settings opened: \(opened)")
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
        let labels = Shortcut.all.map(\.label) + [Shortcut.shelfLabel]
        let taken = shortcuts.register(Shortcut.all.map(\.code) + [Shortcut.shelfCode],
                                       modifiers: commandShift ? cmdKey | shiftKey : controlKey | optionKey)
        windowMessage = taken.isEmpty ? nil
            : "Taken by another app: " + taken.map { modifiers + labels[$0] }.joined(separator: ", ")
        log("\(labels.count - taken.count) of \(labels.count) shortcuts registered")
    }

    func move(_ move: WindowMove) {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        // Try even if the overall check says no: access can be limited to chosen apps.
        windowMessage = mover.perform(move, pid: app.processIdentifier)
        log("\(move.rawValue) in \(app.localizedName ?? "?"): \(windowMessage ?? "moved")")
        if windowMessage != nil {
            NSSound.beep()
            // Once per run, so repeated presses don't keep bringing System Settings forward.
            if !AXIsProcessTrusted(), !askedFromShortcut {
                askedFromShortcut = true
                askForAccess()
            }
        }
    }

    // MARK: Mouse

    private static func savedMouse() -> MouseSettings {
        UserDefaults.standard.data(forKey: "mouse")
            .flatMap { try? JSONDecoder().decode(MouseSettings.self, from: $0) } ?? MouseSettings()
    }

    private func act(_ action: MouseAction) {
        switch action {
        case .windowLeft: move(.left)
        case .windowRight: move(.right)
        case .windowFill: move(.fill)
        default: carryOut(action)
        }
    }

    private func handle(_ event: Logitech.Event) {
        switch event {
        case .state(let state): logitech = state
        case .action(let action): act(action)
        }
    }

    func readBattery() { logitechControl.readBattery() }

    private func startMouse() {
        mouseControl.watch { [weak self] button in
            MainActor.assumeIsolated {
                self?.lastButton = button
                log("mouse: button \(button + 1) pressed, not handled by Mira")
            }
        }
        mouseControl.update(mouse)
        logitechControl.update(mouse)
        // Opening the mouse before permission is given would fail and not be retried.
        if AXIsProcessTrusted() { return logitechControl.start() }
        // Pick the buttons up as soon as permission is given, without a restart.
        accessTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, AXIsProcessTrusted() else { return }
                self.mouseControl.startIfNeeded()
                self.logitechControl.start()
                self.dictation.update()
                timer.invalidate()
            }
        }
    }

    // MARK: Sound and energy

    func setOutput(_ id: AudioDeviceID) {
        soundMessage = Sound.setOutput(id) ? nil : "Couldn't switch to that output."
        refresh()
    }

    func setMicMuted(_ muted: Bool) {
        soundMessage = Sound.setMicrophoneMuted(muted) ? nil : "The microphone didn't confirm the change."
        refresh()
    }

    func setKeepsAwake(_ on: Bool) {
        if on, !keepsAwake {
            keepsAwake = IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleDisplaySleep as CFString,
                                                     IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                     "Mira is keeping the Mac awake" as CFString,
                                                     &awake) == kIOReturnSuccess
        } else if !on, keepsAwake {
            IOPMAssertionRelease(awake)
            keepsAwake = false
        }
    }

    // MARK: Tools

    func pickColor() {
        NSColorSampler().show { [weak self] color in
            guard let color = color?.usingColorSpace(.sRGB) else { return }
            let parts = [color.redComponent, color.greenComponent, color.blueComponent].map { Int(($0 * 255).rounded()) }
            let hex = String(format: "#%02X%02X%02X", parts[0], parts[1], parts[2])
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(hex, forType: .string)
            MainActor.assumeIsolated { self?.generalMessage = "Copied \(hex)" }
        }
    }

    func cleanKeyboard() {
        if cleaning.start() {
            generalMessage = nil
        } else {
            generalMessage = "macOS hasn't allowed Mira to lock the keyboard."
            askForAccess()
        }
    }

    // MARK: Brightness

    func readBrightness() {
        brightnessQueue.async {
            let builtin = Brightness.builtin(), external = Brightness.externalValue()
            DispatchQueue.main.async { (self.builtinBrightness, self.externalBrightness) = (builtin, external) }
        }
    }

    func setBrightness(_ value: Double, external: Bool) {
        if external { externalBrightness = value } else { builtinBrightness = value }
        brightnessQueue.async {
            let done = external ? Brightness.setExternal(value) : Brightness.setBuiltin(value)
            log("brightness: \(external ? "external" : "built-in") \(Int(value * 100))%\(done ? "" : " failed")")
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
