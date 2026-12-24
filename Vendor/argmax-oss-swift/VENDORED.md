# Vendored Argmax SDK

- Upstream: <https://github.com/argmaxinc/argmax-oss-swift>
- Commit: `10a0d01` (`Number merged transcription segments sequentially (#568)`)
- License: MIT (see `LICENSE` and `NOTICES` in this directory)
- Vendored on: 2026-12-12

## What was kept

- `Sources/ArgmaxCore` (includes the vendored `swift-transformers` in
  `External/`)
- `Sources/WhisperKit`

## What was removed

- `ArgmaxCLI`, `TTSKit`, `SpeakerKit`, examples and tests.
- `Package.swift` was replaced with a minimal manifest that only exposes the
  `WhisperKit` library and drops the `swift-argument-parser` dependency.

No source files were modified, with one small exception:

- `WhisperKit/Core/Audio/AudioStreamTranscriber.swift`: added a
  `minimumBufferSeconds` parameter (default `1.0`, so upstream behaviour is
  unchanged) to let the teleprompter transcribe slightly smaller audio windows
  (0.8s) for lower latency.
