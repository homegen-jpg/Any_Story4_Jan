import Foundation

public struct NarrativeChunk: Equatable, Sendable {
    public let text: String
    public let rateMultiplier: Float
    public let trailingPauseMs: Int

    public init(text: String, rateMultiplier: Float, trailingPauseMs: Int) {
        self.text = text
        self.rateMultiplier = rateMultiplier
        self.trailingPauseMs = trailingPauseMs
    }
}

/// Splits preprocessed story segments into natural conversational breath units
/// with genre-friendly pauses for sentences, dialogue turns, paragraphs, and scene breaks.
public struct StoryChunker {
    public let maxChars: Int

    private static let abbreviations: Set<String> = [
        "mr.", "mrs.", "ms.", "dr.", "prof.", "sr.", "jr.", "st.", "vs.", "etc.",
        "ave.", "rd.", "blvd.", "apt.", "no.", "fig.", "vol.", "ch.", "p.", "pp.",
        "a.m.", "p.m.", "e.g.", "i.e."
    ]

    public init(maxChars: Int = 220) {
        self.maxChars = max(80, maxChars)
    }

    public func chunk(segments: [ParsedSSMLSegment], settings: ProsodySettings) -> [NarrativeChunk] {
        var output: [NarrativeChunk] = []

        for segment in segments {
            let preprocessed = StoryTextPreprocessor.preprocess(segment.text)
            guard !preprocessed.isEmpty else { continue }

            let paragraphs = preprocessed
                .components(separatedBy: "\n\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }

            var producedAnyInSegment = false

            for (pIndex, paragraph) in paragraphs.enumerated() {
                if paragraph == StoryTextPreprocessor.sceneBreakToken {
                    if let last = output.popLast() {
                        let scenePause = settings.paragraphPauseMs + 160
                        output.append(
                            NarrativeChunk(
                                text: last.text,
                                rateMultiplier: last.rateMultiplier,
                                trailingPauseMs: max(last.trailingPauseMs, scenePause)
                            )
                        )
                    }
                    continue
                }

                let sentences = splitIntoSentences(paragraph)
                let grouped = groupOrSplitSentences(sentences)
                let isLastParagraph = (pIndex == paragraphs.count - 1)

                for (gIndex, text) in grouped.enumerated() {
                    let isLastInParagraph = (gIndex == grouped.count - 1)
                    var pauseMs: Int

                    if isLastInParagraph && !isLastParagraph {
                        pauseMs = settings.paragraphPauseMs
                    } else if settings.smoothDialogueTransitions && endsWithDialogueQuote(text) {
                        pauseMs = settings.dialoguePauseMs
                    } else {
                        pauseMs = settings.sentencePauseMs
                    }

                    if isLastInParagraph && isLastParagraph {
                        pauseMs = max(pauseMs, segment.trailingBreakMs)
                    }

                    output.append(
                        NarrativeChunk(
                            text: text,
                            rateMultiplier: segment.rateMultiplier,
                            trailingPauseMs: pauseMs
                        )
                    )
                    producedAnyInSegment = true
                }
            }

            if !producedAnyInSegment && segment.trailingBreakMs > 0, let last = output.popLast() {
                output.append(
                    NarrativeChunk(
                        text: last.text,
                        rateMultiplier: last.rateMultiplier,
                        trailingPauseMs: max(last.trailingPauseMs, segment.trailingBreakMs)
                    )
                )
            }
        }

        return output
    }

    public func splitIntoSentences(_ paragraph: String) -> [String] {
        let chars = Array(paragraph)
        var sentences: [String] = []
        var start = 0
        var i = 0

        while i < chars.count {
            let ch = chars[i]
            if ch == "." || ch == "!" || ch == "?" {
                // Skip ellipses ("...") as a single punctuation cluster.
                if ch == "." && i + 1 < chars.count && chars[i + 1] == "." {
                    while i + 1 < chars.count && chars[i + 1] == "." {
                        i += 1
                    }
                    i += 1
                    continue
                }

                var endIndex = i
                // Absorb closing quotes or parentheses immediately after sentence punctuation.
                while endIndex + 1 < chars.count && isClosingWrapper(chars[endIndex + 1]) {
                    endIndex += 1
                }

                let isAtEnd = (endIndex == chars.count - 1)
                let followedByWhitespace = (endIndex + 1 < chars.count && chars[endIndex + 1].isWhitespace)

                if isAtEnd || followedByWhitespace {
                    let candidate = String(chars[start...endIndex])
                        .trimmingCharacters(in: .whitespacesAndNewlines)

                    if ch == "." && isAbbreviationEnding(candidate) && !isAtEnd {
                        i = endIndex + 1
                        continue
                    }

                    if !candidate.isEmpty {
                        sentences.append(candidate)
                    }
                    start = endIndex + 1
                    while start < chars.count && chars[start].isWhitespace {
                        start += 1
                    }
                    i = start
                    continue
                }
            }
            i += 1
        }

        if start < chars.count {
            let remainder = String(chars[start...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !remainder.isEmpty {
                sentences.append(remainder)
            }
        }

        return sentences
    }

    private func groupOrSplitSentences(_ sentences: [String]) -> [String] {
        var result: [String] = []
        var buffer = ""

        for sentence in sentences {
            if sentence.count > maxChars {
                if !buffer.isEmpty {
                    result.append(buffer)
                    buffer = ""
                }
                result.append(contentsOf: splitLongSentence(sentence))
                continue
            }

            // Do not merge across dialogue turns so each speaker gets a natural breath pause.
            let shouldKeepSeparate = !buffer.isEmpty && (endsWithDialogueQuote(buffer) || sentence.hasPrefix("\""))
            if !buffer.isEmpty && (shouldKeepSeparate || buffer.count + 1 + sentence.count > maxChars) {
                result.append(buffer)
                buffer = sentence
            } else if buffer.isEmpty {
                buffer = sentence
            } else {
                buffer += " " + sentence
            }
        }

        if !buffer.isEmpty {
            result.append(buffer)
        }
        return result
    }

    private func splitLongSentence(_ sentence: String) -> [String] {
        var parts: [String] = []
        var remaining = sentence.trimmingCharacters(in: .whitespacesAndNewlines)

        while remaining.count > maxChars {
            let prefixLimit = remaining.index(remaining.startIndex, offsetBy: maxChars)
            let searchWindow = remaining[..<prefixLimit]

            let splitIndex: String.Index? =
                searchWindow.lastIndex(of: ";")
                ?? searchWindow.lastIndex(of: ":")
                ?? searchWindow.lastIndex(of: ",")
                ?? searchWindow.lastIndex(of: " ")

            guard let idx = splitIndex, idx > remaining.startIndex else {
                parts.append(String(remaining[..<prefixLimit]).trimmingCharacters(in: .whitespaces))
                remaining = String(remaining[prefixLimit...]).trimmingCharacters(in: .whitespaces)
                continue
            }

            let includeChar = remaining[idx] != " "
            let cutEnd = includeChar ? remaining.index(after: idx) : idx
            let chunk = String(remaining[..<cutEnd]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !chunk.isEmpty {
                parts.append(chunk)
            }
            remaining = String(remaining[cutEnd...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if !remaining.isEmpty {
            parts.append(remaining)
        }
        return parts
    }

    private func isAbbreviationEnding(_ text: String) -> Bool {
        let lower = text.lowercased()
        guard let lastWord = lower.split(separator: " ").last else { return false }
        let cleaned = lastWord.trimmingCharacters(in: CharacterSet(charactersIn: "\"'()"))
        if Self.abbreviations.contains(cleaned) {
            return true
        }
        // Single-letter middle initials like "J."
        if cleaned.count == 2 && cleaned.hasSuffix(".") && cleaned.first?.isLetter == true {
            return true
        }
        return false
    }

    private func endsWithDialogueQuote(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasSuffix(".\"")
            || trimmed.hasSuffix("?\"")
            || trimmed.hasSuffix("!\"")
            || trimmed.hasSuffix(".'")
    }

    private func isClosingWrapper(_ ch: Character) -> Bool {
        ch == "\"" || ch == "'" || ch == ")" || ch == "]"
    }
}
