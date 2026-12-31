import AVFoundation
import LayoutCore
#if TINYASR
import TinyASR

/// Turns speech into text with TinyASR, a small open model that comes with Mira. Everything happens on this Mac.
final class TinyTranscription: Transcriber, @unchecked Sendable {
    /// Language codes, and the model file each one is in.
    private static let files = ["en": "en-ru-uk", "ta": "ta-te-kn-ml"]
    static let languages = files.keys.sorted().map(Locale.init(identifier:))
    static let isAvailable = files.values.allSatisfy { path($0, "tzf") != nil } && path("silero_vad", "onnx") != nil
    static let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)

    final class Model {
        fileprivate let pointer: OpaquePointer
        fileprivate let language: String

        fileprivate init(_ language: String) throws {
            guard let file = files[language], let model = path(file, "tzf"), let voice = path("silero_vad", "onnx") else {
                throw LayoutError("The speech model is missing.")
            }
            var problem = [CChar](repeating: 0, count: 512)
            guard let pointer = tinyasr_load_file(model, voice, &problem, problem.count) else {
                throw LayoutError(String(cString: problem))
            }
            tinyasr_set_threads(pointer, 4)
            self.pointer = pointer
            self.language = language
        }

        deinit { tinyasr_free(pointer) }
    }

    /// Loading takes a moment, so it's done ahead of the first recording.
    static func load(_ language: String) async throws -> Model {
        try await Task.detached(priority: .userInitiated) { try Model(language) }.value
    }

    private static func path(_ name: String, _ type: String) -> String? {
        Bundle.main.path(forResource: name, ofType: type, inDirectory: "TinyASR")
    }

    private let model: Model
    private let heard: @MainActor (String) -> Void
    /// The library's objects are only used here, one call at a time.
    private let queue = DispatchQueue(label: "in.sreerams.mira.tinyasr", qos: .userInitiated)
    /// Gives the text while speaking.
    private let live: OpaquePointer
    /// Hears the same sound with more context, and gives the text that is typed.
    private let careful: OpaquePointer
    private var settled: [String] = []
    private var words: [String] = []
    private var isCancelled = false

    /// `heard` gets the text so far, on the main thread.
    init(model: Model, heard: @escaping @MainActor (String) -> Void) throws {
        var problem = [CChar](repeating: 0, count: 512)
        guard let live = tinyasr_session_new(model.pointer, model.language, nil, 0, 0, &problem, problem.count) else {
            throw LayoutError(String(cString: problem))
        }
        guard let careful = tinyasr_file_new(model.pointer, model.language, 0, &problem, problem.count) else {
            tinyasr_session_free(live)
            throw LayoutError(String(cString: problem))
        }
        self.model = model
        self.heard = heard
        self.live = live
        self.careful = careful
    }

    deinit {
        tinyasr_session_free(live)
        tinyasr_file_free(careful)
    }

    func add(_ buffer: AVAudioPCMBuffer) {
        guard let sound = buffer.floatChannelData?[0] else { return }
        let samples = Array(UnsafeBufferPointer(start: sound, count: Int(buffer.frameLength)))
        queue.async { [self] in
            guard !isCancelled else { return }
            tinyasr_file_push(careful, samples, samples.count)
            collect()
            show(tinyasr_session_push(live, samples, samples.count))
        }
    }

    func finish() async throws -> String {
        await withCheckedContinuation { done in
            queue.async { [self] in
                if !isCancelled {
                    tinyasr_file_finish(careful)
                    collect()
                }
                done.resume(returning: cleanEnding(words.joined(separator: " ")))
            }
        }
    }

    func cancel() { queue.async { [self] in isCancelled = true } }

    private func collect() {
        while let piece = tinyasr_file_next(careful) { words += Self.texts(Self.parse(piece)) }
    }

    private func show(_ events: UnsafePointer<CChar>?) {
        guard let events else { return }
        var open: [String]?
        for event in Self.parse(events) {
            switch event["type"] as? String {
            case "commit":
                settled += Self.texts(event["words"])
                open = open ?? []
            case "replace": settled = Self.texts(event["words"])
            case "partial": open = Self.texts(event["open"]) + Self.texts(event["tail"])
            default: break
            }
        }
        guard let open else { return }
        let text = (settled + open).joined(separator: " ")
        Task { @MainActor [heard] in heard(text) }
    }

    private static func parse(_ json: UnsafePointer<CChar>) -> [[String: Any]] {
        (try? JSONSerialization.jsonObject(with: Data(String(cString: json).utf8))) as? [[String: Any]] ?? []
    }

    private static func texts(_ words: Any?) -> [String] {
        (words as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }
    }
}
#endif
