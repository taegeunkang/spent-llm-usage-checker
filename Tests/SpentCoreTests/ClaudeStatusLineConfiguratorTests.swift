import Foundation
import XCTest
@testable import SpentCore

final class ClaudeStatusLineConfiguratorTests: XCTestCase {
    func testConfiguratorDoesNotReplaceExistingStatusLine() throws {
        let settings = try TemporaryJSONFile(contents: #"{"statusLine":{"command":"/usr/local/bin/custom-status"}}"#)
        let recordURL = settings.url.deletingLastPathComponent().appending(path: "install.json")

        let result = try ClaudeStatusLineConfigurator(
            settingsURL: settings.url,
            installRecordURL: recordURL
        ).installIfNeeded(
            relayURL: URL(fileURLWithPath: "/Users/me/Library/Application Support/Spent/bin/SpentRelay")
        )

        XCTAssertEqual(result, .existingStatusLine)
        XCTAssertEqual(try String(contentsOf: settings.url), #"{"statusLine":{"command":"/usr/local/bin/custom-status"}}"#)
        XCTAssertFalse(FileManager.default.fileExists(atPath: recordURL.path))
    }

    func testConfiguratorPreservesUnrelatedSettingsAndRecordsExactQuotedCommand() throws {
        let settings = try TemporaryJSONFile(contents: #"{"theme":"dark","permissions":{"allow":["git status"]}}"#)
        let recordURL = settings.url.deletingLastPathComponent().appending(path: "install.json")
        let relayURL = URL(fileURLWithPath: "/Users/me/Library/Application Support/Spent/bin/Spent Relay's")

        let result = try ClaudeStatusLineConfigurator(
            settingsURL: settings.url,
            installRecordURL: recordURL
        ).installIfNeeded(relayURL: relayURL)

        XCTAssertEqual(result, .installed)
        let settingsObject = try JSONSerialization.jsonObject(with: Data(contentsOf: settings.url)) as? [String: Any]
        XCTAssertEqual(settingsObject?["theme"] as? String, "dark")
        XCTAssertEqual((settingsObject?["permissions"] as? [String: Any])?["allow"] as? [String], ["git status"])
        XCTAssertEqual(
            (settingsObject?["statusLine"] as? [String: Any])?["command"] as? String,
            #"'/Users/me/Library/Application Support/Spent/bin/Spent Relay'"'"'s'"#
        )

        let record = try JSONSerialization.jsonObject(with: Data(contentsOf: recordURL)) as? [String: String]
        XCTAssertEqual(record?["settingsURL"], settings.url.path)
        XCTAssertEqual(record?["command"], #"'/Users/me/Library/Application Support/Spent/bin/Spent Relay'"'"'s'"#)
    }

    func testConfiguratorDoesNotOverwriteStatusLineCreatedAfterInitialRead() throws {
        let settings = try TemporaryJSONFile(contents: #"{"theme":"dark"}"#)
        let recordURL = settings.url.deletingLastPathComponent().appending(path: "install.json")
        let configurator = ClaudeStatusLineConfigurator(
            settingsURL: settings.url,
            installRecordURL: recordURL,
            beforeConditionalWrite: {
                try #"{"theme":"light","statusLine":{"command":"/usr/local/bin/user-status"}}"#
                    .write(to: settings.url, atomically: true, encoding: .utf8)
            }
        )

        XCTAssertEqual(
            try configurator.installIfNeeded(relayURL: URL(fileURLWithPath: "/tmp/SpentRelay")),
            .existingStatusLine
        )
        XCTAssertEqual(
            try String(contentsOf: settings.url),
            #"{"theme":"light","statusLine":{"command":"/usr/local/bin/user-status"}}"#
        )
        XCTAssertFalse(FileManager.default.fileExists(atPath: recordURL.path))
    }

    func testRemoveIfOwnedLeavesChangedStatusLineUntouched() throws {
        let settings = try TemporaryJSONFile(contents: #"{"theme":"dark"}"#)
        let recordURL = settings.url.deletingLastPathComponent().appending(path: "install.json")
        let configurator = ClaudeStatusLineConfigurator(settingsURL: settings.url, installRecordURL: recordURL)
        _ = try configurator.installIfNeeded(relayURL: URL(fileURLWithPath: "/tmp/SpentRelay"))
        try #"{"theme":"dark","statusLine":{"command":"/usr/local/bin/user-status"}}"#.write(to: settings.url, atomically: true, encoding: .utf8)

        XCTAssertFalse(try configurator.removeIfOwned())
        XCTAssertEqual(
            try String(contentsOf: settings.url),
            #"{"theme":"dark","statusLine":{"command":"/usr/local/bin/user-status"}}"#
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: recordURL.path))
    }

    func testRemoveIfOwnedRemovesOnlyOwnedStatusLine() throws {
        let settings = try TemporaryJSONFile(contents: #"{"theme":"dark"}"#)
        let recordURL = settings.url.deletingLastPathComponent().appending(path: "install.json")
        let configurator = ClaudeStatusLineConfigurator(settingsURL: settings.url, installRecordURL: recordURL)
        _ = try configurator.installIfNeeded(relayURL: URL(fileURLWithPath: "/tmp/SpentRelay"))

        XCTAssertTrue(try configurator.removeIfOwned())
        let settingsObject = try JSONSerialization.jsonObject(with: Data(contentsOf: settings.url)) as? [String: Any]
        XCTAssertEqual(settingsObject?["theme"] as? String, "dark")
        XCTAssertNil(settingsObject?["statusLine"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: recordURL.path))
    }

    func testRemoveIfOwnedDoesNotRemoveStatusLineChangedAfterInitialRead() throws {
        let settings = try TemporaryJSONFile(contents: #"{"theme":"dark"}"#)
        let recordURL = settings.url.deletingLastPathComponent().appending(path: "install.json")
        let configurator = ClaudeStatusLineConfigurator(settingsURL: settings.url, installRecordURL: recordURL)
        _ = try configurator.installIfNeeded(relayURL: URL(fileURLWithPath: "/tmp/SpentRelay"))

        let racingConfigurator = ClaudeStatusLineConfigurator(
            settingsURL: settings.url,
            installRecordURL: recordURL,
            beforeConditionalWrite: {
                try #"{"theme":"light","statusLine":{"command":"/usr/local/bin/user-status"}}"#
                    .write(to: settings.url, atomically: true, encoding: .utf8)
            }
        )

        XCTAssertFalse(try racingConfigurator.removeIfOwned())
        XCTAssertEqual(
            try String(contentsOf: settings.url),
            #"{"theme":"light","statusLine":{"command":"/usr/local/bin/user-status"}}"#
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: recordURL.path))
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
