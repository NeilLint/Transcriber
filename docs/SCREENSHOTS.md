# Reproducing the screenshots / 截图复现

README images are native SwiftUI/AppKit view snapshots from the running app, not design mockups. The main and caption windows display **Demo preview / 演示预览**. All text is synthetic documentation content.

`--demo` skips credentials and stored history, does not capture audio or connect to the provider, and does not save sample transcripts. `--screenshots` is accepted only in demo mode. Snapshot mode uses separate window sizing without saving those window frames.

Build first, then quit every running Transcriber instance. Run one language at a time and quit the app before the next command:

```sh
zsh scripts/build-app.sh

open .build/Transcriber.app --args --demo \
  -appLanguage zh-Hans -captionTransparency 0.22 -captionFontSize 24 \
  -captionTheme dark -captionPinned YES \
  --screenshots "$PWD/docs/images/zh"

# Quit Transcriber before starting the English session.
open .build/Transcriber.app --args --demo \
  -appLanguage en -captionTransparency 0.22 -captionFontSize 24 \
  -captionTheme dark -captionPinned YES \
  --screenshots "$PWD/docs/images/en"
```

Each run writes `main.png`, `captions.png`, `appearance.png` and `service.png` after laying out the real windows. macOS appearance and display scale affect rendering; the committed set uses dark appearance at 2× scale. Caption images retain the window’s background alpha.

Review every image for clipping, stale language or accidental private content before committing. Do not run the documentation capture in a live transcription session. Quit and relaunch the app normally afterward to leave demo mode.

界面截图共八张，覆盖中英文主窗口、悬浮字幕、外观设置和语音设置。截图文本是虚构示例，不调用识别模型，也不会读取用户的真实历史和密钥。
