import AppKit
import Carbon.HIToolbox

/// Makes ⌘X and ⌘V move files in Finder, using Finder's own Copy and Move Item Here, so Finder does the moving and
/// ⌘Z undoes it. The two shortcuts are only registered while Finder is in front.
@MainActor
final class FinderCut {
    private lazy var shortcuts = HotKeys(signature: 0x4D49_4643) { [weak self] index in // "MIFC"
        MainActor.assumeIsolated { index == 0 ? self?.cut() : self?.paste() }
    }
    private var observer: NSObjectProtocol?
    /// The clipboard's change number after our cut. If it has changed since, something else was copied.
    private var cutChange: Int?

    func enable(_ on: Bool) {
        if on, observer == nil {
            observer = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.update() }
                }
            update()
        } else if !on, let old = observer {
            NSWorkspace.shared.notificationCenter.removeObserver(old)
            observer = nil
            cutChange = nil
            shortcuts.clear()
        }
    }

    private var finder: NSRunningApplication? {
        let app = NSWorkspace.shared.frontmostApplication
        return app?.bundleIdentifier == "com.apple.finder" ? app : nil
    }

    private func update() {
        if finder != nil {
            let taken = shortcuts.register([kVK_ANSI_X, kVK_ANSI_V], modifiers: cmdKey)
            if !taken.isEmpty { log("finder: another app has ⌘X or ⌘V") }
        } else {
            shortcuts.clear()
        }
    }

    private func cut() {
        guard let finder else { return }
        // Renaming a file or searching: cut the text as usual.
        if isEditingText(finder) { return press(kVK_ANSI_X, .maskCommand, finder) }
        let board = NSPasteboard.general, before = board.changeCount
        cutChange = nil
        press(kVK_ANSI_C, .maskCommand, finder)
        waitForCopy(board, before, tries: 20)
    }

    private func waitForCopy(_ board: NSPasteboard, _ before: Int, tries: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            if board.changeCount != before {
                if board.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) {
                    self.cutChange = board.changeCount
                    log("finder: cut \(board.pasteboardItems?.count ?? 0) item(s)")
                }
            } else if tries > 0 {
                self.waitForCopy(board, before, tries: tries - 1)
            } else {
                log("finder: nothing was cut")
                NSSound.beep()
            }
        }
    }

    private func paste() {
        guard let finder else { return }
        if let change = cutChange, change == NSPasteboard.general.changeCount, !isEditingText(finder) {
            cutChange = nil
            press(kVK_ANSI_V, [.maskCommand, .maskAlternate], finder)
            log("finder: moved")
        } else {
            press(kVK_ANSI_V, .maskCommand, finder)
        }
    }

    private func isEditingText(_ app: NSRunningApplication) -> Bool {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.5)
        var focused: CFTypeRef?, role: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID(),
              AXUIElementCopyAttributeValue(focused as! AXUIElement, kAXRoleAttribute as CFString, &role) == .success
        else { return false }
        return [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role as? String ?? "")
    }

    /// Sent straight to Finder, so it doesn't trigger our own shortcuts again.
    private func press(_ code: Int, _ flags: CGEventFlags, _ app: NSRunningApplication) {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: down)
            event?.flags = flags
            event?.postToPid(app.processIdentifier)
        }
    }
}
