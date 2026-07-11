import Foundation

public struct ClaudeStatusLineGuide: Sendable {
    public enum Variant: Sendable {
        case standaloneStatusLine
        case existingCustomStatusLine
    }

    public static var defaultSettingsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appending(path: ".claude", directoryHint: .isDirectory)
            .appending(path: "settings.json")
    }

    public let settingsURL: URL
    public let command: String

    public init(
        relayURL: URL,
        settingsURL: URL = ClaudeStatusLineGuide.defaultSettingsURL
    ) {
        self.settingsURL = settingsURL
        command = Self.shellQuoted(relayURL.path)
    }

    public func instruction(for variant: Variant) -> String {
        switch variant {
        case .standaloneStatusLine:
            "Add \(command) as your Claude status line command in \(settingsURL.path)."
        case .existingCustomStatusLine:
            "Keep your existing Claude status line. Update it yourself to also run \(command) with the same status-line JSON input in \(settingsURL.path)."
        }
    }

    private static func shellQuoted(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
    }
}
