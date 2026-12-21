import Foundation

enum KubectlError: LocalizedError {
    case notFound
    case failed(code: Int32, message: String)

    var errorDescription: String? {
        switch self {
        case .notFound:
            "kubectl not found in /opt/homebrew/bin, /usr/local/bin or /usr/bin."
        case let .failed(code, message):
            "kubectl exited with \(code): \(message.trimmingCharacters(in: .whitespacesAndNewlines))"
        }
    }
}

/// Read-only kubectl wrapper bound to one kube context.
struct Kubectl: Sendable {
    let context: String

    private static let searchPaths = [
        "/opt/homebrew/bin",
        "/usr/local/bin",
        "/usr/bin",
        "/opt/homebrew/share/google-cloud-sdk/bin",
    ]

    func run(_ arguments: [String]) async throws -> Data {
        let context = context
        return try await Task.detached(priority: .userInitiated) {
            try Self.runBlocking(["--context", context, "--request-timeout=20s"] + arguments)
        }.value
    }

    func text(_ arguments: [String]) async throws -> String {
        String(decoding: try await run(arguments), as: UTF8.self)
    }

    private static func runBlocking(_ arguments: [String]) throws -> Data {
        guard let executable = searchPaths
            .map({ "\($0)/kubectl" })
            .first(where: { FileManager.default.isExecutableFile(atPath: $0) })
        else { throw KubectlError.notFound }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        // Apps launched from Finder get a minimal PATH; the GKE auth plugin needs gcloud on it.
        var environment = ProcessInfo.processInfo.environment
        let inherited = environment["PATH"] ?? ""
        environment["PATH"] = (searchPaths + [inherited]).joined(separator: ":")
        process.environment = environment

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        try process.run()

        // Drain stderr concurrently so a full pipe cannot block the child.
        let errorBox = DataBox()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async {
            errorBox.data = stderr.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw KubectlError.failed(
                code: process.terminationStatus,
                message: String(decoding: errorBox.data, as: UTF8.self)
            )
        }
        return output
    }
}

private final class DataBox: @unchecked Sendable {
    var data = Data()
}
