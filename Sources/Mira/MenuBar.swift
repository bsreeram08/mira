import AppKit
import SwiftUI
import LayoutCore

/// The menu bar icon, with the things worth reaching without opening the window.
@MainActor
final class MenuBar: NSObject, NSMenuDelegate, NSPopoverDelegate {
    private let model: Model
    private let openWindow: () -> Void
    private var item: NSStatusItem?
    private let menu = NSMenu()
    private let popover = NSPopover()

    init(model: Model, openWindow: @escaping () -> Void) {
        self.model = model
        self.openWindow = openWindow
        super.init()
        menu.delegate = self
        popover.delegate = self
        popover.behavior = .transient
    }

    func show(_ visible: Bool, dashboard: Bool) {
        popover.close()
        if visible, item == nil {
            let new = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            new.button?.image = Self.icon()
            new.button?.setAccessibilityLabel("Mira")
            item = new
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak new] in
                let window = new?.button?.window
                log("menu bar: icon at \(window?.frame ?? .zero), on screen \(window?.occlusionState.contains(.visible) ?? false)")
            }
        } else if !visible, let old = item {
            NSStatusBar.system.removeStatusItem(old)
            item = nil
        }
        item?.menu = dashboard ? nil : menu
        if dashboard {
            item?.button?.target = self
            item?.button?.action = #selector(clicked)
            item?.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        item?.button?.toolTip = dashboard ? "Mira Dashboard · Right-click for controls" : "Mira"
    }

    @objc private func clicked() {
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            showControls()
        } else if popover.isShown {
            popover.close()
        } else {
            showDashboard()
        }
    }

    private func showControls() {
        popover.close()
        guard let button = item?.button else { return }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY), in: button)
    }

    private func showDashboard() {
        guard let button = item?.button else { return }
        model.refresh()
        model.menuApps.refresh()
        let view = Dashboard(model: model, icons: model.menuApps,
                             controls: { [weak self] in self?.showControls() },
                             settings: { [weak self] in
                                 self?.popover.close()
                                 self?.model.section = .menuBar
                                 self?.openWindow()
                             },
                             open: { [weak self] app in
                                 self?.popover.close()
                                 self?.model.menuApps.open(app)
                             })
        let controller = NSHostingController(rootView: view)
        controller.sizingOptions = [.preferredContentSize]
        popover.contentViewController = controller
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    func popoverDidClose(_ notification: Notification) {
        // Release the hosting view and cancel its sampling task even when clicking outside.
        if !popover.isShown { popover.contentViewController = nil }
    }

    // Built each time it opens, so it always shows the current state.
    func menuNeedsUpdate(_ menu: NSMenu) {
        model.refresh()
        model.readBattery()
        menu.removeAllItems()

        if !model.showsDashboard {
            menu.addItem(ActionItem("Enable Dashboard") { [weak self] in
                self?.model.showsDashboard = true
                DispatchQueue.main.async { self?.showDashboard() }
            })
            menu.addItem(.separator())
        }
        if !model.hasAccess {
            menu.addItem(ActionItem("Allow Windows and Mouse…") { [model] in model.askForAccess() })
            menu.addItem(.separator())
        }
        if let mouse = model.logitech, let battery = mouse.battery {
            menu.addItem(NSMenuItem(title: "\(mouse.name): \(battery)%\(mouse.charging ? ", charging" : "")",
                                    action: nil, keyEquivalent: ""))
            menu.addItem(.separator())
        }

        menu.addItem(submenu("Window", Shortcut.all.map { shortcut in
            ActionItem("\(shortcut.title)   \(model.modifiers)\(shortcut.label)") { [model] in model.move(shortcut.move) }
        }))
        var displays: [NSMenuItem] = model.layouts.map { name in ActionItem(name) { [model] in model.apply(name) } }
        if !displays.isEmpty { displays.append(.separator()) }
        displays += Side.allCases.map { side in
            ActionItem("External Display: \(side.rawValue.capitalized)") { [model] in model.place(side) }
        }
        menu.addItem(submenu("Displays", displays))
        menu.addItem(submenu("Sound Output", model.outputs.map { output in
            ActionItem(output.name, on: output.id == model.output) { [model] in model.setOutput(output.id) }
        }))
        menu.addItem(.separator())

        if let muted = model.micMuted {
            menu.addItem(ActionItem("Mute Microphone", on: muted) { [model] in model.setMicMuted(!muted) })
        }
        menu.addItem(ActionItem("Keep Awake", on: model.keepsAwake) { [model] in model.setKeepsAwake(!model.keepsAwake) })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Shelf   \(model.modifiers)\(Shortcut.shelfLabel)") { [model] in model.shelf.toggle() })
        if model.dictation.last != nil {
            menu.addItem(ActionItem("Copy Last Dictation") { [model] in model.dictation.copyLast() })
        }
        menu.addItem(ActionItem("Pick a Color") { [model] in model.pickColor() })
        menu.addItem(ActionItem("Clean Keyboard") { [model] in model.cleanKeyboard() })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Open Mira…") { [openWindow] in openWindow() })
        menu.addItem(ActionItem("Quit Mira") { NSApp.terminate(nil) })
    }

    private func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        items.forEach(menu.addItem)
        parent.submenu = menu
        return parent
    }

    /// The eye from the app icon, as a template so macOS colours it to suit the menu bar.
    static func icon() -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 16), flipped: false) { _ in
            NSColor.black.set()
            let eye = NSBezierPath()
            eye.move(to: NSPoint(x: 1, y: 8))
            eye.curve(to: NSPoint(x: 19, y: 8), controlPoint1: NSPoint(x: 5.5, y: 15.5), controlPoint2: NSPoint(x: 14.5, y: 15.5))
            eye.curve(to: NSPoint(x: 1, y: 8), controlPoint1: NSPoint(x: 14.5, y: 0.5), controlPoint2: NSPoint(x: 5.5, y: 0.5))
            eye.close()
            eye.lineWidth = 1.5
            eye.lineJoinStyle = .round
            eye.stroke()
            let star = NSBezierPath()
            let center = NSPoint(x: 10, y: 8)
            for i in 0..<8 {
                let angle = CGFloat(i) * .pi / 4, radius: CGFloat = i % 2 == 0 ? 4 : 1.5
                let point = NSPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                if i == 0 { star.move(to: point) } else { star.line(to: point) }
            }
            star.close()
            star.fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}

/// A menu item that runs a closure.
final class ActionItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, on: Bool = false, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(chosen), keyEquivalent: "")
        target = self
        state = on ? .on : .off
    }

    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func chosen() { run() }
}
