# 0011 Sounds registered in memory

Status: Accepted, seen working in game on 42.23 with `tools/game-harness`.

## Context

Until 1.1.2 the scanner wrote a sound script (`GeneratedRadios.txt`) and a manifest into the mod folder with `getModFileWriter`, then asked the game to reload sound files. Project Zomboid 42.23 removed `getModFileWriter` from every class of the game jar, so a new install had no sound at all (`sound '...' isn't registered`), while installs with an earlier script kept working. Before that, a changed script only played after a second start of the game.

## Decision

- `shared/SoundRegistry.lua` builds each sound with `GameSoundScript.new():Load(name, block)` and hands it to `GameSounds.OnReloadSound`, both exposed to Lua. Nothing is written to disk.
- `GameSounds.Reset` drops every sound, so playback asks `SoundRegistry.ensure(name)`, which registers a known sound again.
- Sounds are named `MaelstromTrack_<station>_<index>`. A leftover script of an older version still loads at boot with `BroadcastTrack_` names and must not override the new entries.

## Rejected

- `ScriptManager.ParseScript`: its mode argument, `ScriptLoadMode`, is not exposed to Lua.
- Writing the script elsewhere with `getFileWriter`: it writes under the `Lua` folder of the user directory, which the game does not load scripts from.

## Evidence

Read from the 42.23 jar: no `getModFileWriter`, `GameSounds` and `GameSoundScript` are exposed, `addSound` replaces a sound of the same name, `Reset` clears the list and the map. The blocks built by `Scanner/Script.lua` were parsed and registered with the game's own classes outside the game, including file names with spaces, brackets and dashes.

## Consequences

The manifest, the schema version and `reloadSoundFiles` are gone. Leftover files of older versions are harmless for playback, but the game still includes a leftover script in its multiplayer content check.
