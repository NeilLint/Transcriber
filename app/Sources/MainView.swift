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

            HStack(spacing: 14) {
                Text(model.sessionName ?? (model.recordingURL != nil || model.fileLines != nil ? L("转录回顾", "Session review") : L("实时转录", "Live transcript")))
                    .font(.system(size: 26, weight: .semibold))
                    .lineLimit(1).truncationMode(.middle).help(model.sessionName ?? "")
                if model.fileLines != nil {
                    Picker(L("转录版本", "Transcript version"), selection: $model.showingFile) {
                        Text(L("实时稿", "Live")).tag(false)
                        Text(L("录音稿", "Recording")).tag(true)
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 168).layoutPriority(1)
                }
                Spacer()
                HStack(spacing: 6) {
                    Circle().fill(model.isActive ? Color.green : Color.secondary.opacity(0.45)).frame(width: 6, height: 6)
                    Text(model.status).font(.system(size: 11, weight: .medium))
                }.foregroundStyle(.secondary).padding(.horizontal, 10).padding(.vertical, 6)
                    .background(.primary.opacity(0.035), in: Capsule()).fixedSize()
            }.padding(.horizontal, 32).padding(.bottom, 17)

            VStack(spacing: 0) {
                if model.lines.isEmpty && model.recordingURL != nil {
                    VStack(spacing: 10) {
                        Image(systemName: "waveform").font(.title).foregroundStyle(Palette.accent)
                        Text(L("实时稿中没有文字", "No live text")).font(.headline)
                        Text(L("可以回放录音，或使用下方的「重新转写」。", "Play the recording or choose Re-transcribe below."))
                            .font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if model.lines.isEmpty { emptyState }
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
                    if let url = model.recordingURL, !model.isActive {
                        PlaybackBar(model: model, player: model.player, url: url)
                    } else {
                        Image(systemName: "desktopcomputer").font(.system(size: 12))
                        Text(L("系统音频", "System audio")).font(.system(size: 11))
                        Text("·").padding(.horizontal, 2)
                        Text(model.clock).font(.system(size: 11, design: .monospaced))
                        Spacer()
                    }
                    if let toast = model.toast, model.recordingURL == nil { Text(toast).font(.system(size: 11)).foregroundStyle(Palette.accent) }
                    if model.recordingURL != nil && !model.isActive {
                        QuietIconButton(symbol: "folder", help: L("在访达中显示录音", "Show recording in Finder")) {
                            if let url = model.recordingURL { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                        }
                    }
                    QuietIconButton(symbol: model.toast == nil ? "doc.on.doc" : "checkmark", help: L("复制转录", "Copy transcript"), active: model.toast != nil) { model.copyText() }.disabled(model.lines.isEmpty)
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
                    Text(model.isActive ? L("正在聆听 Mac 的声音", "Listening to your Mac") :
                            model.recordingURL != nil ? L("录音已保存在本机", "Recording saved on this Mac") :
                            L("系统静音，也能听见", "Even when your Mac is muted"))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    Text(!model.isActive && model.recordingURL != nil ?
                         L("点击时间戳可从对应位置播放", "Select a timestamp to play from that point.") :
                         L("音频发送至豆包识别，录音和文字保存在本机", "Audio goes to Doubao. Recordings and text are saved locally."))
                        .font(.system(size: 10)).foregroundStyle(.secondary)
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
                }.buttonStyle(.plain).disabled(model.phase == .stopping || model.isTranscribingFile).keyboardShortcut("r", modifiers: [.command])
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
                            let time = Text(TranscriberModel.time(line.seconds)).font(.system(size: 11, design: .monospaced))
                            if model.recordingURL != nil && !model.isActive {
                                Button { model.play(from: line.seconds) } label: {
                                    time.foregroundStyle(Palette.accent).frame(width: 52, height: 24, alignment: .leading)
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain).help(L("从这里播放", "Play from here"))
                            } else {
                                time.foregroundStyle(.secondary).frame(width: 52, alignment: .leading).padding(.top, 5)
                            }
                            Text(line.text).font(.system(size: 16)).lineSpacing(7)
                                .foregroundStyle(line.isFinal || !model.isActive ? Color.primary : Palette.accent)
                                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    Color.clear.frame(height: 1).id("latest")
                }.padding(26)
            }.id(model.showingFile).onChange(of: model.text) { _, _ in
                guard model.isActive else { return }
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("latest", anchor: .bottom) }
            }
        }
    }
}

