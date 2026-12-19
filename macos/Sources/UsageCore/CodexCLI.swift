import Foundation

/// Codex가 로그인을 관리한다. stdout에서 요청한 한도 필드만 읽는다.
enum CodexCLI {
    private struct Reply: Decodable {
        struct Payload: Decodable {
            let rateLimits: CodexLimits?
            let rateLimitsByLimitId: [String: CodexLimits]?
        }
        struct Failure: Decodable {
            let code: Int
            let message: String
        }
        let id: Int?
        let result: Payload?
        let error: Failure?
    }

    static func read() throws -> CodexLimits {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = [
            "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
            "/Applications/Codex.app/Contents/Resources/codex",
            "/opt/homebrew/bin/codex", "/usr/local/bin/codex", home + "/.local/bin/codex"
        ] + (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":")
            .filter { $0.hasPrefix("/") }.map { $0 + "/codex" }
        guard let path = paths.first(where: FileManager.default.isExecutableFile(atPath:)) else {
            throw CodexFailure.missingCLI
        }
        let process = Process()
        let input = Pipe(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["app-server"]
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        defer {
            try? input.fileHandleForWriting.close()
            if process.isRunning { process.terminate() }
        }
        let timeout = DispatchWorkItem {
            if process.isRunning { process.terminate() }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 12, execute: timeout)
        defer { timeout.cancel() }

        func send(_ request: String) throws {
            try input.fileHandleForWriting.write(contentsOf: Data((request + "\n").utf8))
        }
        try send(#"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"claude_usage_bar","title":"Usage Bar","version":"1"}}}"#)
        var buffer = Data()
        while buffer.count < 1024 * 1024 {
            let bytes = output.fileHandleForReading.availableData
            guard !bytes.isEmpty else { break }
            buffer.append(bytes)
            while let end = buffer.firstIndex(of: 10) {
                let line = buffer[..<end]
                buffer.removeSubrange(...end)
                guard let reply = try? JSONDecoder().decode(Reply.self, from: line), let id = reply.id else { continue }
                if let error = reply.error {
                    if error.code == 429 || error.message.contains("429") { throw CodexFailure.rateLimited }
                    throw CodexFailure.failed
                }
                if id == 1 {
                    try send(#"{"method":"initialized"}"#)
                    try send(#"{"id":2,"method":"account/rateLimits/read"}"#)
                } else if id == 2 {
                    guard let limits = reply.result?.rateLimitsByLimitId?["codex"] ?? reply.result?.rateLimits
                    else { throw CodexFailure.unavailable }
                    return limits
                }
            }
        }
        throw CodexFailure.failed
    }
}
