import SwiftUI

struct StoryToneSettingsView: View {
    @Binding var settings: ProsodySettings
    @ObservedObject var player: StoryAuditionPlayer
    let sampleText: String

    private var previewVoice: StoryVoiceProfile? {
        AppGroupStorage.shared.publishedSystemVoices().first
            ?? VoiceCatalog.voices.first(where: { voice in
                guard let pack = VoiceCatalog.pack(withID: voice.packID) else { return false }
                return AppGroupStorage.shared.isPackInstalled(pack)
            })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Tone Warmth", selection: $settings.warmthPreset) {
                        ForEach(WarmthPreset.allCases) { preset in
                            Text(preset.displayName).tag(preset)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(settings.warmthPreset.summary)
                        .font(.caption)
                        .foregroundColor(.secondary)
                } header: {
                    Text("Voice Warmth & Softening")
                } footer: {
                    Text("Gently smooths bright digital sibilance so voices sound natural and pleasant during long listening sessions.")
                }

                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Narration Pace")
                            Spacer()
                            Text(String(format: "%.2fx", settings.baseSpeed))
                                .monospacedDigit()
                                .foregroundColor(.secondary)
                        }
                        Slider(value: $settings.baseSpeed, in: 0.75...1.35, step: 0.01)
                    }

                    HStack(spacing: 8) {
                        paceChip(title: "Bedtime", speed: 0.88)
                        paceChip(title: "Conversational", speed: 0.95)
                        paceChip(title: "Brisk", speed: 1.08)
                    }
                    .padding(.vertical, 2)
                } header: {
                    Text("Pacing")
                } footer: {
                    Text("Keeping speed slightly below 1.00x gives stories a relaxed, human storytelling rhythm.")
                }

                Section {
                    pauseSlider(
                        title: "Sentence Pause",
                        value: $settings.sentencePauseMs,
                        range: 100...500
                    )
                    pauseSlider(
                        title: "Dialogue Turn Pause",
                        value: $settings.dialoguePauseMs,
                        range: 150...600
                    )
                    pauseSlider(
                        title: "Paragraph / Scene Pause",
                        value: $settings.paragraphPauseMs,
                        range: 250...900
                    )
                } header: {
                    Text("Natural Breath Pauses")
                } footer: {
                    Text("Adds unhurried breathing room between speakers, paragraphs, and scene dividers (*** or ---).")
                }

                Section("Audio Polish") {
                    Toggle("Smooth Loudness Across Dialogue", isOn: $settings.normalizeLoudness)
                    Toggle("Extra Breath After Quoted Dialogue", isOn: $settings.smoothDialogueTransitions)
                }

                Section {
                    if let voice = previewVoice {
                        Button {
                            player.togglePreview(
                                voice: voice,
                                text: sampleText,
                                settings: settings
                            )
                        } label: {
                            HStack {
                                Image(systemName: player.playingVoiceID == voice.id ? "stop.circle.fill" : "play.circle.fill")
                                Text(player.playingVoiceID == voice.id
                                     ? "Stop Preview"
                                     : "Hear Current Settings (\(voice.shortName))")
                            }
                        }
                    } else {
                        Text("Download a voice pack in the Narrators tab to audition your tone settings.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Button("Restore Recommended Defaults") {
                        settings = .default
                    }
                    .foregroundColor(.secondary)
                }
            }
            .navigationTitle("Story Tone")
        }
    }

    private func paceChip(title: String, speed: Float) -> some View {
        let isSelected = abs(settings.baseSpeed - speed) < 0.015
        return Button(title) {
            settings.baseSpeed = speed
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(isSelected ? Color.accentColor : Color.secondary.opacity(0.14))
        .foregroundColor(isSelected ? .white : .primary)
        .clipShape(Capsule())
        .buttonStyle(.plain)
    }

    private func pauseSlider(title: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value.wrappedValue) ms")
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }
            Slider(
                value: Binding(
                    get: { Double(value.wrappedValue) },
                    set: { value.wrappedValue = Int($0.rounded()) }
                ),
                in: Double(range.lowerBound)...Double(range.upperBound),
                step: 10
            )
        }
    }
}
