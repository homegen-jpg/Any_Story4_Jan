import Foundation

#if canImport(SherpaOnnxC)
import SherpaOnnxC
#endif

public enum SherpaTTSError: LocalizedError, Sendable {
    case unavailableRuntime
    case packNotFound(String)
    case modelNotInstalled(String)
    case failedToInitializeEngine(String)
    case generationFailed

    public var errorDescription: String? {
        switch self {
        case .unavailableRuntime:
            return "The on-device Sherpa-ONNX runtime is not linked in this build."
        case .packNotFound(let id):
            return "Voice pack '\(id)' was not found in the catalog."
        case .modelNotInstalled(let name):
            return "Voice pack '\(name)' has not been downloaded yet."
        case .failedToInitializeEngine(let name):
            return "Could not initialize the neural engine for '\(name)'."
        case .generationFailed:
            return "Speech synthesis failed for this passage."
        }
    }
}

public final class SherpaTTSEngine: @unchecked Sendable {
    public static let shared = SherpaTTSEngine()
    public static let targetBusSampleRate = 24_000

    private let lock = NSLock()
    private let storage: AppGroupStorage
    private var ttsPointer: OpaquePointer?
    private var loadedPackID: String?

    public init(storage: AppGroupStorage = .shared) {
        self.storage = storage
    }

    deinit {
        unloadModel()
    }

    public func unloadModel() {
        lock.lock()
        defer { lock.unlock() }
        unloadLocked()
    }

    /// Synthesizes a single narrative chunk, applies resampling to `targetSampleRate`,
    /// warms the tone, smooths loudness, adds click-free fades, and appends breath silence.
    public func synthesize(
        chunk: NarrativeChunk,
        voice: StoryVoiceProfile,
        settings: ProsodySettings,
        targetSampleRate: Int = SherpaTTSEngine.targetBusSampleRate
    ) throws -> [Float] {
        guard let pack = VoiceCatalog.pack(withID: voice.packID) else {
            throw SherpaTTSError.packNotFound(voice.packID)
        }

        let effectiveSpeed = min(
            max(settings.baseSpeed * voice.defaultSpeedMultiplier * chunk.rateMultiplier, 0.65),
            1.6
        )

        let raw = try generateRawSamples(
            text: chunk.text,
            speakerID: voice.speakerID,
            speed: effectiveSpeed,
            pack: pack
        )

        let resampled = PCMResampler.resample(
            raw.samples,
            from: raw.sampleRate,
            to: targetSampleRate
        )
        var mastered = AudioWarmthProcessor.process(
            resampled,
            sampleRate: targetSampleRate,
            settings: settings
        )
        if chunk.trailingPauseMs > 0 {
            mastered.append(
                contentsOf: AudioWarmthProcessor.silenceSamples(
                    milliseconds: chunk.trailingPauseMs,
                    sampleRate: targetSampleRate
                )
            )
        }
        return mastered
    }

    private func generateRawSamples(
        text: String,
        speakerID: Int,
        speed: Float,
        pack: VoicePack
    ) throws -> (samples: [Float], sampleRate: Int) {
        #if canImport(SherpaOnnxC)
        lock.lock()
        defer { lock.unlock() }

        let tts = try ensureModelLoadedLocked(pack: pack)
        let audioPtr: UnsafePointer<SherpaOnnxGeneratedAudio>? = text.withCString { cText in
            SherpaOnnxOfflineTtsGenerate(tts, cText, Int32(speakerID), speed)
        }

        guard let audioPtr else {
            throw SherpaTTSError.generationFailed
        }
        defer {
            SherpaOnnxDestroyOfflineTtsGeneratedAudio(audioPtr)
        }

        let count = Int(audioPtr.pointee.n)
        let sampleRate = Int(audioPtr.pointee.sample_rate)
        guard count > 0, sampleRate > 0, let rawPtr = audioPtr.pointee.samples else {
            throw SherpaTTSError.generationFailed
        }

        let samples = Array(UnsafeBufferPointer(start: rawPtr, count: count))
        return (samples: samples, sampleRate: sampleRate)
        #else
        throw SherpaTTSError.unavailableRuntime
        #endif
    }

    #if canImport(SherpaOnnxC)
    private func ensureModelLoadedLocked(pack: VoicePack) throws -> OpaquePointer {
        if loadedPackID == pack.id, let existing = ttsPointer {
            return existing
        }

        unloadLocked()

        guard let paths = storage.resolvedModelPaths(for: pack) else {
            throw SherpaTTSError.modelNotInstalled(pack.displayName)
        }

        let created = createOfflineTts(pack: pack, paths: paths)
        guard let created else {
            throw SherpaTTSError.failedToInitializeEngine(pack.displayName)
        }

        ttsPointer = created
        loadedPackID = pack.id
        return created
    }

    private func createOfflineTts(pack: VoicePack, paths: ResolvedModelPaths) -> OpaquePointer? {
        let provider = "cpu"
        let empty = ""

        return paths.modelPath.withCString { modelC in
            paths.tokensPath.withCString { tokensC in
                paths.dataDirPath.withCString { dataDirC in
                    provider.withCString { providerC in
                        empty.withCString { emptyC in
                            withOptionalCString(paths.voicesPath) { voicesC in
                                var config = SherpaOnnxOfflineTtsConfig()
                                config.model.num_threads = 2
                                config.model.debug = 0
                                config.model.provider = providerC
                                config.max_num_sentences = 1
                                config.silence_scale = 0.2

                                switch pack.engine {
                                case .kokoro:
                                    config.model.kokoro.model = modelC
                                    config.model.kokoro.voices = voicesC ?? emptyC
                                    config.model.kokoro.tokens = tokensC
                                    config.model.kokoro.data_dir = dataDirC
                                    config.model.kokoro.length_scale = 1.0
                                    config.model.kokoro.dict_dir = emptyC
                                    config.model.kokoro.lexicon = emptyC
                                    config.model.kokoro.lang = emptyC
                                case .piperVits:
                                    config.model.vits.model = modelC
                                    config.model.vits.lexicon = emptyC
                                    config.model.vits.tokens = tokensC
                                    config.model.vits.data_dir = dataDirC
                                    config.model.vits.noise_scale = 0.667
                                    config.model.vits.noise_scale_w = 0.8
                                    config.model.vits.length_scale = 1.0
                                    config.model.vits.dict_dir = emptyC
                                }

                                return SherpaOnnxCreateOfflineTts(&config)
                            }
                        }
                    }
                }
            }
        }
    }

    private func withOptionalCString<R>(_ string: String?, _ body: (UnsafePointer<CChar>?) -> R) -> R {
        guard let string else {
            return body(nil)
        }
        return string.withCString(body)
    }
    #endif

    private func unloadLocked() {
        #if canImport(SherpaOnnxC)
        if let ttsPointer {
            SherpaOnnxDestroyOfflineTts(ttsPointer)
        }
        #endif
        ttsPointer = nil
        loadedPackID = nil
    }
}
