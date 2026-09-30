import SwiftUI

struct CaptionView: View {
    @ObservedObject var model: TranscriberModel
    @ObservedObject var preferences: Preferences
    var showSettings: () -> Void
    var hide: () -> Void
    @Environment(\.colorScheme) private var scheme
    @StateObject private var windowReference = CaptionWindowReference()
    private var dark: Bool { preferences.theme == "dark" || (preferences.theme == "system" && scheme == .dark) }
    private var ink: Color { dark ? .white : Color(white: 0.12) }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                HStack(spacing: 7) {
                    Circle().fill(model.isActive ? Color(red: 0.61, green: 0.85, blue: 0.68) : ink.opacity(0.3))
                        .frame(width: 5, height: 5)
                    Text(model.isActive ? L("实时字幕", "Live captions") : "TRANSCRIBER")
                        .font(.system(size: 10, weight: .semibold)).tracking(model.isActive ? 1 : 1.6)
                    Text("·").foregroundStyle(ink.opacity(0.25))
                    Text(model.status).font(.system(size: 10)).foregroundStyle(ink.opacity(0.4))
                    Spacer(minLength: 0)
                }.frame(maxWidth: .infinity, minHeight: 25)
                    .contentShape(Rectangle())
                    .gesture(windowDrag(resize: false))
                    .onHover { NSCursor.openHand.set(); if !$0 { NSCursor.arrow.set() } }
                    .help(L("拖动这里移动字幕窗", "Drag here to move captions"))
                captionButton(preferences.pinned ? "pin.fill" : "pin", label: preferences.pinned ? L("取消置顶", "Unpin window") : L("窗口置顶", "Keep on top")) {
                    preferences.pinned.toggle()
                }.foregroundStyle(preferences.pinned ? Color(red: 0.73, green: 0.70, blue: 1) : ink.opacity(0.45))
                captionButton("slider.horizontal.3", label: L("字幕设置", "Caption settings"), action: showSettings)
                captionButton("xmark", label: L("隐藏字幕窗", "Hide captions"), action: hide)
            }.foregroundStyle(ink.opacity(0.55))

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(model.captionText.isEmpty ? (model.isActive ? L("正在等待声音…", "Waiting for audio…") : L("准备好聆听下一段声音", "Ready for the next voice")) : model.captionText)
                            .font(.system(size: preferences.fontSize, weight: .medium))
                            .foregroundStyle(ink.opacity(model.captionText.isEmpty ? 0.52 : 0.96))
                            .lineSpacing(7).frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        Color.clear.frame(height: 1).id("caption-bottom")
                    }
                }.scrollIndicators(.hidden)
                    .onChange(of: model.captionText) { _, _ in proxy.scrollTo("caption-bottom", anchor: .bottom) }
                    .onChange(of: preferences.fontSize) { _, _ in proxy.scrollTo("caption-bottom", anchor: .bottom) }
            }
            HStack {
                if let notice = model.notice, model.isActive {
                    Text(notice).font(.system(size: 10)).lineLimit(1).foregroundStyle(ink.opacity(0.55))
                }
                Spacer()
                Image(systemName: "line.3.horizontal").font(.system(size: 9)).rotationEffect(.degrees(-45))
                    .foregroundStyle(ink.opacity(0.4))
                    .frame(width: 22, height: 16)
                    .contentShape(Rectangle())
                    .gesture(windowDrag(resize: true))
                    .onHover { NSCursor.crosshair.set(); if !$0 { NSCursor.arrow.set() } }
                    .help(L("拖动这里调整字幕窗大小", "Drag here to resize captions"))
            }.frame(height: 16)
        }.padding(.horizontal, 22).padding(.top, 15).padding(.bottom, 12)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill((dark ? Color(red: 0.09, green: 0.10, blue: 0.14) : Color(red: 0.98, green: 0.98, blue: 1))
                    .opacity(1 - preferences.transparency)))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(ink.opacity(0.12), lineWidth: 0.7))
            .padding(6)
            .background(CaptionWindowReader(reference: windowReference).allowsHitTesting(false))
    }
    private func windowDrag(resize: Bool) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in windowReference.drag(resize: resize) }
            .onEnded { _ in windowReference.endDrag() }
    }
    private func captionButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .medium))
                .frame(width: 28, height: 28).contentShape(Rectangle())
        }.buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
}

@MainActor
final class CaptionWindowReference: ObservableObject {
    weak var window: NSWindow?
    private var initialFrame: NSRect?
    private var initialMouse: NSPoint?
    func drag(resize: Bool) {
        guard let window else { return }
        // Use the event's coordinates, not the global hardware cursor. They also
        // work for accessibility/remote input, whose cursor can be independent.
        let mouse: NSPoint
        if let event = NSApp.currentEvent, event.window === window {
            mouse = window.convertPoint(toScreen: event.locationInWindow)
        } else { mouse = NSEvent.mouseLocation }
        if initialFrame == nil { initialFrame = window.frame; initialMouse = mouse }
        guard let frame = initialFrame, let origin = initialMouse else { return }
        if resize {
            let width = min(window.maxSize.width, max(window.minSize.width, frame.width + mouse.x - origin.x))
            let height = min(window.maxSize.height, max(window.minSize.height, frame.height - mouse.y + origin.y))
            window.setFrame(NSRect(x: frame.minX, y: frame.maxY - height, width: width, height: height), display: true)
        } else {
            window.setFrameOrigin(NSPoint(x: frame.minX + mouse.x - origin.x, y: frame.minY + mouse.y - origin.y))
        }
    }
    func endDrag() {
        initialFrame = nil; initialMouse = nil
        window?.saveFrame(usingName: "TranscriberCaption")
    }
}

struct CaptionWindowReader: NSViewRepresentable {
    let reference: CaptionWindowReference
    func makeNSView(context: Context) -> ReaderView { ReaderView(reference: reference) }
    func updateNSView(_ nsView: ReaderView, context: Context) {}
    final class ReaderView: NSView {
        let reference: CaptionWindowReference
        init(reference: CaptionWindowReference) { self.reference = reference; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); reference.window = window }
    }
}
