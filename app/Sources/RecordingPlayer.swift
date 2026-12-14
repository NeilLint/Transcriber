import AVFoundation
import Combine

@MainActor
final class RecordingPlayer: ObservableObject {
    @Published private(set) var isPlaying = false
    @Published private(set) var position = 0.0
    private var audio: AVAudioPlayer?
    private var timer: Task<Void, Never>?

    func toggle(url: URL) throws {
        if let audio, isPlaying {
            audio.pause()
            position = audio.currentTime
            isPlaying = false
            timer?.cancel()
            return
        }
        if audio == nil { audio = try AVAudioPlayer(contentsOf: url) }
        guard let audio else { return }
        audio.currentTime = position >= audio.duration ? 0 : position
        guard audio.play() else { throw CocoaError(.fileReadUnknown) }
        isPlaying = true
        timer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled, let self else { return }
                guard audio.isPlaying else { self.stop(); return }
                self.position = audio.currentTime
            }
        }
    }

    func seek(_ seconds: Double) {
        position = max(0, seconds)
        audio?.currentTime = position
    }

    func stop() {
        timer?.cancel()
        timer = nil
        audio?.stop()
        audio = nil
        isPlaying = false
        position = 0
    }
}
