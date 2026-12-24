import SwiftUI

struct ControlBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            if model.showTranscript {
                TranscriptPanel()
                Rectangle().fill(Theme.stroke).frame(height: 1)
            }

            DownloadProgressBar()

            HStack(spacing: 14) {
                micButton
                LevelMeter()
                StatusLabel()

                Spacer(minLength: 8)

                iconButton("textformat.size.smaller", help: "کوچک‌تر کردن متن") {
                    model.changeFontSize(by: -2)
                }

                Text("\(Int(model.fontSize))")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 24)

                iconButton("textformat.size.larger", help: "بزرگ‌تر کردن متن") {
                    model.changeFontSize(by: 2)
                }

                divider

                iconButton(model.gradualReveal ? "eye" : "eye.slash", help: "نمایش تدریجی متن") {
                    model.toggleGradualReveal()
                }

                iconButton("captions.bubble", help: "نمایش رونویسی گفتار") {
                    model.showTranscript.toggle()
                }

                iconButton("square.and.pencil", help: "ویرایش متن") {
                    model.openEditor()
                }

                iconButton("arrow.counterclockwise", help: "برگشت به ابتدای متن") {
                    model.reset()
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .background(Theme.panel)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.stroke).frame(height: 1)
        }
    }

    private var micButton: some View {
        Button {
            model.toggleListening()
        } label: {
            ZStack {
                Circle()
                    .fill(model.isListening ? Theme.danger : Color.white.opacity(0.10))
                    .overlay(
                        Circle().stroke(
                            model.isListening ? Theme.danger.opacity(0.55) : Theme.stroke,
                            lineWidth: 1
                        )
                    )
                    .frame(width: 44, height: 44)

                if model.isBusy {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                } else {
                    Image(systemName: model.isListening ? "mic.fill" : "mic.slash.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(model.isListening ? .white : .white.opacity(0.75))
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(model.isBusy)
        .keyboardShortcut(.space, modifiers: [])
        .help(model.isListening ? "توقف میکروفون (Space)" : "شروع میکروفون (Space)")
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.stroke)
            .frame(width: 1, height: 22)
    }

    private func iconButton(
        _ systemName: String,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.72))
                .frame(width: 32, height: 32)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Only this view subscribes to the (very frequent) microphone level, so audio
/// updates never invalidate the prompter text.
private struct LevelMeter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(0..<12, id: \.self) { index in
                let threshold = Float(index) / 12
                Capsule()
                    .fill(threshold < model.micLevel ? Theme.accent : Color.white.opacity(0.10))
                    .frame(width: 3, height: 5 + CGFloat(index) * 1.5)
            }
        }
        .frame(width: 56, height: 24)
        .animation(.easeOut(duration: 0.06), value: model.micLevel)
    }
}

private struct StatusLabel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Text(model.statusMessage)
            .font(.system(size: 12))
            .foregroundStyle(Theme.muted)
            .lineLimit(1)
            .truncationMode(.tail)
            .layoutPriority(1)
    }
}

private struct TranscriptPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            Text(model.transcript.isEmpty ? "هنوز چیزی شنیده نشده…" : model.transcript)
                .font(.system(size: 13))
                .foregroundStyle(model.transcript.isEmpty ? Theme.muted : Color.white.opacity(0.82))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
        }
        .frame(height: 76)
    }
}

private struct DownloadProgressBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let progress = model.downloadProgress {
            ProgressView(value: progress)
                .progressViewStyle(.linear)
                .tint(Theme.accent)
                .padding(.horizontal, 24)
                .padding(.top, 10)
        }
    }
}
