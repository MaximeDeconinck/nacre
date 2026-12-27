import CryptoKit
import Foundation

// ---------------------------------------------------------------------------
// LlamaServer: one local model in llama.cpp's server
//
// Started at its first use and stopped with this app. It listens on this Mac
// only, on a free port, and wants a key made for the run.
// ---------------------------------------------------------------------------

/// What a model has answered since this app started, in memory only. The same
/// words always get the same answer (temperature 0), so a second question
/// about the same 22 bills reads none of them again.
final class Remembered: @unchecked Sendable {
    private let lock = NSLock()
    private var answers: [SHA256Digest: Data] = [:]
    private var order: [SHA256Digest] = []
    private var bytes = 0
    private let most: Int
    init(most: Int = 24_000_000) { self.most = most }

    static func key(_ path: String, _ asked: String) -> SHA256Digest { SHA256.hash(data: Data((path + "\n" + asked).utf8)) }
    subscript(_ key: SHA256Digest) -> Data? { lock.withLock { answers[key] } }

    func keep(_ answer: Data, for key: SHA256Digest) {
        lock.withLock {
            guard answers[key] == nil, answer.count < most / 4 else { return }
            (answers[key], bytes) = (answer, bytes + answer.count)
            order.append(key)
            // The oldest go first.
            var gone = 0
            while bytes > most, gone < order.count { bytes -= answers.removeValue(forKey: order[gone])?.count ?? 0; gone += 1 }
            order.removeFirst(gone)
        }
    }
}

final class LlamaServer: @unchecked Sendable {
    private let known = Remembered()
    private let executable: URL
    private let arguments: [String]
    private let lock = NSLock()
    private var process: Process?
    private var port: UInt16 = 0
    private let key = UUID().uuidString
    private var loadTime: Double = 0
    private var uses = 0

    init(_ executable: URL, model: URL, context: Int, _ more: [String] = []) {
        self.executable = executable
        arguments = ["-m", model.path, "-ngl", "99", "-c", String(context), "-np", "1", "--no-ui"] + more
    }

    deinit { process?.terminate() }

    var loadMs: Double { lock.withLock { loadTime } }

    /// A trial says how long every call took.
    private static let traces = SharedBuild.isTrial

    func ensureReady() throws -> Double {
        lock.lock()
        defer { lock.unlock() }
        if let process, process.isRunning { return loadTime }
        let started = DispatchTime.now()
        port = try Self.freePort()
        let process = Process()
        // The shell stays between the two: its input ends when this app does,
        // however it ends, and then it stops the server.
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        let script = "\"$0\" \"$@\" </dev/null & server=$!; trap 'kill $server; exit' TERM; read -r _; kill $server"
        process.arguments = ["-c", script, executable.path, "--host", "127.0.0.1", "--port", String(port)] + arguments
        var environment = ProcessInfo.processInfo.environment
        environment["LLAMA_API_KEY"] = key
        process.environment = environment
        process.standardInput = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        self.process = process
        while elapsedMsPublic(started) < 60_000 {
            guard process.isRunning else { break }
            if (try? send("GET", "health", nil, timeout: 1)) != nil {
                loadTime = elapsedMsPublic(started)
                return loadTime
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        process.terminate()
        self.process = nil
        throw SkyfallError("the local model did not start: \(executable.path)")
    }

    /// Gives the memory back unless it is used again within `seconds`.
    func rest(after seconds: Double) {
        let turn = lock.withLock { () -> Int in uses += 1; return uses }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, lock.withLock({ self.uses == turn }) else { return }
            stop()
        }
    }

    private func stop() {
        lock.withLock {
            process?.terminate()
            process = nil
        }
    }

    private static func freePort() throws -> UInt16 {
        let socket = socket(AF_INET, SOCK_STREAM, 0)
        guard socket >= 0 else { throw SkyfallError("no free port for the local model") }
        defer { close(socket) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(socket, $0, length) == 0 && getsockname(socket, $0, &length) == 0
            }
        }
        guard bound else { throw SkyfallError("no free port for the local model") }
        return UInt16(bigEndian: address.sin_port)
    }

    /// No proxy, no cache and no cookies: what is on the screen stays here.
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [:]
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    /// Collects one reply, and passes each line on as it comes.
    private final class Reply: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        let done = DispatchSemaphore(value: 0)
        let onLine: ((String) -> Void)?
        var data = Data()
        var status = 0
        var error: (any Error)?
        private var read = 0

        init(_ onLine: ((String) -> Void)?) { self.onLine = onLine }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            self.data.append(data)
            guard let onLine else { return }
            while let end = self.data[read...].firstIndex(of: 10) {
                onLine(String(decoding: self.data[read..<end], as: UTF8.self))
                read = end + 1
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
            (self.error, status) = (error, (task.response as? HTTPURLResponse)?.statusCode ?? 0)
            done.signal()
        }
    }

    /// Asks the server, once more with a new one when it is gone.
    func post(_ path: String, _ body: JSONValue, onLine: ((String) -> Void)? = nil) throws -> Data {
        let text = JSON.stringify(body), key = Remembered.key(path, text)
        if let answer = known[key] {
            if Self.traces { FileHandle.standardError.write(Data("[trial] known: \(text.count) characters\n".utf8)) }
            if let onLine { String(decoding: answer, as: UTF8.self).split(separator: "\n").forEach { onLine(String($0)) } }
            return answer
        }
        let answer = try asked(path, text, body, onLine: onLine)
        known.keep(answer, for: key)
        return answer
    }

    private func asked(_ path: String, _ text: String, _ body: JSONValue, onLine: ((String) -> Void)?) throws -> Data {
        _ = try ensureReady()
        let began = DispatchTime.now()
        defer {
            if Self.traces {
                let asked = body.get("questions").map { JSON.stringify($0) } ?? "text"
                FileHandle.standardError.write(Data(String(format: "[trial] model: %.0f ms, %d characters, %@\n", elapsedMsPublic(began), text.count, String(asked.prefix(150))).utf8))
            }
        }
        do {
            return try send("POST", path, text, timeout: 30, onLine: onLine)
        } catch let error as URLError where error.code != .timedOut {
            stop()
            _ = try ensureReady()
            return try send("POST", path, text, timeout: 30, onLine: onLine)
        }
    }

    private func send(
        _ method: String, _ path: String, _ body: String?, timeout: Double, onLine: ((String) -> Void)? = nil
    ) throws -> Data {
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/\(path)")!, timeoutInterval: timeout)
        request.httpMethod = method
        request.httpBody = body.map { Data($0.utf8) }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let reply = Reply(onLine)
        let task = session.dataTask(with: request)
        task.delegate = reply
        task.resume()
        reply.done.wait()
        if let error = reply.error { throw error }
        guard reply.status == 200 else {
            // The server's own reason, without what was asked.
            let reason = JSON.parseOptional(String(decoding: reply.data, as: UTF8.self))?.get("error")?.get("message")?.stringValue ?? nil
            throw SkyfallError("the local model answered \(reply.status)" + (reason.map { ": \($0.prefix(160))" } ?? ""))
        }
        return reply.data
    }
}
