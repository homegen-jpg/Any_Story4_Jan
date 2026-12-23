import Foundation

public struct ResolvedModelPaths: Sendable {
    public let modelPath: String
    public let voicesPath: String?
    public let tokensPath: String
    public let dataDirPath: String
}

public final class AppGroupStorage: @unchecked Sendable {
    public static let appGroupID = "group.com.storyvoice.provider"
    public static let shared = AppGroupStorage()

    private enum Keys {
        static let enabledVoiceIDs = "storyvoice.enabledVoiceIDs"
        static let prosodySettings = "storyvoice.prosodySettings"
        static let customSampleText = "storyvoice.customSampleText"
    }

    private let fileManager: FileManager
    private let defaults: UserDefaults
    private let containerURL: URL

    public init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let groupURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupID),
           let groupDefaults = UserDefaults(suiteName: Self.appGroupID) {
            self.containerURL = groupURL
            self.defaults = groupDefaults
        } else {
            let fallback = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.containerURL = fallback.appendingPathComponent("StoryVoiceFallback", isDirectory: true)
            self.defaults = UserDefaults.standard
        }
        try? fileManager.createDirectory(at: modelsDirectoryURL, withIntermediateDirectories: true)
    }

    public var modelsDirectoryURL: URL {
        containerURL.appendingPathComponent("Models", isDirectory: true)
    }

    public func packDirectoryURL(for pack: VoicePack) -> URL {
        modelsDirectoryURL.appendingPathComponent(pack.archiveFolderName, isDirectory: true)
    }

    public func isPackInstalled(_ pack: VoicePack) -> Bool {
        resolvedModelPaths(for: pack) != nil
    }

    /// Resolves ONNX, voices, tokens, and espeak-ng-data paths cleanly whether extracted
    /// directly into `packDirectoryURL` or nested inside a single subdirectory.
    public func resolvedModelPaths(for pack: VoicePack) -> ResolvedModelPaths? {
        let rootDir = packDirectoryURL(for: pack)
        guard fileManager.fileExists(atPath: rootDir.path) else {
            return nil
        }

        let candidateDirs = candidateDirectories(startingAt: rootDir)
        for dir in candidateDirs {
            let tokensURL = dir.appendingPathComponent(pack.tokensFilename)
            let dataDirURL = dir.appendingPathComponent(pack.dataDirName)
            guard fileManager.fileExists(atPath: tokensURL.path),
                  fileManager.fileExists(atPath: dataDirURL.path) else {
                continue
            }

            let modelURL = locateModelFile(in: dir, preferredName: pack.preferredModelFilename)
            guard let modelURL else { continue }

            var voicesPath: String?
            if let voicesFilename = pack.voicesFilename {
                let candidateVoices = dir.appendingPathComponent(voicesFilename)
                guard fileManager.fileExists(atPath: candidateVoices.path) else { continue }
                voicesPath = candidateVoices.path
            }

            return ResolvedModelPaths(
                modelPath: modelURL.path,
                voicesPath: voicesPath,
                tokensPath: tokensURL.path,
                dataDirPath: dataDirURL.path
            )
        }
        return nil
    }

    public func deletePack(_ pack: VoicePack) throws {
        let dir = packDirectoryURL(for: pack)
        if fileManager.fileExists(atPath: dir.path) {
            try fileManager.removeItem(at: dir)
        }
        let idsToRemove = Set(VoiceCatalog.voices(in: pack.id).map(\.id))
        var current = enabledVoiceIDs
        current.subtract(idsToRemove)
        enabledVoiceIDs = current
    }

    public var enabledVoiceIDs: Set<String> {
        get {
            let list = defaults.stringArray(forKey: Keys.enabledVoiceIDs) ?? []
            return Set(list)
        }
        set {
            defaults.set(Array(newValue).sorted(), forKey: Keys.enabledVoiceIDs)
        }
    }

    public func setVoice(_ voiceID: String, enabled: Bool) {
        var current = enabledVoiceIDs
        if enabled {
            current.insert(voiceID)
        } else {
            current.remove(voiceID)
        }
        enabledVoiceIDs = current
    }

    public func isVoiceEnabled(_ voiceID: String) -> Bool {
        enabledVoiceIDs.contains(voiceID)
    }

    public var prosodySettings: ProsodySettings {
        get {
            guard let data = defaults.data(forKey: Keys.prosodySettings),
                  let decoded = try? JSONDecoder().decode(ProsodySettings.self, from: data) else {
                return .default
            }
            return decoded.clamped()
        }
        set {
            if let data = try? JSONEncoder().encode(newValue.clamped()) {
                defaults.set(data, forKey: Keys.prosodySettings)
            }
        }
    }

    public var customSampleText: String {
        get {
            let saved = defaults.string(forKey: Keys.customSampleText)
            return (saved?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
                ? saved!
                : VoiceCatalog.defaultStoryExcerpt
        }
        set {
            defaults.set(newValue, forKey: Keys.customSampleText)
        }
    }

    /// Voices currently enabled by the user whose backing offline model pack is installed.
    public func publishedSystemVoices() -> [StoryVoiceProfile] {
        let enabled = enabledVoiceIDs
        let installedPackIDs = Set(VoiceCatalog.packs.filter(isPackInstalled).map(\.id))
        return VoiceCatalog.voices.filter { enabled.contains($0.id) && installedPackIDs.contains($0.packID) }
    }

    private func candidateDirectories(startingAt root: URL) -> [URL] {
        var results: [URL] = [root]
        if let contents = try? fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for item in contents {
                let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if isDir && item.lastPathComponent != "espeak-ng-data" {
                    results.append(item)
                }
            }
        }
        return results
    }

    private func locateModelFile(in directory: URL, preferredName: String) -> URL? {
        let preferred = directory.appendingPathComponent(preferredName)
        if fileManager.fileExists(atPath: preferred.path) {
            return preferred
        }
        guard let contents = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        let onnxFiles = contents
            .filter { $0.pathExtension.lowercased() == "onnx" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        if let int8 = onnxFiles.first(where: { $0.lastPathComponent.contains("int8") }) {
            return int8
        }
        if let fp16 = onnxFiles.first(where: { $0.lastPathComponent.contains("fp16") }) {
            return fp16
        }
        return onnxFiles.first
    }
}
