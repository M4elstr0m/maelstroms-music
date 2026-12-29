# Maelstrom's Music

Project Zomboid (Build 42) Lua mod that turns user audio files (mp3, ogg, flac, wav) into tunable radio stations, TV channels, an adaptive background soundtrack and a main menu theme. Content is declared with a JSON file plus a sibling folder, no custom UI. Other Workshop mods plug in as "addons" with the same convention (see `ADDONS.md`).

The mod ID is `maelstromsmusic`. The Lua namespace is the single global `MaelstromMusic`.

Deeper engine knowledge (quirks, confirmed limitations, reverted approaches) lives in @docs/ENGINE_NOTES.md. Read it before touching anything audio related.

Decisions and their reasoning are architecture decision records in `docs/adr/` (index in `docs/adr/README.md`). Read the relevant one before changing its area, and add or supersede a record when a decision changes. Current state, what is verified and what is open: @docs/HANDOFF.md, update it at the end of every session.

## Repository layout

```txt
Contents/mods/maelstroms-music/
  42/mod.info, 42/media/lua/{shared,client,server}/   Lua source (Build 42 only)
  common/media/{radios,televisions,backgrounds,mainmenu,deaths}/   user content (JSON + folders)
workshop.txt, preview.png    Steam Workshop item metadata (repo root, outside Contents/), workshop.txt is generated
workshop/                    sources of the Workshop page: description.md (Markdown) and item.json
CHANGELOG.md                 single source of the release notes and the Workshop change note
README.md, ADDONS.md         user and addon author documentation
docs/                        developer notes: ENGINE_NOTES.md, HANDOFF.md, adr/ (not shipped to the Workshop)
tools/fmod-lab/              offline FMOD probes (pan and occlusion), see its README
justfile                     test, harness and release recipes (just --list)
tools/release.sh             the release steps behind just release
tools/game-harness/          runs the real game unattended and measures what the mod plays, see its README
tools/lua-tests/             stubbed engine tests of the scanner, playback, music and json logic
tools/workshop/              builds workshop.txt and the change note from the sources above, see its README
```

Only `Contents/` is uploaded to the Workshop. Everything else in the repo is development material.

## Architecture map

A module is a file that fills one table of the `MaelstromMusic` namespace. When a module grows past about 150 lines it becomes a folder of submodules, and the file of the same name stays as a facade that only holds the entry points (the way a Rust `mod.rs` re-exports its children). The tables that hold submodules (`Json`, `Playback.Device`, `Playback.Tick`, `MainMenu`) are declared in `Namespace.lua`, because a submodule loads before its parent file runs.

- `shared/Namespace.lua`: the `MaelstromMusic` table, the area tables, directory names, shared constants (`FREQ_STEP`, `AUDIOFILE_EXTENSIONS`).
- `shared/Json.lua` and `Json/Scalars.lua`: hand written JSON decoder (the Lua sandbox has none), strings and numbers in the submodule.
- `shared/Fs.lua`: read only file access through `getModFileReader` and `listFilesInModDirectory` (42.23 removed the writer).
- `shared/SoundRegistry.lua`: registers the sounds in the game's memory and again when the game drops them, no file is written (ADR 0011).
- `shared/Hash.lua`: the stable string hash behind frequency slots and device windows.
- `shared/Frequency.lua`: deterministic frequency assignment (hash plus linear probing over a universal band then an extended band). Fixed `frequency` values are reserved first.
- `shared/Scanner/`: one module per step of the scan. `Scanner.lua` runs it: sources, then `Stations.lua` (radios, TVs, the one background set), `Merge.lua` (`mergeTracks`), `Pools.lua` (main menu and game over pools), `Station.lua` (validates one JSON file), `Tracks.lua` (playable files of a folder), then frequencies, `Runtime.lua` (the station tables the game reads), `Sequences.lua` (`sequences` gating) and `Script.lua` (the sound of each track).
- `shared/Addons/`: addon discovery (`getActivatedMods`, `require=maelstromsmusic`, `maelstroms-music-addon.json` marker with `apiVersion`).
- `client/Sound.lua`: facade of `Sound/`: `Core.lua` wraps an FMOD emitter, `Fading.lua` and `Spatial.lua` add the fades and the positioning. `Fader.lua` is the linear ramp behind the fades.
- `client/Playback/`: radio and TV engine. `Hooks.lua` wraps vanilla radio actions and preset loading. `Device.lua` starts tracks and adopts muted entries, with `Device/Mode.lua` (held, vehicle, world), `Location.lua`, `Voices.lua` (the main sound and its companion) and `Orphans.lua`. `Tick.lua` runs the update loop, with `Tick/Lifecycle.lua` (vanished devices, track end) and `Tick/Volume.lua` (range, dropoff, stage). `Staging.lua`, `Stage.lua`, `Occlusion.lua` and `ListenerFrame.lua` implement the stereo safe positioning. `PickQueue.lua` is the 2 track lookahead shared with the backgrounds. `Discovery.lua` finds powered devices near the player, `Warmup.lua` pre-decodes tracks, `Cache.lua` and `DeviceRange.lua` hold state helpers.
- `client/Backgrounds/`: `Director.lua` is the adaptive soundtrack state machine, `Voice.lua` is the track it plays (fades, gaps, resume), `Mood.lua` computes the 0 to 10 drama value from zombie counts and picks the closest mood.
- `client/MainMenu.lua`: events and the per frame loop of the main menu theme, carried through the loading screen. `MainMenu/Theme.lua` is the track, `MainMenu/Mix.lua` its volume and the mute of the vanilla soundtrack.
- `client/VanillaMusic.lua`: claim based suppression of the vanilla soundtrack.
- `client/DeathMusic.lua`: plays the pooled game over tracks on player death, at the music volume.
- `client/VoicePreview.lua`: detects the character creation voice preview so the menu theme can step aside.
- `client/Options.lua`: the mod options page (`PZAPI.ModOptions`) and typed accessors for its values.
- `server/Channels.lua`: registers each station as a `DynamicRadioChannel`.

