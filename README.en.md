<div align="center">

# Transcriber

**Every word, in view.**

Live captions for your Mac’s audio — even when your Mac is muted.

**English** · [简体中文](README.md)

![macOS](https://img.shields.io/badge/macOS-14.2%2B-222222?logo=apple&logoColor=white)
![Apple Silicon](https://img.shields.io/badge/Apple_Silicon-arm64-7768DE)
[![MIT](https://img.shields.io/badge/license-MIT-5B9A7B)](LICENSE)

<img src="docs/images/en/main.png" width="860" alt="Transcriber with timestamped text, copy and export controls">

</div>

## What you can do

- **Transcribe live**: turn meetings, lectures, videos and podcasts into text. No microphone or virtual audio driver needed.
- **Read in silence**: keep transcribing with Mac system volume at zero or system mute enabled.
- **Float your captions**: pin them above other windows, drag the top to move, resize from the bottom-right corner, and select text to copy.
- **Make it comfortable**: adjust transparency, text size and theme; switch between English and Chinese interfaces.
- **Save and revisit**: copy or export text, and browse your last 50 transcripts stored on this Mac.

<img src="docs/images/en/captions.png" width="860" alt="Movable, resizable floating captions with pinning controls">

> Keep the player running with its own volume enabled, then **mute your Mac’s system output**. Muting or pausing the player can leave no audio to recognize.

## Install

Requires an **Apple Silicon Mac with macOS 14.2+**. Download `Transcriber-macOS-arm64.zip` from [Releases](https://github.com/NeilLint/Transcriber/releases/latest), unzip it and move the app into Applications.

Alternatively, build from source with Xcode or Command Line Tools:

```sh
git clone https://github.com/NeilLint/Transcriber.git
cd Transcriber
zsh scripts/build-app.sh
zsh scripts/package-app.sh
open dist/Transcriber.app
```

You can move `dist/Transcriber.app` into Applications. The current build is locally signed and has not been Apple notarized.

## Get started

1. Open **Settings → Speech service**, enter your own [Doubao speech API key](https://console.volcengine.com/speech/new/setting/apikeys) and choose **Save key**.
2. The default model is **Doubao Streaming ASR 2.0**. Enable the corresponding service in your provider account and ensure you have available quota.
3. Choose **Start**, allow system audio recording when macOS asks, and play the content you want to transcribe.
4. Show floating captions and place them where you need them. Hiding the caption window does not stop transcription.

<table>
<tr><th>Appearance</th><th>Speech service</th></tr>
<tr>
<td width="50%"><img src="docs/images/en/appearance.png" alt="Transparency, text size, theme and language settings"></td>
<td width="50%"><img src="docs/images/en/service.png" alt="API key and speech model settings"></td>
</tr>
</table>

Screenshots show real app windows with demo text. See the [Chinese README](README.md) for the Chinese interface.

| Action | Shortcut |
| --- | --- |
| Start / stop | `⌘ R` |
| Show / hide captions | `⌘ J` |
| Settings | `⌘ ,` |
| Export text | `⌘ E` |

Shortcuts work while the app has focus. After closing the main window, use the menu-bar waveform icon to control transcription.

## Data & usage

Audio is sent over an encrypted connection to Doubao. Internet access is required and provider charges apply. Keys are stored in macOS Keychain; normal use does not save recordings, and transcript history stays on your Mac. Capture includes other apps’ system output, so only enable it when sharing that audio is appropriate. Connection interruptions can lose words.

[Privacy details](SECURITY.md) · [Contribute](CONTRIBUTING.md) · [MIT license](LICENSE)
