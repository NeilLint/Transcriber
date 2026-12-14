import Foundation

// Link the model against synthetic capture and live results. No access to the
// user's Keychain, system audio, network or Application Support in these tests.
@MainActor final class Preferences {
    let key = "fixture"
    let resource = "fixture"
    let showOnStart = false
}

@MainActor final class AudioCapture {
    static var pcm = Data(repeating: 12, count: 32_240)
    let send: (Data) -> Void
    init(onPCM: @escaping (Data) -> Void, onLevel: @escaping (Double) -> Void, onError: @escaping (String) -> Void) {
        send = onPCM
    }
    func start() throws {
        var index = 0
        while index + 6400 <= Self.pcm.count {
            send(Self.pcm.subdata(in: index..<index + 6400))
            index += 6400
        }
    }
    func stop() {
        let tail = Self.pcm.count % 6400
        if tail > 0 { send(Data(Self.pcm.suffix(tail))) }
    }
}

@MainActor final class SpeechClient {
    var onEvent: ((SpeechEvent) -> Void)?
    var onFailure: ((String) -> Void)?
    func connect(key: String, resource: String) async throws {}
    func append(_ data: Data) {}
    func cancel() {}
    func finish() async -> Bool {
        onEvent?(SpeechEvent(text: "Live transcript", utterances: [], final: true))
        return true
    }
}
