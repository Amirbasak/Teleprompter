import Testing
@testable import TeleprompterCore

struct PersianTextTests {

    @Test func normalizationCollapsesArabicAndPersianSpellings() {
        #expect(PersianText.normalizeToken("ميخواهم") == "میخواهم")
        #expect(PersianText.normalizeToken("كتاب") == "کتاب")
        #expect(PersianText.normalizeToken("می‌شود") == "میشود")
        #expect(PersianText.normalizeToken("آسمان") == "اسمان")
    }

    @Test func normalizationRemovesDiacriticsAndPunctuation() {
        #expect(PersianText.normalizeToken("سَلام،") == "سلام")
        #expect(PersianText.normalizeToken("«خوب»") == "خوب")
        #expect(PersianText.normalizeToken("۱۲۳") == "123")
    }

    @Test func tokenizerKeepsDisplayAndNormalizedForms() {
        let tokens = PersianText.tokenize(line: "سلام، به همه!")
        #expect(tokens.count == 3)
        #expect(tokens[0].display == "سلام،")
        #expect(tokens[0].normalized == "سلام")
        #expect(tokens[2].normalized == "همه")
    }
}

struct ScriptDocumentTests {

    @Test func documentParsesLinesAndTokenIds() {
        let document = ScriptDocument(text: "سلام، به همه!\nامروز خوب است.")
        #expect(document.lines.count == 2)
        #expect(document.tokens.count == 6)
        #expect(document.lineIndex(forToken: 0) == 0)
        #expect(document.lineIndex(forToken: 3) == 1)
        #expect(document.lineIndex(forToken: 5) == 1)
    }

    @Test func leadingAndTrailingBlankLinesAreTrimmed() {
        let document = ScriptDocument(text: "\n\nسلام به همه\n\n")
        #expect(document.lines.count == 1)
        #expect(document.tokens.count == 3)
        #expect(document.lineIndex(forToken: 2) == 0)
    }

    @Test func blankLinesInsideTextArePreserved() {
        let document = ScriptDocument(text: "خط اول\n\nخط دوم")
        #expect(document.lines.count == 3)
        #expect(document.lines[1].tokens.count == 0)
        #expect(document.lineIndex(forToken: 2) == 2)
    }
}

struct FuzzyMatchTests {

    @Test func identicalStringsScoreOne() {
        #expect(FuzzyMatch.similarity("سلام", "سلام") == 1.0)
    }

    @Test func singleEditIsStillSimilar() {
        #expect(FuzzyMatch.similarity("سلام", "صلام") >= 0.7)
    }

    @Test func completelyDifferentStringsScoreLow() {
        #expect(FuzzyMatch.similarity("سلام", "کتاب") < 0.3)
    }
}

struct ScriptTrackerTests {

    private func makeTracker(_ script: String) -> ScriptTracker {
        ScriptTracker(document: ScriptDocument(text: script))
    }

    @Test func advancesToTheEndOfAShortPhrase() {
        let tracker = makeTracker("سلام به همه دوستان امروز درباره هوش مصنوعی صحبت می کنیم")
        let update = tracker.update(transcript: "سلام به همه")

        #expect(update.advanced)
        #expect(tracker.cursor == 3)
    }

    @Test func advancesIncrementally() {
        let tracker = makeTracker("سلام به همه دوستان امروز درباره هوش مصنوعی صحبت می کنیم")

        _ = tracker.update(transcript: "سلام به همه")
        #expect(tracker.cursor == 3)

        _ = tracker.update(transcript: "سلام به همه دوستان امروز")
        #expect(tracker.cursor == 5)
    }

    @Test func toleratesOneMisrecognizedWord() {
        let tracker = makeTracker("سلام به همه دوستان امروز درباره هوش مصنوعی صحبت می کنیم")
        let update = tracker.update(transcript: "سلام یه همه")

        #expect(update.advanced)
        #expect(tracker.cursor == 3)
    }

    @Test func neverMovesBackwardsOnShorterTranscript() {
        let tracker = makeTracker("سلام به همه دوستان امروز درباره هوش مصنوعی صحبت می کنیم")
        _ = tracker.update(transcript: "سلام به همه دوستان")
        let afterAdvance = tracker.cursor
        #expect(afterAdvance == 4)

        _ = tracker.update(transcript: "سلام")
        #expect(tracker.cursor == afterAdvance)
    }

    @Test func jumpForwardIsCappedPerUpdateButEventuallyCatchesUp() {
        let words = (0..<80).map { "واژه\($0)" }
        let tracker = makeTracker(words.joined(separator: " "))
        let spoken = "واژه40 واژه41 واژه42 واژه43 واژه44"

        _ = tracker.update(transcript: spoken)
        #expect(tracker.cursor <= 40)

        _ = tracker.update(transcript: spoken)
        #expect(tracker.cursor >= 42)
    }

    @Test func silenceDoesNotMoveTheCursor() {
        let tracker = makeTracker("سلام به همه دوستان")
        let update = tracker.update(transcript: "")
        #expect(!update.advanced)
        #expect(tracker.cursor == 0)
    }

    @Test func reset() {
        let tracker = makeTracker("سلام به همه دوستان")
        _ = tracker.update(transcript: "سلام به همه")
        tracker.reset(to: 0)
        #expect(tracker.cursor == 0)
    }
}
