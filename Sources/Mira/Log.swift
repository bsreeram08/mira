import Foundation

let logFile = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Mira.log")

/// Adds a line to ~/Library/Logs/Mira.log, starting over once it passes 1 MB.
func log(_ message: String) {
    let size = (try? FileManager.default.attributesOfItem(atPath: logFile.path)[.size] as? Int) ?? 0
    if size > 1_000_000 { try? FileManager.default.removeItem(at: logFile) }
    let line = Data("\(Date().formatted(.iso8601)) \(message)\n".utf8)
    if let handle = try? FileHandle(forWritingTo: logFile) {
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: line)
    } else {
        try? line.write(to: logFile)
    }
}
