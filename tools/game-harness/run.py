"""Runs the real game unattended and measures what the mod's radios play.

usage: python3 tools/game-harness/run.py [--view vanilla|first|third|isometric] [--stereo off|on|both]
       [--mods minimal|real|ID,ID] [--without ID,ID] [--contents DIR] [--profile DIR] [--keep-audio]

The game runs with its own user folder (-cachedir), on a virtual KWin display, into a silent PulseAudio
null sink, so nothing shows up, nothing is heard and ~/Zomboid is only read. A test station plays a pure
tone and the report gives its level during each phase of the scenario. Steam must be running.
"""
import argparse
import json
import os
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

import numpy as np

import lab_profile

ROOT = Path(__file__).resolve().parents[2]
GAME = Path(os.environ.get("PZ_DIR", "~/Games/Steam/steamapps/common/ProjectZomboid/projectzomboid")).expanduser()
SINK = "pzlab"
RATE = 48000
CHANNELS = 2
TIMEOUT_SECONDS = 1200
CLICK_EVERY_SECONDS = 6


def start_sink():
    """Creates the silent sink the game plays into and returns the module to unload."""
    command = ["pactl", "load-module", "module-null-sink", f"sink_name={SINK}", f"channels={CHANNELS}", f"rate={RATE}"]
    return subprocess.run(command, check=True, capture_output=True, text=True).stdout.strip()


def record(path):
    """Records everything played into the silent sink to a raw file."""
    command = ["parec", "-d", f"{SINK}.monitor", "--format=s16le", f"--rate={RATE}", f"--channels={CHANNELS}",
               "--latency-msec=50", "--raw", str(path)]
    return subprocess.Popen(command)


def capture_streams(group):
    """Moves the audio streams of the game's process group, and only those, onto the silent sink."""
    listing = subprocess.run(["pactl", "-f", "json", "list", "sink-inputs"], capture_output=True, text=True).stdout
    for stream in json.loads(listing or "[]"):
        owner = stream.get("properties", {}).get("application.process.id", "")
        try:
            owned = owner.isdigit() and os.getpgid(int(owner)) == group
        except ProcessLookupError:
            continue
        if owned:
            subprocess.run(["pactl", "move-sink-input", str(stream["index"]), SINK], capture_output=True)


def start_game(profile):
    """Starts a virtual KWin session running the game on the isolated profile."""
    session = profile / "session.sh"
    session.write_text(
        "#!/usr/bin/env bash\n"
        f"echo \"$DISPLAY ${{XAUTHORITY:-}}\" > '{profile}/display'\n"
        f"cd '{GAME}'\n"
        "export SteamAppId=108600 SteamGameId=108600\n"
        f"export PULSE_SINK={SINK} XMODIFIERS=\n"
        "export PATH=\"$PWD/jre64/bin:$PATH\"\n"
        "export LD_LIBRARY_PATH=\"$PWD/natives:$PWD:$PWD/jre64/lib\" LD_PRELOAD=libjsig.so:libPZXInitThreads64.so\n"
        "export __NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia\n"
        f"exec ./ProjectZomboid64 -javaagent:ZombieBuddy.jar -Xmx8192m -- -cachedir='{profile}' > '{profile}/stdout.log' 2>&1\n",
        encoding="utf-8")
    session.chmod(0o755)
    command = ["dbus-run-session", "--", "kwin_wayland", "--virtual", "--width", "1280", "--height", "720", "--xwayland",
               "--no-lockscreen", "--no-global-shortcuts", "--socket", "pzlab-wayland", "--exit-with-session", str(session)]
    return subprocess.Popen(command, stdout=(profile / "kwin.log").open("w"), stderr=subprocess.STDOUT, start_new_session=True)


def click(profile):
    """Clicks in the middle of the virtual display, which the loading screen waits for."""
    parts = (profile / "display").read_text().split()
    env = dict(os.environ, DISPLAY=parts[0])
    if len(parts) > 1:
        env["XAUTHORITY"] = parts[1]
    # The loading screen polls the button once per frame, an instant click falls between two polls.
    subprocess.run(["xdotool", "mousemove", "640", "360", "mousedown", "1", "sleep", "0.6", "mouseup", "1"], env=env, capture_output=True)


