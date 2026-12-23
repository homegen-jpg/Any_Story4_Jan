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
    public let activeAppGroupID: String?

    public init(fileManager: FileManager = .default, bundle: Bundle = .main) {
        self.fileManager = fileManager
        let candidates = Self.resolveCandidateAppGroupIDs(bundle: bundle)
        var resolvedID: String?
        var resolvedURL: URL?
        var resolvedDefaults: UserDefaults?

        for candidate in candidates {
            if let groupURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: candidate),
               let groupDefaults = UserDefaults(suiteName: candidate) {
                resolvedID = candidate
                resolvedURL = groupURL
                resolvedDefaults = groupDefaults
                break
            }
        }

        if let resolvedURL, let resolvedDefaults {
            self.activeAppGroupID = resolvedID
            self.containerURL = resolvedURL
            self.defaults = resolvedDefaults
        } else {
            let fallback = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.activeAppGroupID = nil
            self.containerURL = fallback.appendingPathComponent("StoryVoiceFallback", isDirectory: true)
            self.defaults = UserDefaults.standard
        }
        try? fileManager.createDirectory(at: modelsDirectoryURL, withIntermediateDirectories: true)
    }

    /// Collects candidate App Group identifiers in priority order so AltStore/SideStore/Sideloadly
    /// re-signed builds (which append `<TeamID>`) share the same container across app and extension.
    public static func resolveCandidateAppGroupIDs(bundle: Bundle = .main) -> [String] {
        var candidates: [String] = []
        var seen = Set<String>()

        func appendUnique(_ raw: String) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("group."), !trimmed.contains("*"), seen.insert(trimmed).inserted else {
                return
            }
            candidates.append(trimmed)
        }

        func collect(from targetBundle: Bundle) {
            if let altGroups = targetBundle.infoDictionary?["ALTAppGroups"] as? [String] {
                altGroups.forEach(appendUnique)
            }
            if let profileURL = targetBundle.url(forResource: "embedded", withExtension: "mobileprovision"),
               let profileData = try? Data(contentsOf: profileURL) {
                extractAppGroups(fromProvisioningData: profileData).forEach(appendUnique)
            }
        }

        collect(from: bundle)

        // App extensions live at `<Host>.app/PlugIns/<Extension>.appex` — also inspect the host app bundle.
        if bundle.bundleURL.pathExtension == "appex" {
            let hostAppURL = bundle.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            if let hostBundle = Bundle(url: hostAppURL) {
                collect(from: hostBundle)
            }
        }

        appendUnique(appGroupID)
        return candidates
    }

    /// Extracts `com.apple.security.application-groups` entries from a CMS-signed `embedded.mobileprovision` blob.
    public static func extractAppGroups(fromProvisioningData data: Data) -> [String] {
        guard let startMarker = "<plist".data(using: .utf8),
              let endMarker = "</plist>".data(using: .utf8),
              let startRange = data.range(of: startMarker),
              let endRange = data.range(of: endMarker, options: [], in: startRange.lowerBound..<data.endIndex) else {
            return []
        }

        let plistData = data[startRange.lowerBound..<endRange.upperBound]
        guard let plist = try? PropertyListSerialization.propertyList(
            from: plistData,
            options: [],
            format: nil
        ) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String] else {
            return []
        }

        return groups
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.hasPrefix("group.") && !$0.contains("*") }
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
