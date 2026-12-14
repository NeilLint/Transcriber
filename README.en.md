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
- **Replay recordings**. Select a timestamp to play the recording. Name a session to keep it on this Mac.
- **Re-transcribe**. Generate a separate transcript from the recording, compare it with the live version and copy or export either one.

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

## Playback and re-transcription

After stopping, press Play, drag the slider or select a timestamp. Open **History** to revisit a session with a waveform icon. The folder button reveals its WAV file in Finder. Older text-only sessions have no recording to replay.

In **History**, click the pencil next to a session, enter a name and save. Use **Named** to find bookmarked sessions. Their original recordings and both transcript versions are kept until you delete them, in addition to the latest 50 unnamed sessions. You can also name older text-only sessions.

The name applies to the local WAV and the suggested filename for text exports. Recordings with identical names live in separate folders. Previously exported files stay unchanged.

Choose **Re-transcribe → Upload and transcribe** to send the recording directly to Doubao Flash file recognition (`volc.bigasr.auc_turbo`). This requires separate service access and may incur charges. Long recordings are split into parts of up to five minutes, preferably at pauses. The recording transcript updates after all parts succeed. The original live transcript stays available. Cancelling or encountering an error preserves existing text. Submitted audio may still incur charges.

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

Audio is sent over an encrypted connection to Doubao. Internet access is required and provider charges apply. Keys are stored in macOS Keychain. Recordings and transcripts are saved on this Mac. Capture includes other apps’ system output, so only start when it is appropriate to record and upload that audio. Connection interruptions can lose words in live transcripts.

Recordings are stored in `~/Library/Application Support/Transcriber/Recordings/` as 16 kHz mono WAV files (about 115 MB per hour). Deleting a session or exceeding the limit of 50 unnamed sessions moves the removed recording to Trash.

[Privacy details](SECURITY.md) · [Contribute](CONTRIBUTING.md) · [MIT license](LICENSE)
