import Combine
import LayoutCore
import SwiftUI

enum SettingsSection: String, CaseIterable {
    case windows = "Windows", mouse = "Mouse", displays = "Displays", files = "Files"
    case dictation = "Dictation", menuBar = "Menu Bar", general = "General"

    var symbol: (name: String, color: Color) {
        switch self {
        case .windows: return ("rectangle.split.2x1", .blue)
        case .mouse: return ("computermouse.fill", .purple)
        case .displays: return ("display", .indigo)
        case .files: return ("folder.fill", .orange)
        case .dictation: return ("waveform", .pink)
        case .menuBar: return ("menubar.rectangle", .teal)
        case .general: return ("gearshape.fill", .gray)
        }
    }
}

struct MainView: View {
    @ObservedObject var model: Model
    @State private var newName = ""
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 38, height: 38)
                    Text("Mira").font(.title2.bold())
                }
                .padding(.leading, 14).padding(.top, 16)
                List(SettingsSection.allCases, id: \.self, selection: $model.section) { item in
                    HStack(spacing: 9) {
                        Image(systemName: item.symbol.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 23, height: 23)
                            .background(item.symbol.color.gradient, in: RoundedRectangle(cornerRadius: 6))
                        Text(item.rawValue).font(.body)
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.sidebar)
            }
            .frame(width: 176)
            .background(.regularMaterial)
            Divider()

            VStack(alignment: .leading, spacing: 0) {
                Text(model.section.rawValue).font(.title.bold())
                    .padding(.top, 20).padding(.horizontal, 22)
                Form {
                    if !model.hasAccess && [.windows, .mouse, .dictation, .menuBar].contains(model.section) { access }
                    switch model.section {
                    case .windows: windows
                    case .mouse: mouse
                    case .displays: displays
                    case .files: files
                    case .dictation: DictationSettings(dictation: model.dictation)
                    case .menuBar: MenuBarSettings(model: model, icons: model.menuApps)
                    case .general: general
                    }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .id(model.section)
            }
        }
        .frame(width: 726, height: 572)
        .onReceive(clock) { _ in model.refresh() }
    }

    private var access: some View {
        Section {
            HStack {
                Label("Allow Mira to control other apps.", systemImage: "lock")
                Spacer()
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                Button("Allow…") { model.askForAccess() }
            }
        } footer: {
            Text("Windows, mouse, dictation and menu bar apps need permission. Choose Override System Protections for mouse and menu bar access.")
        }
    }

    private var windows: some View {
        Section {
            ForEach(Shortcut.all) { shortcut in
                HStack {
                    VStack(alignment: .leading) {
                        Text(shortcut.title).fontWeight(.medium)
                        Text("Press again · \(shortcut.again)").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    HStack(spacing: 4) {
                        ForEach(Array(model.modifiers + shortcut.label), id: \.self) { key in
                            Text(String(key)).font(.system(size: 14, weight: .medium, design: .rounded))
                                .frame(width: 26, height: 24)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(model.modifiers + shortcut.label)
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

private struct MenuBarSettings: View {
    @ObservedObject var model: Model
    @ObservedObject var icons: MenuApps

    var body: some View {
        Section {
            Toggle("Show Mira in the menu bar", isOn: $model.showsMenuBarIcon)
            if model.showsMenuBarIcon {
                Toggle("Open dashboard on click", isOn: $model.showsDashboard)
                if model.showsDashboard {
                    if #available(macOS 27, *) {
                        Toggle("Group app icons under Mira",
                               isOn: Binding(get: { icons.grouping }, set: icons.setGrouping))
                            .disabled(!model.hasAccess && !icons.grouping)
                    }
                }
            }
            if icons.needsRestore { Button("Restore Menu Bar Icons…") { icons.retryRestore() } }
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if let message = icons.message { Text(message).foregroundStyle(.orange) }
                if model.showsMenuBarIcon && model.showsDashboard {
                    Text("Right-click Mira for the usual controls. The dashboard shows app menus and live Mac stats.")
                    if #available(macOS 27, *) {
                        Text("Grouping changes other apps’ menu bar switches while Mira runs. Turn it off or quit Mira to restore them.")
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        Section("Dashboard preview") {
            StatsGrid()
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
