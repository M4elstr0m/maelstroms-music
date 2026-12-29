"""Builds the isolated user folder the game harness runs on: mods, options and a test station."""
import re
import shutil
import subprocess
from pathlib import Path

HARNESS = Path(__file__).resolve().parent / "mod" / "mmharness"
REAL_PROFILE = Path("~/Zomboid").expanduser()
TONE_HZ = 1234
OTHER_TONES_HZ = {"menu": 2345, "background": 3456, "death": 4567}
TV_TONE_HZ = 5678
TV_FREQUENCY = 210000
TONE_SECONDS = 420
FREQUENCY = 100000
NEXT_VIEW = {"vanilla": None, "first": "third", "third": "isometric", "isometric": "first"}
STEREO = {"off": "false", "on": "true", "both": "false, true"}
VIEWPOINT_FILES = ("viewpoint.properties", "viewpoint-live.properties", "viewpoint-frame-caps.properties")
GENERATED = ("GeneratedRadios.txt", "_radios_manifest.txt")
OPTIONS = {
    "fullScreen": "false", "width": "1280", "height": "720", "frameRate": "60", "uiRenderFPS": "30",
    "soundVolume": "3", "musicVolume": "5", "ambientVolume": "0", "vehicleEngineVolume": "0", "jumpScareVolume": "0",
}


def write(path, text):
    """Writes a text file, creating its folders."""
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def real_mods(profile):
    """Copies the locally installed mods of the real profile and returns its list of enabled mods."""
    for folder in (REAL_PROFILE / "Workshop").glob("*/Contents/mods/*"):
        target = profile / "mods" / folder.name
        if not target.exists():
            shutil.copytree(folder, target, ignore=shutil.ignore_patterns(*GENERATED))
    return re.findall(r"mod = ([^,\n]+),", (REAL_PROFILE / "mods" / "default.txt").read_text(encoding="utf-8"))


def copy_mods(profile, contents, view, mods):
    """Copies the mod and the harness into the profile and returns the list of mods to enable."""
    shutil.copytree(contents / "mods" / "maelstroms-music", profile / "mods" / "maelstroms-music",
                    ignore=shutil.ignore_patterns(*GENERATED))
    shutil.copytree(HARNESS, profile / "mods" / "mmharness")
    if mods == "real":
        return real_mods(profile) + ["mmtone", "mmharness"]
    enabled = ["ZombieBuddy", "maelstromsmusic", "mmtone", "mmharness"] + ([] if mods == "minimal" else mods.split(","))
    return enabled + (["Viewpoint"] if view != "vanilla" and "Viewpoint" not in enabled else [])


def write_tone(path, frequency):
    """Writes a pure tone as an audio file."""
    path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["ffmpeg", "-loglevel", "error", "-f", "lavfi", "-i", f"sine=frequency={frequency}:duration={TONE_SECONDS}",
                    "-ac", "2", "-c:a", "libvorbis", str(path)], check=True)


def write_tone_addon(profile):
    """Writes an addon whose radio, menu theme, background and game over each play their own pure tone."""
    root = profile / "mods" / "mmtone"
    write(root / "42" / "mod.info", "name=Harness tone\nid=mmtone\ndescription=Test only.\nrequire=maelstromsmusic\n")
    write(root / "common" / "maelstroms-music-addon.json", '{"addon": "maelstroms-music-addon", "apiVersion": 1}\n')
    write(root / "common" / "media" / "radios" / "tone.json", '{"title": "Harness Tone", "frequency": %g}\n' % (FREQUENCY / 1000))
    media = root / "common" / "media"
    write_tone(media / "radios" / "tone" / "tone.ogg", TONE_HZ)
    write(media / "televisions" / "tv.json", '{"title": "Harness TV", "frequency": %g}\n' % (TV_FREQUENCY / 1000))
    write_tone(media / "televisions" / "tv" / "tv.ogg", TV_TONE_HZ)
    write_tone(media / "mainmenu" / "menu.ogg", OTHER_TONES_HZ["menu"])
    write(media / "backgrounds" / "calm.json", '{"title": "Harness calm", "drama": 0}\n')
    write_tone(media / "backgrounds" / "calm" / "calm.ogg", OTHER_TONES_HZ["background"])
    write(media / "deaths" / "end.json", '{"title": "Harness game over"}\n')
    write_tone(media / "deaths" / "end" / "end.ogg", OTHER_TONES_HZ["death"])


def write_options(profile):
    """Copies the game options of the real profile with a small silent window, and clears the mod options."""
    lines = (REAL_PROFILE / "options.ini").read_text(encoding="utf-8").splitlines()
    kept = [line for line in lines if line.partition("=")[0] not in OPTIONS]
    write(profile / "options.ini", "\n".join(kept + [f"{key}={value}" for key, value in OPTIONS.items()]) + "\n")
    write(profile / "Lua" / "ModOptions.ini", "tickbox|maelstromsmusic|stereoSafePositioning|false\n"
          "slider|maelstromsmusic|backgroundGapMinSeconds|0\nslider|maelstromsmusic|backgroundGapMaxSeconds|5\n")
    # Without the version stamp the game treats the profile as a fresh install and disables every mod.
    shutil.copy(REAL_PROFILE / "version.txt", profile / "version.txt")
    # Without this marker the game empties the mod list once, as it did when Build 42 came out.
    for marker in (REAL_PROFILE / "mods").glob("reset-mods-*.txt"):
        shutil.copy(marker, profile / "mods" / marker.name)


def build(profile, contents, view, stereo, mods, without):
    """Rebuilds the profile from scratch for one run."""
    if profile.exists():
        shutil.rmtree(profile)
    profile.mkdir(parents=True)
    enabled = [mod for mod in copy_mods(profile, contents, view, mods) if mod not in without]
    write_tone_addon(profile)
    next_view = NEXT_VIEW[view]
    write(profile / "mods" / "mmharness" / "42" / "media" / "lua" / "client" / "MMHarnessConfig.lua",
          "MMHarnessConfig = { frequency = %d, tvFrequency = %d, viewpointNext = %s, stereo = { %s } }\n"
          % (FREQUENCY, TV_FREQUENCY, f'"{next_view}"' if next_view else "nil", STEREO[stereo]))
    listed = "".join(f"    mod = {mod},\n" for mod in enabled)
    write(profile / "mods" / "default.txt", "VERSION = 1,\n\nmods\n{\n" + listed + "}\n\nmaps\n{\n}\n")
    write_options(profile)
    if "Viewpoint" in enabled:
        for name in VIEWPOINT_FILES:
            if (REAL_PROFILE / name).exists():
                shutil.copy(REAL_PROFILE / name, profile / name)
