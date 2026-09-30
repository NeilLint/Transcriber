import AppKit
import Combine
import Security

enum Credentials {
    private static let service = "local.transcriber.desktop"
    static func read() -> String {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service, kSecAttrAccount as String: "doubao-voice",
            kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }
    static func save(_ value: String) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service, kSecAttrAccount as String: "doubao-voice"]
        if value.isEmpty { SecItemDelete(query as CFDictionary); return }
        let attributes = [kSecValueData as String: Data(value.utf8)]
        let update = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if update == errSecItemNotFound {
            var add = query
            add.merge(attributes) { _, new in new }
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else {
                throw TranscriberError(message: L("无法保存到钥匙串，请检查钥匙串访问权限。", "Cannot save to Keychain. Check access permissions."))
            }
        } else if update != errSecSuccess { throw TranscriberError(message: L("无法更新钥匙串中的 API Key。", "Cannot update the API key in Keychain.")) }
    }
    static func developmentKey() -> String {
        // A local checkout convenience only. The build never embeds .env or credentials.
        let root = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath: root.appendingPathComponent("app/Sources").path),
              let contents = try? String(contentsOf: root.appendingPathComponent(".env"), encoding: .utf8) else { return "" }
        for line in contents.components(separatedBy: .newlines) {
            let parts = line.split(separator: "=", maxSplits: 1).map(String.init)
            if parts.count == 2, parts[0].trimmingCharacters(in: .whitespaces) == "DOUBAO_VOICE_APIKEY" {
                return parts[1].trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\"'")))
            }
        }
        return ""
    }
}

@MainActor
final class Preferences: ObservableObject {
    private let defaults = UserDefaults.standard
    @Published var language: String { didSet { defaults.set(language, forKey: "appLanguage") } }
    @Published var transparency: Double { didSet { defaults.set(transparency, forKey: "captionTransparency") } }
    @Published var fontSize: Double { didSet { defaults.set(fontSize, forKey: "captionFontSize") } }
    @Published var pinned: Bool { didSet { defaults.set(pinned, forKey: "captionPinned") } }
    @Published var showOnStart: Bool { didSet { defaults.set(showOnStart, forKey: "showOnStart") } }
    @Published var theme: String { didSet { defaults.set(theme, forKey: "captionTheme") } }
    @Published var resource: String { didSet { defaults.set(resource, forKey: "speechResource") } }
    @Published var key: String
    @Published var keyError: String?
    init() {
        defaults.register(defaults: ["captionTransparency": 0.22, "captionFontSize": 24.0,
            "captionPinned": true, "showOnStart": true, "captionTheme": "dark",
            "speechResource": "volc.seedasr.sauc.duration"])
        language = defaults.string(forKey: "appLanguage") ?? "system"
        transparency = defaults.double(forKey: "captionTransparency")
        fontSize = defaults.double(forKey: "captionFontSize")
        pinned = defaults.bool(forKey: "captionPinned")
        showOnStart = defaults.bool(forKey: "showOnStart")
        theme = defaults.string(forKey: "captionTheme") ?? "dark"
        resource = defaults.string(forKey: "speechResource") ?? "volc.seedasr.sauc.duration"
        key = CommandLine.arguments.contains("--demo") ? "" : Credentials.read()
        if key.isEmpty && !CommandLine.arguments.contains("--demo") { key = Credentials.developmentKey() }
    }
    func saveKey(_ value: String) -> Bool {
        do {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            try Credentials.save(trimmed); key = trimmed; keyError = nil; return true
        } catch { keyError = error.localizedDescription; return false }
    }
}
