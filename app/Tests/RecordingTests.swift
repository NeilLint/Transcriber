import AVFoundation
import Foundation

private final class FileService: URLProtocol {
    static var mode = "success"
    static var sizes: [Int] = []
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        precondition(request.url?.path == "/api/v3/auc/bigmodel/recognize/flash")
        precondition(request.value(forHTTPHeaderField: "X-Api-Resource-Id") == "volc.bigasr.auc_turbo")
        precondition(request.value(forHTTPHeaderField: "X-Api-Key") == "fixture")
        precondition(request.value(forHTTPHeaderField: "X-Api-Sequence") == "-1")
        let stream = request.httpBodyStream ?? InputStream(data: request.httpBody!)
        stream.open()
        defer { stream.close() }
        let payload = try! JSONSerialization.jsonObject(with: stream) as! [String: Any]
        let audio = payload["audio"] as! [String: String]
        let wav = Data(base64Encoded: audio["data"]!)!
        let bytes = wav.count - Recording.headerSize
        precondition(wav.prefix(44) == Recording.header(bytes: bytes))
        Self.sizes.append(bytes)
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil,
            headerFields: ["X-Api-Status-Code": Self.mode == "denied" ? "45000001" : "20000000"])!
        let json: String
        switch Self.mode {
        case "empty": json = #"{"result":{"text":""}}"#
        case "text": json = #"{"result":{"text":"Text only"}}"#
        case "invalid": json = "invalid"
        default: json = #"{"result":{"utterances":[{"text":"File transcript","start_time":100}]}}"#
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main enum RecordingTests {
    @MainActor static func main() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FileService.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        var count = 0
        func check(_ success: Bool, _ name: String) {
            precondition(success, name)
            count += 1
        }
        @MainActor func waitForResult(_ model: TranscriberModel) async throws {
            for _ in 0..<200 where model.isTranscribingFile { try await Task.sleep(for: .milliseconds(10)) }
            precondition(!model.isTranscribingFile)
        }

        let store = try SessionHistory(directory: directory)
        let index = directory.appendingPathComponent("sessions.json")
        let legacy = #"[{"id":"742CBD0F-FA12-49AC-A982-69028AB51758","date":1,"duration":4,"lines":[{"id":"old","text":"Legacy","seconds":1,"isFinal":true}]}]"#
        try Data(legacy.utf8).write(to: index)
        let model = TranscriberModel(preferences: Preferences(), storageDirectory: directory)
        model.load(model.history[0])
        check(model.text == "Legacy" && model.recordingURL == nil, "legacy sessions remain readable")
        model.retranscribe(session: session)
        check(!model.busy, "no upload for legacy sessions")

        model.start()
        await model.stop()
        let url = model.recordingURL!
        let bytes = try Data(contentsOf: url)
        check(bytes.dropFirst(44) == AudioCapture.pcm, "saved PCM includes the last partial block")
        check(abs(model.duration - 1.0075) < 0.0001, "duration includes the last partial block")
        let playable = try AVAudioFile(forReading: url)
        check(playable.length == AudioCapture.pcm.count / 2 && playable.fileFormat.sampleRate == 16000, "native WAV playback format")
        let attr = try FileManager.default.attributesOfItem(atPath: url.path)
        check(attr[.posixPermissions] as? Int == 0o600, "private recording")
        check(model.text == "Live transcript" && model.history.count == 2, "new session saved alongside old text")
        model.retranscribe(session: session)
        model.start()
        check(!model.isActive && model.isTranscribingFile, "prevent mixed session updates during upload")
        try await waitForResult(model)
        check(model.text == "File transcript" && model.lines.first?.seconds == 0.1, "use file result with timestamps")
        model.showingFile = false
        check(model.text == "Live transcript", "original retained")
        let restored = TranscriberModel(preferences: Preferences(), storageDirectory: directory)
        restored.load(restored.history[0])
        check(restored.recordingURL == url && restored.text == "File transcript" && restored.liveLines == model.liveLines, "restore recording and both versions")
        for mode in ["denied", "empty", "invalid"] {
            FileService.mode = mode
            restored.retranscribe(session: session)
            try await waitForResult(restored)
            check(restored.notice != nil && restored.text == "File transcript", "preserve on " + mode)
        }
        restored.retranscribe(session: session)
        restored.cancelRetranscription()
        try await waitForResult(restored)
        check(restored.text == "File transcript" && restored.notice == nil, "cancel preserves previous result")
        FileService.mode = "text"
        restored.retranscribe(session: session)
        try await waitForResult(restored)
        check(restored.text == "Text only" && restored.liveLines == model.liveLines, "text without utterances")

        let writer = try RecordingWriter(directory: directory, id: UUID())
        var longPCM = Data(repeating: 5, count: 80_000)
        longPCM[20_000..<28_000] = Data(repeating: 0, count: 8000)
        try writer.append(longPCM)
        _ = try writer.finish()
        FileService.sizes = []
        FileService.mode = "success"
        let client = FileTranscriber(key: "fixture", session: session, partSeconds: 1)
        let lines = try await client.transcribe(writer.url) { _ in }
        check(lines.count == 3 && FileService.sizes.reduce(0,+) == longPCM.count, "split long recordings without losing samples")
        check(FileService.sizes[0] < 32_000 && lines[1].seconds == Double(FileService.sizes[0])/32000 + 0.1, "file timestamps use actual split point")
        let empty = try RecordingWriter(directory: directory, id: UUID())
        check(try empty.finish() == 0 && !FileManager.default.fileExists(atPath: empty.url.path), "no empty files")
        try FileManager.default.removeItem(at: url)
        restored.load(restored.history[0])
        check(restored.recordingURL == nil && restored.text == "Text only" && restored.notice != nil, "missing file preserves text")
        restored.delete(restored.history[0])
        check(try store.read().count == 1 && restored.lines.isEmpty, "deleting clears current transcript")
        AudioCapture.pcm = Data(repeating: 0, count: 5_000)
        restored.start()
        await restored.stop()
        check(restored.lines.isEmpty && restored.recordingURL != nil && restored.history.count == 2, "recording kept without live text")
        let original = Data("bad history".utf8)
        try original.write(to: index)
        let damaged = TranscriberModel(preferences: Preferences(), storageDirectory: directory)
        damaged.start()
        await damaged.stop()
        check(try Data(contentsOf: index) == original, "never overwrite unreadable history")
        print("PASS: \(count) recording / file transcription checks")
        try await testNamedSessions(in: directory.appendingPathComponent("named"), session: session)
    }

    @MainActor private static func testNamedSessions(in directory: URL, session: URLSession) async throws {
        var count = 0
        func check(_ success: Bool, _ name: String) {
            precondition(success, name)
            count += 1
        }
        let store = try SessionHistory(directory: directory)
        let legacy = SessionRecord(id: UUID(), date: Date(), duration: 5, lines: [
            TranscriptLine(id: "old", seconds: 0, text: "Original text", isFinal: true)
        ])
        try store.write([legacy])
        let model = TranscriberModel(preferences: Preferences(), storageDirectory: directory)
        model.load(legacy)
        try model.rename(legacy.id, to: "  旧版文字  ")
        check(model.sessionName == "旧版文字" && model.exportFilename == "旧版文字.txt", "trim and name text-only session")
        check(model.text == "Original text" && model.recordingURL == nil, "no fabricated legacy audio")
        AudioCapture.pcm = Data(repeating: 12, count: 32_240)
        model.start()
        await model.stop()
        let first = model.history[0]
        let original = model.recordingURL!
        let samples = try Data(contentsOf: original)
        check(!first.isNamed && model.sessionName == nil, "new session never inherits a name")
        for invalid in ["   ", "../outside", "a:b", "unsafe\nname", String(repeating: "长", count: 100)] {
            do { try model.rename(first.id, to: invalid); preconditionFailure("invalid name accepted") }
            catch is TranscriberError { check(model.recordingURL == original, "invalid name leaves original in place") }
        }
        try model.rename(first.id, to: "会议初稿")
        let initialURL = model.recordingURL!
        check(initialURL.lastPathComponent == "会议初稿.wav" && !FileManager.default.fileExists(atPath: original.path), "WAV renamed on disk")
        check(try Data(contentsOf: initialURL) == samples, "rename preserves original audio bytes")
        try model.rename(first.id, to: "例会")
        let url = model.recordingURL!
        check(url.lastPathComponent == "例会.wav" && model.exportFilename == "例会.txt", "second rename updates the current session")
        FileService.mode = "success"
        model.retranscribe(session: session)
        for _ in 0..<200 where model.isTranscribingFile { try await Task.sleep(for: .milliseconds(10)) }
        check(model.text == "File transcript" && model.exportFilename.hasPrefix("例会-"), "new file result keeps the name")
        let fileExport = model.exportFilename
        model.showingFile = false
        check(model.text == "Live transcript" && model.exportFilename != fileExport, "each transcript has a separate suggested filename")
        model.start()
        await model.stop()
        let second = model.history[0]
        try model.rename(second.id, to: "例会")
        let secondURL = model.recordingURL!
        check(url != secondURL && url.lastPathComponent == secondURL.lastPathComponent, "same names do not collide")

        // A fresh session displaces the oldest unnamed entry, even with older
        // named recordings and a named text-only session at the end of history.
        let recent = (0..<50).map { _ in SessionRecord(id: UUID(), date: Date(), duration: 5, lines: legacy.lines) }
        try store.write(recent + model.history)
        let restored = TranscriberModel(preferences: Preferences(), storageDirectory: directory)
        restored.start()
        await restored.stop()
        let saved = try store.read()
        check(saved.count == 53 && saved.filter(\.isNamed).count == 3, "named sessions are exempt from the 50-session cap")
        check(!saved.contains { $0.id == recent.last!.id } && saved[1].id == recent[0].id, "only the oldest unnamed record expires")
        check(saved.last?.title == "旧版文字" && saved.last?.lines == legacy.lines, "legacy text survives pruning")
        restored.load(first)
        check(restored.sessionName == "例会" && restored.recordingURL == url, "selecting by id loads the latest name and file")
        check(try Data(contentsOf: url) == samples && Data(contentsOf: secondURL) == samples, "both named recordings survive pruning")
        check(restored.text == "File transcript" && restored.liveLines == first.lines, "both named transcript versions survive pruning")
        let index = directory.appendingPathComponent("sessions.json")
        try FileManager.default.moveItem(at: index, to: directory.appendingPathComponent("saved.json"))
        try FileManager.default.createDirectory(at: index, withIntermediateDirectories: false)
        do { try restored.rename(first.id, to: "失败"); preconditionFailure("unwritable index accepted") }
        catch {
            check(try Data(contentsOf: url) == samples && restored.sessionName == "例会", "failed index write rolls the WAV name back")
        }
        print("PASS: \(count) named history / retention checks")
    }
}
