import Foundation

public struct ParsedSSMLSegment: Equatable, Sendable {
    public let text: String
    public let rateMultiplier: Float
    public let trailingBreakMs: Int

    public init(text: String, rateMultiplier: Float = 1.0, trailingBreakMs: Int = 0) {
        self.text = text
        self.rateMultiplier = rateMultiplier
        self.trailingBreakMs = trailingBreakMs
    }
}

public final class SSMLParser {
    public init() {}

    public func parse(_ input: String) -> [ParsedSSMLSegment] {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        // If input does not appear to contain XML markup, return it directly as plain text.
        if !trimmed.contains("<") || !trimmed.contains(">") {
            return [ParsedSSMLSegment(text: trimmed, rateMultiplier: 1.0, trailingBreakMs: 0)]
        }

        let wrapped: String
        if trimmed.lowercased().hasPrefix("<speak") || trimmed.lowercased().hasPrefix("<?xml") {
            wrapped = trimmed
        } else {
            wrapped = "<speak>\(trimmed)</speak>"
        }

        if let data = wrapped.data(using: .utf8) {
            let delegate = SSMLXMLDelegate()
            let parser = XMLParser(data: data)
            parser.delegate = delegate
            parser.shouldProcessNamespaces = false
            parser.shouldResolveExternalEntities = false
            if parser.parse() {
                let segments = delegate.finalizeSegments()
                if !segments.isEmpty {
                    return segments
                }
            }
        }

        // Resilient fallback if SSML contains unescaped characters like '&' or malformed tags.
        let stripped = stripTagsFallback(trimmed)
        guard !stripped.isEmpty else { return [] }
        return [ParsedSSMLSegment(text: stripped, rateMultiplier: 1.0, trailingBreakMs: 0)]
    }

    public static func parseRate(_ rawValue: String) -> Float {
        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch value {
        case "x-slow": return 0.75
        case "slow": return 0.85
        case "medium", "default": return 1.0
        case "fast": return 1.18
        case "x-fast": return 1.35
        default: break
        }

        if value.hasSuffix("%") {
            let numStr = String(value.dropLast())
            if let pct = Float(numStr) {
                let factor: Float
                if numStr.hasPrefix("+") || numStr.hasPrefix("-") {
                    factor = 1.0 + (pct / 100.0)
                } else {
                    factor = pct / 100.0
                }
                return min(max(factor, 0.6), 1.8)
            }
        }

        if let direct = Float(value) {
            return min(max(direct, 0.6), 1.8)
        }
        return 1.0
    }

    public static func parseBreakMilliseconds(time: String?, strength: String?) -> Int {
        if let time {
            let lower = time.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if lower.hasSuffix("ms"), let ms = Double(lower.dropLast(2)) {
                return min(max(Int(ms.rounded()), 0), 3_000)
            }
            if lower.hasSuffix("s"), let seconds = Double(lower.dropLast(1)) {
                return min(max(Int((seconds * 1_000.0).rounded()), 0), 3_000)
            }
        }
        if let strength {
            switch strength.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "none": return 0
            case "x-weak": return 100
            case "weak": return 180
            case "medium": return 320
            case "strong": return 550
            case "x-strong": return 850
            default: break
            }
        }
        return 0
    }

    private func stripTagsFallback(_ input: String) -> String {
        var text = input.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "&amp;", with: "&")
        text = text.replacingOccurrences(of: "&lt;", with: "<")
        text = text.replacingOccurrences(of: "&gt;", with: ">")
        text = text.replacingOccurrences(of: "&quot;", with: "\"")
        text = text.replacingOccurrences(of: "&apos;", with: "'")
        text = text.replacingOccurrences(of: "[ \\t]{2,}", with: " ", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private final class SSMLXMLDelegate: NSObject, XMLParserDelegate {
    private var rateStack: [Float] = [1.0]
    private var currentText = ""
    private var segments: [ParsedSSMLSegment] = []

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let name = elementName.lowercased()
        switch name {
        case "prosody":
            let nextRate: Float
            if let rateAttr = attributeDict["rate"] {
                nextRate = min(max((rateStack.last ?? 1.0) * SSMLParser.parseRate(rateAttr), 0.6), 1.8)
            } else {
                nextRate = rateStack.last ?? 1.0
            }
            flushCurrentText(trailingBreakMs: 0)
            rateStack.append(nextRate)
        case "break":
            let ms = SSMLParser.parseBreakMilliseconds(
                time: attributeDict["time"],
                strength: attributeDict["strength"]
            )
            flushCurrentText(trailingBreakMs: ms)
        case "p":
            flushCurrentText(trailingBreakMs: 0)
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText.append(string)
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let name = elementName.lowercased()
        switch name {
        case "prosody":
            flushCurrentText(trailingBreakMs: 0)
            if rateStack.count > 1 {
                rateStack.removeLast()
            }
        case "p":
            flushCurrentText(trailingBreakMs: 420)
        case "s":
            flushCurrentText(trailingBreakMs: 180)
        default:
            break
        }
    }

    func finalizeSegments() -> [ParsedSSMLSegment] {
        flushCurrentText(trailingBreakMs: 0)
        return segments
    }

    private func flushCurrentText(trailingBreakMs: Int) {
        let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        currentText = ""
        if !trimmed.isEmpty {
            segments.append(
                ParsedSSMLSegment(
                    text: trimmed,
                    rateMultiplier: rateStack.last ?? 1.0,
                    trailingBreakMs: trailingBreakMs
                )
            )
        } else if trailingBreakMs > 0, let last = segments.popLast() {
            segments.append(
                ParsedSSMLSegment(
                    text: last.text,
                    rateMultiplier: last.rateMultiplier,
                    trailingBreakMs: max(last.trailingBreakMs, trailingBreakMs)
                )
            )
        }
    }
}
