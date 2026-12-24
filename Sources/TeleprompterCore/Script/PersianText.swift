import Foundation

/// A single whitespace-delimited word together with its normalized form.
public struct TokenizedWord: Hashable, Sendable {
    public let display: String
    public let normalized: String

    public init(display: String, normalized: String) {
        self.display = display
        self.normalized = normalized
    }
}

/// Normalization and tokenization helpers for Persian (Farsi) text.
///
/// Speech recognition output and human-written scripts rarely agree on
/// orthography: Arabic vs. Persian yeh/kaf, optional ZWNJ, diacritics,
/// punctuation and digits. All comparisons in the tracker go through these
/// helpers so that equivalent spellings collapse to the same token.
public enum PersianText {

    /// Normalizes a whole string for comparison. The original string is never
    /// modified for display purposes.
    public static func normalize(_ input: String) -> String {
        var output = ""
        output.reserveCapacity(input.count)

        for scalar in input.unicodeScalars {
            let value = scalar.value
            switch value {
            // Arabic yeh / alef maksura -> Persian yeh
            case 0x064A, 0x0649:
                output.unicodeScalars.append(Unicode.Scalar(0x06CC)!)
            // Arabic kaf -> Persian keheh
            case 0x0643:
                output.unicodeScalars.append(Unicode.Scalar(0x06A9)!)
            // heh with yeh / teh marbuta -> heh
            case 0x06C0, 0x0629:
                output.unicodeScalars.append(Unicode.Scalar(0x0647)!)
            // alef with madda / hamza above / hamza below -> bare alef
            case 0x0622, 0x0623, 0x0625:
                output.unicodeScalars.append(Unicode.Scalar(0x0627)!)
            // tatweel, ZWNJ, ZWJ, bidi marks, BOM
            case 0x0640, 0x200C, 0x200D, 0x200E, 0x200F, 0xFEFF:
                continue
            // Arabic diacritics and superscript alef
            case 0x064B...0x065F, 0x0670:
                continue
            // Persian digits
            case 0x06F0...0x06F9:
                output.unicodeScalars.append(Unicode.Scalar(value - 0x06F0 + 0x30)!)
            // Arabic-Indic digits
            case 0x0660...0x0669:
                output.unicodeScalars.append(Unicode.Scalar(value - 0x0660 + 0x30)!)
            default:
                output.unicodeScalars.append(scalar)
            }
        }

        return output.lowercased()
    }

    /// Normalizes a single token and strips everything that is not a letter or
    /// digit (punctuation, brackets, quotes, …).
    public static func normalizeToken(_ token: String) -> String {
        let normalized = normalize(token)
        var output = ""
        for scalar in normalized.unicodeScalars where isWordScalar(scalar) {
            output.unicodeScalars.append(scalar)
        }
        return output
    }

    /// Splits a line into display tokens while keeping the original spelling
    /// for rendering.
    public static func tokenize(line: String) -> [TokenizedWord] {
        line.split(whereSeparator: { $0.isWhitespace }).map { piece in
            let display = String(piece)
            return TokenizedWord(display: display, normalized: normalizeToken(display))
        }
    }

    private static func isWordScalar(_ scalar: Unicode.Scalar) -> Bool {
        if CharacterSet.letters.contains(scalar) { return true }
        if CharacterSet.decimalDigits.contains(scalar) { return true }
        return false
    }
}
