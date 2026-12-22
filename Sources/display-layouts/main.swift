import Foundation
import LayoutCore

let usage = """
Usage: display-layouts <command>

  show                             Show the current arrangement
  place left|right|above|below     Put the external display on that side of the built-in one
  main builtin|external            Choose the main display
  save <name>                      Save the current arrangement (replaces one with the same name)
  apply <name>                     Restore a saved arrangement
  list                             List saved arrangements
  delete <name>                    Delete a saved arrangement
"""

func run(_ args: [String]) throws {
    let store = Store()
    let value = args.dropFirst().joined(separator: " ")
    func current() throws -> [Screen] { try connectedDisplays().map(\.screen) }

    switch args.first {
    case "show" where args.count == 1:
        for s in try current() {
            print("\(s.builtin ? "Built-in" : "External"): \(s.mode.width)x\(s.mode.height) at (\(s.x), \(s.y)), "
                + "\(Int(s.mode.refreshRate.rounded())) Hz\(s.isMain ? ", main" : "")")
        }
    case "place":
        guard let side = Side(rawValue: value) else { throw LayoutError(usage) }
        try apply(place(current(), side))
        print("External display: \(side.rawValue)")
    case "main":
        guard let which = Which(rawValue: value) else { throw LayoutError(usage) }
        try apply(makeMain(current(), which))
        print("Main display: \(which.rawValue)")
    case "save":
        let name = try slug(value), screens = try current()
        try check(screens, against: screens)
        try store.save(screens, as: name)
        print("Saved \(name)")
    case "apply":
        let name = try slug(value)
        try apply(store.load(name))
        print("Applied \(name)")
    case "list" where args.count == 1:
        let names = store.names()
        print(names.isEmpty ? "No saved layouts" : names.joined(separator: "\n"))
    case "delete":
        let name = try slug(value)
        try store.delete(name)
        print("Deleted \(name)")
    case "help", "--help", "-h":
        print(usage)
    default:
        throw LayoutError(usage)
    }
}

do {
    try run(Array(CommandLine.arguments.dropFirst()))
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}
