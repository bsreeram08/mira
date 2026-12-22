import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ShelfItem: Identifiable, Equatable {
    enum Content: Equatable { case file(URL), link(URL), text(String) }
    let id = UUID()
    let content: Content

    var title: String {
        switch content {
        case .file(let url): return url.lastPathComponent
        case .link(let url): return url.absoluteString
        case .text(let text): return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
    var icon: NSImage {
        switch content {
        case .file(let url): return NSWorkspace.shared.icon(forFile: url.path)
        case .link: return NSImage(systemSymbolName: "link", accessibilityDescription: "Link")!
        case .text: return NSImage(systemSymbolName: "text.alignleft", accessibilityDescription: "Text")!
        }
    }
    var writer: NSPasteboardWriting {
        switch content {
        case .file(let url), .link(let url): return url as NSURL
        case .text(let text): return text as NSString
        }
    }
    var provider: NSItemProvider {
        switch content {
        case .file(let url), .link(let url): return NSItemProvider(object: url as NSURL)
        case .text(let text): return NSItemProvider(object: text as NSString)
        }
    }
}

/// A small floating panel to park files, links and text on. It only remembers where files are, so it never moves,
/// copies or deletes them, and it empties when Mira quits.
@MainActor
final class Shelf: ObservableObject {
    @Published private(set) var items: [ShelfItem] = []
    private var panel: NSPanel?
    private var monitors: [Any] = []
    private var dragChange = NSPasteboard(name: .drag).changeCount
    private var openedByDrag = false

    /// Whether the shelf appears by itself when a file is dragged.
    func watchDrags(_ on: Bool) {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        guard on else { return }
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] _ in
                MainActor.assumeIsolated { self?.dragged() }
            },
            NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
                // Leaves time for a drop to arrive.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self?.dragEnded() }
            },
        ].compactMap { $0 }
    }

    private func dragged() {
        // The drag clipboard changes once when a drag begins, so dragging windows or selecting text doesn't count.
        let board = NSPasteboard(name: .drag)
        guard board.changeCount != dragChange else { return }
        dragChange = board.changeCount
        guard panel?.isVisible != true, board.types?.contains(.fileURL) == true else { return }
        openedByDrag = true
        show()
    }

    private func dragEnded() {
        if openedByDrag, items.isEmpty { hide() }
        openedByDrag = false
    }

    func toggle() { panel?.isVisible == true ? hide() : show() }

    func hide() { panel?.orderOut(nil) }

    func show() {
        if panel == nil {
            let new = NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .nonactivatingPanel, .utilityWindow],
                              backing: .buffered, defer: false)
            new.title = "Shelf"
            new.contentViewController = NSHostingController(rootView: ShelfView(shelf: self))
            new.level = .floating
            new.hidesOnDeactivate = false
            new.isReleasedWhenClosed = false
            new.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel = new
        }
        guard let panel else { return }
        // The right edge of the screen the pointer is on, level with the pointer.
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main {
            let area = screen.visibleFrame, size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: area.maxX - size.width - 12,
                                         y: min(max(mouse.y - size.height / 2, area.minY + 12), area.maxY - size.height - 12)))
        }
        panel.orderFrontRegardless()
    }

    func add(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.canLoadObject(ofClass: URL.self) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    DispatchQueue.main.async { self.add(url.isFileURL ? .file(url.standardizedFileURL) : .link(url)) }
                }
            } else if provider.canLoadObject(ofClass: String.self) {
                _ = provider.loadObject(ofClass: String.self) { text, _ in
                    guard let text, !text.isEmpty else { return }
                    DispatchQueue.main.async { self.add(.text(text)) }
                }
            }
        }
        return !providers.isEmpty
    }

    func add(_ content: ShelfItem.Content) {
        guard !items.contains(where: { $0.content == content }) else { return }
        items.append(ShelfItem(content: content))
    }

    func remove(_ item: ShelfItem) { items.removeAll { $0.id == item.id } }
    func clear() { items = [] }

    /// Puts everything on the clipboard, ready to paste into Finder or a message.
    func copyAll() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects(items.map(\.writer))
    }
}

struct ShelfView: View {
    @ObservedObject var shelf: Shelf
    @State private var targeted = false

    var body: some View {
        VStack(spacing: 8) {
            if shelf.items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down").font(.largeTitle)
                    Text("Drop files, links or text")
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(shelf.items) { item in
                            HStack {
                                Image(nsImage: item.icon).resizable().scaledToFit().frame(width: 28, height: 28)
                                Text(item.title).lineLimit(1).truncationMode(.middle)
                                Spacer(minLength: 0)
                                Button { shelf.remove(item) } label: { Image(systemName: "xmark.circle.fill") }
                                    .buttonStyle(.plain).foregroundStyle(.secondary).help("Take off the shelf")
                            }
                            .padding(4)
                            .contentShape(Rectangle())
                            .onDrag { item.provider }
                            .help(item.title)
                        }
                    }
                }
                HStack {
                    Button("Copy All") { shelf.copyAll() }
                    Spacer()
                    Button("Clear") { shelf.clear() }
                }
            }
        }
        .padding(10)
        .frame(width: 240, height: 280)
        .background(targeted ? Color.accentColor.opacity(0.2) : .clear)
        .onDrop(of: [.fileURL, .url, .text], isTargeted: $targeted) { shelf.add($0) }
    }
}
