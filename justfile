set shell := ["bash", "-euo", "pipefail", "-c"]

# List the recipes
default:
    @just --list

# Syntax check, unit tests and generated page check
test:
    find Contents tools -name '*.lua' -print0 | xargs -0 -n1 luac5.1 -p
    for suite in tools/lua-tests/*_test.lua; do lua5.1 "$suite" >/dev/null || { lua5.1 "$suite"; exit 1; }; done
    python3 -m unittest discover -q -s tools/workshop/tests
    python3 tools/workshop/build.py check

# Regenerate workshop.txt from the sources in workshop/
build:
    python3 tools/workshop/build.py build

# Copy the mods into the game folder (sync script of the workspace folder)
sync:
    ../sync-mods.sh

# Run the real game unattended and measure what the mod plays (view: vanilla, first, third, isometric)
harness view="vanilla" *args:
    python3 tools/game-harness/run.py --view {{ view }} {{ args }}

# Release the version of mod.info to Steam and GitHub. A dry run unless mode is --publish
release mode="--dry-run":
    bash tools/release.sh {{ mode }}