private struct PlaybackBar: View {
    @ObservedObject var model: TranscriberModel
    @ObservedObject var player: RecordingPlayer
    let url: URL
    @State private var confirmUpload = false

    var body: some View {
        HStack(spacing: 10) {
            Button { model.togglePlayback() } label: {
                Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 26)).foregroundStyle(Palette.accent)
            }.buttonStyle(.plain)
                .help(player.isPlaying ? L("暂停", "Pause") : L("播放录音", "Play recording"))
                .accessibilityLabel(player.isPlaying ? L("暂停", "Pause") : L("播放录音", "Play recording"))
                .accessibilityIdentifier("play-recording")
            Text(TranscriberModel.time(player.position)).monospacedDigit()
            Slider(value: Binding(get: { player.position }, set: player.seek), in: 0...max(0.01, model.duration))
                .controlSize(.small).tint(Palette.accent)
                .accessibilityLabel(L("播放位置", "Playback position"))
            Text(model.clock).monospacedDigit()
            if let progress = model.fileProgress {
                ProgressView().controlSize(.small)
                if progress > 0 { Text(progress, format: .percent.precision(.fractionLength(0))) }
                Button(L("取消", "Cancel")) { model.cancelRetranscription() }.controlSize(.small)
            } else {
                Button { confirmUpload = true } label: {
                    Label(L("重新转写", "Re-transcribe"), systemImage: "arrow.triangle.2.circlepath")
                        .font(.system(size: 12, weight: .medium)).padding(.horizontal, 10).frame(height: 28)
                        .foregroundStyle(Palette.accent).background(Palette.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 7))
                }.buttonStyle(.plain).fixedSize().accessibilityIdentifier("retranscribe-recording")
                    .help(L("使用豆包录音文件识别极速版重新转写", "Re-transcribe with Doubao Flash file recognition"))
            }
        }.font(.system(size: 11)).foregroundStyle(.secondary)
            .alert(L("使用录音重新转写？", "Re-transcribe this recording?"), isPresented: $confirmUpload) {
                Button(L("上传并转写", "Upload and transcribe")) {
                    if url == model.recordingURL { model.retranscribe() }
                }
                Button(L("取消", "Cancel"), role: .cancel) {}
            } message: {
                Text(L("完整录音（\(model.clock)）将发送至豆包录音文件识别极速版，可能产生额外费用。成功后更新录音稿，保留实时稿。",
                       "The full recording (\(model.clock)) will be sent to Doubao Flash. Charges may apply. Success updates the recording transcript and keeps the live version."))
            }
    }
}

