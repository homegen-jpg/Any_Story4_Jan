import AVFAudio
import AudioToolbox
import Foundation

public final class StorySpeechAudioUnit: AVSpeechSynthesisProviderAudioUnit {
    private let sampleRate: Double = Double(SherpaTTSEngine.targetBusSampleRate)
    private let pcmFormat: AVAudioFormat
    private var _outputBusses: AUAudioUnitBusArray!

    private let storage = AppGroupStorage.shared
    private let engine = SherpaTTSEngine.shared
    private let ssmlParser = SSMLParser()
    private let chunker = StoryChunker(maxChars: 220)
    private let frameQueue = PCMChunkQueue(capacity: 240_000)

    private let synthesisQueue = DispatchQueue(
        label: "com.storyvoice.provider.extension.synthesis",
        qos: .userInitiated
    )
    private let generationLock = NSLock()
    private var generationCounter: UInt64 = 0

    public override init(
        componentDescription: AudioComponentDescription,
        options: AudioComponentInstantiationOptions = []
    ) throws {
        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: 1,
            interleaved: false
        ) else {
            throw NSError(
                domain: "com.storyvoice.provider.extension",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Could not create 24 kHz mono PCM format."]
            )
        }
        self.pcmFormat = format
        try super.init(componentDescription: componentDescription, options: options)

        let outputBus = try AUAudioUnitBus(format: pcmFormat)
        outputBus.maximumChannelCount = 1
        _outputBusses = AUAudioUnitBusArray(audioUnit: self, busType: .output, busses: [outputBus])
    }

    public override var outputBusses: AUAudioUnitBusArray {
        _outputBusses
    }

    public override var speechVoices: [AVSpeechSynthesisProviderVoice] {
        get {
            let published = storage.publishedSystemVoices()
            return published.map { profile in
                AVSpeechSynthesisProviderVoice(
                    name: profile.displayName,
                    identifier: profile.id,
                    primaryLanguages: [profile.languageCode],
                    supportedLanguages: ["en-US", "en-GB", "en-AU", "en-CA"]
                )
            }
        }
        set {
            // Read-only: voices are managed from the StoryVoice host app via App Groups.
        }
    }

    public override func synthesizeSpeechRequest(_ speechRequest: AVSpeechSynthesisProviderRequest) {
        let generation = nextGeneration()
        frameQueue.reset(generation: generation)

        let requestedID = speechRequest.voice.identifier
        let ssml = speechRequest.ssmlRepresentation

        synthesisQueue.async { [weak self] in
            guard let self else { return }
            defer {
                self.frameQueue.markFinished(forGeneration: generation)
            }

            guard generation == self.currentGeneration() else { return }

            let availableVoices = self.storage.publishedSystemVoices()
            guard let voice = availableVoices.first(where: { $0.id == requestedID })
                ?? availableVoices.first else {
                return
            }

            let settings = self.storage.prosodySettings
            let segments = self.ssmlParser.parse(ssml)
            let chunks = self.chunker.chunk(segments: segments, settings: settings)
            guard !chunks.isEmpty else { return }

            for chunk in chunks {
                guard generation == self.currentGeneration() else { return }
                do {
                    let samples = try self.engine.synthesize(
                        chunk: chunk,
                        voice: voice,
                        settings: settings,
                        targetSampleRate: Int(self.sampleRate)
                    )
                    guard generation == self.currentGeneration() else { return }
                    self.frameQueue.enqueue(samples, forGeneration: generation)
                } catch {
                    // Fail gracefully by ending the current request cleanly.
                    return
                }
            }
        }
    }

    public override func cancelSpeechRequest() {
        let generation = nextGeneration()
        frameQueue.cancel(newGeneration: generation)
    }

    public override var internalRenderBlock: AUInternalRenderBlock {
        return { [weak self] actionFlags, _, frameCount, _, outputAudioBufferList, _, _ in
            guard let self else {
                actionFlags.pointee = [.offlineUnitRenderAction_Complete]
                return noErr
            }

            let buffers = UnsafeMutableAudioBufferListPointer(outputAudioBufferList)
            guard buffers.count > 0, let mData = buffers[0].mData else {
                actionFlags.pointee = [.offlineUnitRenderAction_Complete]
                return kAudioUnitErr_NoData
            }

            let requestedFrames = Int(frameCount)
            let destination = mData.assumingMemoryBound(to: Float.self)
            let result = self.frameQueue.pullFrames(into: destination, count: requestedFrames)

            buffers[0].mNumberChannels = 1
            buffers[0].mDataByteSize = UInt32(requestedFrames * MemoryLayout<Float>.size)

            if result.isComplete {
                actionFlags.pointee = [.offlineUnitRenderAction_Complete]
            }
            return noErr
        }
    }

    private func nextGeneration() -> UInt64 {
        generationLock.lock()
        generationCounter &+= 1
        let value = generationCounter
        generationLock.unlock()
        return value
    }

    private func currentGeneration() -> UInt64 {
        generationLock.lock()
        let value = generationCounter
        generationLock.unlock()
        return value
    }
}
