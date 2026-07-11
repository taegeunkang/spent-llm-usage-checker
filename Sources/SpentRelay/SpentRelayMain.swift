import Foundation

#if SWIFT_PACKAGE
import SpentCore
#endif

@main
struct SpentRelay {
    static func main() {
        do {
            let input = try FileHandle.standardInput.read(upToCount: ClaudeUsageRelay.maximumInputBytes + 1) ?? Data()
            try ClaudeUsageRelay(store: UsageSnapshotFileStore()).consume(input)
        } catch {
            Foundation.exit(1)
        }
    }
}
