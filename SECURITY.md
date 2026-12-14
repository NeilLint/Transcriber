# Security and privacy

Do not post API keys, raw recordings or private transcripts in public issues.

Report a security vulnerability through GitHub’s private vulnerability reporting feature when available. For ordinary bugs, use an issue with synthetic examples and redact credentials. If a key is exposed, revoke it with the provider before sharing diagnostics.

## Data flow

- Captured system audio is sent over TLS to `openspeech.bytedance.com` for recognition. This is a cloud service, not offline ASR.
- The capture tap includes other applications’ system output. There is currently no per-app selection or microphone capture.
- Starting a live session also saves the captured audio, including silence, to `~/Library/Application Support/Transcriber/Recordings/<session UUID>.wav`. The app creates the directory with mode 0700 and files with mode 0600. It does not separately encrypt these files. Naming a session moves its WAV to `Recordings/<session UUID>/<name>.wav` and keeps its audio and transcripts until explicit deletion. The app additionally retains the latest 50 unnamed sessions. Manual deletion or expiry of an unnamed session moves the corresponding recording to Trash. Copies and backups may remain.
- Re-transcription requires explicit confirmation. It sends the saved audio directly to Doubao Flash file recognition over HTTPS using the same API key. The live and latest successful file transcripts remain separate. Cancel stops further uploads but cannot recall previously sent data.
- Explicit developer smoke-test mode writes audio and events to a chosen local diagnostics folder instead of normal history. The test app exits after writing its result.
- Finished transcripts are stored in `~/Library/Application Support/Transcriber/sessions.json` (all named sessions and up to 50 unnamed sessions). This file is not additionally encrypted by the app.
- API keys saved through Settings use macOS Keychain. A source checkout can also read its ignored `.env` file as a development convenience.
- Demo mode reads no credentials or existing transcript history, performs no audio capture or network requests, and does not save demo transcripts.

The open-source license covers this application, not the Doubao service or models. Provider terms, data processing and charges apply separately.
