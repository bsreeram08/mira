import AppKit
import AVFoundation
import LayoutCore
import Speech
import SwiftUI

enum DictationKey: String, CaseIterable {
    case rightOption, rightCommand, function

    var title: String {
        switch self {
        case .rightOption: return "Right ⌥ Option"
        case .rightCommand: return "Right ⌘ Command"
        case .function: return "fn 🌐"
        }
    }
    var code: UInt16 {
        switch self {
        case .rightOption: return 61
        case .rightCommand: return 54
        case .function: return 63
        }
    }
    var modifier: NSEvent.ModifierFlags {
        switch self {
        case .rightOption: return .option
        case .rightCommand: return .command
        case .function: return []
        }
    }

    /// The low bits tell the key on the right from the one on the left.
    func isDown(_ event: NSEvent) -> Bool {
        switch self {
        case .rightOption: return event.modifierFlags.rawValue & 0x40 != 0
        case .rightCommand: return event.modifierFlags.rawValue & 0x10 != 0
        case .function: return event.modifierFlags.contains(.function)
        }
    }
}

enum SpeechModel: String, CaseIterable {
    case apple, tiny

    var title: String { self == .apple ? "Apple" : "TinyASR" }

    static let available = allCases.filter { model in
        switch model {
        case .apple:
            if #available(macOS 26, *) { return SpeechTranscriber.isAvailable }
            return false
        case .tiny:
            #if TINYASR
            return TinyTranscription.isAvailable
            #else
            return false
            #endif
        }
    }
}

/// Hold a key, speak, let go: the text is typed at the cursor, or shown to copy if there is none.
@MainActor
final class Dictation: ObservableObject {
    enum Stage: Equatable { case idle, listening, writing, done, problem(String) }

    @Published private(set) var stage = Stage.idle
    @Published private(set) var text = ""
    /// The last dictation. Only kept until Mira quits.
    @Published private(set) var last: String?
    @Published private(set) var status: String?
    @Published private(set) var languages: [Locale] = []

    @Published var isOn = UserDefaults.standard.bool(forKey: "dictation") {
        didSet {
            UserDefaults.standard.set(isOn, forKey: "dictation")
            update()
        }
    }
    @Published var trigger = DictationKey(rawValue: UserDefaults.standard.string(forKey: "dictationKey") ?? "") ?? .rightOption {
        didSet {
            UserDefaults.standard.set(trigger.rawValue, forKey: "dictationKey")
            abandon()
        }
    }
    @Published var model = Dictation.savedModel {
        didSet {
            guard model != oldValue else { return }
            UserDefaults.standard.set(model.rawValue, forKey: "dictationModel")
            abandon()
            languages = []
            language = Self.savedLanguage(for: model)
            prepare()
        }
    }
    /// Each model keeps its own, because they name languages differently.
    @Published var language = Dictation.savedLanguage(for: Dictation.savedModel) {
        didSet {
            guard language != oldValue else { return }
            UserDefaults.standard.set(language, forKey: Self.languageKey(for: model))
            abandon()
            prepare()
        }
    }
    @Published var tidies = UserDefaults.standard.object(forKey: "dictationTidies") as? Bool ?? true {
        didSet { UserDefaults.standard.set(tidies, forKey: "dictationTidies") }
    }

    private static let longest: TimeInterval = 300
    private var monitors: [Any] = []
    private var typingMonitor: Any?
    private var startTimer: Timer?
    private var stopTimer: Timer?
    private var hideTimer: Timer?
    private var panel: NSPanel?
    private var microphone: Microphone?
    private var transcription: Transcriber?
    private var format: AVAudioFormat?
    /// Starts turning a recording into text. Set once the model and language are ready.
    private var begin: ((@escaping @MainActor (String) -> Void) throws -> Transcriber)?
    private var preparation = 0
    /// Goes up with every recording, so a late answer to an old one is ignored.
    private var turn = 0

    var isSupported: Bool { !SpeechModel.available.isEmpty }

