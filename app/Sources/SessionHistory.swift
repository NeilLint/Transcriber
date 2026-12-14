import Foundation

struct SessionRecord: Identifiable, Codable {
    var id: UUID
    var date: Date
    var duration: Double
    var lines: [TranscriptLine] // The original live transcript, including legacy sessions.
    var hasRecording: Bool?
    var fileLines: [TranscriptLine]?
    var customName: String?

    var isNamed: Bool { !(customName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }
    var title: String {
        if isNamed, let customName { return customName }
        if let first = fileLines?.first ?? lines.first { return String(first.text.prefix(32)) }
        return hasRecording == true ? L("录音", "Recording") : L("未命名转录", "Untitled transcript")
    }

    static func validatedName(_ input: String) throws -> String {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            throw TranscriberError(message: L("请输入名称。", "Enter a name."))
        }
        guard !name.hasPrefix("."), !name.contains("/"), !name.contains(":"),
              name.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw TranscriberError(message: L("名称不能以点开头，也不能包含斜杠、冒号或换行。", "Avoid a leading dot, slashes, colons and line breaks."))
        }
        guard name.decomposedStringWithCanonicalMapping.utf8.count <= 230 else {
            throw TranscriberError(message: L("名称过长，请缩短后再保存。", "Please choose a shorter name."))
        }
        return name
    }
}

struct SessionHistory {
    static let unnamedLimit = 50
    let directory: URL
    private var index: URL { directory.appendingPathComponent("sessions.json") }

    // Keep the original chronology. Only unnamed sessions spend a slot.
    static func retained(_ records: [SessionRecord]) -> [SessionRecord] {
        var remaining = unnamedLimit
        return records.filter { record in
            if record.isNamed { return true }
            guard remaining > 0 else { return false }
            remaining -= 1
            return true
        }
    }

    init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
    }

    func read() throws -> [SessionRecord] {
        guard FileManager.default.fileExists(atPath: index.path) else { return [] }
        return try JSONDecoder().decode([SessionRecord].self, from: Data(contentsOf: index))
    }

    func write(_ history: [SessionRecord]) throws {
        // Apply permissions before the atomic replacement. Once the index has
        // changed, a caller must never roll a successful rename back.
        let temporary = directory.appendingPathComponent(".\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: temporary) }
        try JSONEncoder().encode(history).write(to: temporary, options: .withoutOverwriting)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temporary.path)
        guard Darwin.rename(temporary.path, index.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    // A directory per named session permits identical titles without ever
    // aliasing two recordings. Unnamed sessions keep their original UUID path.
    private func namedFolder(_ id: UUID) -> URL {
        Recording.url(in: directory, id: id).deletingPathExtension()
    }

    func recording(for record: SessionRecord) -> URL? {
        guard record.hasRecording == true else { return nil }
        let url: URL
        if record.isNamed {
            guard let name = try? SessionRecord.validatedName(record.title),
                  (try? namedFolder(record.id).resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            else { return nil }
            url = namedFolder(record.id).appendingPathComponent(name).appendingPathExtension("wav")
        } else {
            url = Recording.url(in: directory, id: record.id)
        }
        guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { return nil }
        return url
    }

    func rename(_ records: [SessionRecord], at position: Int, to input: String) throws -> [SessionRecord] {
        let old = records[position]
        let name = try SessionRecord.validatedName(input)
        guard name != old.customName else { return records }
        var updated = records
        updated[position].customName = name
        guard let source = recording(for: old) else {
            // Legacy text-only histories and missing recordings can still be kept.
            try write(updated)
            return updated
        }

        let folder = namedFolder(old.id)
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true,
                                    attributes: [.posixPermissions: 0o700])
        guard try folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]).isSymbolicLink != true
        else { throw CocoaError(.fileWriteInvalidFileName) }
        let target = folder.appendingPathComponent(name).appendingPathExtension("wav")
        try manager.moveItem(at: source, to: target)
        do { try write(updated) }
        catch {
            try manager.moveItem(at: target, to: source)
            throw error
        }
        return updated
    }

    func trashRecording(for record: SessionRecord) throws {
        if let url = recording(for: record) {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            if record.isNamed { _ = rmdir(namedFolder(record.id).path) } // only when empty
        }
    }
}
