import AVFoundation
import CoreAudio

final class AudioCapture {
    private var tap: AudioObjectID = 0
    private var device: AudioObjectID = 0
    private var io: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "transcriber.audio.convert", qos: .userInitiated)
    private let slots = DispatchSemaphore(value: 32)
    private var buffers: [AVAudioPCMBuffer] = []
    private var cursor = 0
    private var input: AVAudioFormat!
    private var converter: AVAudioConverter!
    private let output = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000,
                                       channels: 1, interleaved: true)!
    private var outputBuffer: AVAudioPCMBuffer!
    private var pending = Data()
    private var failed = false
    private var reportedOverflow = false
    private let onPCM: (Data) -> Void
    private let onLevel: (Double) -> Void
    private let onError: (String) -> Void

    init(onPCM: @escaping (Data) -> Void, onLevel: @escaping (Double) -> Void,
         onError: @escaping (String) -> Void) {
        self.onPCM = onPCM; self.onLevel = onLevel; self.onError = onError
    }

    func start() throws {
        do {
            let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
            description.name = "Transcriber System Audio"
            description.isPrivate = true
            description.muteBehavior = .unmuted
            try check(AudioHardwareCreateProcessTap(description, &tap), L("创建系统音频采集", "Create system audio capture"))
            var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat,
                mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var format = AudioStreamBasicDescription()
            var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
            try check(AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format), L("读取音频格式", "Read audio format"))
            guard let input = AVAudioFormat(streamDescription: &format),
                  let converter = AVAudioConverter(from: input, to: output) else {
                throw TranscriberError(message: L("当前音频设备的格式不受支持", "The current audio device format is not supported"))
            }
            self.input = input; self.converter = converter
            buffers = (0..<32).compactMap { _ in AVAudioPCMBuffer(pcmFormat: input, frameCapacity: 8192) }
            outputBuffer = AVAudioPCMBuffer(pcmFormat: output,
                frameCapacity: AVAudioFrameCount(ceil(8192 * 16000 / input.sampleRate)) + 128)
            guard buffers.count == 32, outputBuffer != nil else {
                throw TranscriberError(message: L("无法分配音频缓冲区", "Cannot allocate audio buffers"))
            }
            let composition: [String: Any] = [
                kAudioAggregateDeviceNameKey: "Transcriber Capture",
                kAudioAggregateDeviceUIDKey: UUID().uuidString,
                kAudioAggregateDeviceIsPrivateKey: true,
                kAudioAggregateDeviceTapAutoStartKey: false,
                kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString,
                                                 kAudioSubTapDriftCompensationKey: true]]
            ]
            try check(AudioHardwareCreateAggregateDevice(composition as CFDictionary, &device), L("创建采集设备", "Create capture device"))
            try check(AudioDeviceCreateIOProcIDWithBlock(&io, device, nil) { [self] _, list, _, _, _ in
                let source = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
                guard let first = source.first, first.mDataByteSize > 0 else { return }
                let frames = first.mDataByteSize / input.streamDescription.pointee.mBytesPerFrame
                guard frames <= 8192, slots.wait(timeout: .now()) == .success else {
                    if !reportedOverflow {
                        reportedOverflow = true
                        DispatchQueue.main.async { [self] in onError(L("音频处理暂时跟不上，请停止后重新开始。", "Audio processing is falling behind. Stop and try again.")) }
                    }
                    return
                }
                let copy = buffers[cursor]
                cursor = (cursor + 1) % buffers.count
                copy.frameLength = frames
                let destination = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
                guard destination.count == source.count else { slots.signal(); return }
                for i in source.indices {
                    if let from = source[i].mData, let to = destination[i].mData {
                        memcpy(to, from, Int(source[i].mDataByteSize))
                    }
                }
                queue.async { [self] in
                    defer { slots.signal() }
                    convert(copy)
                }
            }, L("建立音频回调", "Create audio callback"))
            try check(AudioDeviceStart(device, io), L("启动采集；请允许系统音频录制权限", "Start capture; allow system audio recording permission"))
        } catch { stop(); throw error }
    }

    private func convert(_ buffer: AVAudioPCMBuffer) {
        guard !failed else { return }
        var supplied = false
        var error: NSError?
        outputBuffer.frameLength = 0
        let status = converter.convert(to: outputBuffer, error: &error) { _, state in
            if supplied { state.pointee = .noDataNow; return nil }
            supplied = true; state.pointee = .haveData; return buffer
        }
        guard status != .error else {
            failed = true
            DispatchQueue.main.async { [self] in onError(L("音频转换失败，请重新开始转录。", "Audio conversion failed. Restart transcription.")) }
            return
        }
        guard outputBuffer.frameLength > 0, let samples = outputBuffer.int16ChannelData?[0] else { return }
        pending.append(Data(bytes: samples, count: Int(outputBuffer.frameLength) * 2))
        while pending.count >= 6400 {
            let chunk = Data(pending.prefix(6400))
            pending.removeFirst(6400)
            let level = chunk.withUnsafeBytes { bytes -> Double in
                let samples = bytes.bindMemory(to: Int16.self)
                return sqrt(samples.reduce(0.0) { $0 + pow(Double($1) / 32768, 2) } / Double(samples.count))
            }
            onPCM(chunk)
            DispatchQueue.main.async { [self] in onLevel(min(1, level * 6)) }
        }
    }

    func stop() {
        if device != 0, let io {
            AudioDeviceStop(device, io)
            AudioDeviceDestroyIOProcID(device, io)
            self.io = nil
        }
        queue.sync {
            if !pending.isEmpty { onPCM(pending); pending.removeAll() }
        }
        if device != 0 { AudioHardwareDestroyAggregateDevice(device); device = 0 }
        if tap != 0 { AudioHardwareDestroyProcessTap(tap); tap = 0 }
    }
    private func check(_ status: OSStatus, _ action: String) throws {
        guard status == noErr else { throw TranscriberError(message: L("\(action)失败（\(status)）。请检查系统音频录制权限。", "\(action) failed (\(status)). Check system audio recording permission.")) }
    }
    deinit { stop() }
}
