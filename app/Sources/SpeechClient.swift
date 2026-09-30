import Foundation

@MainActor
final class SpeechClient {
    private var session: URLSession?
    private var socket: URLSessionWebSocketTask?
    private var sender: Task<Void, Never>?
    private var receiver: Task<Void, Never>?
    private var handshakeTimer: Task<Void, Never>?
    private var continuation: AsyncStream<Data>.Continuation?
    private var sequence: Int32 = 2
    private var closing = false
    private var failed = false
    private(set) var finalized = false
    var onEvent: ((SpeechEvent) -> Void)?
    var onFailure: ((String) -> Void)?

    func connect(key: String, resource: String) async throws {
        var request = URLRequest(url: URL(string: "wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_async")!)
        request.timeoutInterval = 15
        request.setValue(key, forHTTPHeaderField: "X-Api-Key")
        request.setValue(resource, forHTTPHeaderField: "X-Api-Resource-Id")
        request.setValue(UUID().uuidString, forHTTPHeaderField: "X-Api-Request-Id")
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.httpCookieStorage = nil
        let session = URLSession(configuration: config)
        self.session = session
        let socket = session.webSocketTask(with: request)
        socket.maximumMessageSize = 8 * 1024 * 1024
        self.socket = socket
        socket.resume()
        handshakeTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            if !Task.isCancelled { self?.socket?.cancel(with: .goingAway, reason: nil) }
        }
        defer { handshakeTimer?.cancel(); handshakeTimer = nil }
        let payload: [String: Any] = [
            "user": ["uid": "transcriber-macos"],
            "audio": ["format": "pcm", "codec": "raw", "rate": 16000, "bits": 16, "channel": 1],
            "request": ["model_name": "bigmodel", "enable_itn": true, "enable_punc": true,
                        "show_utterances": true, "enable_nonstream": true, "result_type": "full"]
        ]
        do {
            try await socket.send(.data(SpeechProtocol.request(type: 1, sequence: 1,
                                      payload: JSONSerialization.data(withJSONObject: payload))))
            _ = try SpeechProtocol.parse(try await receiveData(socket))
        } catch {
            let httpStatus = (socket.response as? HTTPURLResponse)?.statusCode
            cancel()
            if let typed = error as? TranscriberError { throw typed }
            if let httpStatus, [400, 401, 403, 429].contains(httpStatus) {
                throw TranscriberError(message: L("语音服务拒绝连接（\(httpStatus)）。请检查 API Key、模型权限与额度。", "Connection rejected (\(httpStatus)). Check your API key, model access and quota."))
            }
            throw TranscriberError(message: L("无法连接豆包语音服务，请检查网络。", "Cannot connect to Doubao. Check your network."), retryable: true)
        }
        guard !Task.isCancelled, !closing else { cancel(); throw CancellationError() }
        let (stream, continuation) = AsyncStream.makeStream(of: Data.self, bufferingPolicy: .bufferingOldest(150))
        self.continuation = continuation
        sender = Task { [weak self] in
            guard let self else { return }
            do {
                for await chunk in stream {
                    if Task.isCancelled { return }
                    try await socket.send(.data(SpeechProtocol.request(type: 2, sequence: sequence, payload: chunk)))
                    sequence += 1
                    // Bound catch-up after a slow handshake to at most 2x real time.
                    try await Task.sleep(for: .milliseconds(100))
                }
                if !Task.isCancelled {
                    try await socket.send(.data(SpeechProtocol.request(type: 2, sequence: sequence,
                                                                       payload: Data(), final: true)))
                }
            } catch { if !Task.isCancelled { fail(L("音频发送中断，正在尝试重新连接…", "Audio upload interrupted. Reconnecting…")) } }
        }
        receiver = Task { [weak self] in
            guard let self else { return }
            do {
                while !Task.isCancelled {
                    let event = try SpeechProtocol.parse(try await receiveData(socket))
                    onEvent?(event)
                    if event.final {
                        finalized = true
                        if !closing { fail(L("本次连接已结束，正在继续转录…", "Connection ended. Resuming transcription…")) }
                        return
                    }
                }
            } catch {
                if !Task.isCancelled {
                    fail((error as? TranscriberError)?.message ?? L("网络连接中断，正在尝试重新连接…", "Network interrupted. Reconnecting…"))
                }
            }
        }
    }

    func append(_ data: Data) {
        guard !closing, !failed else { return }
        if case .dropped = continuation?.yield(data) { fail(L("网络发送过慢，正在重新连接。部分音频可能缺失。", "Upload is too slow. Reconnecting; some audio may be lost.")) }
    }
    func audioSink() -> (Data) -> Void {
        let continuation = self.continuation
        return { [weak self] data in
            if case .dropped = continuation?.yield(data) {
                Task { @MainActor in self?.fail(L("网络发送过慢，正在重新连接。部分音频可能缺失。", "Upload is too slow. Reconnecting; some audio may be lost.")) }
            }
        }
    }
    func finish() async -> Bool {
        closing = true
        continuation?.finish()
        for _ in 0..<80 {
            if finalized || failed || Task.isCancelled { break }
            try? await Task.sleep(for: .milliseconds(100))
        }
        let result = finalized
        cancel()
        return result
    }
    func cancel() {
        closing = true
        continuation?.finish(); continuation = nil
        sender?.cancel(); receiver?.cancel(); handshakeTimer?.cancel()
        sender = nil; receiver = nil; handshakeTimer = nil
        socket?.cancel(with: .goingAway, reason: nil); socket = nil
        session?.invalidateAndCancel(); session = nil
    }
    private func fail(_ message: String) {
        guard !failed else { return }
        failed = true
        if !closing { onFailure?(message) }
    }
    private func receiveData(_ socket: URLSessionWebSocketTask) async throws -> Data {
        switch try await socket.receive() {
        case .data(let data): return data
        case .string: throw TranscriberError(message: L("语音服务返回了意外的消息", "Unexpected message from the speech service"))
        @unknown default: throw TranscriberError(message: L("无法读取语音服务响应", "Cannot read the speech service response"))
        }
    }
}
