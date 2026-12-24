import SwiftUI
import TeleprompterCore

enum PrompterLineState: Equatable {
    case past
    case active
    case upcoming(distance: Int)
}

struct PrompterView: View {
    @Environment(AppModel.self) private var model
    @State private var lastScrolledLine = 0

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                list
                    .padding(.horizontal, 84)
                    .padding(.vertical, 160)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black, location: 0.10),
                        .init(color: .black, location: 0.90),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .onChange(of: model.displayCursor) { _, _ in
                scrollIfNeeded(proxy: proxy)
            }
            .onChange(of: model.document.rawText) { _, _ in
                lastScrolledLine = 0
                proxy.scrollTo(0, anchor: .center)
            }
            .onAppear {
                lastScrolledLine = model.currentLine
                proxy.scrollTo(lastScrolledLine, anchor: .center)
            }
        }
    }

    /// A regular `VStack` lays out every line up-front, which keeps scrolling
    /// smooth for normal scripts. Very long documents fall back to a lazy stack
    /// to avoid a large initial layout pass.
    private var list: some View {
        let current = model.currentLine
        let cursor = model.displayCursor

        return Group {
            if model.document.lines.count > 220 {
                LazyVStack(alignment: .leading, spacing: 24) {
                    lines(current: current, cursor: cursor)
                }
            } else {
                VStack(alignment: .leading, spacing: 24) {
                    lines(current: current, cursor: cursor)
                }
            }
        }
    }

    @ViewBuilder
    private func lines(current: Int, cursor: Int) -> some View {
        ForEach(model.document.lines) { line in
            PrompterLineView(
                line: line,
                state: state(for: line, current: current),
                cursor: line.id == current ? cursor : nil,
                fontSize: model.fontSize,
                gradualReveal: model.gradualReveal
            )
            .equatable()
            .id(line.id)
        }
    }

    private func state(for line: ScriptLine, current: Int) -> PrompterLineState {
        if line.id < current { return .past }
        if line.id == current { return .active }
        return .upcoming(distance: line.id - current)
    }

    private func scrollIfNeeded(proxy: ScrollViewProxy) {
        let line = model.currentLine
        guard line != lastScrolledLine else { return }

        let distance = abs(line - lastScrolledLine)
        lastScrolledLine = line

        if distance <= 6 {
            withAnimation(.smooth(duration: 0.5)) {
                proxy.scrollTo(line, anchor: .center)
            }
        } else {
            // A big jump (user skipped a paragraph) should feel instant.
            proxy.scrollTo(line, anchor: .center)
        }
    }
}

/// One rendered line. `Equatable` keeps SwiftUI from rebuilding every visible
/// line when the cursor moves; only the old and new active lines change.
struct PrompterLineView: View, Equatable {
    let line: ScriptLine
    let state: PrompterLineState
    let cursor: Int?
    let fontSize: Double
    let gradualReveal: Bool

    static func == (lhs: PrompterLineView, rhs: PrompterLineView) -> Bool {
        lhs.line == rhs.line
            && lhs.state == rhs.state
            && lhs.cursor == rhs.cursor
            && lhs.fontSize == rhs.fontSize
            && lhs.gradualReveal == rhs.gradualReveal
    }

    var body: some View {
        Group {
            if line.tokens.isEmpty {
                Color.clear.frame(height: fontSize * 0.75)
            } else {
                styledText
                    .font(.system(size: fontSize, weight: .regular))
                    .lineSpacing(fontSize * 0.55)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var styledText: Text {
        var result = Text("")

        for (index, token) in line.tokens.enumerated() {
            var piece = Text(token.display).foregroundColor(color(for: token))
            if let cursor, token.id == cursor {
                // Underline instead of bold: bold changes the glyph width and
                // would make the whole line reflow on every word.
                piece = piece.underline(true, color: Theme.accent)
            }

            result = result + piece
            if index < line.tokens.count - 1 {
                result = result + Text(" ")
            }
        }

        return result
    }

    private func color(for token: ScriptToken) -> Color {
        switch state {
        case .past:
            return Theme.spoken

        case .active:
            guard let cursor else { return Theme.upcoming }
            if token.id < cursor { return Theme.spoken }
            if token.id == cursor { return Theme.accent }
            return Theme.upcoming

        case .upcoming(let distance):
            guard gradualReveal else { return Theme.upcoming }
            if distance <= 2 { return Theme.upcoming }
            if distance <= 5 { return Theme.upcoming.opacity(0.58) }
            return Theme.upcoming.opacity(0.24)
        }
    }
}
