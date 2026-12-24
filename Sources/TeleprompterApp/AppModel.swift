import Foundation
import Observation
import TeleprompterCore

/// Single source of truth for the prompter window.
///
/// Uses the Observation framework (macOS 14+) instead of `ObservableObject` so
/// SwiftUI only re-evaluates the views that actually read a changed property:
/// microphone level updates no longer rebuild the whole text surface, and a
/// cursor move only rebuilds the active line.
@MainActor
@Observable
final class AppModel {

    // MARK: - Observed state

    private(set) var document: ScriptDocument
    /// Logical position reported by the tracker.
    var cursor: Int = 0
    /// Visual position, eased towards `cursor` so highlights glide instead of
    /// jumping several words at once when a transcript chunk arrives.
    private(set) var displayCursor: Int = 0
    var isListening = false
    var micLevel: Float = 0
    var transcript = ""
    var statusMessage = "برای شروع، دکمهٔ میکروفون را بزنید"
    var phase: RecognitionPhase = .idle
    var fontSize: Double
    var gradualReveal: Bool
    var showTranscript = false
    var showScriptEditor = false
    var editorText = ""

    // MARK: - Collaborators (not UI state)

    @ObservationIgnored private let recognizer = WhisperRecognizer()
    @ObservationIgnored private var tracker: ScriptTracker
    @ObservationIgnored private var cursorAnimation: Task<Void, Never>?

    private enum DefaultsKey {
        static let script = "teleprompter.script"
        static let fontSize = "teleprompter.fontSize"
        static let gradualReveal = "teleprompter.gradualReveal"
    }

    init() {
        let storedScript = UserDefaults.standard.string(forKey: DefaultsKey.script)
        let text = (storedScript?.isEmpty == false) ? storedScript! : ScriptDocument.sampleText
        let document = ScriptDocument(text: text)

        self.document = document
        self.tracker = ScriptTracker(document: document)
        self.fontSize = UserDefaults.standard.object(forKey: DefaultsKey.fontSize) as? Double ?? 40
        self.gradualReveal = UserDefaults.standard.object(forKey: DefaultsKey.gradualReveal) as? Bool ?? true

        recognizer.onPhaseChange = { [weak self] phase in
            self?.handle(phase: phase)
        }
        recognizer.onTranscript = { [weak self] text in
            self?.consume(transcript: text)
        }
        recognizer.onLevel = { [weak self] level in
            guard let self else { return }
            if abs(self.micLevel - level) > 0.01 {
                self.micLevel = level
            }
        }
    }

    // MARK: - Computed state

    var currentLine: Int {
        guard !document.tokens.isEmpty else { return 0 }
        return document.lineIndex(forToken: min(displayCursor, document.tokens.count - 1))
    }

    var isAtEnd: Bool {
        displayCursor >= document.tokens.count
    }

    var progressLabel: String {
        let done = document.spokenMatchableCount(upTo: displayCursor)
        return "\(done) از \(document.matchableTokenCount)"
    }

    var phaseLabel: String {
        switch phase {
        case .idle:
            return "مدل آماده نیست"
        case .downloading(let progress):
            return "دانلود مدل: \(Int(progress * 100))٪"
        case .loading:
            return "بارگذاری مدل…"
        case .ready:
            return "آماده"
        case .listening:
            return "در حال شنیدن"
        case .failed(let message):
            return message
        }
    }

    var isBusy: Bool {
        switch phase {
        case .downloading, .loading:
            return true
        default:
            return false
        }
    }

    var downloadProgress: Double? {
        if case .downloading(let value) = phase { return value }
        return nil
    }

    // MARK: - Listening

    func toggleListening() {
        if isListening {
            stopListening()
        } else {
            startListening()
        }
    }

