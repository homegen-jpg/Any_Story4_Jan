import Foundation

public enum VoiceEngineKind: String, Codable, Sendable {
    case kokoro
    case piperVits
}

public struct VoicePack: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let displayName: String
    public let subtitle: String
    public let engine: VoiceEngineKind
    public let downloadURL: URL
    public let archiveFolderName: String
    public let approximateSizeMB: Int
    public let preferredModelFilename: String
    public let voicesFilename: String?
    public let tokensFilename: String
    public let dataDirName: String
    public let nativeSampleRate: Int
    public let isRecommended: Bool
    public let memoryTierLabel: String

    public init(
        id: String,
        displayName: String,
        subtitle: String,
        engine: VoiceEngineKind,
        downloadURL: URL,
        archiveFolderName: String,
        approximateSizeMB: Int,
        preferredModelFilename: String,
        voicesFilename: String?,
        tokensFilename: String,
        dataDirName: String,
        nativeSampleRate: Int,
        isRecommended: Bool,
        memoryTierLabel: String
    ) {
        self.id = id
        self.displayName = displayName
        self.subtitle = subtitle
        self.engine = engine
        self.downloadURL = downloadURL
        self.archiveFolderName = archiveFolderName
        self.approximateSizeMB = approximateSizeMB
        self.preferredModelFilename = preferredModelFilename
        self.voicesFilename = voicesFilename
        self.tokensFilename = tokensFilename
        self.dataDirName = dataDirName
        self.nativeSampleRate = nativeSampleRate
        self.isRecommended = isRecommended
        self.memoryTierLabel = memoryTierLabel
    }
}

public struct StoryVoiceProfile: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let displayName: String
    public let shortName: String
    public let accentLabel: String
    public let languageCode: String
    public let packID: String
    public let speakerID: Int
    public let styleTag: String
    public let description: String
    public let defaultSpeedMultiplier: Float
    public let sampleQuote: String

    public init(
        id: String,
        displayName: String,
        shortName: String,
        accentLabel: String,
        languageCode: String,
        packID: String,
        speakerID: Int,
        styleTag: String,
        description: String,
        defaultSpeedMultiplier: Float,
        sampleQuote: String
    ) {
        self.id = id
        self.displayName = displayName
        self.shortName = shortName
        self.accentLabel = accentLabel
        self.languageCode = languageCode
        self.packID = packID
        self.speakerID = speakerID
        self.styleTag = styleTag
        self.description = description
        self.defaultSpeedMultiplier = defaultSpeedMultiplier
        self.sampleQuote = sampleQuote
    }
}

public enum VoiceCatalog {
    public static let kokoroPackID = "kokoro-int8-en"
    public static let piperLessacPackID = "piper-lessac-fp16"
    public static let piperAmyPackID = "piper-amy-fp16"
    public static let piperRyanPackID = "piper-ryan-fp16"

    public static let packs: [VoicePack] = [
        VoicePack(
            id: kokoroPackID,
            displayName: "Kokoro Conversational Pack",
            subtitle: "10 expressive US & British storytelling voices in one offline pack",
            engine: .kokoro,
            downloadURL: URL(string: "https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-en-v0_19.tar.bz2")!,
            archiveFolderName: "kokoro-int8-en-v0_19",
            approximateSizeMB: 99,
            preferredModelFilename: "model.int8.onnx",
            voicesFilename: "voices.bin",
            tokensFilename: "tokens.txt",
            dataDirName: "espeak-ng-data",
            nativeSampleRate: 24_000,
            isRecommended: true,
            memoryTierLabel: "Standard RAM"
        ),
        VoicePack(
            id: piperLessacPackID,
            displayName: "Piper — Lessac (Low RAM)",
            subtitle: "Polished audiobook narrator tuned for lightweight memory usage",
            engine: .piperVits,
            downloadURL: URL(string: "https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper-en_US-lessac-medium-fp16.tar.bz2")!,
            archiveFolderName: "vits-piper-en_US-lessac-medium-fp16",
            approximateSizeMB: 34,
            preferredModelFilename: "en_US-lessac-medium.onnx",
            voicesFilename: nil,
            tokensFilename: "tokens.txt",
            dataDirName: "espeak-ng-data",
            nativeSampleRate: 22_050,
            isRecommended: false,
            memoryTierLabel: "Low RAM"
        ),
        VoicePack(
            id: piperAmyPackID,
            displayName: "Piper — Amy (Low RAM)",
            subtitle: "Friendly, warm conversational reader for older iPhones",
            engine: .piperVits,
            downloadURL: URL(string: "https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper-en_US-amy-medium-fp16.tar.bz2")!,
            archiveFolderName: "vits-piper-en_US-amy-medium-fp16",
            approximateSizeMB: 34,
            preferredModelFilename: "en_US-amy-medium.onnx",
            voicesFilename: nil,
            tokensFilename: "tokens.txt",
            dataDirName: "espeak-ng-data",
            nativeSampleRate: 22_050,
            isRecommended: false,
            memoryTierLabel: "Low RAM"
        ),
        VoicePack(
            id: piperRyanPackID,
            displayName: "Piper — Ryan (Low RAM)",
            subtitle: "Calm, warm male storyteller with compact extension footprint",
            engine: .piperVits,
            downloadURL: URL(string: "https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper-en_US-ryan-medium-fp16.tar.bz2")!,
            archiveFolderName: "vits-piper-en_US-ryan-medium-fp16",
            approximateSizeMB: 34,
            preferredModelFilename: "en_US-ryan-medium.onnx",
            voicesFilename: nil,
            tokensFilename: "tokens.txt",
            dataDirName: "espeak-ng-data",
            nativeSampleRate: 22_050,
            isRecommended: false,
            memoryTierLabel: "Low RAM"
        )
    ]

