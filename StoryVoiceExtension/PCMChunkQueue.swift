import Foundation

/// Thread-safe Float32 ring buffer bridging the background neural synthesis worker
/// and `AVSpeechSynthesisProviderAudioUnit.internalRenderBlock` with zero allocations during pulls.
public final class PCMChunkQueue: @unchecked Sendable {
    private let condition = NSCondition()
    private var buffer: [Float]
    private let capacity: Int
    private var readIndex: Int = 0
    private var writeIndex: Int = 0
    private var availableFrames: Int = 0
    private var activeGeneration: UInt64 = 0
    private var isFinished: Bool = true

    /// Holds ~10 seconds of 24 kHz mono audio by default to bound extension memory.
    public init(capacity: Int = 240_000) {
        self.capacity = max(16_384, capacity)
        self.buffer = [Float](repeating: 0, count: max(16_384, capacity))
    }

    public func reset(generation: UInt64) {
        condition.lock()
        activeGeneration = generation
        readIndex = 0
        writeIndex = 0
        availableFrames = 0
        isFinished = false
        condition.broadcast()
        condition.unlock()
    }

    public func cancel(newGeneration: UInt64) {
        condition.lock()
        activeGeneration = newGeneration
        readIndex = 0
        writeIndex = 0
        availableFrames = 0
        isFinished = true
        condition.broadcast()
        condition.unlock()
    }

    public func currentGeneration() -> UInt64 {
        condition.lock()
        let gen = activeGeneration
        condition.unlock()
        return gen
    }

    /// Blocks only if the ring buffer is completely full (backpressure), keeping RAM bounded.
    public func enqueue(_ samples: [Float], forGeneration generation: UInt64) {
        guard !samples.isEmpty else { return }

        var offset = 0
        condition.lock()
        defer { condition.unlock() }

        while offset < samples.count {
            if generation != activeGeneration {
                return
            }

            let freeSpace = capacity - availableFrames
            if freeSpace == 0 {
                condition.wait(until: Date().addingTimeInterval(0.05))
                continue
            }

            let toCopy = min(freeSpace, samples.count - offset)
            let firstPart = min(toCopy, capacity - writeIndex)
            for i in 0..<firstPart {
                buffer[writeIndex + i] = samples[offset + i]
            }
            let secondPart = toCopy - firstPart
            if secondPart > 0 {
                for i in 0..<secondPart {
                    buffer[i] = samples[offset + firstPart + i]
                }
            }

            writeIndex = (writeIndex + toCopy) % capacity
            availableFrames += toCopy
            offset += toCopy
            condition.broadcast()
        }
    }

    public func markFinished(forGeneration generation: UInt64) {
        condition.lock()
        if generation == activeGeneration {
            isFinished = true
            condition.broadcast()
        }
        condition.unlock()
    }

    /// Copies up to `count` frames into `destination` without heap allocation.
    /// When synthesis is still in progress and temporarily empty, waits briefly (<= 40 ms)
    /// then pads silence so the OS does not terminate the utterance prematurely.
    public func pullFrames(
        into destination: UnsafeMutablePointer<Float>,
        count: Int
    ) -> (framesWritten: Int, isComplete: Bool) {
        guard count > 0 else { return (0, false) }

        condition.lock()
        defer { condition.unlock() }

        if availableFrames == 0 && !isFinished {
            _ = condition.wait(until: Date().addingTimeInterval(0.04))
        }

        let toCopy = min(count, availableFrames)
        if toCopy > 0 {
            let firstPart = min(toCopy, capacity - readIndex)
            for i in 0..<firstPart {
                destination[i] = buffer[readIndex + i]
            }
            let secondPart = toCopy - firstPart
            if secondPart > 0 {
                for i in 0..<secondPart {
                    destination[firstPart + i] = buffer[i]
                }
            }
            readIndex = (readIndex + toCopy) % capacity
            availableFrames -= toCopy
            condition.broadcast()
        }

        if toCopy < count {
            for i in toCopy..<count {
                destination[i] = 0
            }
        }

        let complete = isFinished && availableFrames == 0
        return (framesWritten: toCopy, isComplete: complete)
    }
}
