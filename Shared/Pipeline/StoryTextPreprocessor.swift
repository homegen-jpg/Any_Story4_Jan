import Foundation

/// Cleans raw novel/story text so neural TTS reads naturally and conversationally
/// instead of stumbling over web-novel formatting, scene dividers, or ALL-CAPS headers.
public enum StoryTextPreprocessor {
    public static let sceneBreakToken = "[SCENE_BREAK]"

    private static let preservedAcronyms: Set<String> = [
        "FBI", "CIA", "NSA", "NYC", "USA", "DNA", "RNA", "GPS", "ATM", "VIP",
        "CEO", "CFO", "CTO", "MRI", "PDF", "SMS", "FAQ", "SOS", "DIY", "TV",
        "ID", "OK", "AM", "PM", "UK", "EU", "UN", "VR", "AI", "ER", "ICU", "PR"
    ]

    public static func preprocess(_ input: String) -> String {
        guard !input.isEmpty else { return "" }

        var text = input
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        // Normalize typographic punctuation into TTS-friendly forms.
        text = text
            .replacingOccurrences(of: "\u{201C}", with: "\"") // “
            .replacingOccurrences(of: "\u{201D}", with: "\"") // ”
            .replacingOccurrences(of: "\u{2018}", with: "'")  // ‘
            .replacingOccurrences(of: "\u{2019}", with: "'")  // ’
            .replacingOccurrences(of: "\u{2026}", with: "...") // …
            .replacingOccurrences(of: "\u{00A0}", with: " ")

        // Replace scene break lines (e.g., "***", "---", "~~~", "* * *", "• • •").
        let scenePattern = "(?m)^[ \\t]*(?:\\*[ \\t]*){3,}$|^[ \\t]*(?:-[ \\t]*){3,}$|^[ \\t]*(?:~[ \\t]*){3,}$|^[ \\t]*(?:•[ \\t]*){3,}$"
        text = text.replacingOccurrences(
            of: scenePattern,
            with: "\n\n\(sceneBreakToken)\n\n",
            options: .regularExpression
        )

        // Strip markdown emphasis markers while keeping inner words intact.
        text = text.replacingOccurrences(of: "\\*\\*([^*\\n]+)\\*\\*", with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\*([^*\\n]+)\\*", with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: "__([^_\\n]+)__", with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: "(?<!\\w)_([^_\\n]+)_(?!\\w)", with: "$1", options: .regularExpression)

        // Convert em-dashes and double hyphens into soft conversational pauses.
        text = text.replacingOccurrences(of: "\\s*[—–]\\s*", with: ", ", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\s*--\\s*", with: ", ", options: .regularExpression)

        // Clean repeated punctuation like "...." or ", ," into natural cadence.
        text = text.replacingOccurrences(of: "\\.{4,}", with: "...", options: .regularExpression)
        text = text.replacingOccurrences(of: ",\\s*,", with: ",", options: .regularExpression)
        text = text.replacingOccurrences(of: "([.!?]),", with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: "!{2,}", with: "!", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\?{2,}", with: "?", options: .regularExpression)

        // Normalize paragraph spacing: collapse single line wraps, preserve double newlines.
        let rawParagraphs = text.components(separatedBy: "\n\n")
        let processedParagraphs = rawParagraphs.compactMap { rawParagraph -> String? in
            let collapsedLines = rawParagraph
                .components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            guard !collapsedLines.isEmpty else { return nil }

            let joined = collapsedLines.joined(separator: " ")
            if joined == sceneBreakToken {
                return sceneBreakToken
            }

            let normalizedCase = normalizeAllCapsWords(in: joined)
            return normalizedCase
                .replacingOccurrences(of: "[ \\t]{2,}", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return processedParagraphs.joined(separator: "\n\n")
    }

    private static func normalizeAllCapsWords(in line: String) -> String {
        let lettersOnly = line.filter(\.isLetter)
        let isEntireLineShouted = lettersOnly.count >= 6 && lettersOnly == lettersOnly.uppercased()

        let tokens = line.split(separator: " ", omittingEmptySubsequences: false)
        var result: [String] = []
        result.reserveCapacity(tokens.count)

        for (index, tokenSub) in tokens.enumerated() {
            let token = String(tokenSub)
            if token == sceneBreakToken {
                result.append(token)
                continue
            }

            let coreLetters = token.filter(\.isLetter)
            let isAllCaps = !coreLetters.isEmpty && coreLetters == coreLetters.uppercased()

            if isAllCaps && !preservedAcronyms.contains(coreLetters.uppercased()) {
                if coreLetters.count >= 4 || (isEntireLineShouted && coreLetters.count >= 2) {
                    if isEntireLineShouted && index == 0 {
                        result.append(capitalizingFirstLetter(of: token))
                    } else if isEntireLineShouted {
                        // Title-case short chapter headers (<= 4 words), sentence-case longer shouted lines.
                        result.append(tokens.count <= 4 ? capitalizingFirstLetter(of: token) : token.lowercased())
                    } else {
                        result.append(token.lowercased())
                    }
                    continue
                }
            }
            result.append(token)
        }

        return result.joined(separator: " ")
    }

    private static func capitalizingFirstLetter(of token: String) -> String {
        let lower = token.lowercased()
        guard let firstLetterIndex = lower.firstIndex(where: \.isLetter) else {
            return lower
        }
        var chars = Array(lower)
        let offset = lower.distance(from: lower.startIndex, to: firstLetterIndex)
        chars[offset] = Character(chars[offset].uppercased())
        return String(chars)
    }
}
