import AppKit
import AVFoundation
import CoreAudio

struct ProbeError: Error, CustomStringConvertible {
    let description: String
}
func check(_ status: OSStatus, _ operation: String) throws {
    if status != noErr { throw ProbeError(description: "\(operation): OSStatus \(status)") }
}
func saveJSON(_ value: [String: Any], to path: String) {
    if let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys]) {
        try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
    }
}

// Minimal verification helper. No microphone input, no audio playback, no networking.
// The bounded queue keeps conversion and disk writes out of the audio callback.
final class Capture {
    var tap: AudioObjectID = 0
    var device: AudioObjectID = 0
    var ioProc: AudioDeviceIOProcID?
    let queue = DispatchQueue(label: "transcriber.convert")
    let slots = DispatchSemaphore(value: 32)
    var converter: AVAudioConverter!
    var inputFormat: AVAudioFormat!
    let outputFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000,
                                    channels: 1, interleaved: true)!
    var handle: FileHandle?
    var frames = 0
    var sumSquares = 0.0
    var peak = 0.0
    var nonzero = 0
    var dropped = 0 // only written on the serialized Core Audio callback
    var failure: String?
    let path: String

    init(path: String) { self.path = path }

    func start() throws {
        FileManager.default.createFile(atPath: path, contents: nil)
        handle = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.name = "Transcriber Verification"
        description.isPrivate = true
        description.muteBehavior = .unmuted // Verify the real system volume/mute controls.
        try check(AudioHardwareCreateProcessTap(description, &tap), "Create process tap")
        var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat,
                mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        try check(AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format), "Read tap format")
        guard let input = AVAudioFormat(streamDescription: &format),
              let conversion = AVAudioConverter(from: input, to: outputFormat) else {
            throw ProbeError(description: "Unsupported tap format")
        }
        inputFormat = input
        converter = conversion
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Transcriber Private Capture",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: false,
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapUIDKey: description.uuid.uuidString,
                kAudioSubTapDriftCompensationKey: true
            ]]
        ]
        try check(AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &device), "Create aggregate")
        try check(AudioDeviceCreateIOProcIDWithBlock(&ioProc, device, nil) { [self] _, input, _, _, _ in
            guard slots.wait(timeout: .now()) == .success else { dropped += 1; return }
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            guard let first = buffers.first, first.mDataByteSize > 0 else { slots.signal(); return }
            let count = first.mDataByteSize / inputFormat.streamDescription.pointee.mBytesPerFrame
            guard let copy = AVAudioPCMBuffer(pcmFormat: inputFormat, frameCapacity: count) else {
                slots.signal(); return
            }
            copy.frameLength = count
            let dest = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
            guard dest.count == buffers.count else { slots.signal(); return }
            for i in buffers.indices {
                if let source = buffers[i].mData, let target = dest[i].mData {
                    memcpy(target, source, Int(buffers[i].mDataByteSize))
                }
            }
            queue.async { [self] in
                defer { slots.signal() }
                convert(copy)
            }
        }, "Create IO callback")
        try check(AudioDeviceStart(device, ioProc), "Start capture (check System Audio Recording permission)")
        saveJSON(["state": "ready", "input_rate": input.sampleRate,
                  "input_channels": input.channelCount, "output_rate": 16000,
                  "pid": ProcessInfo.processInfo.processIdentifier], to: path + ".ready.json")
    }

    func convert(_ buffer: AVAudioPCMBuffer) {
        guard failure == nil else { return }
        let capacity = AVAudioFrameCount(ceil(Double(buffer.frameLength) * 16000 / inputFormat.sampleRate)) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return }
        var supplied = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, inputStatus in
            if supplied { inputStatus.pointee = .noDataNow; return nil }
            supplied = true
            inputStatus.pointee = .haveData
            return buffer
        }
        if status == .error { failure = error?.localizedDescription ?? "Conversion failed"; return }
        guard output.frameLength > 0, let samples = output.int16ChannelData?[0] else { return }
        for i in 0..<Int(output.frameLength) {
            let value = Double(samples[i]) / 32768.0
            sumSquares += value * value
            peak = max(peak, abs(value))
            if samples[i] != 0 { nonzero += 1 }
        }
        frames += Int(output.frameLength)
        do { try handle?.write(contentsOf: Data(bytes: samples, count: Int(output.frameLength) * 2)) }
        catch { failure = error.localizedDescription }
    }

    func stop(error: String? = nil) {
        if device != 0, let proc = ioProc {
            AudioDeviceStop(device, proc)
            AudioDeviceDestroyIOProcID(device, proc)
            ioProc = nil
        }
        queue.sync {
            try? handle?.close()
            handle = nil
        }
        if device != 0 { AudioHardwareDestroyAggregateDevice(device); device = 0 }
        if tap != 0 { AudioHardwareDestroyProcessTap(tap); tap = 0 }
        saveJSON(["state": (error ?? failure) == nil ? "complete" : "failed",
                  "error": (error ?? failure) as Any? ?? NSNull(),
                  "frames": frames, "duration_seconds": Double(frames) / 16000,
                  "rms": frames > 0 ? sqrt(sumSquares / Double(frames)) : 0,
                  "peak": peak, "nonzero_samples": nonzero, "dropped_buffers": dropped],
                 to: path + ".done.json")
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    var capture: Capture?
    var timer: Timer?
    var signalSources: [DispatchSourceSignal] = []
    var stopped = false
    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        func option(_ name: String) -> String? {
            guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        guard let path = option("--output") else { NSApp.terminate(nil); return }
        let seconds = Double(option("--seconds") ?? "20") ?? 20
        capture = Capture(path: path)
        for sig in [SIGINT, SIGTERM] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [weak self] in self?.finish() }
            source.resume()
            signalSources.append(source)
        }
        do {
            try capture?.start()
            timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in self?.finish() }
        } catch {
            capture?.stop(error: String(describing: error))
            stopped = true
            NSApp.terminate(nil)
        }
    }
    func finish() {
        guard !stopped else { return }
        stopped = true
        timer?.invalidate()
        capture?.stop()
        NSApp.terminate(nil)
    }
    func applicationWillTerminate(_ notification: Notification) {
        if !stopped { stopped = true; capture?.stop() }
    }
}
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
