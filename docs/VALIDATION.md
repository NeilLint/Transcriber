# Testing

## Offline checks

```sh
zsh scripts/test-app.sh
```

The 15 checks cover compression, binary protocol parsing, malformed frames, partial-result correction and reconnect timelines. No API key or network access is needed. GitHub Actions also builds and validates the app bundle.

## Live smoke test

Build and quit Transcriber first. Configure your speech API key, enable caption pinning and pause unrelated playback: this test captures system audio and sends it to Doubao, consuming service quota. It uses the macOS Tingting voice and preserves system volume/mute settings; generated speech is audible if unmuted.

```sh
zsh scripts/build-app.sh
python3 scripts/smoke-app.py
python3 scripts/smoke-app.py --idle 62
python3 scripts/smoke-app.py --repeat 2
```

Explicit smoke-test mode saves audio, service events and results under the ignored `artifacts/` directory. Normal app operation does not save recordings. A source checkout can read `DOUBAO_VOICE_APIKEY` from its ignored `.env` when no Keychain key is configured; use `.env.example` as a template.

## Coverage

Local checks on an Apple Silicon Mac with built-in speakers covered normal volume, zero system volume, system mute, speech following 62 seconds of silence, and two phrases separated by four seconds. Caption pinning, transparency, dragging, resizing and language switching were also checked.

These are functional checks, not accuracy benchmarks. Bluetooth/HDMI devices, protected media, very quiet speech and long sessions need further validation. UI screenshots use synthetic text and do not test recognition; see [screenshot reproduction](SCREENSHOTS.md).
