import AVFoundation
import Foundation

@MainActor
public final class StoryAuditionPlayer: NSObject, ObservableObject {
    @Published public private(set) var playingVoiceID: String?
    @Published public private(set) var isSynthesizing = false
    @Published public private(set) var lastError: String?
    @Published public private(set) var systemTestStatus: String?
    @Published public private(set) var isSystemTesting = false

    private let audioEngine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let playbackFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: Double(SherpaTTSEngine.targetBusSampleRate),
        channels: 1,
        interleaved: false
    )!
    private let chunker = StoryChunker(maxChars: 220)
    private let storage = AppGroupStorage.shared
    private let synthesizer = AVSpeechSynthesizer()

    private var activeTask: Task<Void, Never>?
    private var scheduledBuffers = 0

    public override init() {
        super.init()
        audioEngine.attach(playerNode)
        audioEngine.connect(playerNode, to: audioEngine.mainMixerNode, format: playbackFormat)
        synthesizer.delegate = self
    }

    public func togglePreview(voice: StoryVoiceProfile, text: String, settings: ProsodySettings) {
        if playingVoiceID == voice.id || (isSynthesizing && playingVoiceID == voice.id) {
            stop()
            return
        }
        playPreview(voice: voice, text: text, settings: settings)
    }

    public func playPreview(voice: StoryVoiceProfile, text: String, settings: ProsodySettings) {
        stop()
        lastError = nil

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let sourceText = trimmed.isEmpty ? voice.sampleQuote : trimmed
        let segments = [ParsedSSMLSegment(text: sourceText, rateMultiplier: 1.0, trailingBreakMs: 0)]
        let chunks = chunker.chunk(segments: segments, settings: settings)
        guard !chunks.isEmpty else { return }

        playingVoiceID = voice.id
        isSynthesizing = true

        configureAudioSession()
        do {
            if !audioEngine.isRunning {
                try audioEngine.start()
            }
            if !playerNode.isPlaying {
                playerNode.play()
            }
        } catch {
            lastError = "Could not start audio playback: \(error.localizedDescription)"
            stop()
            return
        }

        scheduledBuffers = 0
        let engine = SherpaTTSEngine.shared
        let targetRate = SherpaTTSEngine.targetBusSampleRate

        activeTask = Task.detached(priority: .userInitiated) { [weak self] in
            for (index, chunk) in chunks.enumerated() {
                if Task.isCancelled { break }
                do {
                    let samples = try engine.synthesize(
                        chunk: chunk,
                        voice: voice,
                        settings: settings,
                        targetSampleRate: targetRate
                    )
                    if Task.isCancelled { break }

                    await MainActor.run { [weak self] in
                        guard let self, self.playingVoiceID == voice.id else { return }
                        if index == 0 {
                            self.isSynthesizing = false
                        }
                        self.schedule(samples: samples, voiceID: voice.id)
                    }
                } catch {
                    await MainActor.run { [weak self] in
                        guard let self, self.playingVoiceID == voice.id else { return }
                        self.lastError = error.localizedDescription
                        self.stop()
                    }
                    return
                }
            }

            await MainActor.run { [weak self] in
                guard let self, self.playingVoiceID == voice.id else { return }
                self.isSynthesizing = false
                if self.scheduledBuffers == 0 {
                    self.playingVoiceID = nil
                }
            }
        }
    }

    public func stop() {
        activeTask?.cancel()
        activeTask = nil
        playerNode.stop()
        synthesizer.stopSpeaking(at: .immediate)
        scheduledBuffers = 0
        isSynthesizing = false
        isSystemTesting = false
        playingVoiceID = nil
    }

    public func testSystemVoice(voiceID: String?, sampleText: String) {
        stop()
        configureAudioSession()

        AVSpeechSynthesisProviderVoice.updateSpeechVoices()
        let allVoices = AVSpeechSynthesisVoice.speechVoices()
        let matched: AVSpeechSynthesisVoice?

        if let voiceID {
            matched = allVoices.first(where: { $0.identifier == voiceID })
        } else {
            matched = allVoices.first(where: { $0.identifier.hasPrefix("com.storyvoice.provider.voice.") })
        }

        guard let voice = matched else {
            systemTestStatus = "iOS did not list this StoryVoice narrator yet. Make sure a pack is downloaded, the voice is enabled, then wait a few seconds or restart Settings."
            return
        }

        systemTestStatus = "Speaking via iOS system voice: \(voice.name)"
        isSystemTesting = true

        let utterance = AVSpeechUtterance(string: sampleText.isEmpty ? VoiceCatalog.defaultStoryExcerpt : sampleText)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        synthesizer.speak(utterance)
    }

    public func clearError() {
        lastError = nil
    }

    private func schedule(samples: [Float], voiceID: String) {
        guard !samples.isEmpty else { return }
        let frameCount = AVAudioFrameCount(samples.count)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: playbackFormat, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else {
            return
        }

        buffer.frameLength = frameCount
        samples.withUnsafeBufferPointer { src in
            if let base = src.baseAddress {
                channel.update(from: base, count: samples.count)
            }
        }

        scheduledBuffers += 1
        playerNode.scheduleBuffer(buffer) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.scheduledBuffers = max(0, self.scheduledBuffers - 1)
                if self.scheduledBuffers == 0 && !self.isSynthesizing && self.playingVoiceID == voiceID {
                    self.playingVoiceID = nil
                }
            }
        }
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
    }
}

extension StoryAuditionPlayer: AVSpeechSynthesizerDelegate {
    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.isSystemTesting = false
            self?.systemTestStatus = "System voice test completed successfully."
        }
    }

    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.isSystemTesting = false
        }
    }
}
