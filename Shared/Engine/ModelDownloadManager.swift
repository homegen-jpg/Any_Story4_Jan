import AVFoundation
import Foundation

#if canImport(SWCompression)
import SWCompression
#endif

public enum PackInstallState: Equatable, Sendable {
    case notInstalled
    case downloading(Double)
    case extracting
    case installed
    case failed(String)
}

@MainActor
public final class ModelDownloadManager: NSObject, ObservableObject {
    @Published public private(set) var states: [String: PackInstallState] = [:]
    @Published public private(set) var enabledVoiceIDs: Set<String> = []

    private let storage: AppGroupStorage
    private var urlSession: URLSession!
    private var activeTasks: [Int: String] = [:]
    private var taskByPackID: [String: URLSessionDownloadTask] = [:]

    public init(storage: AppGroupStorage = .shared) {
        self.storage = storage
        super.init()
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        self.urlSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        refreshStates()
    }

    public func refreshStates() {
        var nextStates: [String: PackInstallState] = [:]
        for pack in VoiceCatalog.packs {
            if let existing = states[pack.id] {
                switch existing {
                case .downloading, .extracting:
                    nextStates[pack.id] = existing
                    continue
                default:
                    break
                }
            }
            nextStates[pack.id] = storage.isPackInstalled(pack) ? .installed : .notInstalled
        }
        states = nextStates
        enabledVoiceIDs = storage.enabledVoiceIDs
    }

    public func state(for packID: String) -> PackInstallState {
        states[packID] ?? .notInstalled
    }

    public func isVoiceEnabled(_ voiceID: String) -> Bool {
        enabledVoiceIDs.contains(voiceID)
    }

    public func setVoice(_ voiceID: String, enabled: Bool) {
        storage.setVoice(voiceID, enabled: enabled)
        enabledVoiceIDs = storage.enabledVoiceIDs
        AVSpeechSynthesisProviderVoice.updateSpeechVoices()
    }

    public func syncSystemVoices() {
        AVSpeechSynthesisProviderVoice.updateSpeechVoices()
    }

    public func downloadPack(_ pack: VoicePack) {
        guard taskByPackID[pack.id] == nil else { return }
        if case .extracting = states[pack.id] { return }

        states[pack.id] = .downloading(0.0)
        let task = urlSession.downloadTask(with: pack.downloadURL)
        activeTasks[task.taskIdentifier] = pack.id
        taskByPackID[pack.id] = task
        task.resume()
    }

    public func cancelDownload(_ pack: VoicePack) {
        guard let task = taskByPackID.removeValue(forKey: pack.id) else { return }
        activeTasks.removeValue(forKey: task.taskIdentifier)
        task.cancel()
        states[pack.id] = storage.isPackInstalled(pack) ? .installed : .notInstalled
    }

    public func deletePack(_ pack: VoicePack) {
        cancelDownload(pack)
        SherpaTTSEngine.shared.unloadModel()
        do {
            try storage.deletePack(pack)
            states[pack.id] = .notInstalled
            enabledVoiceIDs = storage.enabledVoiceIDs
            AVSpeechSynthesisProviderVoice.updateSpeechVoices()
        } catch {
            states[pack.id] = .failed("Failed to delete pack: \(error.localizedDescription)")
        }
    }

    private func handleDownloadedArchive(packID: String, tempFileURL: URL) {
        guard let pack = VoiceCatalog.pack(withID: packID) else { return }
        states[packID] = .extracting

        let destinationDir = storage.packDirectoryURL(for: pack)
        let stagingDir = storage.modelsDirectoryURL.appendingPathComponent(".staging-\(UUID().uuidString)", isDirectory: true)
        let localArchiveURL = storage.modelsDirectoryURL.appendingPathComponent("\(UUID().uuidString).tar.bz2")

        do {
            try FileManager.default.moveItem(at: tempFileURL, to: localArchiveURL)
        } catch {
            states[packID] = .failed("Could not stage download: \(error.localizedDescription)")
            return
        }

        Task.detached(priority: .userInitiated) { [weak self] in
            do {
                try Self.extractTarBZip2(archiveURL: localArchiveURL, to: stagingDir)
                let fm = FileManager.default
                if fm.fileExists(atPath: destinationDir.path) {
                    try fm.removeItem(at: destinationDir)
                }
                try fm.moveItem(at: stagingDir, to: destinationDir)
                try? fm.removeItem(at: localArchiveURL)

                await MainActor.run {
                    guard let self else { return }
                    guard self.storage.isPackInstalled(pack) else {
                        self.states[packID] = .failed("Archive extracted, but required model files were missing.")
                        return
                    }
                    // Auto-enable curated starter voices if none from this pack are active yet.
                    let packVoiceIDs = Set(VoiceCatalog.voices(in: packID).map(\.id))
                    if self.storage.enabledVoiceIDs.isDisjoint(with: packVoiceIDs) {
                        for id in VoiceCatalog.defaultEnabledVoiceIDs(for: packID) {
                            self.storage.setVoice(id, enabled: true)
                        }
                    }
                    self.enabledVoiceIDs = self.storage.enabledVoiceIDs
                    self.states[packID] = .installed
                    AVSpeechSynthesisProviderVoice.updateSpeechVoices()
                }
            } catch {
                try? FileManager.default.removeItem(at: stagingDir)
                try? FileManager.default.removeItem(at: localArchiveURL)
                await MainActor.run {
                    self?.states[packID] = .failed("Extraction failed: \(error.localizedDescription)")
                }
            }
        }
    }

