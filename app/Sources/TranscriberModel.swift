import AppKit
import Combine
import CoreAudio
import UniformTypeIdentifiers

@MainActor
final class TranscriberModel: ObservableObject {
    enum Phase { case idle, connecting, listening, reconnecting, stopping }
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var liveLines: [TranscriptLine] = []
    @Published private(set) var fileLines: [TranscriptLine]?
    @Published var showingFile = false
    @Published private(set) var recordingURL: URL?
    @Published private(set) var fileProgress: Double?
    let player = RecordingPlayer()
    private var recording: RecordingWriter?
    private var capturedBytes = 0
    private var fileTask: Task<Void, Never>?
    private var store: SessionHistory?
    private var historyReadable = false
    var lines: [TranscriptLine] { showingFile ? fileLines ?? liveLines : liveLines }
    var isTranscribingFile: Bool { fileProgress != nil }
    var busy: Bool { isActive || isTranscribingFile }
    @Published private(set) var level = 0.0
    @Published private(set) var duration = 0.0
    @Published private(set) var history: [SessionRecord] = []
    var sessionName: String? {
        guard let name = history.first(where: { $0.id == sessionID })?.customName else { return nil }
        return try? SessionRecord.validatedName(name)
    }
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
    let isDemo = CommandLine.arguments.contains("--demo")
    var isActive: Bool { phase != .idle }
    var text: String { lines.map(\.text).joined(separator: "\n") }
    var captionText: String { lines.suffix(3).map(\.text).joined(separator: " ") }
    var status: String {
        if isDemo { return L("演示预览", "Demo preview") }
        if isTranscribingFile { return L("正在重新转写", "Re-transcribing") }
        switch phase {
        case .idle: return lines.isEmpty && recordingURL == nil ? L("准备就绪", "Ready") : L("转录已结束", "Finished")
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

    init(preferences: Preferences, storageDirectory: URL? = nil) {
        self.preferences = preferences
        if isDemo { return }
        do {
            let directory = try storageDirectory ?? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                appropriateFor: nil, create: true).appendingPathComponent("Transcriber", isDirectory: true)
            let store = try SessionHistory(directory: directory)
            self.store = store
            history = try store.read()
            historyReadable = true
        } catch { notice = Self.historyError }
        if storageDirectory != nil { return }
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor in
                guard let self, self.wantsRecording else { return }
                self.restartCapture()
            }
        }
        deviceListener = listener
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, listener)
        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification,
                object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.player.stop()
                guard self.isActive else { return }
                await self.stop()
                if self.notice == nil {
                    self.notice = L("Mac 已进入休眠，转录已停止。唤醒后可重新开始。", "Mac went to sleep. Restart transcription after waking.")
                }
            }
        }
    }

    /// Deterministic documentation preview: no capture, network, credentials or history writes.
    func loadDemo() {
        guard isDemo else { return }
        liveLines = [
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
        guard !busy else { return }
        if isDemo { notice = L("演示模式不采集音频。请正常重启应用以开始转录。", "Demo mode does not capture audio. Relaunch normally to transcribe."); return }
        guard !preferences.key.isEmpty else { notice = L("先在设置中填写豆包语音 API Key。", "Add your Doubao speech API key in Settings first."); openSettings?(); return }
        saveSession()
        player.stop()
        buffer = TranscriptBuffer(); liveLines = []; fileLines = nil; showingFile = false
        recordingURL = nil; duration = 0; capturedBytes = 0; notice = nil
        sessionID = UUID(); started = Date()
        wantsRecording = true; token = UUID(); phase = .connecting
        if let directory = diagnosticsDirectory {
            let pcm = directory.appendingPathComponent("captured.pcm")
            let events = directory.appendingPathComponent("events.jsonl")
            FileManager.default.createFile(atPath: pcm.path, contents: nil)
            FileManager.default.createFile(atPath: events.path, contents: nil)
            diagnosticAudio = try? FileHandle(forWritingTo: pcm)
            diagnosticEvents = try? FileHandle(forWritingTo: events)
        } else if let store {
            do { recording = try RecordingWriter(directory: store.directory, id: sessionID) }
            catch { notice = Self.recordingError }
        } else { notice = Self.recordingError }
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
        coordinator.onBegin = { [weak self] seconds in
            guard let self, self.token == current else { return }
            self.buffer.beginConnection(at: seconds)
        }
        coordinator.onEvent = { [weak self] event in
            guard let self, self.token == current else { return }
            if let handle = self.diagnosticEvents {
                let value: [String: Any] = ["text": event.text, "final": event.final, "elapsed": self.duration,
                    "utterances": event.utterances.map { ["text": $0.text, "start": $0.start, "end": $0.end, "definite": $0.definite] }]
                if var data = try? JSONSerialization.data(withJSONObject: value) {
                    data.append(10); try? handle.write(contentsOf: data)
                }
            }
            self.buffer.apply(event); self.liveLines = self.buffer.lines
        }
        coordinator.onConnecting = { [weak self] connecting in
            guard let self, self.token == current, self.phase != .stopping else { return }
            self.phase = connecting ? .connecting : .listening
        }
        coordinator.onNotice = { [weak self] message in
            guard let self, self.token == current else { return }
            self.notice = message
        }
        coordinator.onFatal = { [weak self] message in self?.endWithError(message, token: current) }
        startCapture(current)
    }

    private func startCapture(_ current: UUID) {
        let diagnostic = diagnosticAudio
        let writer = recording
        let capture = AudioCapture(onPCM: { [weak self] data in
            do { try writer?.append(data) }
            catch {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.token == current else { return }
                    self.notice = Self.recordingError
                }
            }
            try? diagnostic?.write(contentsOf: data)
            DispatchQueue.main.async {
                guard let self, self.token == current else { return }
                // Anchor live timestamps to the same samples as the playback slider.
                let seconds = Double(self.capturedBytes) / Double(Recording.bytesPerSecond)
                self.capturedBytes += data.count
                self.coordinator?.append(data, at: seconds)
            }
        }, onLevel: { [weak self] value in
            guard let self, self.token == current else { return }
            self.level = value
        }, onError: { [weak self] message in
            self?.endWithError(message, token: current)
        })
        self.capture = capture
        do { try capture.start(); phase = .listening }
        catch { endWithError(error.localizedDescription, token: current) }
    }

    private func endWithError(_ message: String, token current: UUID) {
        Task { [weak self] in
            guard let self, self.token == current else { return }
            self.notice = message
            await self.stop()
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
        duration = Date().timeIntervalSince(started)
        if let recording {
            do {
                let recorded = try recording.finish()
                if recorded > 0 { recordingURL = recording.url; duration = recorded }
                if recording.failed { notice = Self.recordingError }
            } catch { notice = Self.recordingError }
            self.recording = nil
        }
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

    private static var recordingError: String {
        L("录音未能完整保存，请检查磁盘空间与文件权限。", "Recording incomplete. Check disk space and file permissions.")
    }
    private static var historyError: String {
        L("历史记录不可用，请导出文字并在访达中保留录音。", "History unavailable. Export your text and keep a copy of the recording in Finder.")
    }

    func saveSession() {
        guard !isDemo, diagnosticsDirectory == nil,
              !liveLines.isEmpty || recordingURL != nil || fileLines != nil || recording != nil else { return }
        let index = history.firstIndex { $0.id == sessionID }
        let previous = index.map { history[$0] }
        let recorded = recording != nil || recordingURL != nil || previous?.hasRecording == true
        let record = SessionRecord(id: sessionID, date: started, duration: duration, lines: liveLines,
                                   hasRecording: recorded, fileLines: fileLines, customName: previous?.customName)
        var updated = history
        if let index { updated[index] = record }
        else { updated.insert(record, at: 0) }
        commit(SessionHistory.retained(updated))
    }

    @discardableResult
    private func commit(_ updated: [SessionRecord]) -> Bool {
        guard historyReadable, let store else { notice = Self.historyError; return false }
        do { try store.write(updated) }
        catch { notice = Self.historyError; return false }
        let retained = Set(updated.map(\.id))
        for old in history where !retained.contains(old.id) {
            do { try store.trashRecording(for: old) }
            catch { notice = L("录音未能移至废纸篓，请在访达中处理。", "Could not move the recording to Trash. Check the Recordings folder.") }
        }
        history = updated
        return true
    }

    func rename(_ id: UUID, to name: String) throws {
        guard !busy, historyReadable, let store, let index = history.firstIndex(where: { $0.id == id }) else {
            throw TranscriberError(message: L("这条记录暂时无法修改。", "This session cannot be edited right now."))
        }
        history = try store.rename(history, at: index, to: name)
        if id == sessionID { recordingURL = store.recording(for: history[index]) }
    }

    func load(_ selected: SessionRecord) {
        guard !busy, let record = history.first(where: { $0.id == selected.id }) else { return }
        player.stop()
        sessionID = record.id; started = record.date; duration = record.duration
        liveLines = record.lines; fileLines = record.fileLines; showingFile = fileLines != nil
        recordingURL = store?.recording(for: record)
        notice = record.hasRecording == true && recordingURL == nil
            ? L("本地录音已移走或删除。", "The local recording was moved or deleted.") : nil
    }

    func delete(_ record: SessionRecord) {
        guard !busy else { return }
        if record.id == sessionID { player.stop() }
        guard commit(history.filter { $0.id != record.id }) else { return }
        if record.id == sessionID {
            liveLines = []; fileLines = nil; showingFile = false; recordingURL = nil
            buffer = TranscriptBuffer(); duration = 0
        }
    }

    func togglePlayback() {
        guard let recordingURL, !isActive else { return }
        do { try player.toggle(url: recordingURL) }
        catch { notice = L("录音无法播放，请检查本地文件和输出设备。", "Cannot play this recording. Check the file and output device.") }
    }

    func play(from seconds: Double) {
        guard recordingURL != nil, !isActive else { return }
        player.seek(min(seconds, max(0, duration - 0.05)))
        if !player.isPlaying { togglePlayback() }
    }

    func retranscribe(session: URLSession = URLSession(configuration: .ephemeral)) {
        guard !busy, !isDemo, let recordingURL else { return }
        guard !preferences.key.isEmpty else { openSettings?(); return }
        let client = FileTranscriber(key: preferences.key, session: session)
        fileProgress = 0
        notice = nil
        fileTask = Task {
            defer { fileProgress = nil; fileTask = nil }
            do {
                let result = try await client.transcribe(recordingURL) { self.fileProgress = $0 }
                try Task.checkCancellation()
                fileLines = result
                showingFile = true
                saveSession()
            } catch {
                guard !Task.isCancelled else { return }
                notice = (error as? TranscriberError)?.message ??
                    L("重新转写失败，原稿和录音已保留。请检查网络后重试。", "Re-transcription failed. Your recording and transcript are unchanged. Check your connection and try again.")
            }
        }
    }

    func cancelRetranscription() { fileTask?.cancel() }

    func copyText() {
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
        toast = L("已复制转录内容", "Transcript copied")
        Task { try? await Task.sleep(for: .seconds(2)); toast = nil }
    }
    var exportFilename: String {
        if let sessionName {
            let suffix = fileLines == nil ? "" : (showingFile ? L("-录音稿", "-Recording") : L("-实时稿", "-Live"))
            return sessionName + suffix + ".txt"
        }
        let date = started.formatted(.iso8601.year().month().day())
        return L("转录-\(date).txt", "Transcript-\(date).txt")
    }

    func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = exportFilename
        let contents = text
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            do { try contents.write(to: url, atomically: true, encoding: .utf8) }
            catch { self?.notice = L("导出失败：\(error.localizedDescription)", "Export failed: \(error.localizedDescription)") }
        }
    }
}