    func startListening() {
        guard !isListening, !isBusy else { return }
        statusMessage = "در حال آماده‌سازی…"

        Task {
            guard await MicrophoneCapture.requestPermission() else {
                phase = .failed("دسترسی میکروفون داده نشد")
                statusMessage = "از System Settings › Privacy & Security › Microphone اجازهٔ میکروفون را بدهید."
                return
            }

            await recognizer.prepare()
            guard recognizer.isLoaded else { return }

            do {
                try await recognizer.start()
                isListening = true
                statusMessage = "در حال گوش دادن… بخوانید"
            } catch {
                phase = .failed(error.localizedDescription)
                statusMessage = "شروع نشد: \(error.localizedDescription)"
            }
        }
    }

    func stopListening() {
        recognizer.stop()
        isListening = false
        micLevel = 0
        statusMessage = "متوقف شد"
    }

    // MARK: - Tracking

    private func consume(transcript text: String) {
        guard text != transcript else { return }
        self.transcript = text

        let update = tracker.update(transcript: text)
        if update.advanced, update.cursor != cursor {
            setCursor(update.cursor)
        }
    }

    private func setCursor(_ target: Int) {
        let clamped = min(max(target, 0), document.tokens.count)
        guard clamped != cursor else { return }
        cursor = clamped
        easeDisplayCursor(to: clamped)
    }

    /// Total easing time is proportional to the jump, capped at ~0.3s.
    private func easeDisplayCursor(to target: Int) {
        cursorAnimation?.cancel()

        let start = displayCursor
        let delta = target - start
        guard delta != 0 else { return }

        let steps = min(abs(delta), 12)
        cursorAnimation = Task { @MainActor [weak self] in
            for step in 1...steps {
                try? await Task.sleep(nanoseconds: 25_000_000)
                guard let self, !Task.isCancelled else { return }
                let value = start + Int((Double(delta) * Double(step) / Double(steps)).rounded())
                self.displayCursor = value
            }
        }
    }

    private func handle(phase: RecognitionPhase) {
        self.phase = phase
        switch phase {
        case .downloading(let progress):
            statusMessage = "دانلود مدل: \(Int(progress * 100))٪ (فقط بار اول)"
        case .loading:
            statusMessage = "بارگذاری مدل روی دستگاه…"
        case .ready:
            if !isListening {
                statusMessage = "آماده — دکمهٔ میکروفون را بزنید"
            }
        case .listening:
            statusMessage = "در حال گوش دادن…"
        case .failed(let message):
            isListening = false
            statusMessage = message
        case .idle:
            break
        }
    }

    // MARK: - Navigation

    func reset() {
        tracker.reset(to: 0)
        cursorAnimation?.cancel()
        cursor = 0
        displayCursor = 0
        transcript = ""
        statusMessage = isListening ? "از ابتدا…" : "به ابتدا برگشت"
    }

    func moveCursor(by delta: Int) {
        guard !document.tokens.isEmpty else { return }
        let target = min(max(cursor + delta, 0), document.tokens.count)
        cursorAnimation?.cancel()
        cursor = target
        displayCursor = target
        tracker.reset(to: target)
    }

    func changeFontSize(by delta: Double) {
        fontSize = min(80, max(20, fontSize + delta))
        UserDefaults.standard.set(fontSize, forKey: DefaultsKey.fontSize)
    }

    func toggleGradualReveal() {
        gradualReveal.toggle()
        UserDefaults.standard.set(gradualReveal, forKey: DefaultsKey.gradualReveal)
    }

    // MARK: - Script editing

    func openEditor() {
        editorText = document.rawText
        showScriptEditor = true
    }

    func applyEditor() {
        let text = editorText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        document = ScriptDocument(text: text)
        tracker = ScriptTracker(document: document)
        cursorAnimation?.cancel()
        cursor = 0
        displayCursor = 0
        transcript = ""
        UserDefaults.standard.set(text, forKey: DefaultsKey.script)
        showScriptEditor = false
        statusMessage = "متن به‌روزرسانی شد"
    }

    func restoreSampleScript() {
        editorText = ScriptDocument.sampleText
    }
}
