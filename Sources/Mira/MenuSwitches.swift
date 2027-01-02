import AppKit
import LayoutCore

@MainActor
final class MenuSwitches {
    private let home = FileManager.default.homeDirectoryForCurrentUser
    private let bookmarkKey = "menuBarPreferencesFolder"
    private let container = "group.com.apple.controlcenter"
    private(set) var managedApps = Set<String>()
    private var folder: URL {
        home.appendingPathComponent("Library/Group Containers/\(container)/Library/Preferences", isDirectory: true)
    }
    private var recovery: URL { home.appendingPathComponent(".config/mira/menu-bar.json") }

    private func previous() throws -> Set<String> {
        guard FileManager.default.fileExists(atPath: recovery.path) else { return [] }
        return try JSONDecoder().decode(Set<String>.self, from: Data(contentsOf: recovery))
    }

    var needsRestore: Bool { (try? previous().isEmpty) != true }

    private func save(_ ids: Set<String>) throws {
        try FileManager.default.createDirectory(at: recovery.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(ids.sorted()).write(to: recovery, options: .atomic)
    }

    func requestAccess() -> Bool {
        let chooser = NSOpenPanel()
        chooser.canChooseFiles = false
        chooser.canChooseDirectories = true
        chooser.canCreateDirectories = false
        chooser.directoryURL = folder
        chooser.prompt = "Allow"
        chooser.message = "Select Control Center’s Preferences folder to let Mira turn off other apps’ menu bar switches. Mira restores them when you stop grouping or quit."
        NSApp.activate(ignoringOtherApps: true)
        guard chooser.runModal() == .OK, let selection = chooser.url,
              selection.standardizedFileURL.path == folder.standardizedFileURL.path else { return false }
        return bookmark(selection)
    }

    private func bookmark(_ url: URL) -> Bool {
        guard let token = try? url.bookmarkData(options: .withSecurityScope) else { return false }
        UserDefaults.standard.set(token, forKey: bookmarkKey)
        return true
    }

    func apply(_ apps: Set<String>, parents: [String: String] = [:]) -> Bool {
        do {
            let previous = try previous()
            if apps.isEmpty && previous.isEmpty {
                managedApps = []
                return true
            }
            guard let token = UserDefaults.standard.data(forKey: bookmarkKey) else { return false }
            var stale = false
            let url = try URL(resolvingBookmarkData: token, options: [.withoutUI, .withSecurityScope],
                              relativeTo: nil, bookmarkDataIsStale: &stale)
            guard url.standardizedFileURL.path == folder.standardizedFileURL.path else { return false }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if stale && !bookmark(url) { return false }

            let domain = url.appendingPathComponent(container).path as CFString
            let user = kCFPreferencesCurrentUser, host = kCFPreferencesAnyHost
            let key = "trackedApplications" as CFString
            managedApps = try MenuVisibility.apply(requested: apps, restoring: previous,
                                     ownID: Bundle.main.bundleIdentifier ?? "in.sreerams.mira", parents: parents, read: {
                guard CFPreferencesSynchronize(domain, user, host),
                      let buffer = CFPreferencesCopyValue(key, domain, user, host) as? Data else {
                    throw MenuVisibility.Failure.unsupportedFormat
                }
                return buffer
            }, write: { data in
                CFPreferencesSetValue(key, data as CFData, domain, user, host)
            }, remember: save)
            return !apps.isEmpty || !needsRestore
        } catch {
            log("menu bar grouping failed: \(error)")
            return false
        }
    }
}
