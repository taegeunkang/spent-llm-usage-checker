import Foundation

public struct CLIInstallation: Equatable, Sendable {
    public let product: ProductID
    public let executableURL: URL
    public let version: String

    public init(product: ProductID, executableURL: URL, version: String) {
        self.product = product
        self.executableURL = executableURL
        self.version = version
    }
}

public struct CLIResolver: Sendable {
    private let runner: any CommandRunning
    private let shellURL: URL
    private let homeURL: URL
    private let fileExists: @Sendable (URL) -> Bool

    public init(
        runner: any CommandRunning = SystemCommandRunner(),
        shellURL: URL = URL(fileURLWithPath: "/bin/zsh"),
        homeURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileExists: @escaping @Sendable (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }
    ) {
        self.runner = runner
        self.shellURL = shellURL
        self.homeURL = homeURL
        self.fileExists = fileExists
    }

    public func resolve() async throws -> [ProductID: CLIInstallation] {
        let loginShellOutput = try await runner.run(
            Command(
                executableURL: shellURL,
                arguments: ["-lic", "command -v codex; command -v claude"]
            )
        )
        let shellCandidates = candidatesFromLoginShell(loginShellOutput)
        var installations: [ProductID: CLIInstallation] = [:]

        for product in ProductID.allCases {
            for candidate in uniqueCandidates(
                shellCandidates[product, default: []] + fallbackCandidates(for: product)
            ) {
                let output = try await runner.run(
                    Command(executableURL: candidate, arguments: ["--version"])
                )
                guard output.status == 0, let version = version(from: output.stdout) else { continue }

                installations[product] = CLIInstallation(
                    product: product,
                    executableURL: candidate,
                    version: version
                )
                break
            }
        }

        return installations
    }

    private func candidatesFromLoginShell(_ output: CommandOutput) -> [ProductID: [URL]] {
        guard output.status == 0 else { return [:] }

        return output.stdout
            .split(whereSeparator: \.isNewline)
            .reduce(into: [ProductID: [URL]]()) { candidates, line in
                let path = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard path.hasPrefix("/") else { return }

                let executableURL = URL(fileURLWithPath: path)
                guard let product = ProductID(rawValue: executableURL.lastPathComponent) else { return }
                candidates[product, default: []].append(executableURL)
            }
    }

    private func fallbackCandidates(for product: ProductID) -> [URL] {
        let paths: [String]
        switch product {
        case .codex:
            paths = ["/opt/homebrew/bin/codex", "/usr/local/bin/codex"]
        case .claude:
            paths = [
                "/opt/homebrew/bin/claude",
                "/usr/local/bin/claude",
                homeURL.appending(path: ".local/bin/claude").path
            ]
        }

        return paths
            .map(URL.init(fileURLWithPath:))
            .filter(fileExists)
    }

    private func uniqueCandidates(_ candidates: [URL]) -> [URL] {
        var paths = Set<String>()
        return candidates.filter { paths.insert($0.path).inserted }
    }

    private func version(from stdout: String) -> String? {
        guard let firstLine = stdout.split(separator: "\n", omittingEmptySubsequences: false).first else {
            return nil
        }

        let tokens = firstLine.split(whereSeparator: \.isWhitespace)
        return tokens.last.map(String.init)
    }
}
