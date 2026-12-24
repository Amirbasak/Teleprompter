import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                HeaderView()
                PrompterView()
                ControlBar()
            }
        }
        .sheet(isPresented: $model.showScriptEditor) {
            ScriptEditorView()
                .environment(model)
        }
    }
}

/// Kept separate so that cursor progress updates re-render only this slim bar,
/// not the text surface or the control bar.
struct HeaderView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)

            Text("تله‌پرامپتر هوشمند")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))

            Text("•")
                .foregroundStyle(Theme.muted)

            Text(model.phaseLabel)
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)

            Spacer()

            if model.isAtEnd {
                Text("پایان متن")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.success)
            } else {
                Text(model.progressLabel)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Theme.muted)
                    .contentTransition(.numericText())
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    private var statusColor: Color {
        switch model.phase {
        case .listening:
            return Theme.success
        case .failed:
            return Theme.danger
        case .downloading, .loading:
            return Theme.accent
        case .idle, .ready:
            return Theme.muted
        }
    }
}
