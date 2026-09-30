"""Live system-audio -> Doubao ASR verification, with output-volume restoration.

Run with the project's .venv; no microphone recording. Artifacts stay local,
except captured audio sent to the configured Doubao speech service.
"""
import argparse
import asyncio
import contextlib
import gzip
import json
import os
from pathlib import Path
import re
import signal
import struct
import subprocess
import time
import uuid
import wave

import aiohttp

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / ".build/Transcriber Audio Probe.app"
ENDPOINT = "wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_async"
PHRASE = "这是一段系统音频转录测试。今天下午三点开会，请记得带上电脑。我们正在验证实时语音识别是否正常工作。"


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")


def check_transcript(text):
    # ASR's enabled inverse text normalization turns 三点 into 3点.
    normalized = text.replace("三点", "3点")
    keywords = {word: word in normalized for word in ["系统音频", "3点", "电脑", "语音识别"]}
    clean = lambda s: re.sub(r"[^\w]", "", s.replace("三点", "3点"))
    return keywords, clean(text) == clean(PHRASE)


def evaluate_case(report, asr, pcm_size):
    capture = report["capture"]
    report["keywords"], report["matches_reference_ignoring_punctuation_and_itn"] = check_transcript(report["text"])
    report["streaming_before_playback_finished"] = (
        report.get("first_text_seconds_from_connection", float("inf")) < report["playback_seconds"]
    )
    report["passed"] = (
        capture["state"] == "complete" and capture["rms"] > 0.0001
        and capture["dropped_buffers"] == 0 and all(report["keywords"].values())
        and report["matches_reference_ignoring_punctuation_and_itn"]
        and report["streaming_before_playback_finished"]
        and asr["final_received"] and asr["sent_bytes"] == pcm_size
        and report["settings"] == report["settings_after"]
    )


def evaluate_saved(path):
    report = json.loads(path.read_text())
    for item in report["cases"]:
        name = item["name"]
        asr = json.loads((path.parent / f"{name}.asr.json").read_text())
        evaluate_case(item, asr, (path.parent / f"{name}.pcm").stat().st_size)
    report["evaluation"] = "Full reference comparison, ignoring punctuation and 三点/3点 normalization"
    report["passed"] = (len(report["cases"]) == 3 and all(c["passed"] for c in report["cases"])
                        and report.get("restored_volume") == report["original_volume"]
                        and not report.get("error"))
    write_json(path, report)
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return report["passed"]


def read_key():
    # Never print credentials or pass them on a process command line.
    if os.environ.get("DOUBAO_VOICE_APIKEY"):
        return os.environ["DOUBAO_VOICE_APIKEY"]
    for line in (ROOT / ".env").read_text().splitlines():
        key, sep, value = line.partition("=")
        if sep and key.strip() == "DOUBAO_VOICE_APIKEY":
            return value.strip().strip("\"'")
    raise RuntimeError("DOUBAO_VOICE_APIKEY is missing")


def packet(kind, sequence, payload, final=False):
    body = gzip.compress(payload)
    flags = 3 if final else 1
    return bytes([0x11, kind << 4 | flags, 0x11 if kind == 1 else 0x01, 0]) + struct.pack(
        ">iI", -sequence if final else sequence, len(body)
    ) + body


def parse_packet(data):
    if len(data) < 4 or data[0] >> 4 != 1:
        raise ValueError("Invalid server header")
    kind, flags = data[1] >> 4, data[1] & 15
    offset = (data[0] & 15) * 4
    result = {"last": bool(flags & 2), "code": 0}
    if flags & 1:
        result["sequence"] = struct.unpack_from(">i", data, offset)[0]
        offset += 4
    if flags & 4:
        result["event"] = struct.unpack_from(">i", data, offset)[0]
        offset += 4
    if kind == 15:
        result["code"] = struct.unpack_from(">I", data, offset)[0]
        offset += 4
    elif kind != 9:
        raise ValueError(f"Unexpected server message type: {kind}")
    length = struct.unpack_from(">I", data, offset)[0]
    offset += 4
    body = data[offset:]
    if len(body) != length:
        raise ValueError("Invalid payload length")
    compression = data[2] & 15
    if compression == 1:
        body = gzip.decompress(body)
    elif compression != 0:
        raise ValueError("Unsupported compression")
    result["payload"] = json.loads(body) if body else {}
    return result


