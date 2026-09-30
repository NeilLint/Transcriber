import Foundation

@main
enum ProtocolTests {
    static func main() throws {
        var assertions = 0
        func check(_ condition: @autoclosure () -> Bool, _ name: String) {
            assertions += 1
            guard condition() else { fatalError("FAIL: \(name)") }
        }
        for input in [Data(), Data("静音也能实时转录".utf8), Data((0..<50000).map { UInt8($0 % 256) })] {
            let compressed = try Gzip.transform(input, compress: true)
            let output = try Gzip.transform(compressed, compress: false)
            check(output == input, "gzip round trip")
        }
        let request = try SpeechProtocol.request(type: 2, sequence: 8, payload: Data([1, 2, 3]), final: true)
        check(request.prefix(4) == Data([0x11, 0x23, 0x01, 0]), "final audio header")
        check(Array(request[4..<8]) == [255, 255, 255, 248], "negative final sequence")
        func response(_ object: [String: Any], final: Bool = false) throws -> Data {
            let body = try Gzip.transform(JSONSerialization.data(withJSONObject: object), compress: true)
            var frame = Data([0x11, final ? 0x93 : 0x91, 0x11, 0, 0, 0, 0, 1])
            var length = UInt32(body.count).bigEndian
            withUnsafeBytes(of: &length) { frame.append(contentsOf: $0) }
            frame.append(body)
            return frame
        }
        let parsed = try SpeechProtocol.parse(response(["result": ["text": "你好", "utterances": [
            ["text": "你好", "start_time": 100, "end_time": 600, "definite": true]]]], final: true))
        check(parsed.text == "你好" && parsed.final && parsed.utterances.first?.definite == true, "parse actual result shape")
        let arrayParsed = try SpeechProtocol.parse(response(["result": [["text": "列表结果"]]]))
        check(arrayParsed.text == "列表结果", "support list result")
        for broken in [Data(), Data([0x11]), Data([0x11, 0x91, 0x11, 0]), request] {
            do { _ = try SpeechProtocol.parse(broken); fatalError("accepted malformed packet") }
            catch { assertions += 1 }
        }
        var buffer = TranscriptBuffer()
        func event(_ items: [(String, Int, Bool)]) -> SpeechEvent {
            SpeechEvent(text: items.map(\.0).joined(), utterances: items.map {
                SpeechUtterance(text: $0.0, start: $0.1, end: $0.1 + 100, definite: $0.2)
            }, final: false)
        }
        buffer.beginConnection(at: 0)
        buffer.apply(event([("这是1", 0, false)]))
        buffer.apply(event([("这是一段。", 0, true), ("系统", 1000, false)]))
        buffer.apply(event([("这是一段。", 0, true), ("系统音频。", 1000, true)]))
        check(buffer.lines.count == 2, "partial updates do not duplicate")
        check(buffer.lines.map(\.text).joined() == "这是一段。系统音频。", "correct final replacement")
        buffer.apply(event([("下一句话。", 2500, true)]))
        check(buffer.lines.count == 3, "preserve committed segments omitted from later responses")
        buffer.beginConnection(at: 10)
        buffer.apply(event([("重连后的内容。", 0, true)]))
        check(buffer.lines.count == 4 && buffer.lines.last?.seconds == 10, "reconnection starts a new timeline")
        // Replay real server responses from the verified Python prototype when supplied.
        if CommandLine.arguments.count > 1 {
            let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
            let saved = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            var replay = TranscriptBuffer()
            for entry in saved["events"] as! [[String: Any]] {
                let decoded = try SpeechProtocol.parse(response(entry["payload"] as! [String: Any], final: entry["last"] as! Bool))
                replay.apply(decoded)
            }
            let clean: (String) -> String = { $0.filter { !$0.isWhitespace && !$0.isPunctuation } }
            check(clean(replay.lines.map(\.text).joined()) == clean(saved["text"] as! String), "real ASR events replay without omissions or duplication")
        }
        print("PASS: \(assertions) protocol / transcript checks")
    }
}
