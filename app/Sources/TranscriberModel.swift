import AppKit
import Combine
import CoreAudio
import UniformTypeIdentifiers

struct SessionRecord: Identifiable, Codable {
    var id: UUID
    var date: Date
    var duration: Double
    var lines: [TranscriptLine]
    var title: String { lines.first.map { String($0.text.prefix(32)) } ?? L("未命名转录", "Untitled transcript") }
    var text: String { lines.map(\.text).joined(separator: "\n") }
}

@MainActor
final class TranscriberModel: ObservableObject {
    enum Phase { case idle, connecting, listening, reconnecting, stopping }
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var lines: [TranscriptLine] = []
    @Published private(set) var level = 0.0
    @Published private(set) var duration = 0.0
    @Published private(set) var history: [SessionRecord] = []
    @Published var notice: String?
    @Published var overlayVisible = false
    @Published var toast: String?
    let preferences: Preferences
    var revealOverlay: (() -> Void)?
    var openSettings: (() -> Void)?
    var diagnosticsDirectory: URL?
    private var diagnosticAudio: FileHandle?
    private var diagnosticEvents: FileHandle?
    private var buffer = TranscriptBuffer()
    private var capture: AudioCapture?
    private var coordinator: SpeechCoordinator?
    private var ticker: Task<Void, Never>?
    private var token = UUID()
    private var sessionID = UUID()
    private var started = Date()
    private var wantsRecording = false
    private var deviceListener: AudioObjectPropertyListenerBlock?
    private var sleepObserver: NSObjectProtocol?
    private var persistenceURL: URL?
    let isDemo = CommandLine.arguments.contains("--demo")
    var isActive: Bool { phase != .idle }
    var text: String { lines.map(\.text).joined(separator: "\n") }
    var captionText: String { lines.suffix(3).map(\.text).joined(separator: " ") }
    var status: String {
        if isDemo { return L("演示预览", "Demo preview") }
        switch phase {
        case .idle: return lines.isEmpty ? L("准备就绪", "Ready") : L("转录已结束", "Finished")
        case .connecting: return L("正在连接", "Connecting")
        case .reconnecting: return L("正在重新连接", "Reconnecting")
        case .stopping: return L("正在收尾", "Finishing")
        case .listening: return level > 0.015 ? L("正在转录", "Transcribing") : L("等待声音", "Waiting for audio")
        }
    }
    var clock: String { Self.time(duration) }
    static func time(_ seconds: Double) -> String {
        let value = max(0, Int(seconds))
        return value >= 3600 ? String(format: "%d:%02d:%02d", value / 3600, value / 60 % 60, value % 60)
                             : String(format: "%02d:%02d", value / 60, value % 60)
    }

