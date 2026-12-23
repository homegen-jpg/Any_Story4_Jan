import SwiftUI

struct VoiceLibraryView: View {
    @ObservedObject var downloadManager: ModelDownloadManager
    @ObservedObject var player: StoryAuditionPlayer
    @Binding var settings: ProsodySettings
    @Binding var sampleText: String

    @State private var showDeleteConfirmation: VoicePack?
    @State private var showSyncFeedback = false

    private var publishedCount: Int {
        AppGroupStorage.shared.publishedSystemVoices().count
    }

    var body: some View {
        NavigationStack {
            List {
                statusBannerSection
                samplePassageSection

                ForEach(VoiceCatalog.packs) { pack in
                    packSection(pack)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Narrators")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if player.playingVoiceID != nil {
                        Button("Stop") {
                            player.stop()
                        }
                    } else {
                        Button {
                            downloadManager.syncSystemVoices()
                            showSyncFeedback = true
                        } label: {
                            Label("Sync", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                }
            }
            .alert("Voice Pack", isPresented: Binding(
                get: { showDeleteConfirmation != nil },
                set: { if !$0 { showDeleteConfirmation = nil } }
            )) {
                Button("Delete", role: .destructive) {
                    if let pack = showDeleteConfirmation {
                        player.stop()
                        downloadManager.deletePack(pack)
                    }
                    showDeleteConfirmation = nil
                }
                Button("Cancel", role: .cancel) {
                    showDeleteConfirmation = nil
                }
            } message: {
                if let pack = showDeleteConfirmation {
                    Text("Remove \(pack.displayName) (~\(pack.approximateSizeMB) MB) and disable its voices in iOS Spoken Content?")
                }
            }
            .alert("Playback Error", isPresented: Binding(
                get: { player.lastError != nil },
                set: { if !$0 { player.clearError() } }
            )) {
                Button("OK", role: .cancel) { player.clearError() }
            } message: {
                Text(player.lastError ?? "")
            }
            .alert("Synced with iOS", isPresented: $showSyncFeedback) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("\(publishedCount) narrator voice(s) published to iOS Settings → Accessibility → Spoken Content → Voices.")
            }
        }
    }

    private var statusBannerSection: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: publishedCount > 0 ? "waveform.circle.fill" : "arrow.down.circle.fill")
                    .font(.system(size: 30))
                    .foregroundColor(publishedCount > 0 ? .accentColor : .orange)

                VStack(alignment: .leading, spacing: 3) {
                    Text(publishedCount > 0
                         ? "\(publishedCount) Voice(s) Ready for AnyStories"
                         : "Download a Voice Pack to Begin")
                        .font(.headline)
                    Text(publishedCount > 0
                         ? "Select StoryVoice in iOS Spoken Content, then use Speak Screen inside AnyStories."
                         : "All voices run 100% offline on your iPhone with zero subscription fees.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var samplePassageSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("Audition Passage")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                TextEditor(text: $sampleText)
                    .font(.callout)
                    .frame(minHeight: 74)
                HStack {
                    Spacer()
                    Button("Reset Excerpt") {
                        sampleText = VoiceCatalog.defaultStoryExcerpt
                    }
                    .font(.caption)
                }
            }
            .padding(.vertical, 2)
        } footer: {
            Text("Paste any paragraph from AnyStories to hear how each narrator handles dialogue and pacing.")
        }
    }

    @ViewBuilder
    private func packSection(_ pack: VoicePack) -> some View {
        let state = downloadManager.state(for: pack.id)
        let voices = VoiceCatalog.voices(in: pack.id)

        Section {
            packHeaderRow(pack: pack, state: state)

            ForEach(voices) { voice in
                voiceRow(voice: voice, isPackInstalled: state == .installed)
            }
        } header: {
            HStack {
                Text(pack.displayName)
                if pack.isRecommended {
                    Text("Recommended")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.16))
                        .foregroundColor(.accentColor)
                        .clipShape(Capsule())
                }
            }
        } footer: {
            Text("\(pack.memoryTierLabel) • ~\(pack.approximateSizeMB) MB offline download")
        }
    }

    @ViewBuilder
    private func packHeaderRow(pack: VoicePack, state: PackInstallState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(pack.subtitle)
                .font(.subheadline)
                .foregroundColor(.secondary)

            switch state {
            case .notInstalled:
                Button {
                    downloadManager.downloadPack(pack)
                } label: {
                    Label("Download Pack (~\(pack.approximateSizeMB) MB)", systemImage: "icloud.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

            case .downloading(let progress):
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: progress)
                    HStack {
                        Text("Downloading… \(Int(progress * 100))%")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                        Button("Cancel", role: .destructive) {
                            downloadManager.cancelDownload(pack)
                        }
                        .font(.caption)
                    }
                }

            case .extracting:
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Unpacking offline voice model…")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

            case .installed:
                HStack {
                    Label("Installed Offline", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.green)
                    Spacer()
                    Button("Remove", role: .destructive) {
                        showDeleteConfirmation = pack
                    }
                    .font(.caption)
                }

            case .failed(let message):
                VStack(alignment: .leading, spacing: 6) {
                    Text(message)
                        .font(.caption)
                        .foregroundColor(.red)
                    Button("Retry Download") {
                        downloadManager.downloadPack(pack)
                    }
                    .font(.caption.weight(.semibold))
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func voiceRow(voice: StoryVoiceProfile, isPackInstalled: Bool) -> some View {
        let isPlayingThis = player.playingVoiceID == voice.id
        let isLoadingThis = isPlayingThis && player.isSynthesizing
        let isEnabled = downloadManager.isVoiceEnabled(voice.id)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(voice.shortName)
                            .font(.headline)
                        Text(voice.accentLabel)
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.14))
                            .clipShape(Capsule())
                    }
                    Text(voice.styleTag)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.accentColor)
                    Text(voice.description)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Toggle(
                    "Enable in iOS",
                    isOn: Binding(
                        get: { isEnabled && isPackInstalled },
                        set: { newValue in
                            downloadManager.setVoice(voice.id, enabled: newValue)
                        }
                    )
                )
                .labelsHidden()
                .disabled(!isPackInstalled)
            }

            HStack {
                Button {
                    player.togglePreview(
                        voice: voice,
                        text: sampleText,
                        settings: settings
                    )
                } label: {
                    HStack(spacing: 6) {
                        if isLoadingThis {
                            ProgressView()
                                .scaleEffect(0.75)
                        } else {
                            Image(systemName: isPlayingThis ? "stop.fill" : "play.fill")
                        }
                        Text(isPlayingThis ? "Stop" : "Preview Voice")
                    }
                    .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!isPackInstalled)

                Spacer()

                if isPackInstalled && isEnabled {
                    Label("In iOS Voices", systemImage: "checkmark")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
        .opacity(isPackInstalled ? 1.0 : 0.65)
    }
}
