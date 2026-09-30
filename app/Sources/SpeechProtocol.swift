import Foundation
import zlib

struct TranscriberError: LocalizedError {
    let message: String
    var retryable = false
    var errorDescription: String? { message }
}

enum Gzip {
    static func transform(_ input: Data, compress: Bool) throws -> Data {
        var stream = z_stream()
        let initialized = compress
            ? deflateInit2_(&stream, Z_DEFAULT_COMPRESSION, Z_DEFLATED, 31, 8, Z_DEFAULT_STRATEGY,
                            ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
            : inflateInit2_(&stream, 47, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard initialized == Z_OK else { throw TranscriberError(message: L("音频压缩初始化失败", "Failed to initialize audio compression")) }
        defer { if compress { deflateEnd(&stream) } else { inflateEnd(&stream) } }
        return try input.withUnsafeBytes { bytes in
            stream.next_in = UnsafeMutablePointer(mutating: bytes.bindMemory(to: Bytef.self).baseAddress)
            stream.avail_in = uInt(input.count)
            var output = Data()
            var chunk = [UInt8](repeating: 0, count: 16384)
            while true {
                let status = chunk.withUnsafeMutableBytes { buffer -> Int32 in
                    stream.next_out = buffer.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(buffer.count)
                    return compress ? deflate(&stream, Z_FINISH) : inflate(&stream, Z_NO_FLUSH)
                }
                output.append(contentsOf: chunk.prefix(chunk.count - Int(stream.avail_out)))
                if status == Z_STREAM_END { return output }
                guard status == Z_OK, output.count < 16 * 1024 * 1024 else {
                    throw TranscriberError(message: L("无法解析语音服务的数据", "Cannot decode speech service data"))
                }
            }
        }
    }
}

struct SpeechUtterance {
    var text: String
    var start: Int
    var end: Int
    var definite: Bool
}
struct SpeechEvent {
    var text: String
    var utterances: [SpeechUtterance]
    var final: Bool
}

enum SpeechProtocol {
    static func request(type: UInt8, sequence: Int32, payload: Data, final: Bool = false) throws -> Data {
        let compressed = try Gzip.transform(payload, compress: true)
        var data = Data([0x11, (type << 4) | (final ? 3 : 1), type == 1 ? 0x11 : 0x01, 0])
        var seq = (final ? -sequence : sequence).bigEndian
        var size = UInt32(compressed.count).bigEndian
        withUnsafeBytes(of: &seq) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: &size) { data.append(contentsOf: $0) }
        data.append(compressed)
        return data
    }

    static func parse(_ data: Data) throws -> SpeechEvent {
        let bytes = [UInt8](data)
        guard bytes.count >= 4, bytes[0] >> 4 == 1 else { throw invalid() }
        let type = bytes[1] >> 4, flags = bytes[1] & 15
        var offset = Int(bytes[0] & 15) * 4
        guard offset >= 4, offset <= bytes.count else { throw invalid() }
        func word() throws -> UInt32 {
            guard offset + 4 <= bytes.count else { throw invalid() }
            defer { offset += 4 }
            return bytes[offset..<offset + 4].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        }
        if flags & 1 != 0 { _ = try word() }
        if flags & 4 != 0 { _ = try word() }
        let code = type == 15 ? try word() : 0
        guard type == 9 || type == 15 else { throw invalid() }
        let length = Int(try word())
        guard length == bytes.count - offset else { throw invalid() }
        var body = Data(bytes[offset...])
        if bytes[2] & 15 == 1 { body = try Gzip.transform(body, compress: false) }
        else if bytes[2] & 15 != 0 { throw invalid() }
        let json = body.isEmpty ? [:] : (try JSONSerialization.jsonObject(with: body) as? [String: Any] ?? [:])
        if code != 0 {
            // Use actionable messages without exposing server/request details or credentials.
            throw TranscriberError(message: L("语音服务返回错误（\(code)）。请检查 API Key、服务额度与模型版本。", "Speech service error (\(code)). Check your API key, quota and model version."))
        }
        let result = (json["result"] as? [String: Any]) ?? (json["result"] as? [[String: Any]])?.first ?? [:]
        let utterances = (result["utterances"] as? [[String: Any]] ?? []).map {
            SpeechUtterance(text: $0["text"] as? String ?? "", start: $0["start_time"] as? Int ?? 0,
                            end: $0["end_time"] as? Int ?? 0, definite: $0["definite"] as? Bool ?? false)
        }
        return SpeechEvent(text: result["text"] as? String ?? "", utterances: utterances, final: flags & 2 != 0)
    }
    private static func invalid() -> TranscriberError { TranscriberError(message: L("语音服务返回的数据格式不正确", "Invalid speech service response format")) }
}

struct TranscriptLine: Identifiable, Codable, Equatable {
    let id: String
    var seconds: Double
    var text: String
    var isFinal: Bool
}

struct TranscriptBuffer {
    private(set) var lines: [TranscriptLine] = []
    private var epoch = UUID().uuidString
    private var offset = 0.0

    mutating func beginConnection(at seconds: Double) { epoch = UUID().uuidString; offset = seconds }
    mutating func apply(_ event: SpeechEvent) {
        guard !event.text.isEmpty || !event.utterances.isEmpty else { return }
        if event.utterances.isEmpty {
            let id = epoch + "-fallback"
            lines.removeAll { $0.id.hasPrefix(epoch) }
            lines.append(TranscriptLine(id: id, seconds: offset, text: event.text, isFinal: event.final))
            return
        }
        lines.removeAll { $0.id.hasPrefix(epoch) && (!$0.isFinal || $0.id.hasSuffix("fallback")) }
        for utterance in event.utterances where !utterance.text.isEmpty {
            let id = "\(epoch)-\(utterance.start)"
            let line = TranscriptLine(id: id, seconds: offset + Double(utterance.start) / 1000,
                                      text: utterance.text, isFinal: utterance.definite || event.final)
            if let index = lines.firstIndex(where: { $0.id == id }) { lines[index] = line }
            else { lines.append(line) }
        }
        lines.sort { $0.seconds < $1.seconds }
    }
}