    init(preferences: Preferences) {
        self.preferences = preferences
        if isDemo { return }
        do {
            let directory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                        appropriateFor: nil, create: true)
                .appendingPathComponent("Transcriber", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                   attributes: [.posixPermissions: 0o700])
            persistenceURL = directory.appendingPathComponent("sessions.json")
            if let persistenceURL, FileManager.default.fileExists(atPath: persistenceURL.path) {
                history = try JSONDecoder().decode([SessionRecord].self, from: Data(contentsOf: persistenceURL))
            }
        } catch { notice = L("历史记录暂时无法读取或保存，仍可转录和导出。", "History is unavailable. You can still transcribe and export.") }
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor in
                guard let self, self.phase == .listening else { return }
                self.restartCapture()
            }
        }
        deviceListener = listener
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, listener)
        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification,
                object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isActive else { return }
                await self.stop()
                self.notice = L("Mac 已进入休眠，转录已保存。唤醒后可重新开始。", "Mac went to sleep. Transcript saved; restart after waking.")
            }
        }
    }

    /// Deterministic documentation preview: no capture, network, credentials or history writes.
    func loadDemo() {
        guard isDemo else { return }
        lines = [
            TranscriptLine(id: "demo-1", seconds: 0, text: L("今天我们来讨论一个简单的想法：让声音成为看得见的文字。", "Today, let’s explore a simple idea: making spoken words visible."), isFinal: true),
            TranscriptLine(id: "demo-2", seconds: 8, text: L("无论是在线会议、课程视频，还是喜欢的播客，字幕都能陪你一起看。", "From a team meeting to a lecture or a favorite podcast, captions help you follow along."), isFinal: true),
            TranscriptLine(id: "demo-3", seconds: 17, text: L("即使 Mac 已经静音，也可以继续转录系统正在播放的声音。", "Even with your Mac muted, transcription can continue from the audio your apps are playing."), isFinal: true),
            TranscriptLine(id: "demo-4", seconds: 27, text: L("把字幕放在顺手的位置，调整透明度，专注在眼前的内容。", "Move captions where you need them, adjust the transparency, and stay focused."), isFinal: true)
        ]
        duration = 42
    }

    func toggle() {
        if isActive { Task { await stop() } } else { start() }
    }
    func start() {
        guard !isActive else { return }
        if isDemo { notice = L("演示模式不采集音频。请正常重启应用以开始转录。", "Demo mode does not capture audio. Relaunch normally to transcribe."); return }
        guard !preferences.key.isEmpty else { notice = L("先在设置中填写豆包语音 API Key。", "Add your Doubao speech API key in Settings first."); openSettings?(); return }
        saveSession()
        buffer = TranscriptBuffer(); lines = []; duration = 0; notice = nil
        sessionID = UUID(); started = Date()
        wantsRecording = true; token = UUID(); phase = .connecting
        if let directory = diagnosticsDirectory {
            let pcm = directory.appendingPathComponent("captured.pcm")
            let events = directory.appendingPathComponent("events.jsonl")
            FileManager.default.createFile(atPath: pcm.path, contents: nil)
            FileManager.default.createFile(atPath: events.path, contents: nil)
            diagnosticAudio = try? FileHandle(forWritingTo: pcm)
            diagnosticEvents = try? FileHandle(forWritingTo: events)
        }
        if preferences.showOnStart { revealOverlay?() }
        let current = token
        ticker = Task { [weak self] in
            var ticks = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, self.wantsRecording else { return }
                self.duration = Date().timeIntervalSince(self.started)
                ticks += 1
                if ticks % 10 == 0 { self.saveSession() }
            }
        }
        let coordinator = SpeechCoordinator(key: preferences.key, resource: preferences.resource)
        self.coordinator = coordinator
        coordinator.onBegin = { [weak self] seconds in self?.buffer.beginConnection(at: seconds) }
        coordinator.onEvent = { [weak self] event in
            guard let self, self.token == current else { return }
            if let handle = self.diagnosticEvents {
                let value: [String: Any] = ["text": event.text, "final": event.final, "elapsed": self.duration,
                    "utterances": event.utterances.map { ["text": $0.text, "start": $0.start, "end": $0.end, "definite": $0.definite] }]
                if var data = try? JSONSerialization.data(withJSONObject: value) {
                    data.append(10); try? handle.write(contentsOf: data)
                }
            }
            self.buffer.apply(event); self.lines = self.buffer.lines
        }
        coordinator.onConnecting = { [weak self] connecting in
            guard let self, self.token == current, self.phase != .stopping else { return }
            self.phase = connecting ? .connecting : .listening
        }
        coordinator.onNotice = { [weak self] message in self?.notice = message }
        coordinator.onFatal = { [weak self] message in
            guard let self else { return }
            Task { await self.stop(); self.notice = message }
        }
        startCapture(current)
    }

    private func startCapture(_ current: UUID) {
        let diagnostic = diagnosticAudio
        let started = self.started
        let capture = AudioCapture(onPCM: { [weak self] data in
            try? diagnostic?.write(contentsOf: data)
            let seconds = max(0, Date().timeIntervalSince(started) - Double(data.count) / 32000)
            DispatchQueue.main.async {
                guard let self, self.token == current else { return }
                self.coordinator?.append(data, at: seconds)
            }
        }, onLevel: { [weak self] value in
            guard let self, self.token == current else { return }
            self.level = value
        }, onError: { [weak self] message in
            guard let self, self.token == current else { return }
            Task { await self.stop(); self.notice = message }
        })
        self.capture = capture
        do { try capture.start(); phase = .listening }
        catch {
            self.capture = nil; wantsRecording = false; ticker?.cancel(); phase = .idle
            notice = error.localizedDescription
        }
    }

    private func restartCapture() {
        guard wantsRecording, phase != .stopping else { return }
        capture?.stop(); capture = nil
        notice = L("输出设备已切换，已重新建立采集。", "Output device changed. Audio capture restarted.")
        startCapture(token)
    }

    func stop() async {
        if phase == .stopping {
            while phase == .stopping { try? await Task.sleep(for: .milliseconds(100)) }
            return
        }
        guard isActive else { return }
        phase = .stopping; wantsRecording = false; ticker?.cancel()
        capture?.stop(); capture = nil
        // The audio queue is now drained. This main-queue barrier delivers its final
        // partial PCM block before the network coordinator closes the session.
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { continuation.resume() }
        }
        if let coordinator, !(await coordinator.finish()), notice == nil {
            notice = L("转录已停止，末尾文字可能尚未完成校正。", "Transcription stopped. The last words may not be fully corrected.")
        }
        coordinator = nil; token = UUID(); phase = .idle; level = 0; saveSession()
        try? diagnosticAudio?.close(); diagnosticAudio = nil
        try? diagnosticEvents?.close(); diagnosticEvents = nil
    }

    func saveSession() {
        guard !isDemo, !lines.isEmpty, diagnosticsDirectory == nil else { return }
        let record = SessionRecord(id: sessionID, date: started, duration: duration, lines: lines)
        if let i = history.firstIndex(where: { $0.id == sessionID }) { history[i] = record }
        else { history.insert(record, at: 0) }
        history = Array(history.prefix(50))
        persistHistory()
    }
    private func persistHistory() {
        guard let persistenceURL else { return }
        do {
            try JSONEncoder().encode(history).write(to: persistenceURL, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: persistenceURL.path)
        } catch { notice = L("历史记录保存失败，请使用导出保留本次转录。", "Could not save history. Export this transcript to keep it.") }
    }
    func load(_ record: SessionRecord) {
        guard !isActive else { return }
        saveSession(); sessionID = record.id; started = record.date
        lines = record.lines; duration = record.duration; notice = nil
    }
    func delete(_ record: SessionRecord) {
        history.removeAll { $0.id == record.id }
        if record.id == sessionID, !isActive { lines = []; buffer = TranscriptBuffer(); duration = 0 }
        persistHistory()
    }
    func copyText() {
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
        toast = L("已复制转录内容", "Transcript copied")
        Task { try? await Task.sleep(for: .seconds(2)); toast = nil }
    }
    func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = L("转录-\(started.formatted(.iso8601.year().month().day())).txt", "Transcript-\(started.formatted(.iso8601.year().month().day())).txt")
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url, let self else { return }
            do { try self.text.write(to: url, atomically: true, encoding: .utf8) }
            catch { self.notice = L("导出失败：\(error.localizedDescription)", "Export failed: \(error.localizedDescription)") }
        }
    }
}
