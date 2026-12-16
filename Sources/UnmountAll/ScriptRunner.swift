import Foundation

struct CommandResult: Sendable {
    let output: String
    let error: String
    let status: Int32
}

enum ScriptRunnerError: LocalizedError {
    case scriptNotFound

    var errorDescription: String? {
        switch self {
        case .scriptNotFound:
            "The bundled uma.sh script could not be found."
        }
    }
}

enum ScriptRunner {
    static func run(arguments: [String]) async throws -> CommandResult {
        let scriptURL = try locateScript()

        return try await Task.detached(priority: .userInitiated) {
            let process = Process()
            let standardOutput = Pipe()
            let standardError = Pipe()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = [scriptURL.path] + arguments
            process.standardOutput = standardOutput
            process.standardError = standardError

            try process.run()
            // Drain both pipes before waiting so a full pipe cannot block the child.
            async let stdout = drain(standardOutput.fileHandleForReading)
            async let stderr = drain(standardError.fileHandleForReading)
            let (outputData, errorData) = await (stdout, stderr)
            process.waitUntilExit()
            return CommandResult(
                output: String(decoding: outputData, as: UTF8.self),
                error: String(decoding: errorData, as: UTF8.self),
                status: process.terminationStatus
            )
        }.value
    }

    private static func drain(_ handle: FileHandle) async -> Data {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: handle.readDataToEndOfFile())
            }
        }
    }

    private static func locateScript() throws -> URL {
        if let bundled = Bundle.main.url(forResource: "uma", withExtension: "sh") {
            return bundled
        }

        let workingCopy = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("uma.sh")
        if FileManager.default.fileExists(atPath: workingCopy.path) {
            return workingCopy
        }
        throw ScriptRunnerError.scriptNotFound
    }
}