Design principles: never modify base game files, work through Lua and sounds registered at runtime only, keep content declarative (JSON plus folders), prefer opt-in behaviour over opt-out when an action could silently discard an author's configuration.

## Code standards

The code must always be clean and professional.

- Every function has a one or two line comment above it (a docstring in Python) saying what it does and returns, nothing more. Keep it in sync when the function changes, and add one to every new function. Test methods named as a sentence and engine stubs in the tests are exempt.
- Inside a function, comment only a non-obvious WHY (hidden engine constraint, workaround, subtle invariant). No commented-out code, no TODO markers, no debug leftovers.
- Self-documenting names. Functions are small and do one thing. Prefer guard clauses over deep nesting.
- Follow the existing style: 4 space indentation, double quotes, `local` for everything that is not part of the public namespace, constants in `UPPER_SNAKE_CASE` at the top of the file, one module per file under the `MaelstromMusic.<Area>.<Module>` hierarchy, `require` lines at the top.
- Wrap calls into engine APIs that can fail in `MaelstromMusic.Safe.call` and report through `MaelstromMusic.Log.write`. Do not swallow errors silently.
- Folder names are lowercase. Documentation uses GitHub callouts (`> [!NOTE]`, `> [!IMPORTANT]`, `> [!CAUTION]`) and tables, matching the existing README.
- Keep files at about 150 lines at most, split a larger module into submodules by concern.
- Keep the scope of a change exactly what was asked. No drive-by refactors.
- Never use an em dash or a spaced hyphen as a clause connector in code, docs, commit messages or PR text.

Lua runs on Kahlua (a Lua 5.1 style VM embedded in the game), not stock Lua:

- Java collections are zero based and accessed with `:size()` and `:get(i)`.
- You cannot assign to a public Java field (`obj.field = value` throws). Use a method.
- Avoid `next()`. Use `pairs` with an early return instead.
- `ZombRand(a, b)` excludes `b`.
- `getCore():getOptionMusicVolume()` is an integer from 0 to 10, divide by 10 before passing it to FMOD.
- A mod toggle or "Quit to Menu" reloads the entire Lua VM and wipes every Lua table. State that must survive lives on Java singletons.

## Working method

1. Analyse first. For a bug or a non-trivial feature, investigate, then present findings and a short plan, and wait for confirmation before editing. Small, precisely scoped edits do not need ceremony.
2. Do not guess engine behaviour. Decompile the game and read the bytecode (see "Decompiling the game"). Do not hesitate to do this, it is how most real root causes were found.
3. After a fix, state its blast radius on the other audio systems (radios, backgrounds, main menu). Several early fixes regressed other systems.
4. Check @docs/ENGINE_NOTES.md "Approaches that failed" before proposing a design, to avoid repeating a dead end.
5. Syntax check every edited Lua file: `luac5.1 -p <file>`, and run every `lua5.1 tools/lua-tests/<name>_test.lua` from the repository root (stubbed engine, assertions on the logic, `TRACE=1` prints the state at each step to compare two versions of a refactor). Anything about sound is checked with `tools/fmod-lab`, and end to end with `tools/game-harness`, which runs the real game unattended and measures its output (both views, see its README). Then verify in game and read the console log.

## Decompiling the game

The game is a Java application and its API is not documented. When behaviour is unclear, read the engine. The tooling is a JDK (`jdk-openjdk` on Arch Linux) and `binutils`.

```bash
# locate the game jar: <steam-library>/steamapps/common/ProjectZomboid/projectzomboid/projectzomboid.jar
# steam libraries are listed in ~/.local/share/Steam/steamapps/libraryfolders.vdf
JAR=<path to projectzomboid.jar>

javap -p -c -cp "$JAR" zombie.SoundManager | less        # bytecode of one class
javap -p -cp "$JAR" fmod.fmod.FMODSoundEmitter           # members only
unzip -p "$JAR" zombie/SoundManager.class | strings      # string constants of a class
strings <game dir>/natives/libfmod.so | grep -i flac     # which codecs the native audio library contains
```