async def transcribe(pcm, output, ready, resource):
    start = time.monotonic()
    done_path = Path(str(pcm) + ".done.json")
    results = {"endpoint": ENDPOINT, "resource": resource, "events": [], "text": "",
               "sent_bytes": 0, "final_received": False}
    payload = {
        "user": {"uid": "local-transcriber-probe"},
        "audio": {"format": "pcm", "codec": "raw", "rate": 16000, "bits": 16, "channel": 1},
        "request": {"model_name": "bigmodel", "enable_itn": True, "enable_punc": True,
                    "show_utterances": True, "enable_nonstream": True, "result_type": "full"},
    }
    headers = {"X-Api-Key": read_key(), "X-Api-Resource-Id": resource,
               "X-Api-Request-Id": str(uuid.uuid4())}

    def record(raw):
        event = parse_packet(raw)
        event["elapsed_seconds"] = round(time.monotonic() - start, 3)
        results["events"].append(event)
        if event["code"]:
            raise RuntimeError(f"ASR error {event['code']}: {event['payload']}")
        recognition = event["payload"].get("result", {})
        if isinstance(recognition, list):
            recognition = recognition[0] if recognition else {}
        text = recognition.get("text", "")
        if text and text != results["text"]:
            results["text"] = text
            results.setdefault("first_text_seconds", event["elapsed_seconds"])
            print(f"[{pcm.stem} +{event['elapsed_seconds']:.2f}s] {text}", flush=True)
        results["final_received"] |= event["last"]
        return event

    try:
        timeout = aiohttp.ClientTimeout(total=None, sock_connect=20)
        async with aiohttp.ClientSession(timeout=timeout) as session:
            async with session.ws_connect(ENDPOINT, headers=headers, max_msg_size=8 * 1024 * 1024) as ws:
                await ws.send_bytes(packet(1, 1, json.dumps(payload).encode()))
                ack = await asyncio.wait_for(ws.receive(), 20)
                if ack.type != aiohttp.WSMsgType.BINARY:
                    raise RuntimeError(f"Unexpected handshake: {ack.type}")
                record(ack.data)
                ready.set()

                async def send():
                    sequence = 2
                    with pcm.open("rb") as audio:
                        while True:
                            remaining = pcm.stat().st_size - audio.tell()
                            finished = done_path.exists()
                            if remaining >= 6400 or finished:
                                chunk = audio.read(6400)
                                final = finished and audio.tell() == pcm.stat().st_size
                                await ws.send_bytes(packet(2, sequence, chunk, final))
                                results["sent_bytes"] += len(chunk)
                                sequence += 1
                                if final:
                                    return
                                await asyncio.sleep(0.2)
                            else:
                                await asyncio.sleep(0.02)

                async def receive():
                    async for msg in ws:
                        if msg.type != aiohttp.WSMsgType.BINARY:
                            raise RuntimeError(f"Unexpected WebSocket message: {msg.type}")
                        if record(msg.data)["last"]:
                            return
                    raise RuntimeError("WebSocket closed before final result")

                sender = asyncio.create_task(send())
                receiver = asyncio.create_task(receive())
                try:
                    await asyncio.wait_for(asyncio.gather(sender, receiver), 100)
                finally:
                    sender.cancel()
                    receiver.cancel()
                    await asyncio.gather(sender, receiver, return_exceptions=True)
        if not results["text"]:
            raise RuntimeError("No recognized speech returned")
        return results
    except Exception as error:
        # Do not stringify handshake exceptions (which may embed request headers).
        if isinstance(error, aiohttp.WSServerHandshakeError):
            message = f"ASR WebSocket HTTP {error.status} ({error.message})"
        elif isinstance(error, aiohttp.ClientError):
            message = f"ASR network error: {type(error).__name__}"
        else:
            message = str(error)
        results["error"] = message
        raise RuntimeError(message) from None
    finally:
        write_json(output, results)


def applescript(script):
    return subprocess.check_output(["/usr/bin/osascript", "-e", script], text=True).strip()


def volume_settings():
    raw = applescript("get volume settings")
    match = re.search(r"output volume:(\d+).*output muted:(true|false)", raw)
    if not match:
        raise RuntimeError(f"Cannot read system volume; will not change it: {raw}")
    return {"volume": int(match[1]), "muted": match[2] == "true"}


def set_volume(volume, muted):
    applescript(f"set volume output volume {volume}")
    applescript("set volume " + ("with" if muted else "without") + " output muted")


async def wait_capture(path, process, timeout=90):
    deadline = time.monotonic() + timeout
    ready = Path(str(path) + ".ready.json")
    done = Path(str(path) + ".done.json")
    while time.monotonic() < deadline:
        if done.exists():
            raise RuntimeError(f"Capture ended before readiness: {done.read_text()}")
        if ready.exists():
            return
        if process.returncode is not None:
            raise RuntimeError("Capture app exited before readiness")
        await asyncio.sleep(0.1)
    raise RuntimeError("Timed out waiting for audio permission/capture startup")


