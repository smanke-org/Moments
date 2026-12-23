import AVFoundation
import Speech
import SwiftUI

/// Turns speech into text on the device. The sound itself is never kept.
@MainActor @Observable
final class VoiceNote {
    enum State: Equatable { case idle, preparing, listening, finishing }

    private(set) var state = State.idle
    /// Words heard but not settled yet.
    private(set) var live = ""
    var problem: String?

    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var input: AsyncStream<AnalyzerInput>.Continuation?
    @ObservationIgnored private var analyzer: SpeechAnalyzer?
    @ObservationIgnored private var stopRequested = false

    enum Failure: LocalizedError {
        case noMicrophone, unsupported, noInput
        var errorDescription: String? {
            switch self {
            case .noMicrophone: "Moments isn't allowed to use the microphone. You can change that in Settings."
            case .unsupported: "Voice notes aren't available in your language on this device."
            case .noInput: "No microphone was found."
            }
        }
    }

    func start(onText: @escaping @MainActor (String) -> Void) {
        guard state == .idle else { return }
        state = .preparing
        stopRequested = false
        Task {
            do {
                guard await AVAudioApplication.requestRecordPermission() else { throw Failure.noMicrophone }
                let transcriber = try await Self.transcriber()
                let analyzer = SpeechAnalyzer(modules: [transcriber])
                guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else { throw Failure.unsupported }
                // Stopped while the language was still downloading.
                guard !stopRequested else { return finish() }
                let (stream, input) = AsyncStream.makeStream(of: AnalyzerInput.self)
                self.input = input
                self.analyzer = analyzer
                try await analyzer.start(inputSequence: stream)
                #if os(iOS)
                try AVAudioSession.sharedInstance().setCategory(.record, mode: .default)
                try AVAudioSession.sharedInstance().setActive(true)
                #endif
                let engine = AVAudioEngine()
                self.engine = engine
                try Self.listen(with: engine, as: format, into: input)
                state = .listening
                if stopRequested { stop() }
                for try await result in transcriber.results {
                    let text = String(result.text.characters)
                    if result.isFinal {
                        live = ""
                        let settled = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !settled.isEmpty { onText(settled) }
                    } else { live = text }
                }
            } catch { problem = error.localizedDescription }
            finish()
        }
    }

    func stop() {
        stopRequested = true
        guard state == .listening else { return }
        state = .finishing
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        input?.finish()
        Task {
            do { try await analyzer?.finalizeAndFinishThroughEndOfInput() }
            catch { await analyzer?.cancelAndFinishNow() }
        }
    }

    private func finish() {
        if engine?.isRunning == true { engine?.inputNode.removeTap(onBus: 0); engine?.stop() }
        input?.finish()
        engine = nil; input = nil; analyzer = nil
        live = ""
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
        state = .idle
    }

    private static func transcriber() async throws -> SpeechTranscriber {
        guard SpeechTranscriber.isAvailable, let locale = await SpeechTranscriber.supportedLocale(equivalentTo: .current) else { throw Failure.unsupported }
        let transcriber = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
        // The first use of a language downloads its model from Apple.
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) { try await request.downloadAndInstall() }
        return transcriber
    }

    /// Outside the main actor, because audio arrives on its own thread.
    private nonisolated static func listen(with engine: AVAudioEngine, as format: AVAudioFormat,
                                           into input: AsyncStream<AnalyzerInput>.Continuation) throws {
        let source = engine.inputNode.outputFormat(forBus: 0)
        guard source.sampleRate > 0, source.channelCount > 0, let converter = AVAudioConverter(from: source, to: format) else { throw Failure.noInput }
        converter.primeMethod = .none
        engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: source) { buffer, _ in
            let capacity = AVAudioFrameCount((Double(buffer.frameLength) * format.sampleRate / source.sampleRate).rounded(.up)) + 1
            guard let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return }
            var given = false
            var problem: NSError?
            converter.convert(to: converted, error: &problem) { _, status in
                status.pointee = given ? .noDataNow : .haveData
                defer { given = true }
                return given ? nil : buffer
            }
            if problem == nil, converted.frameLength > 0 { input.yield(AnalyzerInput(buffer: converted)) }
        }
        engine.prepare()
        try engine.start()
    }

    #if DEBUG
    /// Transcribes a recording through the same transcriber.
    static func test(file: URL) async throws -> String {
        let transcriber = try await transcriber()
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let reading = Task {
            var text = ""
            for try await result in transcriber.results where result.isFinal { text += String(result.text.characters) }
            return text
        }
        if let end = try await analyzer.analyzeSequence(from: AVAudioFile(forReading: file)) { try await analyzer.finalizeAndFinish(through: end) }
        else { await analyzer.cancelAndFinishNow() }
        return try await reading.value
    }
    #endif
}

/// The microphone button beside Notes, and what it's hearing.
struct VoiceNoteControl: View {
    let moment: Moment
    @State private var voice = VoiceNote()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                if voice.state == .idle {
                    voice.start { text in moment.note += (moment.note.isEmpty || moment.note.last!.isWhitespace ? "" : " ") + text }
                } else { voice.stop() }
            } label: {
                switch voice.state {
                case .idle: Label("Speak a Note", systemImage: "mic")
                case .preparing: Label("Getting Ready…", systemImage: "hourglass")
                case .listening: Label("Stop", systemImage: "stop.circle.fill").foregroundStyle(.red)
                case .finishing: Label("Finishing…", systemImage: "hourglass")
                }
            }
            .disabled(voice.state == .finishing)
            if voice.state == .listening {
                Text(voice.live.isEmpty ? "Listening…" : voice.live).foregroundStyle(.secondary)
            }
        }
        .onDisappear { voice.stop() }
        .onChange(of: voice.state) { _, state in
            #if os(macOS)
            SyncWatcher.shared.isRecording = state != .idle
            #endif
        }
        .alert("Couldn't Take a Voice Note", isPresented: Binding(get: { voice.problem != nil }, set: { if !$0 { voice.problem = nil } })) {
            Button("OK") {}
        } message: { Text(voice.problem ?? "") }
    }
}
