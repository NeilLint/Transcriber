import Foundation

/// UI language and ASR language are independent. This does not translate transcripts.
enum AppLanguage {
    static var isChinese: Bool {
        let selected = UserDefaults.standard.string(forKey: "appLanguage") ?? "system"
        if selected == "zh-Hans" { return true }
        if selected == "en" { return false }
        return Locale.preferredLanguages.first?.hasPrefix("zh") == true
    }
}

func L(_ chinese: String, _ english: String) -> String {
    AppLanguage.isChinese ? chinese : english
}