async def case(name, settings, directory, audio, resource):
    print(f"Starting {name}: {settings}", flush=True)
    set_volume(**settings)
    actual = volume_settings()
    if actual != settings:
        raise RuntimeError(f"Volume did not apply: expected {settings}, got {actual}")
    pcm = directory / f"{name}.pcm"
    process = await asyncio.create_subprocess_exec("/usr/bin/open", "-n", "-W", str(APP),
        "--args", "--output", str(pcm), "--seconds", "24")
    task = None
    player = None
    try:
        await wait_capture(pcm, process)
        ready = asyncio.Event()
        task = asyncio.create_task(transcribe(pcm, directory / f"{name}.asr.json", ready, resource))
        deadline = time.monotonic() + 25
        while not ready.is_set():
            if task.done():
                await task
            if time.monotonic() > deadline:
                raise RuntimeError("Timed out waiting for ASR handshake")
            await asyncio.sleep(0.05)
        playback_start = time.monotonic()
        print(f"Playing fixed speech for {name}", flush=True)
        player = await asyncio.create_subprocess_exec("/usr/bin/afplay", str(audio))
        if await player.wait() != 0:
            raise RuntimeError("Test audio playback failed")
        playback_seconds = time.monotonic() - playback_start
        result = await task
        await asyncio.wait_for(process.wait(), 10)
        capture = json.loads(Path(str(pcm) + ".done.json").read_text())
        with wave.open(str(directory / f"{name}.wav"), "wb") as wav:
            wav.setnchannels(1)
            wav.setsampwidth(2)
            wav.setframerate(16000)
            wav.writeframes(pcm.read_bytes())
        report = {"name": name, "settings": actual, "settings_after": volume_settings(),
                  "capture": capture, "text": result["text"],
                  "first_text_seconds_from_connection": result.get("first_text_seconds"),
                  "playback_seconds": playback_seconds}
        evaluate_case(report, result, pcm.stat().st_size)
        print(json.dumps(report, ensure_ascii=False), flush=True)
        return report
    finally:
        if player and player.returncode is None:
            player.terminate()
            await player.wait()
        if task and not task.done():
            task.cancel()
            with contextlib.suppress(asyncio.CancelledError):
                await task
        if process.returncode is None:
            marker = Path(str(pcm) + ".ready.json")
            if marker.exists():
                pid = json.loads(marker.read_text())["pid"]
                with contextlib.suppress(ProcessLookupError):
                    os.kill(pid, signal.SIGTERM)
            with contextlib.suppress(asyncio.TimeoutError):
                await asyncio.wait_for(process.wait(), 5)


async def main(args):
    os.umask(0o077)
    directory = ROOT / "artifacts" / time.strftime("verification-%Y%m%d-%H%M%S")
    directory.mkdir(parents=True)
    original = volume_settings()
    report = {"original_volume": original, "phrase": PHRASE, "cases": []}
    write_json(directory / "report.json", report)
    restore = (f"#!/bin/zsh\n/usr/bin/osascript -e 'set volume output volume {original['volume']}' "
               f"-e 'set volume {'with' if original['muted'] else 'without'} output muted'\n")
    (directory / "restore-volume.sh").write_text(restore)
    audio = directory / "test-speech.aiff"
    subprocess.run(["/usr/bin/say", "-v", "Tingting", "-r", "190", "-o", str(audio), PHRASE], check=True)
    report["directory"] = str(directory)
    cases = [("normal", {"volume": min(max(original["volume"], 6), 15), "muted": False}),
             ("volume-zero", {"volume": 0, "muted": False}),
             ("system-muted", {"volume": min(max(original["volume"], 6), 15), "muted": True})]
    try:
        for name, settings in cases:
            report["cases"].append(await case(name, settings, directory, audio, args.resource))
            write_json(directory / "report.json", report)
    except Exception as error:
        report["error"] = str(error)
        raise
    finally:
        try:
            set_volume(**original)
            report["restored_volume"] = volume_settings()
        finally:
            write_json(directory / "report.json", report)
            print(f"Report: {directory / 'report.json'}", flush=True)
    if not evaluate_saved(directory / "report.json"):
        raise RuntimeError("One or more verification cases failed; inspect report.json")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--resource", default="volc.seedasr.sauc.duration")
    parser.add_argument("--evaluate", type=Path, help="Re-evaluate saved evidence without audio/API calls")
    arguments = parser.parse_args()
    try:
        if arguments.evaluate:
            raise SystemExit(0 if evaluate_saved(arguments.evaluate) else 1)
        asyncio.run(main(arguments))
    except KeyboardInterrupt:
        print("Interrupted; volume restoration attempted.")
        raise SystemExit(130)
    except Exception as error:
        print(f"Verification failed: {error}", flush=True)
        raise SystemExit(1)
