# Handoff

Where the project stands, what is verified, and what comes next. Update this file at the end of every working session. Decisions and their reasoning are in [adr/README.md](adr/README.md), verified engine facts in [ENGINE_NOTES.md](ENGINE_NOTES.md).

## Snapshot (2026-12-29)

- Project Zomboid 42.23 broke every new install of 1.1.2: `getModFileWriter` is gone, so no sound script was written (ADR 0011). Branch `fix/register-sounds-in-memory` registers the sounds in memory instead. Not merged, not published. Next: version 1.1.3, merge, publish, when the maintainer asks.
- Radios silent inside a vehicle were KnoxInventory muting every sound whose category says "music" (ENGINE_NOTES, third party interaction). Radio and TV sounds now use `Maelstrom Radio`. Read from its code, never run: its jar awaited the maintainer's ZombieBuddy approval, so confirming with KnoxInventory enabled is the one open check.
- The nearby device scan missed televisions (they are not radios in the engine), so a TV switched on or left on was silent until the channel was changed. Fixed, seen in game in the harness, which now also covers a placed radio and TV through the radio actions.
- Never exercised anywhere: walls and floors, driving, walking out of range, a track ending and the next one starting, quit to menu and reload, multiplayer, a subscribed Workshop install.
- `tools/game-harness` runs the real game unattended and measures its output. On 2026-12-29 menu theme, background, car inside and outside, held radio and game over were heard in the vanilla view and in Viewpoint first person, and with the maintainer's mod list (without KnoxInventory) in Viewpoint's isometric view. Outside the car without stereo safe positioning is silent on PulseAudio in the vanilla view, the known truncation (ADR 0009).
- On 42.23 an old install keeps playing only from its leftover generated script, do not delete it until 1.1.3 is installed.

## Earlier snapshot (2026-11-02)

- Version `1.1.2` is the live Workshop version (published 2026-11-02 with `tools/workshop/steam_publish.py`, the game's uploader cannot ask its confirmation box on this Linux setup, ADR 0010). Tag `v1.1.2` exists locally. `v1.1.1` (the module split, GitHub only) is tagged and released on GitHub, and 1.1.2 carries its changes to the Workshop. Never move a pushed tag.
- The maintainer's GitHub account was suspended on 2026-11-02, so nothing after `v1.1.1` (`93bcc99`) is pushed: local `main` is ahead of `origin/main`, the `v1.1.2` tag is not pushed, and there is no GitHub release for 1.1.2. When the account is back: push `main` and the tag, then create the release with `gh release create` (see `tools/workshop/README.md`). The Workshop page links a Discord server for support meanwhile.
- The maintainer works on Arch Linux. The game is under `~/Games/Steam`, user data in `~/Zomboid`. The workspace folder that contains this repository and the addon repositories has `sync-mods.sh`, run it after every change (ADR 0002). Own published Workshop items are unsubscribed while testing.
- Addons live next to this repository: `maelstroms-music-fallout-radio-addon` (radio stations), `maelstroms-music-rdr-addon` and `maelstroms-music-tlou-addon` (backgrounds, main menu, the TLOU one also ships the game over track "Grieving"). They are not git repositories except this one.

- The module split of PR 52 (every file at most about 160 lines, see the architecture map in `CLAUDE.md`) is merged and live. It added characterisation tests for the scanner, json, frequency, sound, director and main menu (`tools/lua-tests`), and each split was checked against the output of the untouched code (`TRACE=1` prints the state at each step). Not covered by any test: `Hooks.lua`, `Discovery.lua`, `Warmup.lua`, `DeathMusic.lua`, and `steam_publish.py` has only been exercised by the 1.1.2 upload. Candidate not done: `Discovery.scan` visits about 1,700 squares every 100 ticks, `IsoCell.getProcessIsoObjects()` might replace it but whether every powered radio is in that list is unverified.

## What exists

Radios and TV channels (engine 3D, ADR 0003), adaptive background soundtrack, main menu theme carried through loading, game over music (ADR 0006), mod options page (ADR 0007), addon system and `mergeTracks` and `sequences` (ADR 0001), device lifecycle (ADR 0004), vanilla music suppression (ADR 0005).

## Verified in game by the maintainer

Menu theme and suppression, options persistence, background pause sliders, hide example station, TV pickup, voice preview, game over music and its volume, Quit to Menu with a radio playing, picking up and placing a radio keeping its track, no `require` warnings, radios and TVs at their true position with muffling through walls, and stereo safe positioning (ADR 0009) in the isometric view and in Viewpoint first person: pan, muffling, no more silence ahead or behind. The loading screen overlap (PR 37) is only mitigated.

## Stereo safe positioning (ADR 0009)

Root cause of "silent dead ahead and behind" on the maintainer's Linux machine: the game mixes in 5.1 and FMOD's PulseAudio output keeps only the front left and right speakers (`tools/fmod-lab/stage_probe.py`). Opt-in setting: a left and a right emitter per device 40 degrees to each side, equal power pan, placed on squares with the same engine occlusion as the real one so the muffling stays, with the closest square plus a volume make up when none matches, per frame smoothing and a glide between squares. Code: `Playback/Occlusion.lua`, `Stage.lua`, `Staging.lua`, `ListenerFrame.lua`, wiring in `Device.lua` and `Tick.lua`, option in `Options.lua`. The listener frame is automatic: the engine screen vector, or `getLookAngleRadians()` while Viewpoint's first or third person view is active (`Viewpoint.View.next()`). Known limits: behind a wall the muffling of a radio behind the player may be lighter than in front when no square of the same rating exists in the audible arc; third person pan under Viewpoint is approximate. Not verified on Windows or macOS (the default path is the base game's own 3D sound; the option is the fallback).

## Open issues

- 10: Viewpoint spatialization. Expected to work with true positions, needs a test. FMOD alone only dips 3 dB straight ahead or behind (offline probe), a bigger dip would come from occlusion (`isCouldSee`, Viewpoint patches vision) and should be investigated with the probes and the log.
- 1: vanilla music mixing with the mod (older report), 2: multiplayer generated script mismatch (expected, not fixable from the mod).
- The loading screen overlap cannot be fully closed from Lua (ADR 0005).

## Working notes

- Offline checks: `luac5.1 -p` on every Lua file, `lua5.1 tools/lua-tests/playback_test.lua` (stubbed engine: placed, picked up, adopted, TV staying removed, car radio changing state), and `tools/fmod-lab` for anything about sound.
- The permission classifier blocks `git reset --hard`, `git stash`, a `for` loop around `gh pr merge`; use follow up commits and one merge per command. A GitHub 502 can leave a merge stuck "in progress" for about a minute.
- Written output follows the maintainer's global rules: no em dash, no spaced hyphen as a connector, no attribution lines, anonymized content.
