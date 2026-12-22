import Carbon.HIToolbox
import LayoutCore

struct Shortcut: Identifiable {
    let move: WindowMove
    let code: Int
    let label: String
    let title: String
    let again: String
    var id: String { move.rawValue }

    static let all = [
        Shortcut(move: .left, code: kVK_LeftArrow, label: "←", title: "Left half", again: "Moves to the display on the left"),
        Shortcut(move: .right, code: kVK_RightArrow, label: "→", title: "Right half", again: "Moves to the display on the right"),
        Shortcut(move: .up, code: kVK_UpArrow, label: "↑", title: "Top half", again: "Moves to the display above"),
        Shortcut(move: .down, code: kVK_DownArrow, label: "↓", title: "Bottom half", again: "Moves to the display below"),
        Shortcut(move: .fill, code: kVK_Return, label: "↩", title: "Fill the screen", again: "Restores the window"),
        Shortcut(move: .leftSide, code: kVK_ANSI_L, label: "L", title: "Left side", again: "Stays on this display"),
    ]
    static let shelfCode = kVK_ANSI_S
    static let shelfLabel = "S"
}
