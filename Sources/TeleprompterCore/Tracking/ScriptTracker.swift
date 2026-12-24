import Foundation

/// Tuning knobs for the position tracker.
public struct TrackingConfiguration: Sendable {
    /// How many tokens behind the cursor may still be matched. Covers ASR
    /// latency and small over-advances.
    public var lookBehind: Int = 12
    /// How far ahead we are willing to look for a match.
    public var lookAhead: Int = 180
    /// Only the most recent N recognized tokens are used.
    public var transcriptWindow: Int = 24
    public var minTranscriptTokens: Int = 2
    /// Safety cap for a single update; prevents one bad transcript from
    /// teleporting the prompter to the end of the script.
    public var maxAdvancePerUpdate: Int = 40
    public var minConfidence: Double = 0.30
    public var minTokenSimilarity: Double = 0.50
    public var gapPenalty: Double = -0.35
    public var mismatchPenalty: Double = -0.80
    public var minAlignmentScore: Double = 1.20
    public var backtrackLimit: Int = 8
    public var backtrackConfidence: Double = 0.65
    /// Two candidate positions whose scores differ by less than this are
    /// considered a tie; the earliest one wins.
    public var scoreTolerance: Double = 0.25

    public init() {}
}

public struct TrackingUpdate: Sendable {
    public let cursor: Int
    public let target: Int
    public let confidence: Double
    public let advanced: Bool
    public let matchedTokenIndex: Int?

    public static func unchanged(cursor: Int) -> TrackingUpdate {
        TrackingUpdate(cursor: cursor, target: cursor, confidence: 0, advanced: false, matchedTokenIndex: nil)
    }
}

/// Aligns the most recent recognized words against a window of the script and
/// moves the cursor forward.
///
/// The algorithm is a local sequence alignment (Smith–Waterman style) over
/// normalized tokens with fuzzy substitution scores. Local alignment means a
/// misrecognized word or an ad-lib does not derail the whole update, and the
/// "earliest near-best match" rule keeps repeated phrases from teleporting the
/// cursor forward.
public final class ScriptTracker {
    public private(set) var cursor: Int = 0
    public var configuration: TrackingConfiguration

    private let tokens: [ScriptToken]

    public init(tokens: [ScriptToken], configuration: TrackingConfiguration = TrackingConfiguration()) {
        self.tokens = tokens
        self.configuration = configuration
    }

    public convenience init(document: ScriptDocument, configuration: TrackingConfiguration = TrackingConfiguration()) {
        self.init(tokens: document.tokens, configuration: configuration)
    }

    public var tokenCount: Int { tokens.count }

    public func reset(to index: Int = 0) {
        cursor = snappedForward(min(max(index, 0), tokens.count))
    }

    public func update(transcript: String) -> TrackingUpdate {
        guard !tokens.isEmpty, cursor < tokens.count else {
            return .unchanged(cursor: cursor)
        }

        let spokenTokens = PersianText.tokenize(line: transcript)
            .map(\.normalized)
            .filter { !$0.isEmpty }
        let tail = Array(spokenTokens.suffix(configuration.transcriptWindow))

        guard tail.count >= configuration.minTranscriptTokens else {
            return .unchanged(cursor: cursor)
        }

        let windowStart = max(0, cursor - configuration.lookBehind)
        let windowEnd = min(tokens.count, cursor + configuration.lookAhead)
        guard windowStart < windowEnd else {
            return .unchanged(cursor: cursor)
        }

        let candidates = tokens[windowStart..<windowEnd].filter(\.isMatchable)
        guard !candidates.isEmpty else {
            return .unchanged(cursor: cursor)
        }

        let spokenCount = tail.count
        let candidateCount = candidates.count

        // Two-row dynamic programming table. Row 0 and column 0 are zero,
        // which makes the alignment local: prefixes on either side may be
        // skipped for free.
        var previous = [Double](repeating: 0, count: candidateCount + 1)
        var current = [Double](repeating: 0, count: candidateCount + 1)
        let gap = configuration.gapPenalty

        for i in 1...spokenCount {
            current[0] = 0
            let spoken = tail[i - 1]

            for j in 1...candidateCount {
                let similarity = FuzzyMatch.similarity(spoken, candidates[j - 1].normalized)
                let substitution = similarity >= configuration.minTokenSimilarity
                    ? similarity
                    : configuration.mismatchPenalty

                let diagonal = previous[j - 1] + substitution
                let up = previous[j] + gap
                let left = current[j - 1] + gap
                current[j] = max(0, diagonal, up, left)
            }

            swap(&previous, &current)
        }

        // `previous` now holds the final row.
        var bestScore = 0.0
        for j in 1...candidateCount where previous[j] > bestScore {
            bestScore = previous[j]
        }

        guard bestScore >= configuration.minAlignmentScore else {
            return .unchanged(cursor: cursor)
        }

        // Earliest position whose score is close to the best one. This is the
        // key defence against jumping to a repeated phrase later in the text.
        var chosen = 0
        for j in 1...candidateCount where previous[j] >= bestScore - configuration.scoreTolerance {
            chosen = j
            break
        }
        guard chosen > 0 else {
            return .unchanged(cursor: cursor)
        }

        let matchedToken = candidates[chosen - 1]
        // A long transcript window is expected to match a long run of script
        // words. Dividing by the full window keeps a lone coincidental match
        // at the end of a long window from being treated as confident.
        let confidenceDenominator = max(4.0, Double(spokenCount) * 0.6)
        let confidence = min(1.0, bestScore / confidenceDenominator)
        let target = matchedToken.id + 1

        var newCursor = cursor
        if target > cursor, confidence >= configuration.minConfidence {
            newCursor = min(target, cursor + configuration.maxAdvancePerUpdate)
        } else if target < cursor,
                  target >= cursor - configuration.backtrackLimit,
                  confidence >= configuration.backtrackConfidence {
            newCursor = target
        }

        newCursor = snappedForward(newCursor)
        let advanced = newCursor != cursor
        cursor = newCursor

        return TrackingUpdate(
            cursor: cursor,
            target: target,
            confidence: confidence,
            advanced: advanced,
            matchedTokenIndex: matchedToken.id
        )
    }

    private func snappedForward(_ index: Int) -> Int {
        var index = min(max(index, 0), tokens.count)
        while index < tokens.count && !tokens[index].isMatchable {
            index += 1
        }
        return index
    }
}