    private static var savedModel: SpeechModel {
        let saved = SpeechModel(rawValue: UserDefaults.standard.string(forKey: "dictationModel") ?? "") ?? .apple
        return SpeechModel.available.contains(saved) ? saved : SpeechModel.available.first ?? .apple
    }

    private static func languageKey(for model: SpeechModel) -> String {
        model == .apple ? "dictationLanguage" : "dictationTinyLanguage"
    }

    private static func savedLanguage(for model: SpeechModel) -> String {
        UserDefaults.standard.string(forKey: languageKey(for: model)) ?? (model == .apple ? "" : "en")
    }

    /// Call again once permission is given: macOS doesn't pass keys to a monitor made before that.
    func update() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        abandon()
        guard isOn, isSupported else { return }
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                MainActor.assumeIsolated { self?.changed(event) }
            },
            NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                MainActor.assumeIsolated { self?.changed(event) }
                return event
            },
        ].compactMap { $0 }
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined { askForMicrophone() }
        prepare()
    }

    private func askForMicrophone() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { log("dictation: microphone \($0 ? "allowed" : "not allowed")") }
        } else {
            let page = "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
            NSWorkspace.shared.open(URL(string: page)!)
        }
    }

    private func prepare() {
        guard isOn, isSupported else { return }
        preparation += 1
        let mine = preparation
        format = nil
        begin = nil
        status = "Getting the language ready…"
        switch model {
        case .apple: if #available(macOS 26, *) { prepareApple(mine) }
        case .tiny: prepareTiny(mine)
        }
    }

    private func prepareTiny(_ mine: Int) {
        #if TINYASR
        languages = TinyTranscription.languages
        let language = language
        Task {
            do {
                let model = try await TinyTranscription.load(language)
                guard mine == preparation else { return }
                begin = { try TinyTranscription(model: model, heard: $0) }
                format = TinyTranscription.format
                status = nil
                log("dictation: TinyASR \(language) ready")
            } catch {
                guard mine == preparation else { return }
                status = "Couldn't get the language ready: \(error)"
                log("dictation: couldn't prepare TinyASR \(language): \(error)")
            }
        }
        #endif
    }

    @available(macOS 26, *)
    private func prepareApple(_ mine: Int) {
        Task {
            do {
                if languages.isEmpty {
                    let all = await SpeechTranscriber.supportedLocales.sorted { Self.name($0) < Self.name($1) }
                    guard mine == preparation else { return }
                    languages = all
                }
                if language.isEmpty {
                    let match = await SpeechTranscriber.supportedLocale(equivalentTo: Locale.current)
                    guard mine == preparation else { return }
                    language = (match ?? Locale(identifier: "en_US")).identifier // Setting it prepares again.
                    return
                }
                let locale = Locale(identifier: language)
                let ready = try await Transcription.prepare(locale)
                guard mine == preparation else { return }
                begin = { Transcription(language: locale, heard: $0) }
                format = ready
                status = ready == nil ? "macOS can't transcribe this language." : nil
                log("dictation: \(language) \(ready == nil ? "unavailable" : "ready")")
            } catch {
                guard mine == preparation else { return }
                status = "Couldn't get the language ready: \(error.localizedDescription)"
                log("dictation: couldn't prepare \(language): \(error)")
            }
        }
    }

    static func name(_ locale: Locale) -> String {
        Locale.current.localizedString(forIdentifier: locale.identifier) ?? locale.identifier
    }

    // MARK: The key

    private func changed(_ event: NSEvent) {
        guard event.keyCode == trigger.code else {
            // Another modifier makes it a shortcut.
            if startTimer != nil || stage == .listening { abandon() }
            return
        }
        if trigger.isDown(event) { pressed(event) } else { released() }
    }

    private func pressed(_ event: NSEvent) {
        guard startTimer == nil, stage != .listening, stage != .writing,
              event.modifierFlags.intersection([.command, .option, .control, .shift]) == trigger.modifier else { return }
        // Typed keys are only watched while this one is held, to notice shortcuts. Which keys they are isn't looked at.
        typingMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] _ in
            MainActor.assumeIsolated { self?.abandon() }
        }
        startTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.startTimer = nil
                self?.listen()
            }
        }
    }

    private func released() {
        stopWatchingKeys()
        if stage == .listening { finish() }
    }

    private func stopWatchingKeys() {
        startTimer?.invalidate()
        startTimer = nil
        if let typingMonitor { NSEvent.removeMonitor(typingMonitor) }
        typingMonitor = nil
    }

    /// Drops the current recording without typing anything.
    private func abandon() {
        stopWatchingKeys()
        guard stage == .listening || stage == .writing else { return }
        stopRecording()
        transcription?.cancel()
        transcription = nil
        turn += 1
        hide()
    }

    // MARK: Recording

    private func listen() {
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            askForMicrophone()
            return show(.problem("Mira needs permission to use the microphone."))
        }
        guard let format, let begin else { return show(.problem(status ?? "Dictation isn't ready yet.")) }
        turn += 1
        let mine = turn
        text = ""
        let new: Transcriber
        do {
            new = try begin { [weak self] heard in
                if self?.turn == mine { self?.text = heard }
            }
        } catch {
            log("dictation: couldn't start: \(error)")
            return show(.problem("The speech model couldn't start."))
        }
        let recorder = Microphone()
        do {
            try recorder.start(format) { new.add($0) }
        } catch {
            new.cancel()
            log("dictation: couldn't record: \(error)")
            return show(.problem("Couldn't use the microphone."))
        }
        microphone = recorder
        transcription = new
        show(.listening)
        // In case macOS never says the key came up, as while a password is being typed.
        stopTimer = Timer.scheduledTimer(withTimeInterval: Self.longest, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.released() }
        }
        if let app = NSWorkspace.shared.frontmostApplication { askToDescribeItself(app) }
    }

    private func stopRecording() {
        stopTimer?.invalidate()
        microphone?.stop()
        microphone = nil
    }

    private func finish() {
        guard let current = transcription else { return }
        let mine = turn, app = NSWorkspace.shared.frontmostApplication, start = Date()
        let name = "\(model.title) \(language)", spoken = Locale(identifier: language)
        stage = .writing
        Task {
            // The end of the last word is still on its way when the key comes up.
            try? await Task.sleep(for: .milliseconds(150))
            guard mine == turn else { return }
            stopRecording()
            do {
                var result = try await current.finish()
                let heard = String(format: "%.2f", Date().timeIntervalSince(start))
                if #available(macOS 26, *), tidies, mine == turn, !result.isEmpty {
                    result = await tidy(result, in: spoken)
                }
                guard mine == turn else { return }
                transcription = nil
                let time = String(format: "%.2f", Date().timeIntervalSince(start))
                log("dictation: \(name), \(result.count) characters, \(time) s after the key came up (\(heard) s before tidying)")
                deliver(result, to: app)
            } catch {
                guard mine == turn else { return }
                transcription = nil
                log("dictation: failed: \(error)")
                show(.problem("That couldn't be transcribed."))
            }
        }
    }

    private func deliver(_ result: String, to app: NSRunningApplication?) {
        text = result
        guard !result.isEmpty else { return show(.problem("Nothing was heard.")) }
        last = result
        // If another app came forward in the meantime, the text isn't meant for it.
        guard let app, AXIsProcessTrusted(),
              app.processIdentifier == NSWorkspace.shared.frontmostApplication?.processIdentifier else { return show(.done) }
        switch cursor(in: app) {
        case .text:
            typeText(result)
            hide()
        case .unknown:
            // Type it, but leave it on screen for a while in case it went nowhere.
            typeText(result)
            show(.done, for: 8)
        case .none:
            show(.done)
        }
    }

    func copyLast() {
        guard let last else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(last, forType: .string)
    }

    // MARK: Panel

    private func show(_ new: Stage, for seconds: Double? = nil) {
        stage = new
        hideTimer?.invalidate()
        var time = seconds
        if case .problem = new { time = 4 }
        if let time {
            hideTimer = Timer.scheduledTimer(withTimeInterval: time, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.hide() }
            }
        }
        if panel == nil {
            let new = NSPanel(contentRect: NSRect(origin: .zero, size: DictationView.size),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            new.contentView = ClickableView(rootView: DictationView(dictation: self))
            new.isOpaque = false
            new.backgroundColor = .clear
            new.level = .floating
            new.hidesOnDeactivate = false
            new.isReleasedWhenClosed = false
            new.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel = new
        }
        guard let panel, !panel.isVisible else { return }
        let mouse = NSEvent.mouseLocation
        if let area = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: area.midX - panel.frame.width / 2, y: area.minY + 40))
        }
        panel.orderFrontRegardless()
    }

    func hide() {
        hideTimer?.invalidate()
        stage = .idle
        text = ""
        panel?.orderOut(nil)
    }
}

