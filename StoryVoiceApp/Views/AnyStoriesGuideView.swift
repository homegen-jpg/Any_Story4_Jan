import SwiftUI

struct AnyStoriesGuideView: View {
    @ObservedObject var downloadManager: ModelDownloadManager
    @ObservedObject var player: StoryAuditionPlayer
    let sampleText: String

    private var publishedVoices: [StoryVoiceProfile] {
        AppGroupStorage.shared.publishedSystemVoices()
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    guideStep(
                        number: "1",
                        title: "Download & Enable Narrators",
                        detail: "In the Narrators tab, download the Kokoro Conversational Pack (recommended) or a lightweight 34 MB Piper pack, then toggle on the voices you like."
                    )
                    guideStep(
                        number: "2",
                        title: "Choose StoryVoice in iOS Settings",
                        detail: "Open iPhone Settings → Accessibility → Spoken Content → Voices → English, then select a StoryVoice narrator such as Bella, Emma, or Michael."
                    )
                    guideStep(
                        number: "3",
                        title: "Turn On Speak Screen",
                        detail: "Still inside Settings → Accessibility → Spoken Content, switch on Speak Screen. This lets iOS narrate chapter text inside AnyStories."
                    )
                    guideStep(
                        number: "4",
                        title: "Listen Inside AnyStories",
                        detail: "Open any story chapter in AnyStories and swipe down with two fingers from the very top edge of the screen. Use the floating controller to pause or skip."
                    )
                } header: {
                    Text("Listening with AnyStories")
                }

                Section {
                    Button {
                        downloadManager.syncSystemVoices()
                        player.testSystemVoice(
                            voiceID: publishedVoices.first?.id,
                            sampleText: sampleText
                        )
                    } label: {
                        HStack {
                            Image(systemName: player.isSystemTesting ? "waveform" : "speaker.wave.2.fill")
                            Text(player.isSystemTesting ? "Testing iOS Voice…" : "Test iOS System Voice Integration")
                        }
                    }

                    if let status = player.systemTestStatus {
                        Text(status)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                } header: {
                    Text("Verify Extension")
                } footer: {
                    Text("Confirms iOS recognizes your StoryVoice Audio Unit extension and routes system speech through it before you switch to AnyStories.")
                }

                Section("Tips & Troubleshooting") {
                    tipRow(
                        icon: "memorychip",
                        title: "Voice Falls Back to Siri?",
                        detail: "Some older iPhones limit RAM for Speech Audio Unit extensions. Switch to one of the 34 MB Low-RAM Piper packs (Lessac, Amy, or Ryan) in the Narrators tab."
                    )
                    tipRow(
                        icon: "sparkles",
                        title: "Better Dialogue Flow",
                        detail: "Try setting Tone Warmth to Gentle Warmth or Cozy Night and Narration Pace to 0.94–0.96x in the Story Tone tab for relaxed, non-robotic pacing."
                    )
                    tipRow(
                        icon: "info.circle",
                        title: "About AnyStories Audio",
                        detail: "iOS sandboxing prevents third-party apps from replacing AnyStories' own built-in cloud player or recorded audiobooks. Speak Screen works directly over AnyStories' chapter text."
                    )
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("AnyStories Guide")
        }
    }

    private func guideStep(number: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.caption.weight(.bold))
                .foregroundColor(.white)
                .frame(width: 24, height: 24)
                .background(Color.accentColor)
                .clipShape(Circle())
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func tipRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(.accentColor)
                .frame(width: 22)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 3)
    }
}
