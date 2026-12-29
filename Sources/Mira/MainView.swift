import Combine
import LayoutCore
import SwiftUI

struct MainView: View {
    @ObservedObject var model: Model
    @State var tab = "Windows"
    @State private var newName = ""
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: $tab) {
                ForEach(["Windows", "Mouse", "Displays", "Files", "Dictation", "General"], id: \.self) { Text($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding([.horizontal, .top], 20)

            Form {
                if !model.hasAccess { access }
                switch tab {
                case "Mouse": mouse
                case "Displays": displays
                case "Files": files
                case "Dictation": DictationSettings(dictation: model.dictation)
                case "General": general
                default: windows
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 520, height: 640)
        .onReceive(clock) { _ in model.refresh() }
    }

    private var access: some View {
        Section {
            HStack {
                Label("Mira needs permission for windows, mouse and dictation.", systemImage: "lock")
                Spacer()
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                Button("Allow…") { model.askForAccess() }
            }
        } footer: {
            Text("Everything else works without it. The mouse needs Override System Protections, not Choose Apps.")
        }
    }

    private var windows: some View {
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
        } footer: {
            if let message = model.windowMessage { Text(message) }
        }
    }

    // MARK: Mouse

    @ViewBuilder private var mouse: some View {
        let ready = model.logitech?.ready == true
        if let device = model.logitech {
            Section(device.name) {
                if let battery = device.battery {
                    LabeledContent("Battery", value: "\(battery)%\(device.charging ? ", charging" : "")")
                }
                if let speeds = device.speeds {
                    let speed = model.mouse.pointerSpeed ?? device.speed ?? speeds.lowerBound
                    SettingSlider(title: "Pointer speed", value: speed, range: speeds, step: device.speedStep,
                                  label: { "\($0) DPI" }) { model.mouse.pointerSpeed = $0 }
                }
                if let current = device.wheelMode {
                    let mode = model.mouse.wheelMode ?? current
                    Picker("Main wheel", selection: Binding(get: { mode }, set: { model.mouse.wheelMode = $0 })) {
                        ForEach(WheelMode.allCases, id: \.self) { Text($0.title) }
                    }
                    if mode == .smart {
                        SettingSlider(title: "Speed needed to spin freely",
                                      value: model.mouse.smartWheelForce ?? device.wheelForce, range: 1...49, step: 1,
                                      label: { "\($0)" }) { model.mouse.smartWheelForce = $0 }
                    }
                }
            }
        }
        Section {
            action(.back)
            action(.forward)
            // Shown without a mouse too, so they can be chosen at any time.
            if !ready || model.logitech?.hasGestureButton == true { ForEach(MouseInput.gestures) { action($0) } }
            if !ready || model.logitech?.hasWheelButton == true { action(.wheelButton) }
        } header: {
            Text("Buttons")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if model.logitech == nil {
                    Text("No Logitech mouse is connected over Bluetooth. The thumb button and the button behind the "
                         + "wheel start working when one connects.")
                } else if !ready {
                    Text("Waiting for the mouse to answer.")
                }
                if let button = model.lastButton { Text("Mouse button \(button + 1) was pressed but not handled.") }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
        }
        Section("Wheels") {
            Toggle("Smooth scrolling", isOn: $model.mouse.smoothScroll)
            if model.mouse.smoothScroll {
                SettingSlider(title: "Scroll speed", value: model.mouse.scrollSpeed, range: 1...10, step: 1,
                              label: { "\($0)" }) { model.mouse.scrollSpeed = $0 }
                SettingSlider(title: "Glide", value: model.mouse.scrollGlide, range: 1...10, step: 1,
                              label: { "\($0)" }) { model.mouse.scrollGlide = $0 }
            }
            Picker("Thumb wheel", selection: $model.mouse.thumbWheel) {
                ForEach(ThumbWheelUse.allCases, id: \.self) { Text($0.title) }
            }
            Toggle("Reverse the thumb wheel", isOn: $model.mouse.reverseThumbWheel)
            Toggle("Reverse the main wheel, not the trackpad", isOn: $model.mouse.reverseWheel)
        }
    }

    private func action(_ input: MouseInput) -> some View {
        Picker(input.title, selection: $model.mouse[input]) {
            ForEach(MouseAction.allCases) { Text($0.title).tag($0) }
        }
    }

    // MARK: Displays

    @ViewBuilder private var displays: some View {
        if model.builtinBrightness != nil || model.externalBrightness != nil {
            Section("Brightness") {
                if let value = model.builtinBrightness { brightness("Built-in", value, external: false) }
                if let value = model.externalBrightness { brightness("External", value, external: true) }
            }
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
        } footer: {
            if let message = model.displayMessage { Text(message) }
        }
        .disabled(model.busy)
    }

    private func brightness(_ title: String, _ value: Double, external: Bool) -> some View {
        SettingSlider(title: title, value: Int((value * 100).rounded()), range: 0...100, step: 1,
                      label: { "\($0)%" }) { model.setBrightness(Double($0) / 100, external: external) }
    }

    private func save() {
        if model.save(newName) { newName = "" }
    }

    // MARK: Files

    @ViewBuilder private var files: some View {
        Section {
            Toggle("Move files in Finder with ⌘X and ⌘V", isOn: $model.cutsFiles)
        } footer: {
            Text("Files stay where they are until you paste. ⌘Z in Finder undoes the move.")
        }
        Section {
            Toggle("Show the shelf when I drag a file", isOn: $model.shelfOnDrag)
            LabeledContent("Show or hide the shelf") {
                HStack {
                    Text(model.modifiers + Shortcut.shelfLabel).monospaced()
                    Button("Show Shelf") { model.shelf.show() }
                }
            }
        } footer: {
            Text("The shelf holds files, links and text while you find where they go. It empties when Mira quits.")
        }
    }

    // MARK: General

    @ViewBuilder private var general: some View {
        Section {
            Picker("Sound output", selection: Binding(get: { model.output }, set: model.setOutput)) {
                ForEach(model.outputs) { Text($0.name).tag($0.id) }
            }
            if let muted = model.micMuted {
                Toggle("Mute microphone", isOn: Binding(get: { muted }, set: model.setMicMuted))
            }
        } footer: {
            if let message = model.soundMessage { Text(message) }
        }
        Section {
            LabeledContent("Color picker") { Button("Pick a Color") { model.pickColor() } }
            LabeledContent("Lock the keyboard to clean it") { Button("Lock Keyboard") { model.cleanKeyboard() } }
        } footer: {
            if let message = model.generalMessage { Text(message) }
        }
        Section {
            Toggle("Keep this Mac awake", isOn: Binding(get: { model.keepsAwake }, set: model.setKeepsAwake))
            Toggle("Show in the menu bar", isOn: $model.showsMenuBarIcon)
            Toggle("Open at login", isOn: Binding(get: { model.opensAtLogin }, set: model.setOpensAtLogin))
            HStack {
                Text("Closing this window keeps Mira running.").foregroundStyle(.secondary)
                Spacer()
                Button("Show Log") { NSWorkspace.shared.activateFileViewerSelecting([logFile]) }
                Button("Quit Mira") { NSApp.terminate(nil) }
            }
        }
    }
}

/// A slider that applies its value when let go, so the mouse isn't sent every value on the way.
struct SettingSlider: View {
    let title: String
    let value: Int
    let range: ClosedRange<Int>
    let step: Int
    let label: (Int) -> String
    let apply: (Int) -> Void
    @State private var dragged: Double?

    var body: some View {
        let shown = dragged ?? Double(value)
        LabeledContent(title) {
            HStack {
                Slider(value: Binding(get: { shown }, set: { dragged = $0 }),
                       in: Double(range.lowerBound)...Double(range.upperBound)) { editing in
                    if !editing, let final = dragged {
                        dragged = nil
                        apply(rounded(final))
                    }
                }
                .frame(width: 180)
                Text(label(rounded(shown))).monospacedDigit().frame(width: 72, alignment: .trailing)
            }
        }
    }

    private func rounded(_ x: Double) -> Int {
        min(range.lowerBound + Int(((x - Double(range.lowerBound)) / Double(step)).rounded()) * step, range.upperBound)
    }
}
