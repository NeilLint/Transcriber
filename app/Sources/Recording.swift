import Foundation

/// The capture converter already produces 16 kHz, mono, signed 16-bit PCM.
/// Keep that exact timeline, including silence and blocks never sent to live ASR.
enum Recording {
    static let bytesPerSecond = 32_000
    static let headerSize = 44

    static func url(in directory: URL, id: UUID) -> URL {
        directory.appendingPathComponent("Recordings", isDirectory: true)
            .appendingPathComponent(id.uuidString).appendingPathExtension("wav")
    }

    static func header(bytes: Int) -> Data {
        var data = Data("RIFF".utf8)
        func append<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        append(UInt32(bytes + 36))
        data.append(contentsOf: "WAVEfmt ".utf8)
        append(UInt32(16))
        append(UInt16(1)) // PCM
        append(UInt16(1)) // mono
        append(UInt32(16_000))
        append(UInt32(bytesPerSecond))
        append(UInt16(2))
        append(UInt16(16))
        data.append(contentsOf: "data".utf8)
        append(UInt32(bytes))
        return data
    }
}

/// append runs on AudioCapture's serial conversion queue. Stop drains that queue
/// before finish is called, including when replacing a device mid-session.
final class RecordingWriter {
    let url: URL
    private let file: FileHandle
    private var bytes = 0
    private(set) var failed = false

    init(directory: URL, id: UUID) throws {
        url = Recording.url(in: directory, id: id)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let fd = open(url.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw CocoaError(.fileWriteUnknown) }
        file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        do { try file.write(contentsOf: Recording.header(bytes: 0)) }
        catch {
            try? file.close()
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    func append(_ pcm: Data) throws {
        guard !failed, !pcm.isEmpty else { return }
        do {
            guard bytes + pcm.count <= Int(UInt32.max) - 36, pcm.count.isMultiple(of: 2) else {
                throw CocoaError(.fileWriteOutOfSpace)
            }
            try file.write(contentsOf: pcm)
            let previous = bytes
            bytes += pcm.count
            // Keep the file playable up to the last checkpoint if the app crashes.
            if bytes / Recording.bytesPerSecond != previous / Recording.bytesPerSecond {
                try updateHeader()
            }
        } catch {
            failed = true
            throw error
        }
    }

    private func updateHeader() throws {
        try file.seek(toOffset: 0)
        try file.write(contentsOf: Recording.header(bytes: bytes))
        try file.seek(toOffset: UInt64(Recording.headerSize + bytes))
    }

    func finish() throws -> Double {
        defer { try? file.close() }
        if bytes == 0 {
            try FileManager.default.removeItem(at: url)
            return 0
        }
        try file.truncate(atOffset: UInt64(Recording.headerSize + bytes))
        try updateHeader()
        try file.synchronize()
        return Double(bytes) / Double(Recording.bytesPerSecond)
    }
}