To find which class uses a string or event name, scan the jar for it with a short script (read every `.class` entry from the zip and test for the bytes). The vanilla Lua sources are plain text under `projectzomboid/media/lua/` and the vanilla sound scripts under `projectzomboid/media/scripts/`, grep them freely.

Write scratch material (extracted classes, throwaway scripts) outside the repo.

## Git and GitHub workflow

Every `feat` or `fix` has its own issue, its own branch and its own pull request.

- Branch from an up to date `main`, named `<type>/<short-slug>`, for example `feat/bgm-gap-setting` or `fix/tv-pickup-sound`. Types: `feat`, `fix`, `docs`, `refactor`, `perf`, `chore`.
- Commit messages follow Conventional Commits: `type(scope): imperative summary`, lowercase, at most 72 characters, no trailing period. Scopes in use: `playback`, `backgrounds`, `mainmenu`, `deaths`, `scanner`, `addons`, `frequency`, `options`, `workshop`, `docs`. Add a body when the why is not obvious.
- Keep commits atomic and small: roughly 200 changed lines at most per commit. If a change is larger, split it into a logical series (for example engine change, then UI, then docs).
- A pull request that changes what players see adds an entry under `## [Unreleased]` in `CHANGELOG.md`. Never edit `workshop.txt` by hand, change `workshop/description.md` or `workshop/item.json` and run `python3 tools/workshop/build.py build` (`python3 -m unittest discover -s tools/workshop/tests` checks it is up to date).
- A pull request links its issue (`Closes #<n>`), summarises the change and lists the in game steps used to verify it. One concern per pull request.
- Never add a `Co-Authored-By` trailer, and never add a "Generated with Claude Code" line or any similar attribution, in commits or pull request descriptions.
- Line endings are LF. If every file suddenly shows as modified, it is a line ending problem, normalise it instead of committing the noise.
- Run `git commit`, `git push` and `gh` commands only when explicitly asked to in the current session. Apart from the sync script described below, never write into the Steam Workshop or the local game mod folders.
- The repository is public. Do not commit usernames, home directory paths, machine names, tokens or personal information. Use `~` and placeholders in docs.

## Local development and Workshop layout (Linux)

- The game user directory is `~/Zomboid`. Workshop upload staging items live in `~/Zomboid/Workshop/<item>/` and mirror this repository root: `workshop.txt`, `preview.png`, `Contents/mods/<mod id>/{42,common}`. `~/Zomboid/Workshop/ModTemplate` is the reference layout.
- Subscribed Workshop items are installed under `<steam-library>/steamapps/workshop/content/108600/<workshop id>/mods/<mod id>/`.
- The active mod list is `~/Zomboid/mods/default.txt`. Logs are `~/Zomboid/console.txt` and `~/Zomboid/Logs/`.
- A mod ID must exist only once. If the maintainer is subscribed to their own published item, unsubscribe it (or disable it) while testing a local copy, otherwise two copies with the same ID compete.
- Never symlink a mod into `~/Zomboid/Workshop` or `~/Zomboid/mods`. The game resolves mod directories with `getCanonicalFile()` when it loads scripts, so a mod reached through a symlink loses its script files and its sounds stay silent (see @docs/ENGINE_NOTES.md).
- Edit in this repository and deploy by copying `Contents/`, `workshop.txt` and `preview.png` into `~/Zomboid/Workshop/<item>/` as real files, with the sync script kept in the parent workspace folder outside the repository (`sync-mods.sh`). Versions up to 1.1.2 generated `GeneratedRadios.txt` and `_radios_manifest.txt` in the mod folder, leftovers survive a sync and are no longer read by the mod.
- Releases go through the `justfile`: `just release` is a dry run, `just release --publish` publishes to the Steam Workshop, then tags and creates the GitHub release, and `just release --github-only` finishes one whose GitHub step failed. Only publish when the maintainer asked for it. The upload is exported from the committed files. The game's own uploader fails on this machine (ADR 0010). Steps in `tools/workshop/README.md`.
- Always keep the game folder in sync: run the sync script after every change to the working tree (an edit, a branch switch, a merge, a pull), and finish a task by running it from an up to date `main`. The maintainer must never have to ask for it, and a task is not done while `sync-mods.sh status` reports a missing or symlinked item.

## Related repositories

Sibling folders next to this repository hold the addons that depend on it: `maelstroms-music-fallout-radio-addon`, `maelstroms-music-rdr-addon`, `maelstroms-music-tlou-addon` and a throwaway `testaddon`. They contain only JSON and audio, no Lua. Keep the addon API (`apiVersion` in the marker file) backward compatible, and bump it deliberately when the contract changes.
