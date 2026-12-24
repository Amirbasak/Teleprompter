import Foundation

/// Character-level fuzzy matching used to compare spoken tokens with the
/// script. Mirrors the behaviour of `rapidfuzz.fuzz.ratio`: 1.0 for identical
/// strings, 0.0 for completely different ones.
public enum FuzzyMatch {

    public static func similarity(_ lhs: String, _ rhs: String) -> Double {
        if lhs == rhs { return 1.0 }

        let a = Array(lhs)
        let b = Array(rhs)
        guard !a.isEmpty, !b.isEmpty else { return 0.0 }

        let longest = max(a.count, b.count)
        let shortest = min(a.count, b.count)

        // Cheap rejection for tokens with very different lengths, e.g. "و" vs
        // a six-letter word. Short words are exempt because a single edit can
        // already be a meaningful hit ("می" / "نمی").
        if shortest == 0 { return 0.0 }
        if longest >= 5 && Double(shortest) / Double(longest) < 0.34 {
            return 0.0
        }

        var previous = Array(0...b.count)
        var current = [Int](repeating: 0, count: b.count + 1)

        for i in 1...a.count {
            current[0] = i
            for j in 1...b.count {
                let substitution = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(
                    previous[j] + 1,
                    current[j - 1] + 1,
                    previous[j - 1] + substitution
                )
            }
            swap(&previous, &current)
        }

        let distance = previous[b.count]
        return max(0.0, 1.0 - Double(distance) / Double(longest))
    }
}