def follow(game, profile, audio):
    """Follows the game log until the scenario is done, returns the harness lines and the audio offset of each."""
    log = profile / "stdout.log"
    events, position, started, last_click, last_capture = [], 0, time.time(), 0, 0
    loading = False
    while time.time() - started < TIMEOUT_SECONDS:
        time.sleep(0.1)
        if time.time() - last_capture > 0.5:
            last_capture = time.time()
            capture_streams(game.pid)
        if log.exists():
            with log.open("r", encoding="utf-8", errors="replace") as handle:
                handle.seek(position)
                chunk = handle.read()
                complete = chunk.rfind("\n") + 1
                position += len(chunk[:complete].encode("utf-8", errors="replace"))
            for line in chunk[:complete].splitlines():
                if "MMH " not in line:
                    continue
                message = line[line.index("MMH ") + 4:].rstrip(". ")
                offset = audio.stat().st_size if audio.exists() else 0
                events.append((message, offset))
                print(f"{time.time() - started:6.1f}s {message}", flush=True)
                loading = message == "launching" or (loading and not message.startswith("game started"))
                if message == "done":
                    return events
        if loading and time.time() - last_click > CLICK_EVERY_SECONDS:
            last_click = time.time()
            click(profile)
        if game.poll() is not None:
            print("the game exited before the scenario ended", flush=True)
            return events
    print("timed out", flush=True)
    return events


def stop(process):
    """Stops a process group this script started."""
    if process.poll() is not None:
        return
    os.killpg(process.pid, signal.SIGTERM)
    try:
        process.wait(timeout=20)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGKILL)


def tone_level(samples, frequency):
    """Level of a test tone in one channel, in dB relative to full scale."""
    if len(samples) < RATE // 2:
        return float("nan")
    window = np.hanning(len(samples))
    phase = np.exp(-2j * np.pi * frequency * np.arange(len(samples)) / RATE)
    amplitude = 2 * abs(np.sum(samples * window * phase)) / np.sum(window)
    return 20 * np.log10(amplitude + 1e-9)


def report(events, audio):
    """Prints the tone level of each ear during every phase."""
    data = np.fromfile(audio, dtype="<i2").astype(np.float64) / 32768
    data = data[: len(data) // CHANNELS * CHANNELS].reshape(-1, CHANNELS)
    frame = 2 * CHANNELS
    starts = {}
    print(f"\n{'phase':24s} {'left dB':>8s} {'right dB':>9s}  heard")
    for message, offset in events:
        kind, _, name = message.partition(" ")
        if kind == "phase":
            starts[name] = offset // frame
        elif kind == "end" and name in starts:
            part = data[starts[name] + RATE: offset // frame - RATE // 3]
            frequency = lab_profile.TV_TONE_HZ if name.startswith("tv_") else lab_profile.OTHER_TONES_HZ.get(name, lab_profile.TONE_HZ)
            left, right = tone_level(part[:, 0], frequency), tone_level(part[:, 1], frequency)
            heard = "yes" if max(left, right) > -60 else "NO"
            print(f"{name:24s} {left:8.1f} {right:9.1f}  {heard}")


def interrupt(*_):
    """Turns a termination request into an interrupt, so the game and the sink are cleaned up."""
    raise KeyboardInterrupt


def main():
    signal.signal(signal.SIGTERM, interrupt)
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--view", choices=("vanilla", "first", "third", "isometric"), default="vanilla")
    parser.add_argument("--stereo", choices=("off", "on", "both"), default="both")
    parser.add_argument("--mods", default="minimal", help="minimal, real (the list of ~/Zomboid) or extra mod ids")
    parser.add_argument("--without", default="", help="mod ids to leave out, such as a Java mod still awaiting approval")
    parser.add_argument("--contents", type=Path, default=ROOT / "Contents")
    parser.add_argument("--profile", type=Path, default=Path("~/.cache/maelstroms-music-lab").expanduser())
    parser.add_argument("--keep-audio", action="store_true")
    args = parser.parse_args()

    profile = args.profile.resolve()
    lab_profile.build(profile, args.contents.resolve(), args.view, args.stereo, args.mods, args.without.split(","))
    audio = profile / "output.raw"
    module = start_sink()
    recorder = game = None
    try:
        recorder = record(audio)
        game = start_game(profile)
        events = follow(game, profile, audio)
    finally:
        signal.signal(signal.SIGINT, signal.SIG_IGN)
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
        if game:
            stop(game)
        if recorder:
            recorder.terminate()
            recorder.wait()
        subprocess.run(["pactl", "unload-module", module])

    for message, _ in events:
        if message.startswith(("state ", "error ")):
            print(message)
    report(events, audio)
    if not args.keep_audio:
        audio.unlink(missing_ok=True)
    sys.exit(0 if any(message == "done" for message, _ in events) else 1)


if __name__ == "__main__":
    main()
