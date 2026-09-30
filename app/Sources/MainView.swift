import SwiftUI

enum Palette {
    static let accent = Color(red: 0.43, green: 0.39, blue: 0.87)
    static let secondary = Color(nsColor: .secondaryLabelColor)
    static let canvas = Color(nsColor: .windowBackgroundColor)
}

struct WaveMark: View {
    var size: CGFloat = 40
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28).fill(Palette.accent.gradient)
            HStack(spacing: size * 0.075) {
                ForEach(Array([0.22, 0.46, 0.65, 0.37, 0.2].enumerated()), id: \.offset) { _, height in
                    Capsule().fill(.white).frame(width: size * 0.065, height: size * height)
                }
            }
        }.frame(width: size, height: size)
    }
}

struct QuietIconButton: View {
    let symbol: String
    let help: String
    var active = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium))
                .frame(width: 32, height: 30)
                .foregroundStyle(active ? Palette.accent : .secondary)
                .background(active ? Palette.accent.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(help).accessibilityLabel(help)
    }
}

struct LevelMeter: View {
    let level: Double
    var active = false
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<5) { i in
                Capsule().fill(active ? Palette.accent : Color.secondary.opacity(0.3))
                    .frame(width: 3, height: active ? 4 + level * Double([13, 22, 28, 18, 10][i]) : 4)
            }
        }.frame(width: 28, height: 28).animation(.easeOut(duration: 0.16), value: level)
            .accessibilityLabel(active ? L("正在采集系统音频", "Capturing system audio") : L("采集已停止", "Capture stopped"))
    }
}

struct MainView: View {
    @ObservedObject var model: TranscriberModel
    var showSettings: () -> Void
    var showOverlay: () -> Void
    @State private var historyPresented = false
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                WaveMark(size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Transcriber").font(.system(size: 17, weight: .semibold, design: .rounded))
                    Text(L("让每一句，都清晰可见", "Every word, in view")).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
                QuietIconButton(symbol: "clock.arrow.circlepath", help: L("历史转录", "History")) { historyPresented = true }
                QuietIconButton(symbol: "gearshape", help: L("设置", "Settings")) { showSettings() }
            }.padding(.horizontal, 30).padding(.top, 40).padding(.bottom, 27)

            HStack(alignment: .firstTextBaseline) {
                Text(L("实时转录", "Live transcript")).font(.system(size: 26, weight: .semibold))
                Spacer()
                HStack(spacing: 6) {
                    Circle().fill(model.isActive ? Color.green : Color.secondary.opacity(0.45)).frame(width: 6, height: 6)
                    Text(model.status).font(.system(size: 11, weight: .medium))
                }.foregroundStyle(.secondary).padding(.horizontal, 10).padding(.vertical, 6)
                    .background(.primary.opacity(0.035), in: Capsule())
            }.padding(.horizontal, 32).padding(.bottom, 17)

