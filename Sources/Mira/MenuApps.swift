import AppKit
import ApplicationServices
import LayoutCore

struct MenuApp: Identifiable {
    let pid: pid_t
    let bundle: String
    let name: String
    let index: Int
    var id: String { "\(pid)-\(index)" }

    var application: NSRunningApplication? {
        guard let app = NSRunningApplication(processIdentifier: pid), app.bundleIdentifier == bundle else { return nil }
        return app
    }

    var parent: String? {
        guard var url = application?.bundleURL?.deletingLastPathComponent() else { return nil }
        while url.pathComponents.count > 1 {
            if url.pathExtension == "app" { return Bundle(url: url)?.bundleIdentifier }
            url.deleteLastPathComponent()
        }
        return nil
    }

    // Accessibility calls can block on another process. Only use these from a background queue.
    private static func items(_ pid: pid_t) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        var bar: CFTypeRef?, children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, "AXExtrasMenuBar" as CFString, &bar) == .success,
              let bar, CFGetTypeID(bar) == AXUIElementGetTypeID() else { return [] }
        let extras = bar as! AXUIElement
        AXUIElementSetMessagingTimeout(extras, 0.25)
        guard AXUIElementCopyAttributeValue(extras, kAXChildrenAttribute as CFString, &children) == .success else { return [] }
        return children as? [AXUIElement] ?? []
    }

    static func scan() -> [Self] {
        let own = Bundle.main.bundleIdentifier
        return NSWorkspace.shared.runningApplications.flatMap { app -> [Self] in
            guard let id = app.bundleIdentifier, id != own, !id.hasPrefix("com.apple."),
                  app.processIdentifier != getpid(), !app.isTerminated else { return [] }
            let pid = app.processIdentifier, name = app.localizedName ?? id
            let icons = items(pid)
            return icons.indices.map { index in
                Self(pid: pid, bundle: id, name: icons.count == 1 ? name : "\(name) \(index + 1)", index: index)
            }
        }
    }

    func press(afterReveal: Bool) -> Bool {
        guard application != nil else { return false }
        var icons = Self.items(pid)
        if afterReveal {
            for _ in 0..<10 {
                if icons.indices.contains(index) { break }
                Thread.sleep(forTimeInterval: 0.1)
                guard application != nil else { return false }
                icons = Self.items(pid)
            }
        }
        guard icons.indices.contains(index) else { return false }
        AXUIElementSetMessagingTimeout(icons[index], 1)
        let result = AXUIElementPerformAction(icons[index], kAXPressAction as CFString)
        // Apps tracking a menu may not answer until the user dismisses it.
        return result == .success || result == .cannotComplete
    }
}

@MainActor
final class MenuApps: ObservableObject {
    @Published private(set) var apps: [MenuApp] = []
    @Published private(set) var scanning = false
    @Published private(set) var grouping = UserDefaults.standard.bool(forKey: "groupMenuApps")
    @Published private(set) var message: String?
    private let switches = MenuSwitches()
    private var timer: Timer?
    private var revealed: [String: Date] = [:]
    private var active = false
    private var scanID = 0
    private let queue = DispatchQueue(label: "in.sreerams.mira.menuApps", qos: .userInitiated)

    var needsRestore: Bool { !grouping && switches.needsRestore }

    func start(enabled: Bool) {
        active = enabled
        if #available(macOS 27, *), enabled, grouping, AXIsProcessTrusted() {
            watch()
        } else {
            stop()
        }
    }

    func setGrouping(_ enabled: Bool) {
        guard enabled else { return stop() }
        guard #available(macOS 27, *), active, AXIsProcessTrusted(), switches.requestAccess() else {
            message = "Grouping needs access to the Control Center Preferences folder."
            return
        }
        grouping = true
        UserDefaults.standard.set(true, forKey: "groupMenuApps")
        message = nil
        watch()
    }

    private func watch() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        // An upgrade or crash can leave switches off before we have any cached items.
        if apps.isEmpty && switches.needsRestore {
            guard switches.apply([]) else { return stop() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                if self?.grouping == true { self?.refresh() }
            }
        } else {
            refresh()
        }
    }

    func stop(quitting: Bool = false) {
        timer?.invalidate()
        timer = nil
        scanID += 1
        scanning = false
        revealed.removeAll()
        if !quitting {
            grouping = false
            UserDefaults.standard.set(false, forKey: "groupMenuApps")
        }
        message = switches.apply([]) ? nil : "Couldn’t restore icons. Allow access again or turn them on in System Settings → Menu Bar."
    }

    func retryRestore() {
        if switches.requestAccess() { stop() }
    }

    func refresh() {
        guard active, !scanning else { return }
        guard AXIsProcessTrusted() else {
            apps = []
            if grouping { stop() }
            return
        }
        scanning = true
        let request = scanID
        queue.async { [weak self] in
            let found = MenuApp.scan()
            DispatchQueue.main.async {
                guard let self, self.scanID == request else { return }
                self.scanning = false
                // Some apps stop exposing AXExtrasMenuBar while their switch is off.
                let retained = self.grouping ? self.switches.managedApps : []
                let cached = self.apps.filter { retained.contains($0.bundle) && $0.application != nil }
                self.apps = MenuVisibility.merge(found, cached: cached, process: \.pid)
                    .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                if self.grouping { self.syncVisibility() }
            }
        }
    }

    private func syncVisibility() {
        revealed = revealed.filter { $0.value > Date() }
        let ids = Set(apps.map(\.bundle)).subtracting(revealed.keys)
        var parents = [String: String]()
        for app in apps where ids.contains(app.bundle) { parents[app.bundle] = app.parent }
        if !AXIsProcessTrusted() || !switches.apply(ids, parents: parents) {
            stop()
            if message == nil { message = "Grouping stopped. Check folder access and the menu bar settings." }
        } else {
            let skipped = apps.filter { ids.contains($0.bundle) && !switches.managedApps.contains($0.bundle) }
            message = skipped.isEmpty ? nil : "No available menu bar switch for " + skipped.map(\.name).joined(separator: ", ") + "."
        }
    }

    func open(_ app: MenuApp) {
        // Give native menus and popovers a real anchor, then regroup on a later refresh.
        if grouping {
            revealed[app.bundle] = Date().addingTimeInterval(15)
            syncVisibility()
        }
        let wait = grouping
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + (wait ? 0.4 : 0)) {
            if !app.press(afterReveal: wait) {
                DispatchQueue.main.async {
                    if app.application?.activate(options: []) != true { NSSound.beep() }
                }
            }
        }
    }
}
