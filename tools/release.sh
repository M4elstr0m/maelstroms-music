#!/usr/bin/env bash
# usage: tools/release.sh [--dry-run|--publish|--github-only]
# Releases the version of mod.info to the Steam Workshop and GitHub. The default --dry-run checks everything and
# prepares the Workshop update without submitting it. --publish is only for an explicit go ahead of the maintainer.
# --github-only finishes a release whose Workshop upload succeeded but whose tag or GitHub release failed.
set -euo pipefail

mode="${1:---dry-run}"
case "$mode" in --dry-run | --publish | --github-only) ;; *) echo "unknown mode $mode" >&2; exit 2 ;; esac

cd "$(dirname "$0")/.."
version="$(sed -n 's/^modversion=//p' Contents/mods/maelstroms-music/42/mod.info)"
tag="v$version"

# Prints the name of the stage about to run.
step() { printf '\n== %s\n' "$*"; }
# Stops the release with a reason.
fail() { echo "release: $*" >&2; exit 1; }

step "checks for $tag"
[ -z "$(git status --porcelain)" ] || fail "the working tree has uncommitted changes"
just test
gh auth status >/dev/null 2>&1 || fail "gh is not logged in"
if [ "$mode" != --dry-run ]; then
    [ "$(git branch --show-current)" = main ] || fail "releases are made from main"
    git fetch -q --tags origin
    git merge-base --is-ancestor origin/main HEAD || fail "origin/main has commits that main does not"
    git push -q --dry-run origin main || fail "GitHub refuses a push"
fi
if [ "$mode" = --publish ]; then
    ! git rev-parse -q --verify "refs/tags/$tag" >/dev/null || fail "tag $tag already exists, bump the version"
    ! gh release view "$tag" >/dev/null 2>&1 || fail "GitHub already has a release $tag"
fi
python3 tools/workshop/live_page.py

if [ "$mode" != --github-only ]; then
    step "upload folder from the committed files"
    staging="$(mktemp -d)"
    trap 'rm -rf "$staging"' EXIT
    git archive HEAD Contents workshop.txt preview.png | tar -x -C "$staging"

    step "Steam Workshop, dry run"
    PZ_STAGING="$staging" python3 tools/workshop/steam_publish.py
    python3 tools/workshop/build.py changenote --version "$version" --plain
fi

title="$(python3 tools/workshop/build.py github-release --title)"
if [ "$mode" = --dry-run ]; then
    step "dry run"
    echo "nothing submitted, tagged or pushed. GitHub would get tag $tag and release \"$title\""
    exit 0
fi

if [ "$mode" = --publish ]; then
    step "Steam Workshop, publishing"
    PZ_STAGING="$staging" python3 tools/workshop/steam_publish.py --submit
fi

step "tag and GitHub release"
git rev-parse -q --verify "refs/tags/$tag" >/dev/null || git tag -a "$tag" -m "$tag"
git push -q origin main
git push -q origin "refs/tags/$tag"
gh release view "$tag" >/dev/null 2>&1 ||
    gh release create "$tag" --verify-tag --latest --title "$title" --notes "$(python3 tools/workshop/build.py github-release)"
echo "released $tag"
