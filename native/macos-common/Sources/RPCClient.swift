import Foundation

/// 与 `glassmc --rpc` 通信的最小客户端：一行一个 JSON。
final class RPCClient {
    private let process = Process()
    private let stdin = Pipe()
    private let stdout = Pipe()
    private var buffer = Data()
    private var nextID = 1
    private var pending: [Int: (Result<Any, Error>) -> Void] = [:]
    /// 服务端通知（task.progress / game.log / game.exit 等），不带 id。
    var onNotification: (([String: Any]) -> Void)?

    init(corePath: String) {
        process.executableURL = URL(fileURLWithPath: corePath)
        process.arguments = ["--rpc"]
        process.standardInput = stdin
        process.standardOutput = stdout
        let stderr = Pipe()
        process.standardError = stderr
        stderr.fileHandleForReading.readabilityHandler = { handle in
            _ = handle.availableData // 必须持续排空，避免 stderr 管道写满阻塞核心
        }
        stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { return }
            self?.consume(data)
        }
        do { try process.run() } catch {
            NSLog("[GlassMC] RPC 启动失败: \(error)")
        }
    }

    deinit {
        _ = send("shutdown", [:], id: 0)
        process.terminate()
    }

    private func consume(_ data: Data) {
        buffer.append(data)
        while let idx = buffer.firstIndex(of: 0x0A) {
            let line = buffer.prefix(upTo: idx)
            buffer.removeSubrange(0...idx)
            guard !line.isEmpty,
                  let obj = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any] else { continue }
            if obj["id"] == nil {
                let payload = obj["params"] as? [String: Any] ?? [:]
                let method = obj["method"] as? String ?? ""
                DispatchQueue.main.async { [weak self] in
                    self?.onNotification?(["method": method, "params": payload])
                }
                continue
            }
            guard let id = obj["id"] as? Int else { continue }
            let cb = pending.removeValue(forKey: id)
            if let error = obj["error"] as? [String: Any] {
                cb?(.failure(RPCError.message(error["message"] as? String ?? "未知错误")))
            } else {
                cb?(.success(obj["result"] ?? NSNull()))
            }
        }
    }

    func call(_ method: String, _ params: [String: Any] = [:], timeout: TimeInterval = 30, completion: @escaping (Result<Any, Error>) -> Void) {
        let id = nextID
        nextID += 1
        pending[id] = completion
        if timeout > 0 {
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [weak self] in
                guard let self = self, let cb = self.pending.removeValue(forKey: id) else { return }
                cb(.failure(RPCError.message("RPC 超时：\(method)")))
            }
        }
        send(method, params, id: id) { [weak self] result in
            if case .failure(let e) = result { self?.pending.removeValue(forKey: id); completion(.failure(e)) }
        }
    }

    @discardableResult
    private func send(_ method: String, _ params: [String: Any], id: Int, completion: ((Result<Any, Error>) -> Void)? = nil) -> Bool {
        let req: [String: Any] = ["jsonrpc": "2.0", "id": id, "method": method, "params": params]
        guard let data = try? JSONSerialization.data(withJSONObject: req) else { return false }
        var line = data
        line.append(0x0A)
        do {
            try stdin.fileHandleForWriting.write(contentsOf: line)
            return true
        } catch {
            completion?(.failure(error))
            return false
        }
    }
}

enum RPCError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let m) = self { return m }; return nil }
}

extension Dictionary where Key == String, Value == Any {
    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        let data = try JSONSerialization.data(withJSONObject: self)
        return try JSONDecoder().decode(type, from: data)
    }
}

func decodeJSON<T: Decodable>(_ value: Any, _ type: T.Type) throws -> T {
    let data = try JSONSerialization.data(withJSONObject: value)
    return try JSONDecoder().decode(type, from: data)
}
