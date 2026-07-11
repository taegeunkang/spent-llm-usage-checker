import Foundation
import XCTest
@testable import SpentCore

final class ClaudeStatusLineGuideTests: XCTestCase {
    func testGuideReturnsCopyableCommandWithoutChangingExistingSettingsBytes() throws {
        let settings = try TemporaryJSONFile(
            contents: "{\n  \"statusLine\": { \"command\": \"/usr/local/bin/custom-status\" }\n}\n"
        )
        let originalBytes = try Data(contentsOf: settings.url)
        let guide = ClaudeStatusLineGuide(
            relayURL: URL(fileURLWithPath: "/Users/me/Library/Application Support/Spent/bin/Spent Relay's"),
            settingsURL: settings.url
        )

        XCTAssertEqual(guide.settingsURL, settings.url)
        XCTAssertEqual(guide.command, #"'/Users/me/Library/Application Support/Spent/bin/Spent Relay'"'"'s'"#)
        XCTAssertEqual(guide.detectedState(claudeCLIAvailable: true), .existingStatusLine)
        _ = guide.instruction(for: .existingCustomStatusLine)

        XCTAssertEqual(try Data(contentsOf: settings.url), originalBytes)
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: settings.directoryURL.appending(path: "claude-status-line-install.json").path
            )
        )
    }

    func testGuideExplainsStandaloneAndExistingCustomStatusLineVariants() throws {
        let settings = try TemporaryJSONFile(contents: "{}")
        let guide = ClaudeStatusLineGuide(
            relayURL: URL(fileURLWithPath: "/tmp/SpentRelay"),
            settingsURL: settings.url
        )

        XCTAssertEqual(
            guide.instruction(for: .standaloneStatusLine),
            "Add '/tmp/SpentRelay' as your Claude status line command in \(settings.url.path)."
        )
        XCTAssertEqual(
            guide.instruction(for: .existingCustomStatusLine),
            "Keep your existing Claude status line. Update it yourself to also run '/tmp/SpentRelay' with the same status-line JSON input in \(settings.url.path)."
        )
    }
}

private final class TemporaryJSONFile {
    let directoryURL: URL
    let url: URL

    init(contents: String) throws {
        directoryURL = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        url = directoryURL.appending(path: "settings.json")
        try contents.write(to: url, atomically: true, encoding: .utf8)
    }

    deinit {
        try? FileManager.default.removeItem(at: directoryURL)
    }
}