struct HistoryView: View {
    @ObservedObject var model: TranscriberModel
    @Binding var presented: Bool
    @State private var deleting: SessionRecord?
    @State private var renaming: SessionRecord?
    @State private var namedOnly = false
    private var records: [SessionRecord] { namedOnly ? model.history.filter(\.isNamed) : model.history }
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text(L("历史转录", "History")).font(.system(size: 20, weight: .semibold))
                Spacer()
                Picker(L("筛选历史记录", "Filter history"), selection: $namedOnly) {
                    Text(L("全部", "All")).tag(false)
                    Text(L("已命名", "Named")).tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 144)
                Button(L("完成", "Done")) { presented = false }.keyboardShortcut(.cancelAction)
            }
            Text(L("命名后，录音与文字会一直保留。未命名的记录只保留最近 50 条。", "Named sessions keep their audio and text until you delete them. The latest 50 unnamed sessions are also kept."))
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if model.history.isEmpty {
                ContentUnavailableView(L("还没有历史记录", "No transcripts yet"), systemImage: "clock", description: Text(L("完成一次转录后，文字会自动保存在这里。", "Finished transcripts are saved here automatically.")))
            } else if records.isEmpty {
                ContentUnavailableView(L("还没有已命名的记录", "No named sessions"), systemImage: "bookmark", description: Text(L("在「全部」中点铅笔图标给记录命名。", "Choose All and use the pencil to name a session.")))
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(records) { record in
                            HStack(spacing: 12) {
                                Button {
                                    model.load(record); presented = false
                                } label: {
                                    VStack(alignment: .leading, spacing: 7) {
                                        HStack(spacing: 6) {
                                            if record.isNamed {
                                                Image(systemName: "bookmark.fill").foregroundStyle(Palette.accent)
                                                    .accessibilityLabel(L("长期保留", "Kept until deleted"))
                                            }
                                            Text(record.title).lineLimit(1).help(record.title)
                                        }.font(.system(size: 13, weight: .medium))
                                        Text(record.date.formatted(date: .abbreviated, time: .shortened) + "  ·  " + TranscriberModel.time(record.duration))
                                            .font(.system(size: 11)).foregroundStyle(.secondary)
                                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                                }.buttonStyle(.plain).disabled(model.busy)
                                if record.hasRecording == true {
                                    Image(systemName: "waveform").foregroundStyle(Palette.accent).help(L("包含录音", "Includes recording"))
                                }
                                QuietIconButton(symbol: "pencil", help: L("重命名并保留", "Rename and keep")) {
                                    renaming = record
                                }.disabled(model.busy).accessibilityIdentifier("rename-session")
                                QuietIconButton(symbol: "trash", help: L("删除这条记录", "Delete this transcript")) { deleting = record }.disabled(model.busy)
                            }.padding(.vertical, 16)
                            Divider()
                        }
                    }
                }
            }
            if model.busy { Text(L("结束当前转录后，可以查看、重命名或删除记录。", "Finish transcription to open, rename or delete a session.")).font(.system(size: 11)).foregroundStyle(.secondary) }
        }.padding(26).frame(width: 500, height: 430)
            .sheet(item: $renaming) { record in
                RenameSessionView(model: model, record: record)
            }
            .alert(deleting?.isNamed == true ? L("删除已保留的「\(deleting?.title ?? "")」？", "Delete “\(deleting?.title ?? "")”?") :
                    L("删除这次转录？", "Delete this session?"), isPresented: Binding(
                get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { record in
                Button(L("删除", "Delete"), role: .destructive) { model.delete(record) }
                Button(L("取消", "Cancel"), role: .cancel) {}
            } message: { record in
                Text(record.hasRecording == true
                     ? L("转录文字将被删除，录音将移至废纸篓。", "The transcripts will be deleted and the recording moved to Trash.")
                     : L("转录文字将被删除。", "The transcript will be deleted."))
            }
    }
}

struct RenameSessionView: View {
    @ObservedObject var model: TranscriberModel
    let record: SessionRecord
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var draft = ""
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(L("重命名并保留", "Rename and keep"), systemImage: "bookmark.fill")
                .font(.headline).foregroundStyle(Palette.accent)
            TextField(L("输入名称", "Session name"), text: $draft)
                .textFieldStyle(.roundedBorder).controlSize(.large).focused($focused)
                .accessibilityIdentifier("session-name")
                .onChange(of: draft) { _, _ in errorMessage = nil }
            Text(L("名称用于历史记录、录音文件和导出文本。命名后，这条记录不会被自动删除。",
                   "The name applies to the history entry, recording and text exports. This session will be kept until you delete it."))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let errorMessage { Text(errorMessage).font(.callout).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button(L("取消", "Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L("保存", "Save")) {
                    do {
                        try model.rename(record.id, to: draft)
                        dismiss()
                    } catch {
                        errorMessage = (error as? TranscriberError)?.message ??
                            L("重命名失败，请检查磁盘空间、文件权限或同名文件。", "Could not rename. Check disk space, file permissions or a conflicting file.")
                    }
                }.keyboardShortcut(.defaultAction)
                    .disabled(model.busy || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.padding(24).frame(width: 398)
            .onAppear { draft = record.customName ?? ""; focused = true }
    }
}
