import Foundation

/// One token of the script. `id` is the global position in the whole document
/// and is what the tracker advances.
public struct ScriptToken: Identifiable, Hashable, Sendable {
    public let id: Int
    /// Original spelling, used for rendering.
    public let display: String
    /// Normalized spelling, used for matching.
    public let normalized: String

    public init(id: Int, display: String, normalized: String) {
        self.id = id
        self.display = display
        self.normalized = normalized
    }

    /// Punctuation-only tokens are rendered but never matched by the tracker.
    public var isMatchable: Bool { !normalized.isEmpty }
}

public struct ScriptLine: Identifiable, Hashable, Sendable {
    public let id: Int
    public let tokens: [ScriptToken]

    public init(id: Int, tokens: [ScriptToken]) {
        self.id = id
        self.tokens = tokens
    }

    public var text: String {
        tokens.map(\.display).joined(separator: " ")
    }
}

/// A parsed teleprompter script. Lines are kept (including intentional blank
/// lines inside the text) because they drive the visual rhythm of the
/// prompter.
public struct ScriptDocument: Sendable {
    public let rawText: String
    public let lines: [ScriptLine]
    public let tokens: [ScriptToken]

    /// Maps a global token index to its line index.
    private let tokenToLine: [Int]

    /// Prefix count of matchable tokens, so progress can be computed in O(1)
    /// on every cursor update instead of scanning the whole document.
    private let matchablePrefix: [Int]

    public init(text: String) {
        self.rawText = text

        var groups: [[ScriptToken]] = []
        var allTokens: [ScriptToken] = []
        var mapping: [Int] = []

        for rawLine in text.components(separatedBy: .newlines) {
            let pieces = PersianText.tokenize(line: rawLine)
            var lineTokens: [ScriptToken] = []

            for piece in pieces {
                let token = ScriptToken(
                    id: allTokens.count,
                    display: piece.display,
                    normalized: piece.normalized
                )
                allTokens.append(token)
                lineTokens.append(token)
                mapping.append(groups.count)
            }

            groups.append(lineTokens)
        }

        // Drop leading/trailing empty lines but keep blank lines that separate
        // paragraphs inside the script.
        var leadingTrimmed = 0
        while let first = groups.first, first.isEmpty {
            groups.removeFirst()
            leadingTrimmed += 1
        }
        while let last = groups.last, last.isEmpty {
            groups.removeLast()
        }

        self.lines = groups.enumerated().map { index, tokens in
            ScriptLine(id: index, tokens: tokens)
        }
        self.tokens = allTokens
        self.tokenToLine = mapping.map { $0 - leadingTrimmed }

        var prefix = [Int]()
        prefix.reserveCapacity(allTokens.count + 1)
        prefix.append(0)
        for token in allTokens {
            prefix.append(prefix[prefix.count - 1] + (token.isMatchable ? 1 : 0))
        }
        self.matchablePrefix = prefix
    }

    public var isEmpty: Bool { tokens.isEmpty }

    public var matchableTokenCount: Int { matchablePrefix.last ?? 0 }

    public func spokenMatchableCount(upTo tokenIndex: Int) -> Int {
        guard !matchablePrefix.isEmpty else { return 0 }
        let clamped = min(max(tokenIndex, 0), tokens.count)
        return matchablePrefix[clamped]
    }

    public func lineIndex(forToken tokenIndex: Int) -> Int {
        guard !tokenToLine.isEmpty else { return 0 }
        let clamped = min(max(tokenIndex, 0), tokenToLine.count - 1)
        return tokenToLine[clamped]
    }

    public static let sample: ScriptDocument = ScriptDocument(text: sampleText)

    public static let sampleText = """
    سلام، خوش آمدید. این یک متن نمونه برای تله‌پرامپتر هوشمند است.

    وقتی صحبت می‌کنید، برنامه صدای شما را می‌شنود، آن را به متن تبدیل می‌کند و تشخیص می‌دهد که در کجای متن قرار دارید. سپس متن به‌صورت خودکار و نرم همراه با شما جلو می‌رود.

    اگر جایی از متن را جا بیندازید، برنامه تفاوت را متوجه می‌شود و از موقعیت جدید شما ادامه می‌دهد. اگر مکث کنید، متن هم منتظر می‌ماند.

    می‌توانید اندازهٔ قلم و حالت نمایش را با دکمه‌های پایین صفحه تنظیم کنید. برای شروع، دکمهٔ میکروفون را فشار دهید و با آرامش بخوانید.
    """
}
