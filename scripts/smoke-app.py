"""Reproducible native-app test. Quit Transcriber before running.

This test preserves system volume/mute settings. It plays a generated phrase,
which will be audible if your Mac is unmuted, and validates the cloud transcript.
Only --smoke-test enables local PCM/response diagnostics in the native app.
"""
import argparse
import json
from pathlib import Path
import re
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
PHRASE = "这是一段系统音频转录测试。今天下午三点开会，请记得带上电脑。我们正在验证实时语音识别是否正常工作。"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--idle", type=int, default=0, help="Seconds of leading silence (0–62)")
    parser.add_argument("--repeat", type=int, default=1, choices=[1, 2], help="Repeat the phrase after a 4s pause")
    args = parser.parse_args()
    if not 0 <= args.idle <= 62:
        parser.error("--idle must be between 0 and 62")
    if args.repeat == 2 and args.idle > 35:
        parser.error("Two phrases require --idle <= 35")
    executable = ROOT / ".build/Transcriber.app/Contents/MacOS/Transcriber"
    running = subprocess.run(["pgrep", "-f", "^" + re.escape(str(executable)) + "$"], capture_output=True)
    if running.returncode == 0:
        raise SystemExit("Quit Transcriber first so the app can receive the test launch arguments.")
    if not executable.exists():
        raise SystemExit("Build first: zsh scripts/build-app.sh")
    output = ROOT / "artifacts" / time.strftime(f"native-app-idle{args.idle}-%Y%m%d-%H%M%S")
    output.mkdir(parents=True, mode=0o700)
    audio = output / "test-speech.aiff"
    subprocess.run(["say", "-v", "Tingting", "-r", "190", "-o", str(audio), PHRASE], check=True)
    subprocess.run(["open", str(ROOT / ".build/Transcriber.app"), "--args", "--smoke-test", str(output),
                    "--smoke-seconds", str(min(90, args.idle + 18 + 14 * args.repeat))], check=True)
    print(f"Evidence: {output}", flush=True)
    deadline = time.monotonic() + 20
    while time.monotonic() < deadline:
        progress = output / "progress.json"
        if progress.exists():
            state = json.loads(progress.read_text())
            if state["phase"] == "listening":
                break
            if state["phase"] == "idle":
                raise SystemExit(f"App could not start: {state['notice']}")
        time.sleep(0.1)
    else:
        raise SystemExit("Timed out waiting for capture. Check system audio permission.")
    print(f"Connected; {args.idle}s silence before playback.", flush=True)
    time.sleep(args.idle)
    print("Playing fixed speech.", flush=True)
    for index in range(args.repeat):
        if index:
            time.sleep(4)
            print("Playing second phrase after pause.", flush=True)
        subprocess.run(["afplay", str(audio)], check=True)
    deadline = time.monotonic() + 35
    while time.monotonic() < deadline:
        result_file = output / "result.json"
        if result_file.exists():
            result = json.loads(result_file.read_text())
            normalize = lambda text: re.sub(r"[^\w]", "", text.replace("三点", "3点"))
            result["matches_reference"] = normalize(result["text"]) == normalize(PHRASE * args.repeat)
            result["passed"] = (result["matches_reference"] and result["completed"] and
                result["phase"] == "idle" and result["peak_level"] > 0.01 and result["updates"] > 3 and
                result["overlay_visible"] and result["overlay_level"] == 3 and result["notice"] is None)
            (output / "verification.json").write_text(json.dumps(result, ensure_ascii=False, indent=2))
            print(json.dumps(result, ensure_ascii=False, indent=2), flush=True)
            raise SystemExit(0 if result["passed"] else 1)
        time.sleep(0.1)
    raise SystemExit("No final result; inspect the app and progress.json.")


if __name__ == "__main__":
    main()
