# Contributing

Small, focused pull requests are welcome. For a larger feature, open an issue to discuss the behavior first.

## Local setup

Use an Apple Silicon Mac with macOS 14.2+ and a recent Xcode / Command Line Tools SDK.

```sh
zsh scripts/test-app.sh
zsh scripts/build-app.sh
open .build/Transcriber.app
```

The protocol tests and the native build do not need an API key or audio permission. The optional live smoke test calls Doubao, captures system audio and may incur provider charges; see [validation](docs/VALIDATION.md).

## Before submitting

- Describe the user-visible change and how you verified it.
- Keep Chinese and English UI strings paired through `L(chinese, english)`.
- Check both languages at the minimum window size when changing layouts.
- Keep secrets, personal transcripts, captured audio and build output out of commits.
- Use synthetic demo content for screenshots; see [screenshots](docs/SCREENSHOTS.md).
- Never log authorization headers, API keys or arbitrary system audio in normal operation.

The GitHub workflow builds, tests and packages the app. It does not exercise system audio permissions or cloud recognition. Contributions are provided under the repository’s MIT license.
