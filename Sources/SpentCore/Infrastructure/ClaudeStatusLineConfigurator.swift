import Foundation

public enum ClaudeStatusLineInstallResult: Equatable, Sendable {
    case installed
    case existingStatusLine
}

public struct ClaudeStatusLineConfigurator {
    public static var defaultSettingsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appending(path: ".claude", directoryHint: .isDirectory)
            .appending(path: "settings.json")
    }

    public static var defaultInstallRecordURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support/Spent", directoryHint: .isDirectory)
            .appending(path: "claude-status-line-install.json")
    }

    private let settingsURL: URL
    private let installRecordURL: URL
    private let beforeConditionalWrite: (() throws -> Void)?

    public init(
        settingsURL: URL = ClaudeStatusLineConfigurator.defaultSettingsURL,
        installRecordURL: URL = ClaudeStatusLineConfigurator.defaultInstallRecordURL
    ) {
        self.init(
            settingsURL: settingsURL,
            installRecordURL: installRecordURL,
            beforeConditionalWrite: nil
        )
    }

    init(
        settingsURL: URL,
        installRecordURL: URL,
        beforeConditionalWrite: (() throws -> Void)?
    ) {
        self.settingsURL = settingsURL
        self.installRecordURL = installRecordURL
        self.beforeConditionalWrite = beforeConditionalWrite
    }

    public func installIfNeeded(relayURL: URL) throws -> ClaudeStatusLineInstallResult {
        let command = shellQuoted(relayURL.path)
        for _ in 0 ..< Self.maximumConditionalWriteAttempts {
            let snapshot = try readSettingsSnapshot()
            guard snapshot.settings["statusLine"] == nil else {
                return .existingStatusLine
            }

            var settings = snapshot.settings
            settings["statusLine"] = ["command": command]
            guard try writeSettings(settings, onlyIfUnchangedFrom: snapshot) else {
                continue
            }

            try writeInstallRecord(InstallRecord(settingsURL: settingsURL.path, command: command))
            return .installed
        }

        throw ClaudeStatusLineConfiguratorError.settingsChanged
    }

    @discardableResult
    public func removeIfOwned() throws -> Bool {
        guard FileManager.default.fileExists(atPath: installRecordURL.path) else {
            return false
        }

        let record = try JSONDecoder().decode(InstallRecord.self, from: Data(contentsOf: installRecordURL))
        guard record.settingsURL == settingsURL.path else {
            return false
        }

        for _ in 0 ..< Self.maximumConditionalWriteAttempts {
            let snapshot = try readSettingsSnapshot()
            guard isOwnedStatusLine(snapshot.settings["statusLine"], command: record.command) else {
                return false
            }

            var settings = snapshot.settings
            settings.removeValue(forKey: "statusLine")
            guard try writeSettings(settings, onlyIfUnchangedFrom: snapshot) else {
                continue
            }

            try FileManager.default.removeItem(at: installRecordURL)
            return true
        }

        throw ClaudeStatusLineConfiguratorError.settingsChanged
    }

    private static let maximumConditionalWriteAttempts = 3

    private func readSettingsSnapshot() throws -> SettingsSnapshot {
        guard FileManager.default.fileExists(atPath: settingsURL.path) else {
            return SettingsSnapshot(data: nil, settings: [:])
        }

        let data = try Data(contentsOf: settingsURL)
        let object = try JSONSerialization.jsonObject(with: data)
        guard let settings = object as? [String: Any] else {
            throw ClaudeStatusLineConfiguratorError.invalidSettings
        }
        return SettingsSnapshot(data: data, settings: settings)
    }

    private func writeSettings(
        _ settings: [String: Any],
        onlyIfUnchangedFrom snapshot: SettingsSnapshot
    ) throws -> Bool {
        try beforeConditionalWrite?()
        guard try readSettingsSnapshot().data == snapshot.data else {
            return false
        }

        let data = try JSONSerialization.data(withJSONObject: settings, options: [.sortedKeys])
        try FileManager.default.createDirectory(
            at: settingsURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: settingsURL, options: .atomic)
        return true
    }

    private func writeInstallRecord(_ record: InstallRecord) throws {
        let data = try JSONEncoder().encode(record)
        try FileManager.default.createDirectory(
            at: installRecordURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: installRecordURL, options: .atomic)
    }

    private func isOwnedStatusLine(_ value: Any?, command: String) -> Bool {
        guard let statusLine = value as? [String: Any], statusLine.count == 1 else {
            return false
        }
        return statusLine["command"] as? String == command
    }

    private func shellQuoted(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
    }
}

public enum ClaudeStatusLineConfiguratorError: Error {
    case invalidSettings
    case settingsChanged
}

private struct SettingsSnapshot {
    let data: Data?
    let settings: [String: Any]
}

private struct InstallRecord: Codable {
    let settingsURL: String
    let command: String
}
