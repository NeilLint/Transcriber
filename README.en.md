<div align="center">

# Transcriber

### Every word, in view.

Native macOS system-audio transcription — live captions, even when your Mac is muted.

**English** · [简体中文](README.md) · [Build & install](#build--install) · [Models](#models-we-use) · [Contribute](CONTRIBUTING.md)

![macOS](https://img.shields.io/badge/macOS-14.2%2B-222222?logo=apple&logoColor=white)
![Apple Silicon](https://img.shields.io/badge/Apple_Silicon-arm64-7768DE)
![SwiftUI](https://img.shields.io/badge/SwiftUI-%2B_AppKit-F05138?logo=swift&logoColor=white)
[![MIT](https://img.shields.io/badge/license-MIT-5B9A7B)](LICENSE)
[![Build](https://github.com/NeilLint/Transcriber/actions/workflows/macos.yml/badge.svg)](https://github.com/NeilLint/Transcriber/actions/workflows/macos.yml)

<img src="docs/images/en/main.png" width="860" alt="English Transcriber window with a timestamped demo transcript, copy, export and start controls">

</div>

Read, copy and save the spoken content of meetings, lectures, videos and podcasts. Transcriber captures audio produced by Mac applications and sends it to Doubao streaming speech recognition. No microphone or virtual audio driver is needed.

> These are real native-app screenshots using explicitly labeled **Demo preview** text. They are not accuracy or latency measurements. Live transcription requires your own Doubao speech API key and an internet connection.

## What you can do

| Use case | How it helps |
| --- | --- |
| Watch quietly | Set system volume to zero and keep reading captions |
| Follow a meeting | Pin captions above the shared content |
| Review a lecture or podcast | Browse timestamps, copy the transcript or export plain text |
| Revisit a session | Open your last 50 transcripts stored on this Mac |

**System mute is different from muting the player.** Keep the video or audio playing with the player’s own volume enabled. If playback stops, the browser player is muted, or the application emits no audio, there is nothing to recognize. Capture currently includes other applications’ system output; per-app filtering is not available.

## Captions where you need them

<img src="docs/images/en/captions.png" width="860" alt="English floating captions with pin, settings, hide and resize controls">

- Drag the **top status bar** to move; drag the **bottom-right handle** to resize.
- Pin the window above other apps and show it across desktop Spaces.
- Read the latest three segments, scroll, select text and copy it.
- Hide the caption window without stopping transcription.
- Optionally show captions automatically when starting a session.

## A focused interface, with settings in one place

<table>
<tr><th>Appearance</th><th>Speech service</th></tr>
<tr>
<td width="50%"><img src="docs/images/en/appearance.png" alt="English appearance settings with transparency, text size, theme and language"></td>
<td width="50%"><img src="docs/images/en/service.png" alt="English speech settings with API key, model selection and privacy notes"></td>
</tr>
</table>

| Setting | Options |
| --- | --- |
| Background transparency | 0–80%; applies immediately without dimming the text |
| Caption text size | 16–36 pt |
| Caption theme | Dark, light or system |
| Always on top / automatic display | Independent switches |
| Interface language | English, Simplified Chinese or system; changes immediately |
| Speech service | Your own API key and an enabled model resource |

The main window follows macOS appearance. Captions have their own theme. **Changing the interface language does not translate transcripts.**

<details>
<summary><strong>See the Chinese interface</strong></summary>

<img src="docs/images/zh/main.png" width="860" alt="Chinese main window">
<img src="docs/images/zh/captions.png" width="860" alt="Chinese floating captions">
<table>
<tr><td width="50%"><img src="docs/images/zh/appearance.png" alt="Chinese appearance settings"></td><td width="50%"><img src="docs/images/zh/service.png" alt="Chinese speech settings"></td></tr>
</table>

Full Chinese documentation: [README.md](README.md).

</details>

## Models we use

**The app currently uses Volcengine Doubao Streaming ASR 2.0 (Seed ASR), with the duration-based resource `volc.seedasr.sauc.duration` as the default.**

| Role | Current configuration |
| --- | --- |
| Speech to text | Doubao Streaming ASR 2.0 |
| Default resource ID | `volc.seedasr.sauc.duration` |
| WebSocket endpoint | `wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_async` |
| Protocol `model_name` | `bigmodel`; the resource ID selects the service version |
| Input | 16 kHz, 16-bit, mono PCM |
| Recognition options | Punctuation, inverse text normalization, utterances and second-pass correction |
| Text LLM | **Not integrated**; live transcription makes no LLM calls and needs no `ARK_API_KEY` |

Settings also exposes the following resources. Enable the corresponding service in your provider account before selecting one:

| Version | Duration | Concurrent |
| --- | --- | --- |
| 2.0 — default | `volc.seedasr.sauc.duration` | `volc.seedasr.sauc.concurrent` |
| 1.0 — compatibility option | `volc.bigasr.sauc.duration` | `volc.bigasr.sauc.concurrent` |

An early evaluation included a `doubao-seed-evolving` text-model example, but **it is not part of the application’s execution path**. Summarization, translation and chat are not implemented. The selectable 1.0 and concurrent resources have not all received end-to-end validation in this project.

Models are hosted by Volcengine; no weights are included. See the [official authentication reference](https://docs.volcengine.com/docs/6561/2534847?lang=zh) and [streaming protocol documentation](https://docs.byteplus.com/en/docs/byteplusvoice/asrstreaming). The [client source](app/Sources/SpeechClient.swift) is the source of truth for this app’s request configuration.

## Build & install

### Requirements

- **Apple Silicon Mac**, **macOS 14.2+**.
- Recent Xcode or Command Line Tools with the Swift compiler and macOS SDK.
- A Doubao speech API key, enabled ASR service and available quota.
- System audio recording permission.

Building from source is the recommended installation path for this release. The build targets `arm64`; Intel support is not validated. The native application has no Python, Electron or third-party runtime dependency.

```sh
git clone https://github.com/NeilLint/Transcriber.git
cd Transcriber

zsh scripts/build-app.sh
zsh scripts/test-app.sh
zsh scripts/package-app.sh
open dist/Transcriber.app
```

Move `dist/Transcriber.app` into Applications if desired. `dist/Transcriber.zip` contains the same bundle. Builds currently use **local ad-hoc signing and are not Developer ID signed or Apple notarized**; this is not a notarized, ready-to-distribute release.

### First session

1. Open **Settings → Speech service**.
2. Obtain your own key from [Doubao speech API key management](https://console.volcengine.com/speech/new/setting/apikeys), enter it and choose **Save key**. The app stores it in macOS Keychain.
3. Select a resource enabled for your account. The default is **Doubao ASR 2.0 · Duration**. An Ark text-model key is a separate credential and is not used here.
4. Choose **Start**, then allow system audio recording when macOS asks. If permission is blocked, use the settings link to open system recording permissions, authorize the app and relaunch it.
5. Play a video, meeting or podcast. To listen silently, set **Mac system volume to zero or enable system mute**.

For development, copy `.env.example` to `.env` and set `DOUBAO_VOICE_APIKEY`. The fallback is read only when the app is inside the checkout’s `.build/` or `dist/` and no Keychain key is available. It is never bundled. Save the key in Settings before moving the app outside the checkout.

## Controls

Shortcuts work while Transcriber has focus; they are not global hotkeys.

| Action | Shortcut / location |
| --- | --- |
| Start / stop transcription | `⌘ R` |
| Show / hide floating captions | `⌘ J` |
| Settings | `⌘ ,` |
| Export plain text | `⌘ E` |
| Show main window | `⌘ 0` |
| Copy entire transcript | Main-window copy button |
| History | Main-window clock button |
| Background controls | macOS menu-bar waveform icon |

Closing the main window leaves the app running in the menu bar. Quitting stops capture and saves the current text.

## How transcription survives system mute

[Apple Core Audio Process Taps](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps) capture application output directly, without listening to speakers through a microphone. On the output device validated locally, capture continued with zero system volume and with system mute enabled.

```mermaid
flowchart LR
    A[Audio from Mac apps] --> B[Core Audio Process Tap]
    B --> C[16 kHz mono PCM]
    C --> D[Local level detection and pre-roll]
    D -->|TLS / WebSocket| E[Doubao Streaming ASR 2.0]
    E --> F[Partial text and final corrections]
    F --> G[Main window and floating captions]
    F --> H[Local transcript history]
```

The app keeps about **600 ms of pre-roll**, connects when sound arrives and finishes a segment after about **1.6 seconds of silence**. It continues monitoring locally during long quiet periods instead of sending continuous silence. Second-pass recognition may revise partial text. Very quiet speech, background music and different audio devices need further evaluation.

## Data & privacy

| Data | Destination |
| --- | --- |
| System audio | Sent over TLS to Doubao; normal use does not save recordings locally |
| API key | macOS Keychain after saving; development `.env` stays local |
| Transcript history | `~/Library/Application Support/Transcriber/sessions.json`, up to 50 sessions |
| Exports | Plain-text files at your chosen location |
| Developer diagnostics | Audio and events saved only in explicit smoke-test mode, excluded from Git |

Recognition is **cloud-based**, not offline. Provider charges, terms and data handling apply separately from this project’s MIT license. Only start capture when it is appropriate to send the current system output to the provider. See [SECURITY.md](SECURITY.md).

## Validation & limitations

| Check | Result so far |
| --- | --- |
| Normal volume, zero volume and system mute | Fixed Chinese test speech recognized in all three states |
| Speech after 62 seconds of silence | Complete result without repetition |
| Two phrases separated by four seconds | Both retained with a continuous timeline |
| Pinning, transparency, moving and resizing | Checked locally |
| Protocol, compression, partial correction and reconnect timeline | Offline checks in `scripts/test-app.sh` |
| Chinese and English UI | Native screenshots and interaction checks |

These are single-machine functional checks, **not a broad accuracy benchmark or universal device compatibility guarantee**. Reproduction steps and test scope are in [docs/VALIDATION.md](docs/VALIDATION.md).

Current limits: internet and your own key required; no microphone, per-app capture selector, offline recognition, translation, summaries or speaker-label UI. Connection outages can lose words. Output-device changes restart capture; sleep stops transcription. Bluetooth/HDMI devices, protected media and long real-world meetings need further validation.

## Repository map

```text
app/
  Sources/       Native UI, capture, ASR protocol, state and localization
  Resources/     Icon and localized system permission text
  Tests/         Protocol and transcript regression checks
prototype/       Original muted-system-audio feasibility probe
scripts/         Build, test, package and icon generation
docs/
  images/zh/     Chinese native-app screenshots
  images/en/     English native-app screenshots
  VALIDATION.md  Test scope and reproduction
  SCREENSHOTS.md Screenshot reproduction
```

Device reports, recognition edge cases and UI improvements are welcome. Remove keys and personal content before submitting. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE) © 2026 NeilLint. Doubao / Seed ASR names and services belong to their respective owners. This is an independent client, not an affiliated product.