/// Lets the panel's buttons work on the first click, while another app stays in front.
private final class ClickableView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct DictationView: View {
    static let size = NSSize(width: 460, height: 190)
    @ObservedObject var dictation: Dictation

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                switch dictation.stage {
                case .listening: Label("Listening", systemImage: "mic.fill").foregroundStyle(.red)
                case .writing:
                    ProgressView().controlSize(.small)
                    Text("Writing")
                case .problem(let message): Label(message, systemImage: "exclamationmark.triangle")
                case .idle, .done: Label("Dictation", systemImage: "text.bubble")
                }
                Spacer()
                if dictation.stage == .done {
                    Button("Copy") {
                        dictation.copyLast()
                        dictation.hide()
                    }
                    Button("Close") { dictation.hide() }
                }
            }
            .font(.callout.weight(.medium))
            if !dictation.text.isEmpty {
                ViewThatFits(in: .vertical) {
                    words
                    ScrollViewReader { scroll in
                        ScrollView { words.id("words") }
                            .frame(height: 110)
                            .onAppear { scroll.scrollTo("words", anchor: .bottom) }
                            .onChange(of: dictation.text) { _ in scroll.scrollTo("words", anchor: .bottom) }
                    }
                }
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.separator))
        .frame(width: Self.size.width, height: Self.size.height, alignment: .bottom)
    }

    private var words: some View {
        Text(dictation.text).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct DictationSettings: View {
    @ObservedObject var dictation: Dictation

    var body: some View {
        if dictation.isSupported {
            Section {
                Toggle("Dictate while I hold a key", isOn: $dictation.isOn)
                if dictation.isOn {
                    Picker("Key", selection: $dictation.trigger) {
                        ForEach(DictationKey.allCases, id: \.self) { Text($0.title) }
                    }
                    if SpeechModel.available.count > 1 {
                        Picker("Speech model", selection: $dictation.model) {
                            ForEach(SpeechModel.available, id: \.self) { Text($0.title) }
                        }
                    }
                    Picker("Language", selection: $dictation.language) {
                        ForEach(dictation.languages, id: \.identifier) { Text(Dictation.name($0)).tag($0.identifier) }
                    }
                }
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    if let status = dictation.status { Text(status) }
                    Text("Hold the key, speak, then let go. The text is typed at the cursor, or shown to copy if there "
                         + "is none. The sound never leaves this Mac and isn't saved.")
                    if dictation.isOn, dictation.trigger == .function {
                        Text("Set the 🌐 key to Do Nothing in System Settings → Keyboard, or macOS reacts to it too.")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .multilineTextAlignment(.leading)
            }
            if dictation.isOn {
                Section {
                    Toggle("Take out “um”, repeats and false starts", isOn: $dictation.tidies)
                } footer: {
                    Text("Tidying needs Apple Intelligence. It can only remove words and change punctuation.")
                }
            }
        } else {
            Section { Text("Dictation needs macOS 26 or later and a Mac that supports Apple's speech model, "
                             + "or Mira built with TinyASR.") }
        }
    }
}
