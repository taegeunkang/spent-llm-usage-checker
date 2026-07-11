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

    public init(
        settingsURL: URL = ClaudeStatusLineConfigurator.defaultSettingsURL,
        installRecordURL: URL = ClaudeStatusLineConfigurator.defaultInstallRecordURL
    ) {
        self.settingsURL = settingsURL
        self.installRecordURL = installRecordURL
    }

    public func installIfNeeded(relayURL: URL) throws -> ClaudeStatusLineInstallResult {
        var settings = try readSettings()
        guard settings["statusLine"] == nil else {
            return .existingStatusLine
        }

        let command = shellQuoted(relayURL.path)
        settings["statusLine"] = ["command": command]
        try writeSettings(settings)
        try writeInstallRecord(InstallRecord(settingsURL: settingsURL.path, command: command))
        return .installed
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

        var settings = try readSettings()
        guard isOwnedStatusLine(settings["statusLine"], command: record.command) else {
            return false
        }

        settings.removeValue(forKey: "statusLine")
        try writeSettings(settings)
        try FileManager.default.removeItem(at: installRecordURL)
        return true
    }

    private func readSettings() throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: settingsURL.path) else {
            return [:]
        }

        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: settingsURL))
        guard let settings = object as? [String: Any] else {
            throw ClaudeStatusLineConfiguratorError.invalidSettings
        }
        return settings
    }

    private func writeSettings(_ settings: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: settings, options: [.sortedKeys])
        try FileManager.default.createDirectory(
            at: settingsURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: settingsURL, options: .atomic)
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
}

private struct InstallRecord: Codable {
    let settingsURL: String
    let command: String
}