            VStack(spacing: 0) {
                if model.lines.isEmpty { emptyState }
                else { transcript }
                if let notice = model.notice {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle").padding(.top, 1)
                        Text(notice).frame(maxWidth: .infinity, alignment: .leading)
                        Button { model.notice = nil } label: { Image(systemName: "xmark").font(.system(size: 10)) }
                            .buttonStyle(.plain).accessibilityLabel(L("关闭提示", "Dismiss notice"))
                    }.font(.system(size: 12)).foregroundStyle(.secondary).padding(14)
                        .background(Palette.accent.opacity(0.055))
                }
                Divider().opacity(0.5)
                HStack(spacing: 8) {
                    Image(systemName: "desktopcomputer").font(.system(size: 12))
                    Text(L("系统音频", "System audio")).font(.system(size: 11))
                    Text("·").padding(.horizontal, 2)
                    Text(model.clock).font(.system(size: 11, design: .monospaced))
                    Spacer()
                    if let toast = model.toast { Text(toast).font(.system(size: 11)).foregroundStyle(Palette.accent) }
                    QuietIconButton(symbol: "doc.on.doc", help: L("复制转录", "Copy transcript")) { model.copyText() }.disabled(model.lines.isEmpty)
                    QuietIconButton(symbol: "square.and.arrow.up", help: L("导出文本", "Export text")) { model.export() }.disabled(model.lines.isEmpty)
                }.foregroundStyle(.tertiary).padding(.horizontal, 17).padding(.vertical, 7)
            }
            .background(Color(nsColor: .textBackgroundColor).opacity(0.7), in: RoundedRectangle(cornerRadius: 18))
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.065), lineWidth: 1))
            .padding(.horizontal, 30)

            HStack(spacing: 12) {
                LevelMeter(level: model.level, active: model.phase == .listening)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.isActive ? L("正在聆听 Mac 的声音", "Listening to your Mac") : L("系统静音，也能听见", "Even when your Mac is muted"))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    Text(model.isActive ? L("字幕会随语音实时更新", "Captions update as words arrive") : L("直接转录应用音频，无需打开麦克风", "Transcribe app audio. No microphone needed."))
                        .font(.system(size: 10)).foregroundStyle(.tertiary)
                }
                Spacer()
                QuietIconButton(symbol: "rectangle.on.rectangle", help: L("显示悬浮字幕", "Show floating captions"), active: model.overlayVisible) { showOverlay() }
                Button { model.toggle() } label: {
                    HStack(spacing: 8) {
                        if model.phase == .connecting || model.phase == .stopping || model.phase == .reconnecting {
                            ProgressView().controlSize(.small).scaleEffect(0.75).frame(width: 14, height: 14)
                        } else { Image(systemName: model.isActive ? "stop.fill" : "play.fill").font(.system(size: 11)) }
                        Text(model.phase == .stopping ? L("正在收尾", "Finishing") : model.isActive ? L("结束转录", "Stop") : L("开始转录", "Start"))
                            .font(.system(size: 13, weight: .semibold))
                    }.foregroundStyle(.white).frame(width: 122, height: 40)
                        .background(model.isActive ? Color(red: 0.34, green: 0.34, blue: 0.39) : Palette.accent, in: RoundedRectangle(cornerRadius: 11))
                }.buttonStyle(.plain).disabled(model.phase == .stopping).keyboardShortcut("r", modifiers: [.command])
                    .accessibilityIdentifier("toggle-transcription")
            }.padding(.horizontal, 32).padding(.top, 22).padding(.bottom, 26)
        }
        .background(Palette.canvas)
        .frame(minWidth: 660, minHeight: 490)
        .sheet(isPresented: $historyPresented) { HistoryView(model: model, presented: $historyPresented) }
    }

    private var emptyState: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 20)
            ZStack {
                Circle().fill(Palette.accent.opacity(0.035)).frame(width: 108, height: 108)
                Circle().stroke(Palette.accent.opacity(0.09), lineWidth: 1).frame(width: 83, height: 83)
                Image(systemName: model.isActive ? "waveform" : "text.bubble")
                    .font(.system(size: 30, weight: .light)).foregroundStyle(Palette.accent.opacity(0.8))
            }
            Text(model.isActive ? L("声音到来，文字即刻呈现", "Audio in. Words on screen.") : L("留住声音里的每一个细节", "Keep every detail in view"))
                .font(.system(size: 17, weight: .medium)).padding(.top, 19)
            Text(model.isActive ? L("播放视频、会议或播客，转录将出现在这里。", "Play a video, meeting or podcast. Words appear here.") : L("会议、视频、播客，让正在播放的声音化为文字。", "Turn meetings, videos and podcasts into readable text."))
                .font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 9)
            if model.isActive {
                Text(L("首次使用请允许系统音频录制权限", "Allow system audio recording on first use"))
                    .font(.system(size: 11)).foregroundStyle(.secondary).padding(.top, 10)
            } else {
                HStack(spacing: 6) {
                    Text("⌘ R").font(.system(size: 10, design: .monospaced)).padding(.horizontal, 5).padding(.vertical, 3)
                        .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 4))
                    Text(L("开始一次转录", "Start a transcript")).font(.system(size: 10))
                }.foregroundStyle(.tertiary).padding(.top, 23)
            }
            Spacer(minLength: 25)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    ForEach(model.lines) { line in
                        HStack(alignment: .top, spacing: 18) {
                            Text(TranscriberModel.time(line.seconds)).font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.tertiary).frame(width: 40, alignment: .leading).padding(.top, 5)
                            Text(line.text).font(.system(size: 16)).lineSpacing(7)
                                .foregroundStyle(line.isFinal || !model.isActive ? Color.primary : Palette.accent)
                                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    Color.clear.frame(height: 1).id("latest")
                }.padding(26)
            }.onChange(of: model.text) { _, _ in
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("latest", anchor: .bottom) }
            }
        }
    }
}

struct HistoryView: View {
    @ObservedObject var model: TranscriberModel
    @Binding var presented: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text(L("历史转录", "History")).font(.system(size: 20, weight: .semibold))
                Spacer()
                Button(L("完成", "Done")) { presented = false }.keyboardShortcut(.cancelAction)
            }
            Text(L("最近 50 次转录，仅保存在这台 Mac 上。", "Your last 50 transcripts, stored only on this Mac.")).font(.system(size: 12)).foregroundStyle(.secondary)
            if model.history.isEmpty {
                ContentUnavailableView(L("还没有历史记录", "No transcripts yet"), systemImage: "clock", description: Text(L("完成一次转录后，文字会自动保存在这里。", "Finished transcripts are saved here automatically.")))
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.history) { record in
                            HStack(spacing: 12) {
                                Button {
                                    model.load(record); presented = false
                                } label: {
                                    VStack(alignment: .leading, spacing: 7) {
                                        Text(record.title).lineLimit(1).font(.system(size: 13, weight: .medium))
                                        Text(record.date.formatted(date: .abbreviated, time: .shortened) + "  ·  " + TranscriberModel.time(record.duration))
                                            .font(.system(size: 11)).foregroundStyle(.secondary)
                                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                                }.buttonStyle(.plain).disabled(model.isActive)
                                QuietIconButton(symbol: "trash", help: L("删除这条记录", "Delete this transcript")) { model.delete(record) }.disabled(model.isActive)
                            }.padding(.vertical, 16)
                            Divider()
                        }
                    }
                }
            }
            if model.isActive { Text(L("结束当前转录后，可以查看或删除历史记录。", "Stop transcription to open or delete a past session.")).font(.system(size: 11)).foregroundStyle(.secondary) }
        }.padding(26).frame(width: 500, height: 430)
    }
}
