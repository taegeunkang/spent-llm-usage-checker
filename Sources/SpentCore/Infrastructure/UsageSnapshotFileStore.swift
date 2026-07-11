import Darwin
import Foundation

public struct UsageSnapshotFileStore: Sendable {
    public static var defaultURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support/Spent", directoryHint: .isDirectory)
            .appending(path: "claude-usage-snapshot.json")
    }

    public let url: URL

    public init(url: URL = UsageSnapshotFileStore.defaultURL) {
        self.url = url
    }

    public func loadClaudeSnapshot() throws -> UsageSnapshot? {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }

        let stored = try JSONDecoder().decode(StoredClaudeSnapshot.self, from: Data(contentsOf: url))
        guard !stored.windows.isEmpty else {
            return nil
        }
        return UsageSnapshot(
            product: .claude,
            observedAt: Date(timeIntervalSince1970: stored.observedAt),
            windows: stored.windows.map {
                UsageWindow(
                    durationMinutes: $0.durationMinutes,
                    usedPercent: $0.usedPercent,
                    resetsAt: $0.resetsAt.map { Date(timeIntervalSince1970: TimeInterval($0)) }
                )
            },
            state: .ready
        )
    }

    func saveClaudeSnapshot(observedAt: Date, windows: [StoredClaudeWindow]) throws {
        let stored = StoredClaudeSnapshot(
            product: .claude,
            observedAt: observedAt.timeIntervalSince1970,
            windows: windows
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try atomicallyReplace(with: encoder.encode(stored))
    }

    private func atomicallyReplace(with data: Data) throws {
        let directoryURL = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        var template = Array(directoryURL.appending(path: ".spent-XXXXXX").path.utf8CString)
        let fileDescriptor = mkstemp(&template)
        guard fileDescriptor >= 0 else {
            throw UsageSnapshotFileStoreError.writeFailed
        }

        let temporaryPath = String(
            decoding: template.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) },
            as: UTF8.self
        )
        let temporaryURL = URL(fileURLWithPath: temporaryPath)
        var shouldRemoveTemporaryFile = true
        defer {
            if shouldRemoveTemporaryFile {
                try? FileManager.default.removeItem(at: temporaryURL)
            }
        }

        let handle = FileHandle(fileDescriptor: fileDescriptor, closeOnDealloc: true)
        try handle.write(contentsOf: data)
        try handle.synchronize()
        try handle.close()

        guard chmod(temporaryURL.path, 0o600) == 0 else {
            throw UsageSnapshotFileStoreError.writeFailed
        }
        guard rename(temporaryURL.path, url.path) == 0 else {
            throw UsageSnapshotFileStoreError.writeFailed
        }
        shouldRemoveTemporaryFile = false
    }
}

enum UsageSnapshotFileStoreError: Error {
    case writeFailed
}

struct StoredClaudeWindow: Codable, Equatable, Sendable {
    let durationMinutes: Int
    let usedPercent: Int
    let resetsAt: Int64?
}

private struct StoredClaudeSnapshot: Codable {
    let product: ProductID
    let observedAt: TimeInterval
    let windows: [StoredClaudeWindow]
}
