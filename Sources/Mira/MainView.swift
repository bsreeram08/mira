import Combine
import LayoutCore
import SwiftUI

struct MainView: View {
    @ObservedObject var model: Model
    @State private var newName = ""
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            if !model.hasAccess {
                Section {
                    HStack {
                        Label("Mira needs permission for windows and the mouse.", systemImage: "lock")
                        Spacer()
                        Button("Show in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                        }
                        Button("Allow…") { model.askForAccess() }
                    }
                } footer: {
                    Text("Everything else works without it. The mouse needs Override System Protections, not Choose Apps.")
                }
            }

            Section {
                ForEach(Shortcut.all) { shortcut in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(shortcut.title)
                            Text("Again: \(shortcut.again)").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(model.modifiers + shortcut.label).monospaced().foregroundStyle(.secondary)
                    }
                }
                Picker("Shortcut keys", selection: $model.commandShift) {
                    Text("⌃⌥ Control Option").tag(false)
                    Text("⇧⌘ Shift Command").tag(true)
                }
            } header: {
                Text("Windows")
            } footer: {
                if let message = model.windowMessage { Text(message) }
            }

            Section {
                Picker("Back side button", selection: $model.mouse.button4) { sideActions }
                Picker("Front side button", selection: $model.mouse.button5) { sideActions }
                Toggle("Reverse the mouse wheel, not the trackpad", isOn: $model.mouse.reverseWheel)
            } header: {
                Text("Mouse")
            } footer: {
                if let button = model.lastButton { Text("Mouse button \(button + 1) was pressed but not handled.") }
            }

            Section {
                HStack {
                    Text("External display")
                    Spacer()
                    ForEach(Side.allCases, id: \.self) { side in
                        Button(side.rawValue.capitalized) { model.place(side) }
                    }
                }
                HStack {
                    Text("Main display")
                    Spacer()
                    Button("Built-in") { model.makeMain(.builtin) }
                    Button("External") { model.makeMain(.external) }
                }
                ForEach(model.layouts, id: \.self) { name in
                    HStack {
                        Text(name)
                        Spacer()
                        Button("Apply") { model.apply(name) }
                        Button("Delete", role: .destructive) { model.delete(name) }
                    }
                }
                HStack {
                    TextField("Save this arrangement as", text: $newName, prompt: Text("Name")).onSubmit(save)
                    Button("Save", action: save).disabled(newName.isEmpty)
                }
            } header: {
                Text("Displays")
            } footer: {
                if let message = model.displayMessage { Text(message) }
            }
            .disabled(model.busy)

            Section {
                Picker("Output", selection: Binding(get: { model.output }, set: model.setOutput)) {
                    ForEach(model.outputs) { Text($0.name).tag($0.id) }
                }
                if let muted = model.micMuted {
                    Toggle("Mute microphone", isOn: Binding(get: { muted }, set: model.setMicMuted))
                }
            } header: {
                Text("Sound")
            } footer: {
                if let message = model.soundMessage { Text(message) }
            }

            Section("General") {
                Toggle("Keep this Mac awake", isOn: Binding(get: { model.keepsAwake }, set: model.setKeepsAwake))
                Toggle("Open at login", isOn: Binding(get: { model.opensAtLogin }, set: model.setOpensAtLogin))
                HStack {
                    Text("Closing this window keeps Mira running.").foregroundStyle(.secondary)
                    Spacer()
                    Button("Show Log") { NSWorkspace.shared.activateFileViewerSelecting([logFile]) }
                    Button("Quit Mira") { NSApp.terminate(nil) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 680)
        .onReceive(clock) { _ in model.refresh() }
    }

    private var sideActions: some View {
        ForEach(SideAction.allCases, id: \.self) { Text($0.title).tag($0) }
    }

    private func save() {
        if model.save(newName) { newName = "" }
    }
}