    public static let voices: [StoryVoiceProfile] = [
        // Kokoro INT8 English v0.19 curated speaker IDs
        StoryVoiceProfile(
            id: "com.storyvoice.provider.voice.kokoro.bella",
            displayName: "StoryVoice — Bella",
            shortName: "Bella",
            accentLabel: "US English",
            languageCode: "en-US",
            packID: kokoroPackID,
            speakerID: 1,
            styleTag: "Warm Romance & Fiction",
            description: "Warm, expressive, and gently conversational—ideal for long romance and drama chapters.",
            defaultSpeedMultiplier: 0.95,
            sampleQuote: "The rain tapped softly against the café window. \"You came back,\" she whispered, setting her teacup down."
        ),
        StoryVoiceProfile(
            id: "com.storyvoice.provider.voice.kokoro.nicole",
            displayName: "StoryVoice — Nicole",
            shortName: "Nicole",
            accentLabel: "US English",
            languageCode: "en-US",
            packID: kokoroPackID,
            speakerID: 2,
            styleTag: "Intimate Soft Narrator",
            description: "Soft, soothing, close-mic cadence that feels relaxed and cozy for late-night listening.",
            defaultSpeedMultiplier: 0.94,
            sampleQuote: "By midnight, the house had finally gone quiet, leaving only the cedarwood crackle of the fireplace."
        ),
        StoryVoiceProfile(
            id: "com.storyvoice.provider.voice.kokoro.sarah",
            displayName: "StoryVoice — Sarah",
            shortName: "Sarah",
            accentLabel: "US English",
            languageCode: "en-US",
            packID: kokoroPackID,
            speakerID: 3,
            styleTag: "Clear Conversational",
            description: "Pleasant, balanced everyday tone that stays easy to listen to across hours of chapters.",
            defaultSpeedMultiplier: 0.97,
            sampleQuote: "She folded the letter twice before tucking it into her coat pocket and stepping into the morning sun."
        ),
        StoryVoiceProfile(
            id: "com.storyvoice.provider.voice.kokoro.sky",
            displayName: "StoryVoice — Sky",
            shortName: "Sky",
            accentLabel: "US English",
            languageCode: "en-US",
            packID: kokoroPackID,
            speakerID: 4,
            styleTag: "Bright Expressive",
            description: "Light, lively storytelling energy that brings witty banter and modern fiction to life.",
            defaultSpeedMultiplier: 0.98,
            sampleQuote: "\"Tell me you didn't actually bring the map,\" Leo laughed, squinting at the crumpled parchment."
        ),
        StoryVoiceProfile(
            id: "com.storyvoice.provider.voice.kokoro.adam",
            displayName: "StoryVoice — Adam",
            shortName: "Adam",
            accentLabel: "US English",
            languageCode: "en-US",
            packID: kokoroPackID,
            speakerID: 5,
            styleTag: "Steady Conversational",
            description: "Grounded, natural male voice with relaxed phrasing suited for contemporary novels.",
            defaultSpeedMultiplier: 0.96,
            sampleQuote: "The harbor smelled of salt and cedar. He checked his watch once, then smiled at the approaching ferry."
        ),
        StoryVoiceProfile(
            id: "com.storyvoice.provider.voice.kokoro.michael",
            displayName: "StoryVoice — Michael",
            shortName: "Michael",
            accentLabel: "US English",
            languageCode: "en-US",
            packID: kokoroPackID,
            speakerID: 6,
            styleTag: "Calm Deep Storyteller",
            description: "Deep, unhurried baritone with smooth warmth—great for suspense, fantasy, and bedtime stories.",
            defaultSpeedMultiplier: 0.94,
            sampleQuote: "Beyond the northern ridge, lanterns blinked to life one by one—a quiet promise that the pass was open."
        ),
        StoryVoiceProfile(
            id: "com.storyvoice.provider.voice.kokoro.emma",
            displayName: "StoryVoice — Emma",
            shortName: "Emma",
            accentLabel: "British English",
            languageCode: "en-GB",
            packID: kokoroPackID,
            speakerID: 7,
            styleTag: "Classic British Novel",
            description: "Warm British elegance with crisp diction and natural conversational flow.",
            defaultSpeedMultiplier: 0.95,
            sampleQuote: "Autumn arrived in the Cotswolds with crisp skies and the unmistakable scent of woodsmoke."
        ),
        StoryVoiceProfile(
            id: "com.storyvoice.provider.voice.kokoro.isabella",
            displayName: "StoryVoice — Isabella",
            shortName: "Isabella",
            accentLabel: "British English",
            languageCode: "en-GB",
            packID: kokoroPackID,
            speakerID: 8,
            styleTag: "Gentle British Fiction",
            description: "Tender, graceful British narration tailored for heartfelt fiction and historical romance.",
            defaultSpeedMultiplier: 0.94,
            sampleQuote: "\"Some promises,\" she murmured by the garden gate, \"are worth keeping even after all these years.\""
        ),
        StoryVoiceProfile(
            id: "com.storyvoice.provider.voice.kokoro.george",
            displayName: "StoryVoice — George",
            shortName: "George",
            accentLabel: "British English",
            languageCode: "en-GB",
            packID: kokoroPackID,
            speakerID: 9,
            styleTag: "Mystery & Fantasy",
            description: "Rich, measured British storyteller ideal for atmospheric mysteries and sweeping fantasy.",
            defaultSpeedMultiplier: 0.95,
            sampleQuote: "The library clock struck eleven. Somewhere behind the oak shelves, a hidden latch clicked open."
        ),
        StoryVoiceProfile(
            id: "com.storyvoice.provider.voice.kokoro.lewis",
            displayName: "StoryVoice — Lewis",
            shortName: "Lewis",
            accentLabel: "British English",
            languageCode: "en-GB",
            packID: kokoroPackID,
            speakerID: 10,
            styleTag: "Friendly British Male",
            description: "Approachable, conversational British voice that feels like a friend reading aloud.",
            defaultSpeedMultiplier: 0.96,
            sampleQuote: "He poured two mugs of tea and slid one across the table. \"Right then—start from the beginning.\""
        ),

        // Piper FP16 lightweight low-RAM fallback voices
        StoryVoiceProfile(
            id: "com.storyvoice.provider.voice.piper.lessac",
            displayName: "StoryVoice — Lessac (Lite)",
            shortName: "Lessac",
            accentLabel: "US English",
            languageCode: "en-US",
            packID: piperLessacPackID,
            speakerID: 0,
            styleTag: "Cozy Audiobook (Low RAM)",
            description: "Polished, classic audiobook cadence in a compact 34 MB pack for memory-constrained devices.",
            defaultSpeedMultiplier: 0.96,
            sampleQuote: "A thin mist drifted over the meadow as the first pale light touched the treetops."
        ),
        StoryVoiceProfile(
            id: "com.storyvoice.provider.voice.piper.amy",
            displayName: "StoryVoice — Amy (Lite)",
            shortName: "Amy",
            accentLabel: "US English",
            languageCode: "en-US",
            packID: piperAmyPackID,
            speakerID: 0,
            styleTag: "Conversational (Low RAM)",
            description: "Warm and approachable US narrator with an ultra-light runtime footprint.",
            defaultSpeedMultiplier: 0.96,
            sampleQuote: "\"I almost didn't recognize you,\" she said with a bright smile, brushing snow from her scarf."
        ),
        StoryVoiceProfile(
            id: "com.storyvoice.provider.voice.piper.ryan",
            displayName: "StoryVoice — Ryan (Lite)",
            shortName: "Ryan",
            accentLabel: "US English",
            languageCode: "en-US",
            packID: piperRyanPackID,
            speakerID: 0,
            styleTag: "Warm Male (Low RAM)",
            description: "Relaxed, steady male voice packaged for smooth offline narration on any iOS 16+ device.",
            defaultSpeedMultiplier: 0.95,
            sampleQuote: "They stayed on the porch until the stars came out, listening to the quiet hum of the summer night."
        )
    ]