    private nonisolated static func extractTarBZip2(archiveURL: URL, to destinationDir: URL) throws {
        #if canImport(SWCompression)
        let fm = FileManager.default
        try fm.createDirectory(at: destinationDir, withIntermediateDirectories: true)

        let compressedData = try Data(contentsOf: archiveURL, options: .mappedIfSafe)
        let tarData = try BZip2.decompress(data: compressedData)
        let entries = try TarContainer.open(container: tarData)
        let resolvedRoot = destinationDir.standardizedFileURL.path

        for entry in entries {
            let rawName = entry.info.name
            guard !rawName.isEmpty,
                  !rawName.hasPrefix("/"),
                  !rawName.contains("..") else {
                continue
            }

            let targetURL = destinationDir.appendingPathComponent(rawName).standardizedFileURL
            guard targetURL.path.hasPrefix(resolvedRoot + "/") || targetURL.path == resolvedRoot else {
                continue
            }

            switch entry.info.type {
            case .directory:
                try fm.createDirectory(at: targetURL, withIntermediateDirectories: true)
            case .regular:
                let parent = targetURL.deletingLastPathComponent()
                try fm.createDirectory(at: parent, withIntermediateDirectories: true)
                if let fileData = entry.data {
                    try fileData.write(to: targetURL, options: .atomic)
                }
            default:
                continue
            }
        }
        #else
        throw NSError(
            domain: "StoryVoice.Downloader",
            code: -1,
            userInfo: [NSLocalizedDescriptionKey: "SWCompression is required to unpack .tar.bz2 voice packs on iOS."]
        )
        #endif
    }
}

extension ModelDownloadManager: URLSessionDownloadDelegate {
    public nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let progress: Double
        if totalBytesExpectedToWrite > 0 {
            progress = min(max(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 0.0), 1.0)
        } else {
            progress = 0.0
        }

        Task { @MainActor [weak self] in
            guard let self, let packID = self.activeTasks[downloadTask.taskIdentifier] else { return }
            self.states[packID] = .downloading(progress)
        }
    }

    public nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        // Copy synchronously because URLSession deletes `location` immediately after this method returns.
        let tempCopy = FileManager.default.temporaryDirectory
            .appendingPathComponent("storyvoice-dl-\(UUID().uuidString).tar.bz2")
        do {
            try FileManager.default.copyItem(at: location, to: tempCopy)
        } catch {
            Task { @MainActor [weak self] in
                guard let self, let packID = self.activeTasks.removeValue(forKey: downloadTask.taskIdentifier) else { return }
                self.taskByPackID.removeValue(forKey: packID)
                self.states[packID] = .failed("Failed to save download: \(error.localizedDescription)")
            }
            return
        }

        Task { @MainActor [weak self] in
            guard let self, let packID = self.activeTasks.removeValue(forKey: downloadTask.taskIdentifier) else {
                try? FileManager.default.removeItem(at: tempCopy)
                return
            }
            self.taskByPackID.removeValue(forKey: packID)
            self.handleDownloadedArchive(packID: packID, tempFileURL: tempCopy)
        }
    }

    public nonisolated func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error else { return }
        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled { return }

        Task { @MainActor [weak self] in
            guard let self, let packID = self.activeTasks.removeValue(forKey: task.taskIdentifier) else { return }
            self.taskByPackID.removeValue(forKey: packID)
            self.states[packID] = .failed(error.localizedDescription)
        }
    }
}
