import Foundation
import CoreFoundation

/// A reversible edit to Control Center's trackedApplications value.
public struct MenuVisibility {
    public enum Failure: Error { case unsupportedFormat, duplicateSwitch, changedDuringUpdate }
    public let replacement: Data?
    public let grouped: Set<String>
    public let managedApps: Set<String>

    /// Replace all entries for a process together, including when the number of icons changes.
    public static func merge<Item>(_ found: [Item], cached: [Item], process: KeyPath<Item, Int32>) -> [Item] {
        let scanned = Set(found.map { $0[keyPath: process] })
        return found + cached.filter { !scanned.contains($0[keyPath: process]) }
    }

    public init(data: Data, requested: Set<String>, restoring: Set<String>, ownID: String,
                parents: [String: String] = [:]) throws {
        var format = PropertyListSerialization.PropertyListFormat.binary
        let root = try PropertyListSerialization.propertyList(from: data, format: &format)
        guard format == .binary, var records = root as? [Any], records.count % 2 == 0 else {
            throw Failure.unsupportedFormat
        }

        var indices: [String: Int] = [:]
        var owners: [String: Set<String>] = [:]
        var protected = Set<String>()
        // The plist contains alternating identity and settings dictionaries.
        for index in records.indices where index % 2 == 1 {
            guard let key = records[index - 1] as? [String: [String: String]], key.count == 1,
                  let id = key["bundle"]?["_0"], !id.isEmpty, id != ownID, !id.hasPrefix("com.apple.") else { continue }
            guard indices.updateValue(index, forKey: id) == nil else { throw Failure.duplicateSwitch }
            let settings = records[index] as? [String: Any]
            for location in settings?["menuItemLocations"] as? [[String: Any]] ?? [] {
                guard let bundle = (location["bundle"] as? [String: String])?["_0"] else { continue }
                if bundle == ownID || bundle.hasPrefix("com.apple.") { protected.insert(id) }
                owners[bundle, default: []].insert(id)
            }
        }

        // Prefer an exact match. A helper may be listed under its host app, or packaged
        // inside the host without a separate switch. Never choose between ambiguous owners.
        var matches: [String: String] = [:]
        for app in requested where app != ownID && !app.hasPrefix("com.apple.") {
            if indices[app] != nil {
                matches[app] = app
            } else if let candidates = owners[app] {
                if candidates.count == 1 { matches[app] = candidates.first }
            } else if let parent = parents[app], indices[parent] != nil {
                matches[app] = parent
            }
        }
        let wanted = Set(matches.values).subtracting(protected)
        var managed = Set<String>()
        var changed = false
        for (id, index) in indices where wanted.contains(id) || restoring.contains(id) {
            guard var settings = records[index] as? [String: Any],
                  let current = settings["isAllowed"], CFGetTypeID(current as CFTypeRef) == CFBooleanGetTypeID(),
                  let visible = current as? Bool else { throw Failure.unsupportedFormat }

            // An invisible icon we didn't hide belongs to the user. Never claim it.
            guard visible || restoring.contains(id) else { continue }
            if wanted.contains(id) { managed.insert(id) }
            let show = !managed.contains(id)
            if visible != show {
                settings["isAllowed"] = show
                records[index] = settings
                changed = true
            }
        }
        // A missing switch may reappear after an app update. Don't discard its recovery record.
        managedApps = Set(matches.compactMap { managed.contains($0.value) ? $0.key : nil })
        grouped = managed.union(restoring.subtracting(indices.keys))
        replacement = changed ? try PropertyListSerialization.data(fromPropertyList: records, format: format, options: 0) : nil
    }

    /// Persist the recovery list before the system edit. On a failed write or verification,
    /// leave enough information to recover both the old and the newly hidden icons.
    @discardableResult
    public static func apply(requested: Set<String>, restoring: Set<String>, ownID: String, parents: [String: String] = [:],
                             read: () throws -> Data, write: (Data) throws -> Void,
                             remember: (Set<String>) throws -> Void) throws -> Set<String> {
        let source = try read()
        let edit = try Self(data: source, requested: requested, restoring: restoring, ownID: ownID, parents: parents)
        let pending = restoring.union(edit.grouped)
        if let replacement = edit.replacement {
            guard try read() == source else { throw Failure.changedDuringUpdate }
            if pending != restoring { try remember(pending) }
            try write(replacement)
            guard try read() == replacement else { throw Failure.changedDuringUpdate }
        }
        if pending != edit.grouped { try remember(edit.grouped) }
        return edit.managedApps
    }
}
