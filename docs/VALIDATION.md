# Testing

## Offline checks

```sh
zsh scripts/test-app.sh
```

The protocol suite covers compression, binary protocol parsing, malformed frames, partial-result correction and reconnect timelines. Recording checks use synthetic PCM, temporary history and an intercepted HTTP transport. They cover WAV output and permissions, final partial blocks, reloading both versions, long recordings, time offsets, cancellation, service errors and legacy history. Named session checks cover renaming, preserving original WAV bytes and both transcript versions, duplicate titles, failure recovery and retention beyond the 50 unnamed sessions. No API key or network access is needed. GitHub Actions also builds and validates the app bundle.

## Live smoke test

Build and quit Transcriber first. Configure your speech API key, enable caption pinning and pause unrelated playback: this test captures system audio and sends it to Doubao, consuming service quota. It uses the macOS Tingting voice and preserves system volume/mute settings; generated speech is audible if unmuted.

```sh
zsh scripts/build-app.sh
python3 scripts/smoke-app.py
python3 scripts/smoke-app.py --idle 62
python3 scripts/smoke-app.py --repeat 2
```

Explicit smoke-test mode saves audio, service events and results under the ignored `artifacts/` directory. The test app exits when done. Normal sessions keep WAV recordings and text in Application Support. A source checkout can read `DOUBAO_VOICE_APIKEY` from its ignored `.env` when no Keychain key is configured; use `.env.example` as a template.

## Coverage

Local checks on an Apple Silicon Mac with built-in speakers covered normal volume, zero system volume, system mute, speech following 62 seconds of silence, and two phrases separated by four seconds. Caption pinning, transparency, dragging, resizing and language switching were also checked.

These are functional checks, not accuracy benchmarks. Bluetooth/HDMI devices, protected media, very quiet speech and long sessions need further validation. UI screenshots use synthetic text and do not test recognition; see [screenshot reproduction](SCREENSHOTS.md).

## Recording playback and file recognition

1. Start a normal session with only synthetic speech playing. Stop and verify that the folder button reveals a playable WAV. Try Play, Pause, the slider and a timestamp.
2. Choose Re-transcribe and confirm only if the account has Flash file recognition access and the upload is appropriate. This test consumes quota. Compare the result to the test phrase, switch back to Live and check that copy and export use the selected version.
3. Relaunch, select the session in History and verify both transcripts and playback. Rename the test session using the pencil, check the Named filter, then reopen it and check the WAV and suggested export names. Delete only the test session and verify the recording moves to Trash.
