import Foundation
import LayoutCore

/// Saved display arrangements, one JSON file each.
struct Store {
    private let folder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/display-layouts/layouts")

    private func file(_ name: String) -> URL { folder.appendingPathComponent("\(name).json") }

    func names() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.map { $0.deletingPathExtension().lastPathComponent }.sorted()
    }

    func load(_ name: String) throws -> [Screen] {
        guard names().contains(name) else { throw LayoutError("No layout called '\(name)'.") }
        return try JSONDecoder().decode([Screen].self, from: Data(contentsOf: file(name)))
    }

    func save(_ screens: [Screen], as name: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(screens).write(to: file(name), options: .atomic)
    }

    func delete(_ name: String) throws {
        guard names().contains(name) else { throw LayoutError("No layout called '\(name)'.") }
        try FileManager.default.removeItem(at: file(name))
    }
}
