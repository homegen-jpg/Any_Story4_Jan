import XCTest
@testable import StoryVoiceApp

final class StoryPipelineTests: XCTestCase {

    // MARK: - SSMLParser

    func testSSMLParserExtractsRateAndBreak() {
        let ssml = """
        <speak>
          <prosody rate="slow">The rain slowed.</prosody>
          <break time="450ms"/>
          <prosody rate="115%">Then she ran.</prosody>
        </speak>
        """
        let segments = SSMLParser().parse(ssml)
        XCTAssertEqual(segments.count, 2)
        XCTAssertEqual(segments[0].text, "The rain slowed.")
        XCTAssertEqual(segments[0].rateMultiplier, 0.85, accuracy: 0.01)
        XCTAssertEqual(segments[0].trailingBreakMs, 450)
        XCTAssertEqual(segments[1].text, "Then she ran.")
        XCTAssertEqual(segments[1].rateMultiplier, 1.15, accuracy: 0.01)
    }

    func testSSMLParserFallsBackForMalformedMarkup() {
        let malformed = "<speak>Tom & Jerry looked outside <prosody rate='slow'>quietly</speak>"
        let segments = SSMLParser().parse(malformed)
        XCTAssertEqual(segments.count, 1)
        XCTAssertTrue(segments[0].text.contains("Tom & Jerry"))
        XCTAssertFalse(segments[0].text.contains("<speak>"))
    }

    func testSSMLParserHandlesPlainText() {
        let plain = "Just a quiet chapter line."
        let segments = SSMLParser().parse(plain)
        XCTAssertEqual(segments, [ParsedSSMLSegment(text: plain, rateMultiplier: 1.0, trailingBreakMs: 0)])
    }

    // MARK: - StoryTextPreprocessor

    func testPreprocessorNormalizesSceneBreaksAndTypography() {
        let raw = "CHAPTER TWELVE\n\n\u{201C}Wait\u{2014}don't go!\u{201D} *she whispered*\n\n***\n\nThe FBI arrived at 9:00."
        let clean = StoryTextPreprocessor.preprocess(raw)

        XCTAssertTrue(clean.contains("Chapter Twelve"))
        XCTAssertTrue(clean.contains("\"Wait, don't go!\""))
        XCTAssertTrue(clean.contains("she whispered"))
        XCTAssertFalse(clean.contains("*she"))
        XCTAssertTrue(clean.contains(StoryTextPreprocessor.sceneBreakToken))
        XCTAssertTrue(clean.contains("FBI"))
    }

    func testPreprocessorDoesNotSpellOutLongCapsWords() {
        let raw = "SUDDENLY the lantern went dark."
        let clean = StoryTextPreprocessor.preprocess(raw)
        XCTAssertEqual(clean, "suddenly the lantern went dark.")
    }

    // MARK: - StoryChunker

    func testChunkerPreservesAbbreviationsAndAssignsGenrePauses() {
        let text = "Dr. Vance checked the letter.\n\n\"Are you sure?\" she asked.\n\n***\n\nMorning broke softly."
        let settings = ProsodySettings(
            baseSpeed: 0.95,
            sentencePauseMs: 220,
            dialoguePauseMs: 320,
            paragraphPauseMs: 500,
            warmthPreset: .gentle,
            normalizeLoudness: true,
            smoothDialogueTransitions: true
        )
        let chunks = StoryChunker(maxChars: 200).chunk(
            segments: [ParsedSSMLSegment(text: text)],
            settings: settings
        )

        XCTAssertEqual(chunks.count, 3)
        XCTAssertTrue(chunks[0].text.contains("Dr. Vance"))
        XCTAssertEqual(chunks[0].trailingPauseMs, 500)
        // Scene break adds +160 ms breathing room after the dialogue paragraph.
        XCTAssertEqual(chunks[1].trailingPauseMs, 660)
        XCTAssertEqual(chunks[2].trailingPauseMs, 220)
    }

