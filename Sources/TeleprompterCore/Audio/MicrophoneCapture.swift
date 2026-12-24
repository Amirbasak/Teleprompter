import AVFoundation
import Foundation

/// Captures microphone audio, converts it to 16 kHz mono Float32 samples and
/// publishes the current input level. A rolling buffer keeps the last minute
/// of audio available for recognition.
public final class MicrophoneCapture {

    public enum CaptureError: LocalizedError {
        case noInputDevice
        case unsupportedFormat
        case converterUnavailable

        public var errorDescription: String? {
            switch self {
            case .noInputDevice:
                return "هیچ ورودی صوتی پیدا نشد."
            case .unsupportedFormat:
                return "قالب صدای میکروفون پشتیبانی نمی‌شود."
            case .converterUnavailable:
                return "تبدیل قالب صدا ممکن نشد."
            }
        }
    }

    public private(set) var isRunning = false

    /// Called on the main queue with a normalized level between 0 and 1.
    public var onLevel: ((Float) -> Void)?
    /// Called on the main queue with each converted 16 kHz chunk.
    public var onAudioChunk: (([Float]) -> Void)?

    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var rollingBuffer: [Float] = []
    private let maximumSamples = 16_000 * 60

    public init() {}

    /// Requests microphone access. Returns immediately if the user already
    /// answered the system prompt.
    public static func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    continuation.resume(returning: granted)
                }
            }
        default:
            return false
        }
    }

    public func start() throws {
        guard !isRunning else { return }

        let inputNode = engine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw CaptureError.noInputDevice
        }
        guard let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 16_000,
            channels: 1,
            interleaved: false
        ) else {
            throw CaptureError.unsupportedFormat
        }
        guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            throw CaptureError.converterUnavailable
        }

        inputNode.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { [weak self] buffer, _ in
            self?.process(buffer: buffer, converter: converter, targetFormat: targetFormat)
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            throw error
        }
        isRunning = true
    }

    public func stop() {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        isRunning = false
    }

    public func snapshot() -> [Float] {
        lock.lock()
        defer { lock.unlock() }
        return rollingBuffer
    }

    private func process(buffer: AVAudioPCMBuffer, converter: AVAudioConverter, targetFormat: AVAudioFormat) {
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 64
        guard let converted = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else {
            return
        }

        var conversionError: NSError?
        var consumedInput = false
        let status = converter.convert(to: converted, error: &conversionError) { _, inputStatus in
            if consumedInput {
                inputStatus.pointee = .noDataNow
                return nil
            }
            consumedInput = true
            inputStatus.pointee = .haveData
            return buffer
        }

        guard status != .error, conversionError == nil,
              converted.frameLength > 0,
              let channel = converted.floatChannelData?[0] else {
            return
        }

        let sampleCount = Int(converted.frameLength)
        let samples = Array(UnsafeBufferPointer(start: channel, count: sampleCount))

        var sumOfSquares: Float = 0
        for sample in samples {
            sumOfSquares += sample * sample
        }
        let rms = sqrt(sumOfSquares / Float(max(sampleCount, 1)))
        let decibels = 20 * log10(max(rms, 1e-7))
        let level = min(1, max(0, (decibels + 60) / 60))

        lock.lock()
        rollingBuffer.append(contentsOf: samples)
        if rollingBuffer.count > maximumSamples {
            rollingBuffer.removeFirst(rollingBuffer.count - maximumSamples)
        }
        lock.unlock()

        DispatchQueue.main.async { [weak self] in
            self?.onLevel?(level)
            self?.onAudioChunk?(samples)
        }
    }
}
