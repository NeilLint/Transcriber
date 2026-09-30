# Validation / 验证说明

## Scope

The initial local validation was performed on 2026-09-29 using an Apple Silicon Mac, macOS 27.0.1 and the built-in speakers. The app build target is macOS 14.2; the minimum deployment target itself has not been tested on every OS release.

| Condition | Observed RMS | Result |
| --- | ---: | --- |
| Normal system volume (6) | 0.08242113 | Reference phrase recognized |
| System volume zero | 0.08242138 | Reference phrase recognized |
| System mute enabled | 0.08242137 | Reference phrase recognized |

The probe played a fixed Chinese phrase through `afplay`, captured system output through Core Audio and sent that captured audio to ASR. It did not upload the source audio file directly. All three runs reported zero dropped buffers and a final service response. Matching ignores punctuation and the service’s normalization of 三点 to 3点.

Native-app follow-up checks covered 62 seconds of leading silence, two phrases separated by a four-second pause, caption pinning and background transparency (50% setting measured approximately 0.502 alpha). Mouse movement and resize controls were tested separately. Raw local evidence contains recordings and is deliberately excluded from the public repository. These figures are reported observations, not a public benchmark dataset.

## Offline regression

```sh
zsh scripts/test-app.sh
```

The base suite contains 15 checks: gzip round trips, binary frame construction/parsing, malformed-frame rejection, partial-result replacement and reconnect timeline behavior. It needs no credentials and makes no network requests.

An optional local JSON fixture from the original probe adds a real-server-response replay check:

```sh
zsh scripts/test-app.sh /path/to/your/case.asr.json
```

Fixtures are not bundled. CI runs only the offline suite, native build and bundle verification. UI language/layout is checked with the [demo workflow](SCREENSHOTS.md).

## Native end-to-end test

Quit all running Transcriber instances before starting. Pause unrelated playback: the test captures system output and sends it to Doubao. This requires a real speech API key and provider quota. It generates test speech with the macOS Tingting voice; install that voice in macOS settings if unavailable. Audio is audible if the Mac is unmuted. The script preserves system volume and mute settings.

The test checks the default pinned-caption configuration, so enable caption pinning in Settings before running it.

```sh
zsh scripts/build-app.sh
python3 scripts/smoke-app.py
python3 scripts/smoke-app.py --idle 62
python3 scripts/smoke-app.py --repeat 2
```

Only explicit `--smoke-test` launches write PCM, service events and snapshot diagnostics. Output is saved under the ignored `artifacts/` directory. Demo mode is separate: it neither exercises the network nor proves recognition quality.

## Original mute-comparison probe

The older probe temporarily changes system volume/mute, plays fixed speech and restores the prior state. It uses Python only for development; the native application does not depend on Python.

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r prototype/requirements.txt
zsh scripts/build-probe.sh
.venv/bin/python prototype/verify.py
```

Use the ignored `.env` file for `DOUBAO_VOICE_APIKEY`. Pause other audio before testing. The probe creates a local restoration script alongside evidence for recovery if the process is force-killed.

## Not yet established

- Accuracy or stable end-to-end latency across a representative dataset.
- Behavior across all Bluetooth, HDMI, virtual or protected-media outputs.
- Exhaustive testing of every selectable ASR resource or billing mode.
- Intel builds, signed/notarized distribution and long-session stress testing.
- Robustness of the energy gate for very quiet speech or continuous background music.

中文摘要：目前验证的是单机上的静音采集可行性和主要功能。离线回归不需要密钥；端到端测试会上传系统音频并消耗服务额度。截图中的示例文字不能作为识别准确率证据。