    public static func defaultEnabledVoiceIDs(for packID: String) -> [String] {
        switch packID {
        case kokoroPackID:
            return [
                "com.storyvoice.provider.voice.kokoro.bella",
                "com.storyvoice.provider.voice.kokoro.emma",
                "com.storyvoice.provider.voice.kokoro.michael",
                "com.storyvoice.provider.voice.kokoro.george"
            ]
        case piperLessacPackID:
            return ["com.storyvoice.provider.voice.piper.lessac"]
        case piperAmyPackID:
            return ["com.storyvoice.provider.voice.piper.amy"]
        case piperRyanPackID:
            return ["com.storyvoice.provider.voice.piper.ryan"]
        default:
            return voices.filter { $0.packID == packID }.prefix(2).map(\.id)
        }
    }

    public static func pack(withID id: String) -> VoicePack? {
        packs.first { $0.id == id }
    }

    public static func voice(withID id: String) -> StoryVoiceProfile? {
        voices.first { $0.id == id }
    }

    public static func voices(in packID: String) -> [StoryVoiceProfile] {
        voices.filter { $0.packID == packID }
    }

    public static let defaultStoryExcerpt =
        "The evening breeze carried the scent of jasmine across the courtyard. \"You're late,\" Maya said, though the smile tugging at the corner of her lips gave her away. Liam set two warm cups of chai on the wooden railing and leaned beside her. \"Traffic on the bridge—and I stopped for the cinnamon rolls you like.\""
}
