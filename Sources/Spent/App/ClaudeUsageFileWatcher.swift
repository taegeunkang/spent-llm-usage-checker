import Foundation

#if SWIFT_PACKAGE
import SpentCore
#endif

final class ClaudeUsageFileWatcher: @unchecked Sendable {
    private let directoryURL: URL
    private let refresh: @MainActor @Sendable () -> Void
    private let queue = DispatchQueue(label: "com.spent.claude-usage-file-watcher")
    private var source: DispatchSourceFileSystemObject?
    private var fileDescriptor: Int32 = -1
    private var debounceWorkItem: DispatchWorkItem?

    init(
        snapshotURL: URL = UsageSnapshotFileStore.defaultURL,
        refresh: @escaping @MainActor @Sendable () -> Void
    ) {
        directoryURL = snapshotURL.deletingLastPathComponent()
        self.refresh = refresh
    }

    deinit {
        stop()
    }

    func start() {
        queue.async { [weak self] in
            self?.replaceSource()
        }
    }

    func stop() {
        queue.sync {
            debounceWorkItem?.cancel()
            debounceWorkItem = nil
            cancelSource()
        }
    }

    private func replaceSource() {
        cancelSource()

        fileDescriptor = open(directoryURL.path, O_EVTONLY)
        guard fileDescriptor >= 0 else {
            return
        }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor,
            eventMask: [.write, .rename, .delete],
            queue: queue
        )
        let watchedFileDescriptor = fileDescriptor
        source.setEventHandler { [weak self, weak source] in
            guard let self, let source else { return }
            let events = source.data
            self.debounceRefresh()
            if events.contains(.rename) || events.contains(.delete) {
                self.replaceSource()
            }
        }
        source.setCancelHandler {
            Darwin.close(watchedFileDescriptor)
        }
        self.source = source
        source.resume()
    }

    private func debounceRefresh() {
        debounceWorkItem?.cancel()
        let workItem = DispatchWorkItem { [refresh] in
            Task { @MainActor in
                refresh()
            }
        }
        debounceWorkItem = workItem
        queue.asyncAfter(deadline: .now() + .milliseconds(100), execute: workItem)
    }

    private func cancelSource() {
        source?.cancel()
        source = nil
        fileDescriptor = -1
    }
}
