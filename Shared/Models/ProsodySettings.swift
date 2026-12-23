import Foundation

public enum WarmthPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case off
    case gentle
    case cozyNight

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .off: return "Neutral"
        case .gentle: return "Gentle Warmth"
        case .cozyNight: return "Cozy Night"
        }
    }

    public var summary: String {
        switch self {
        case .off: return "Unfiltered voice output"
        case .gentle: return "Softens sharp highs for natural conversational listening"
        case .cozyNight: return "Softer, darker tone tailored for bedtime stories"
        }
    }

    /// 1-pole low-pass softening blend amount (0 = dry, higher = warmer/softer highs).
    public var cutoffHz: Float? {
        switch self {
        case .off: return nil
        case .gentle: return 6_400
        case .cozyNight: return 4_400
        }
    }

    /// Wet mix ratio for high-shelf softening so consonant clarity stays intact.
    public var wetMix: Float {
        switch self {
        case .off: return 0
        case .gentle: return 0.42
        case .cozyNight: return 0.62
        }
    }
}

public struct ProsodySettings: Codable, Equatable, Sendable {
    public var baseSpeed: Float
    public var sentencePauseMs: Int
    public var dialoguePauseMs: Int
    public var paragraphPauseMs: Int
    public var warmthPreset: WarmthPreset
    public var normalizeLoudness: Bool
    public var smoothDialogueTransitions: Bool

    public init(
        baseSpeed: Float = 0.95,
        sentencePauseMs: Int = 240,
        dialoguePauseMs: Int = 310,
        paragraphPauseMs: Int = 520,
        warmthPreset: WarmthPreset = .gentle,
        normalizeLoudness: Bool = true,
        smoothDialogueTransitions: Bool = true
    ) {
        self.baseSpeed = baseSpeed
        self.sentencePauseMs = sentencePauseMs
        self.dialoguePauseMs = dialoguePauseMs
        self.paragraphPauseMs = paragraphPauseMs
        self.warmthPreset = warmthPreset
        self.normalizeLoudness = normalizeLoudness
        self.smoothDialogueTransitions = smoothDialogueTransitions
    }

    public static let `default` = ProsodySettings()

    public func clamped() -> ProsodySettings {
        ProsodySettings(
            baseSpeed: min(max(baseSpeed, 0.75), 1.35),
            sentencePauseMs: min(max(sentencePauseMs, 100), 500),
            dialoguePauseMs: min(max(dialoguePauseMs, 150), 600),
            paragraphPauseMs: min(max(paragraphPauseMs, 250), 900),
            warmthPreset: warmthPreset,
            normalizeLoudness: normalizeLoudness,
            smoothDialogueTransitions: smoothDialogueTransitions
        )
    }
}
