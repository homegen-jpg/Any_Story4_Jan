import AVFAudio
import AudioToolbox
import Foundation

@objc(AudioUnitFactory)
public final class AudioUnitFactory: NSObject, AUAudioUnitFactory {
    public func beginRequest(with context: NSExtensionContext) {
        // Headless Speech Synthesis Provider Audio Unit extension.
    }

    public func createAudioUnit(with componentDescription: AudioComponentDescription) throws -> AUAudioUnit {
        try StorySpeechAudioUnit(componentDescription: componentDescription, options: [])
    }
}