    func testChunkerRespectsMaxCharsOnLongSentences() {
        let longSentence = Array(repeating: "the soft lantern glow shimmered across the quiet courtyard", count: 8)
            .joined(separator: ", ") + "."
        let chunks = StoryChunker(maxChars: 140).chunk(
            segments: [ParsedSSMLSegment(text: longSentence)],
            settings: .default
        )
        XCTAssertGreaterThan(chunks.count, 2)
        for chunk in chunks {
            XCTAssertLessThanOrEqual(chunk.text.count, 145)
        }
    }

    // MARK: - PCMResampler

    func testResamplerConverts22050To24000() {
        let sourceRate = 22_050
        let targetRate = 24_000
        let input = (0..<sourceRate).map { sinf(2.0 * Float.pi * 440.0 * Float($0) / Float(sourceRate)) }
        let output = PCMResampler.resample(input, from: sourceRate, to: targetRate)

        XCTAssertEqual(output.count, targetRate)
        XCTAssertFalse(output.contains { $0.isNaN || $0.isInfinite })
    }

    func testResamplerFastPathsMatchingRate() {
        let input: [Float] = [0.1, 0.2, 0.3, 0.4]
        let output = PCMResampler.resample(input, from: 24_000, to: 24_000)
        XCTAssertEqual(output, input)
    }

    // MARK: - AudioWarmthProcessor

    func testWarmthProcessorAppliesFadesAndStaysBounded() {
        let sampleRate = 24_000
        var raw = [Float](repeating: 0, count: 2_000)
        raw.append(contentsOf: (0..<12_000).map { 0.08 * sinf(2.0 * Float.pi * 220.0 * Float($0) / Float(sampleRate)) })
        raw.append(contentsOf: [Float](repeating: 0, count: 2_000))

        let mastered = AudioWarmthProcessor.process(raw, sampleRate: sampleRate, settings: .default)
        XCTAssertFalse(mastered.isEmpty)
        XCTAssertLessThan(mastered.count, raw.count)
        XCTAssertEqual(mastered.first ?? 1, 0, accuracy: 0.001)
        XCTAssertEqual(mastered.last ?? 1, 0, accuracy: 0.001)
        XCTAssertTrue(mastered.allSatisfy { !$0.isNaN && !$0.isInfinite && abs($0) <= 0.95 })
    }

    // MARK: - VoiceCatalog

    func testVoiceCatalogIntegrity() {
        let voiceIDs = Set(VoiceCatalog.voices.map(\.id))
        let packIDs = Set(VoiceCatalog.packs.map(\.id))

        XCTAssertEqual(voiceIDs.count, VoiceCatalog.voices.count, "Duplicate voice ID found")
        XCTAssertEqual(packIDs.count, VoiceCatalog.packs.count, "Duplicate pack ID found")

        for voice in VoiceCatalog.voices {
            XCTAssertTrue(packIDs.contains(voice.packID), "Missing pack for voice \(voice.id)")
            XCTAssertGreaterThanOrEqual(voice.speakerID, 0)
        }

        let kokoroVoices = VoiceCatalog.voices(in: VoiceCatalog.kokoroPackID)
        XCTAssertEqual(kokoroVoices.count, 10)
    }

    // MARK: - AppGroupStorage

    func testExtractAppGroupsFromMobileProvision() {
        let plistXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Entitlements</key>
            <dict>
                <key>com.apple.security.application-groups</key>
                <array>
                    <string>group.com.storyvoice.provider.ABC123XYZ9</string>
                    <string>group.com.storyvoice.*</string>
                </array>
            </dict>
        </dict>
        </plist>
        """
        var cmsWrapped = Data([0x30, 0x82, 0x01, 0x00, 0x00])
        cmsWrapped.append(Data(plistXML.utf8))
        cmsWrapped.append(Data([0x00, 0xDE, 0xAD, 0xBE, 0xEF]))

        let extracted = AppGroupStorage.extractAppGroups(fromProvisioningData: cmsWrapped)
        XCTAssertEqual(extracted, ["group.com.storyvoice.provider.ABC123XYZ9"])

        let invalid = Data("not a provisioning profile".utf8)
        XCTAssertEqual(AppGroupStorage.extractAppGroups(fromProvisioningData: invalid), [])
    }
}
