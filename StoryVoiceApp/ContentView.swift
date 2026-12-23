import SwiftUI

struct ContentView: View {
    @StateObject private var downloadManager = ModelDownloadManager()
    @StateObject private var player = StoryAuditionPlayer()

    @State private var settings: ProsodySettings = AppGroupStorage.shared.prosodySettings
    @State private var sampleText: String = AppGroupStorage.shared.customSampleText

    var body: some View {
        TabView {
            VoiceLibraryView(
                downloadManager: downloadManager,
                player: player,
                settings: $settings,
                sampleText: $sampleText
            )
            .tabItem {
                Label("Narrators", systemImage: "waveform")
            }

            StoryToneSettingsView(
                settings: $settings,
                player: player,
                sampleText: sampleText
            )
            .tabItem {
                Label("Story Tone", systemImage: "slider.horizontal.3")
            }

            AnyStoriesGuideView(
                downloadManager: downloadManager,
                player: player,
                sampleText: sampleText
            )
            .tabItem {
                Label("AnyStories", systemImage: "book.fill")
            }
        }
        .onChange(of: settings) { newValue in
            AppGroupStorage.shared.prosodySettings = newValue
        }
        .onChange(of: sampleText) { newValue in
            AppGroupStorage.shared.customSampleText = newValue
        }
    }
}
