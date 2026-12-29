"""Fails when the live Workshop page is not one this repository published, so a release never wipes a hand edit.

usage: python3 tools/workshop/live_page.py

Reads the page through Steam's public API (no login) and compares it with workshop.txt as committed in every
version tag and in the working tree.
"""
import difflib
import json
import re
import subprocess
import sys
import urllib.parse
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import sources

DETAILS_URL = "https://api.steampowered.com/ISteamRemoteStorage/GetPublishedFileDetails/v1/"


def normalise(text):
    """Removes the differences Steam introduces: line endings and surrounding blank space."""
    return text.replace("\r\n", "\n").strip()


def is_ours(live, published):
    """Whether the live description is one of the descriptions this repository published."""
    return normalise(live) in {normalise(text) for text in published}


def live_description(item_id):
    """The description of the Workshop item as Steam serves it now."""
    query = urllib.parse.urlencode({"itemcount": 1, "publishedfileids[0]": item_id}).encode()
    with urllib.request.urlopen(DETAILS_URL, query, timeout=30) as response:
        details = json.load(response)["response"]["publishedfiledetails"][0]
    if "description" not in details:
        sys.exit(f"Steam returned no description for item {item_id}")
    return details["description"]


def git(*arguments):
    """Output of a git command in the repository, or None when it fails."""
    result = subprocess.run(["git", "-C", str(sources.ROOT), *arguments], capture_output=True, text=True)
    return result.stdout if result.returncode == 0 else None


def published_descriptions(mod_id):
    """The descriptions of the working tree and of every version tag, newest first."""
    texts = [sources.WORKSHOP_TXT.read_text(encoding="utf-8")]
    for tag in (git("tag", "--list", "v*", "--sort=-creatordate") or "").split():
        text = git("show", f"{tag}:workshop.txt")
        if text and "description=" in text:
            texts.append(text)
    return [sources.published_description(text, mod_id) for text in texts]


def main():
    mod_id = re.search(r"^id=(.+)$", sources.MOD_INFO.read_text(encoding="utf-8"), re.MULTILINE).group(1).strip()
    live = live_description(sources.load_item()["id"])
    published = published_descriptions(mod_id)
    if is_ours(live, published):
        print("the live Workshop page is one this repository published")
        return
    changes = difflib.unified_diff(normalise(published[0]).split("\n"), normalise(live).split("\n"),
                                   "this repository", "live on Steam", lineterm="", n=1)
    print("\n".join(changes))
    sys.exit("the Workshop page was edited on Steam, copy the edit into workshop/description.md first")


if __name__ == "__main__":
    main()
