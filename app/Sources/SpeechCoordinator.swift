import Foundation

/// Keeps long desktop silences out of ASR sessions. 600 ms of pre-roll protects
/// the first phoneme; 1.6 seconds of trailing silence allows normal sentence ends.
@MainActor
final class SpeechCoordinator {
    private struct Chunk { let data: Data; let seconds: Double }
    private enum State { case waiting, connecting, streaming, finishing, closed }
    private var state: State = .waiting
    private var client: SpeechClient?
    private var work: Task<Void, Never>?
    private var preRoll: [Chunk] = []
    private var backlog: [Chunk] = []
    private var silentSeconds = 0.0
    private var stopping = false
    private var failed = false
    private var version = UUID()
    private let key: String
    private let resource: String
    var onBegin: ((Double) -> Void)?
    var onEvent: ((SpeechEvent) -> Void)?
    var onConnecting: ((Bool) -> Void)?
    var onNotice: ((String) -> Void)?
    var onFatal: ((String) -> Void)?

    init(key: String, resource: String) { self.key = key; self.resource = resource }

    func append(_ data: Data, at seconds: Double) {
        guard !stopping, state != .closed else { return }
        let chunk = Chunk(data: data, seconds: seconds)
        let audible = Self.isAudible(data)
        switch state {
        case .waiting:
            preRoll.append(chunk); preRoll = Array(preRoll.suffix(3))
            if audible { backlog = preRoll; preRoll = []; launchConnection() }
        case .connecting:
            enqueue(chunk)
        case .streaming:
            client?.append(data)
            silentSeconds = audible ? 0 : silentSeconds + Double(data.count) / 32000
            if silentSeconds >= 1.6 {
                state = .finishing
                work = Task { await closeTurn() }
            }
        case .finishing:
            if !backlog.isEmpty { enqueue(chunk) }
            else {
                preRoll.append(chunk); preRoll = Array(preRoll.suffix(3))
                if audible { backlog = preRoll; preRoll = [] }
            }
        case .closed: break
        }
    }

    static func isAudible(_ data: Data) -> Bool {
        guard !data.isEmpty else { return false }
        return data.withUnsafeBytes { bytes in
            let samples = bytes.bindMemory(to: Int16.self)
            let sum = samples.reduce(0.0) { $0 + pow(Double($1) / 32768, 2) }
            return sum / Double(samples.count) > 0.0005 * 0.0005
        }
    }

    private func enqueue(_ chunk: Chunk) {
        backlog.append(chunk)
        if backlog.count > 150 {
            backlog.removeFirst()
            onNotice?(L("连接持续缓慢，部分音频可能缺失。", "The connection is slow. Some audio may be lost."))
        }
    }
    private func launchConnection() {
        state = .connecting
        onConnecting?(true)
        work = Task { await openTurn() }
    }

    private func openTurn() async {
        for attempt in 0..<3 {
            let connection = SpeechClient()
            client = connection
            let id = UUID(); version = id
            connection.onEvent = { [weak self] event in
                guard let self, self.version == id else { return }
                self.onEvent?(event)
            }
            connection.onFailure = { [weak self] message in
                guard let self, self.version == id, self.state == .streaming, !self.stopping else { return }
                self.client?.cancel(); self.client = nil
                self.onNotice?(message + L(" 中断期间可能缺失少量文字。", " Some words may be lost during the interruption."))
                self.state = .waiting
                self.onConnecting?(false)
            }
            do {
                try await connection.connect(key: key, resource: resource)
                guard !Task.isCancelled, state != .closed else { connection.cancel(); return }
                onBegin?(backlog.first?.seconds ?? 0)
                for chunk in backlog { connection.append(chunk.data) }
                backlog = []; silentSeconds = 0
                state = .streaming; onConnecting?(false)
                return
            } catch {
                connection.cancel(); client = nil
                if (error as? TranscriberError)?.retryable == true, attempt < 2, !stopping {
                    onNotice?(L("暂时无法连接语音服务，正在重试…", "Unable to connect. Retrying…"))
                    try? await Task.sleep(for: .seconds(attempt + 1))
                } else {
                    failed = true; state = .closed
                    onFatal?((error as? TranscriberError)?.message ?? L("语音服务连接失败，请检查网络和密钥。", "Connection failed. Check your network and API key."))
                    return
                }
            }
        }
    }

    private func closeTurn() async {
        if let client, !(await client.finish()) {
            failed = true
            onNotice?(L("本段末尾文字可能尚未完成校正。", "The last words may not have received their final correction."))
        }
        client = nil; state = .waiting; onConnecting?(false)
        if !stopping, !backlog.isEmpty { launchConnection() }
    }

    func finish() async -> Bool {
        stopping = true
        await work?.value
        // A new phrase may have begun while the previous one was finalizing.
        if state == .waiting, !backlog.isEmpty {
            state = .connecting
            await openTurn()
        }
        if state == .streaming { await closeTurn() }
        client?.cancel(); client = nil; state = .closed
        return !failed
    }
}
