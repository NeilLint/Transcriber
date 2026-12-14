import SwiftUI

struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    @ObservedObject var model: TranscriberModel
    @State var tab = 0
    @State private var draft = ""
    @State private var saved = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text(L("设置", "Settings")).font(.system(size: 24, weight: .semibold))
                Spacer()
                WaveMark(size: 29)
            }.padding(.top, 8)
            Picker(L("设置分类", "Settings category"), selection: $tab) {
                Text(L("字幕外观", "Appearance")).tag(0)
                Text(L("语音服务", "Speech service")).tag(1)
            }.pickerStyle(.segmented).labelsHidden()
            if tab == 0 { appearance } else { service }
            Spacer(minLength: 0)
            Divider()
            HStack {
                Text(L("界面语言", "Interface language")).font(.system(size: 12))
                Spacer()
                Picker(L("界面语言", "Interface language"), selection: $preferences.language) {
                    Text(L("跟随系统", "System")).tag("system")
                    Text("简体中文").tag("zh-Hans")
                    Text("English").tag("en")
                }.labelsHidden().frame(width: 150)
            }
        }.padding(28).frame(width: 480, height: 700)
            .background(Palette.canvas).tint(Palette.accent)
            .onAppear { draft = preferences.key }
    }

    private var appearance: some View {
        VStack(alignment: .leading, spacing: 22) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: [Color(red: 0.73, green: 0.75, blue: 0.91),
                    Color(red: 0.86, green: 0.77, blue: 0.75), Color(red: 0.76, green: 0.84, blue: 0.86)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 5) {
                        Circle().fill(Color.green.opacity(0.7)).frame(width: 4, height: 4)
                        Text(L("实时字幕", "Live captions")).font(.system(size: 9, weight: .medium)).opacity(0.5)
                        Spacer()
                        Image(systemName: "pin.fill").font(.system(size: 9)).opacity(0.6)
                    }
                    Text(L("让声音，成为看得见的文字。", "Every word, in view."))
                        .font(.system(size: min(preferences.fontSize, 28), weight: .medium)).lineLimit(2)
                }.foregroundStyle(previewDark ? .white : Color(white: 0.12)).padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14)
                        .fill((previewDark ? Color(red: 0.09, green: 0.10, blue: 0.14) : Color(white: 0.98))
                            .opacity(1 - preferences.transparency)))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.12), lineWidth: 1))
                    .padding(16)
            }.frame(height: 146).accessibilityLabel(L("字幕外观实时预览", "Live caption preview"))
            VStack(spacing: 19) {
                VStack(spacing: 9) {
                    HStack {
                        Text(L("背景透明度", "Background transparency"))
                        Spacer()
                        Text("\(Int(preferences.transparency * 100))%")
                            .monospacedDigit().foregroundStyle(.secondary)
                    }
                    Slider(value: $preferences.transparency, in: 0...0.8, step: 0.01)
                        .accessibilityLabel(L("背景透明度", "Background transparency"))
                    HStack { Text(L("不透明", "Opaque")); Spacer(); Text(L("更通透", "Transparent")) }.font(.system(size: 10)).foregroundStyle(.tertiary)
                }
                HStack(spacing: 16) {
                    Text(L("字幕字号", "Text size"))
                    Slider(value: $preferences.fontSize, in: 16...36, step: 1).accessibilityLabel(L("字幕字号", "Text size"))
                    Text("\(Int(preferences.fontSize))").monospacedDigit().foregroundStyle(.secondary).frame(width: 23)
                }
                HStack {
                    Text(L("字幕主题", "Caption theme"))
                    Spacer()
                    Picker(L("字幕主题", "Caption theme"), selection: $preferences.theme) {
                        Text(L("深色", "Dark")).tag("dark"); Text(L("浅色", "Light")).tag("light"); Text(L("跟随系统", "System")).tag("system")
                    }.labelsHidden().frame(width: 130)
                }
            }.font(.system(size: 12))
            Divider()
            VStack(spacing: 15) {
                HStack { Text(L("字幕窗口置顶", "Keep captions on top")); Spacer(); Toggle(L("字幕窗口置顶", "Keep captions on top"), isOn: $preferences.pinned).labelsHidden() }
                HStack { Text(L("开始转录时显示字幕窗", "Show captions when starting")); Spacer(); Toggle(L("开始转录时显示字幕窗", "Show captions when starting"), isOn: $preferences.showOnStart).labelsHidden() }
            }.font(.system(size: 12)).toggleStyle(.switch).controlSize(.small)
            Text(L("调整即时生效。拖动字幕窗顶部可移动位置，拖动右下角可调整大小。", "Changes apply instantly. Drag the top to move; drag the bottom-right corner to resize."))
                .font(.system(size: 10)).foregroundStyle(.tertiary)
        }
    }
    private var previewDark: Bool { preferences.theme == "dark" || (preferences.theme == "system" && scheme == .dark) }

    private var service: some View {
        VStack(alignment: .leading, spacing: 23) {
            HStack(spacing: 12) {
                Image(systemName: "waveform.circle.fill").font(.system(size: 35)).foregroundStyle(Palette.accent)
                VStack(alignment: .leading, spacing: 5) {
                    Text(L("豆包实时语音识别", "Doubao streaming ASR")).font(.system(size: 14, weight: .semibold))
                    Text(L("流式转录 · 自动标点 · 中英混合", "Live text · Punctuation · Chinese & English")).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }.padding(.vertical, 10)
            VStack(alignment: .leading, spacing: 9) {
                Text("API Key").font(.system(size: 12, weight: .medium))
                SecureField(L("输入豆包语音服务的 API Key", "Enter your Doubao speech API key"), text: $draft)
                    .textFieldStyle(.roundedBorder).controlSize(.large).disabled(model.busy || model.isDemo)
                Text(L("保存后安全存放在 macOS 钥匙串中。", "Stored securely in macOS Keychain when saved.")).font(.system(size: 10)).foregroundStyle(.tertiary)
            }
            VStack(alignment: .leading, spacing: 9) {
                Text(L("实时识别模型", "Live recognition model")).font(.system(size: 12, weight: .medium))
                Picker(L("实时识别模型", "Live recognition model"), selection: $preferences.resource) {
                    Text(L("豆包语音 2.0 · 小时版", "Doubao ASR 2.0 · Duration")).tag("volc.seedasr.sauc.duration")
                    Text(L("豆包语音 2.0 · 并发版", "Doubao ASR 2.0 · Concurrent")).tag("volc.seedasr.sauc.concurrent")
                    Text(L("豆包语音 1.0 · 小时版", "Doubao ASR 1.0 · Duration")).tag("volc.bigasr.sauc.duration")
                    Text(L("豆包语音 1.0 · 并发版", "Doubao ASR 1.0 · Concurrent")).tag("volc.bigasr.sauc.concurrent")
                }.labelsHidden().disabled(model.busy || model.isDemo)
            }
            HStack {
                if let error = preferences.keyError { Text(error).font(.system(size: 11)).foregroundStyle(.red) }
                else if saved { Label(L("已保存", "Saved"), systemImage: "checkmark.circle.fill").font(.system(size: 11)).foregroundStyle(.green) }
                Spacer()
                Button(L("保存密钥", "Save key")) { saved = preferences.saveKey(draft) }.buttonStyle(.borderedProminent).disabled(model.busy || model.isDemo)
            }
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                Label(L("仅采集系统音频，不使用麦克风", "System audio only. No microphone access."), systemImage: "desktopcomputer")
                Label(L("实时识别与重新转写均会向豆包发送音频", "Live and file transcription send audio to Doubao."), systemImage: "lock.shield")
                Label(L("录音与转录文字保存在本机，可从历史记录回放", "Recordings and text are saved on this Mac. Replay in History."), systemImage: "doc.text")
            }.font(.system(size: 11)).foregroundStyle(.secondary)
            Button(L("打开系统录制权限设置", "Open system recording permissions")) {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
            }.font(.system(size: 11)).buttonStyle(.link)
            if model.busy { Text(L("结束当前转录后，可修改语音服务设置。", "Stop transcription before changing the speech service.")).font(.system(size: 11)).foregroundStyle(.secondary) }
        }
    }
}
