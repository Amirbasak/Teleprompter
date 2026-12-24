import Foundation
import TeleprompterCore
import WhisperKit

enum RecognitionPhase: Equatable {
    case idle
    case downloading(Double)
    case loading
    case ready
    case listening
    case failed(String)
}

enum RecognitionError: LocalizedError {
    case notReady

    var errorDescription: String? {
        switch self {
        case .notReady:
            return "مدل تبدیل گفتار آماده نیست."
        }
    }
}

/// Wraps WhisperKit's on-device streaming transcription.
///
/// The model is downloaded once into Application Support and then loaded fully
/// offline. `AudioStreamTranscriber` handles the microphone, voice activity
/// detection and the rolling transcription loop.
@MainActor
final class WhisperRecognizer {

    /// Whisper's Persian language code.
    private static let language = "fa"
    /// Argmax recommends this compressed large-v3-turbo build for macOS.
    private static let modelVariant = "large-v3-v20240930_626MB"

    private(set) var phase: RecognitionPhase = .idle {
        didSet {
            guard phase != oldValue else { return }
            onPhaseChange?(phase)
        }
    }

    var onPhaseChange: ((RecognitionPhase) -> Void)?
    var onTranscript: ((String) -> Void)?
    var onLevel: ((Float) -> Void)?

    private var whisperKit: WhisperKit?
    private var streamTranscriber: AudioStreamTranscriber?
    private var streamTask: Task<Void, Never>?
    private var isPreparing = false
    private var lastLevelUpdate: CFTimeInterval = 0

    var isLoaded: Bool { whisperKit != nil }

    func prepare() async {
        guard !isLoaded, !isPreparing else { return }
        isPreparing = true
        defer { isPreparing = false }

        do {
            let modelsDirectory = try Self.modelsDirectory()
            phase = .downloading(0)

            let modelFolder = try await WhisperKit.download(
                variant: Self.modelVariant,
                downloadBase: modelsDirectory,
                progressCallback: { progress in
                    let fraction = progress.fractionCompleted
                    Task { @MainActor [weak self] in
                        self?.phase = .downloading(fraction)
                    }
                }
            )

            phase = .loading
            let configuration = WhisperKitConfig(
                downloadBase: modelsDirectory,
                modelFolder: modelFolder.path,
                verbose: false,
                logLevel: .error,
                prewarm: false,
                load: true,
                download: false
            )
            // Core ML model loading can take several seconds; keep it off the
            // main actor so the window never freezes while the model warms up.
            let loaded = try await Task.detached(priority: .userInitiated) {
                try await WhisperKit(configuration)
            }.value
            whisperKit = loaded
            phase = .ready
        } catch {
            phase = .failed(Self.friendlyMessage(for: error))
        }
    }

    func start() async throws {
        guard let whisperKit, let tokenizer = whisperKit.tokenizer else {
            throw RecognitionError.notReady
        }
        guard streamTranscriber == nil else { return }

        let options = DecodingOptions(
            verbose: false,
            task: .transcribe,
            language: Self.language,
            temperature: 0,
            temperatureIncrementOnFallback: 0.2,
            temperatureFallbackCount: 1,
            sampleLength: 128,
            usePrefillPrompt: true,
            skipSpecialTokens: true,
            withoutTimestamps: false,
            wordTimestamps: false,
            suppressBlank: true,
            compressionRatioThreshold: 2.4,
            logProbThreshold: -1.0,
            noSpeechThreshold: 0.6
        )

        let transcriber = AudioStreamTranscriber(
            audioEncoder: whisperKit.audioEncoder,
            featureExtractor: whisperKit.featureExtractor,
            segmentSeeker: whisperKit.segmentSeeker,
            textDecoder: whisperKit.textDecoder,
            tokenizer: tokenizer,
            audioProcessor: whisperKit.audioProcessor,
            decodingOptions: options,
            requiredSegmentsForConfirmation: 1,
            silenceThreshold: 0.28,
            useVAD: true,
            minimumBufferSeconds: 0.8
        ) { [weak self] oldState, newState in
            // `state` also changes for every audio buffer (energy meter), so
            // only rebuild the transcript string when segments actually change.
            let segmentsChanged = oldState.confirmedSegments != newState.confirmedSegments
                || oldState.unconfirmedSegments != newState.unconfirmedSegments
            let text = segmentsChanged ? Self.joinedText(from: newState) : nil
            let level = min(1, max(0, (newState.bufferEnergy.last ?? 0) * 2.5))

            Task { @MainActor [weak self] in
                guard let self else { return }
                if let text, !text.isEmpty {
                    self.onTranscript?(text)
                }

                let now = CFAbsoluteTimeGetCurrent()
                if now - self.lastLevelUpdate >= 0.05 {
                    self.lastLevelUpdate = now
                    self.onLevel?(level)
                }
            }
        }

        streamTranscriber = transcriber
        phase = .listening

        streamTask = Task { [weak self] in
            do {
                try await transcriber.startStreamTranscription()
            } catch {
                await MainActor.run {
                    self?.phase = .failed(Self.friendlyMessage(for: error))
                }
            }
        }
    }

    func stop() {
        guard let transcriber = streamTranscriber else { return }
        streamTranscriber = nil
        phase = .ready

        Task {
            await transcriber.stopStreamTranscription()
        }
        streamTask?.cancel()
        streamTask = nil
    }

    private nonisolated static func joinedText(from state: AudioStreamTranscriber.State) -> String {
        let confirmed = state.confirmedSegments
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let pending = state.unconfirmedSegments
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        return (confirmed + pending)
            .joined(separator: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    private nonisolated static func modelsDirectory() throws -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Teleprompter", isDirectory: true)
            .appendingPathComponent("Models", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    private nonisolated static func friendlyMessage(for error: Error) -> String {
        let text = error.localizedDescription
        if text.localizedCaseInsensitiveContains("internet")
            || text.localizedCaseInsensitiveContains("network")
            || text.localizedCaseInsensitiveContains("offline") {
            return "دانلود مدل ممکن نشد؛ اتصال اینترنت را بررسی کنید."
        }
        return "خطا: \(text)"
    }
}
