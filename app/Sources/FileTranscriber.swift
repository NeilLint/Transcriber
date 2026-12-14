import Foundation

/// Doubao file recognition. Upload directly to the provider only on explicit
/// request. Each part is a complete WAV, independent of the live WebSocket.
struct FileTranscriber {
    private let key: String
    private let session: URLSession
    private let partSize: Int

    init(key: String, session: URLSession = URLSession(configuration: .ephemeral), partSeconds: Int = 300) {
        self.key = key
        self.session = session
        self.partSize = partSeconds * Recording.bytesPerSecond
    }

    func transcribe(_ url: URL, progress: @MainActor (Double) -> Void) async throws -> [TranscriptLine] {
        let invalid = TranscriberError(message: L("录音缺失或无法读取，请检查本地文件。", "Recording missing or unreadable. Check the local file."))
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw invalid }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { throw invalid }
        let size = Int(info.st_size) - Recording.headerSize
        guard size > 0, size <= Int(UInt32.max) - 36, size.isMultiple(of: 2),
              try file.read(upToCount: Recording.headerSize) == Recording.header(bytes: size) else { throw invalid }

        var lines: [TranscriptLine] = []
        var offset = 0
        while offset < size {
            try Task.checkCancellation()
            let length = min(size - offset, partSize)
            try file.seek(toOffset: UInt64(Recording.headerSize + offset))
            guard var pcm = try file.read(upToCount: length), pcm.count == length else { throw invalid }
            if offset + length < size {
                pcm = pcm.prefix(Self.cutPoint(in: pcm))
            }
            if pcm.contains(where: { $0 != 0 }) {
                let part = try await recognize(pcm, offset: offset)
                lines.append(contentsOf: part)
            }
            offset += pcm.count
            try Task.checkCancellation()
            await progress(Double(offset) / Double(size))
        }
        guard !lines.isEmpty else {
            throw TranscriberError(message: L("没有识别到语音，已保留原稿。", "No speech detected. Your transcript is unchanged."))
        }
        return lines
    }

    // Look for a quiet 200 ms window in the last 15 seconds, so a boundary
    // normally falls inside a pause. Keep both sides of the cut exactly once.
    static func cutPoint(in pcm: Data) -> Int {
        let window = Recording.bytesPerSecond / 5
        let lower = max(pcm.count / 2, pcm.count - 15 * Recording.bytesPerSecond)
        return pcm.withUnsafeBytes { bytes in
            let samples = bytes.bindMemory(to: Int16.self)
            var best = pcm.count
            var lowest = Int64.max
            for end in stride(from: pcm.count, through: lower + window, by: -window) {
                var energy: Int64 = 0
                for sample in samples[(end - window) / 2 ..< end / 2] {
                    energy += Int64(sample) * Int64(sample)
                }
                if energy < lowest {
                    best = end - window / 2
                    lowest = energy
                    if energy == 0 { break }
                }
            }
            return best
        }
    }

    private func recognize(_ pcm: Data, offset: Int) async throws -> [TranscriptLine] {
        var request = URLRequest(url: URL(string: "https://openspeech.bytedance.com/api/v3/auc/bigmodel/recognize/flash")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "X-Api-Key")
        request.setValue("volc.bigasr.auc_turbo", forHTTPHeaderField: "X-Api-Resource-Id")
        request.setValue(UUID().uuidString, forHTTPHeaderField: "X-Api-Request-Id")
        request.setValue("-1", forHTTPHeaderField: "X-Api-Sequence")
        let audio = Recording.header(bytes: pcm.count) + pcm
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "user": ["uid": "transcriber-macos"],
            "audio": ["format": "wav", "data": audio.base64EncodedString()],
            "request": ["model_name": "bigmodel", "show_utterances": true, "enable_itn": true, "enable_punc": true]
        ], options: .withoutEscapingSlashes)
        try Task.checkCancellation()
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        let code = http.value(forHTTPHeaderField: "X-Api-Status-Code").flatMap(Int.init)
        guard http.statusCode == 200 && code == 20000000 else {
            let status = code ?? http.statusCode
            throw TranscriberError(message: L("文件转写失败（\(status)）。请检查 API Key、录音文件识别极速版权限和额度。",
                                               "File transcription failed (\(status)). Check your API key, Doubao Flash access and quota."))
        }
        let payload = try JSONDecoder().decode(Response.self, from: data)
        let start = Double(offset) / Double(Recording.bytesPerSecond)
        let duration = Double(pcm.count) / Double(Recording.bytesPerSecond)
        let result = payload.result
        var lines: [TranscriptLine] = []
        for item in result.utterances ?? [] where !item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let seconds = min(duration, max(0, Double(item.start_time ?? 0) / 1000))
            lines.append(TranscriptLine(id: "file-\(offset)-\(lines.count)", seconds: start + seconds, text: item.text, isFinal: true))
        }
        if lines.isEmpty, let text = result.text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append(TranscriptLine(id: "file-\(offset)", seconds: start, text: text, isFinal: true))
        }
        return lines
    }

    private struct Response: Decodable {
        struct Result: Decodable {
            struct Utterance: Decodable {
                var text: String
                var start_time: Int?
            }
            var text: String?
            var utterances: [Utterance]?
        }
        var result: Result
    }
}
