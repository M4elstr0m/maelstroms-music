# Workshop publishing tools

One source for the Workshop page and one for the change notes, so nothing is copied by hand into the game's uploader. Python 3, standard library only.

| Source (edit this) | Generates |
| ------------------ | --------- |
| `workshop/description.md` (Markdown subset) | the `description=` lines of `workshop.txt` (Steam BBCode) |
| `workshop/item.json` (id, title, tags, visibility) | the other fields of `workshop.txt` |
| `CHANGELOG.md` (Keep a Changelog layout) | the Workshop change note, the GitHub release notes, a check against `mod.info` |

`workshop.txt` is generated and committed, never edit it by hand.

## Publishing a release

1. Move the entries of `## [Unreleased]` in `CHANGELOG.md` under a new `## [X.Y.Z] - YYYY-MM-DD` heading and set `modversion` in `mod.info` to `X.Y.Z`. `python3 tools/workshop/build.py draft` lists the merged `feat` and `fix` commits since the last tag as a starting point.
2. Edit `workshop/description.md` if the page changes (the roadmap, for example), then `just build`.
3. Merge that into `main`, with the Steam client running and `gh` logged in.
4. `just release` is a dry run: it runs the tests, checks GitHub and the live Workshop page, prepares the Steam update without submitting it and prints the change note.
5. `just release --publish` publishes the Workshop update, then tags `vX.Y.Z`, pushes and creates the GitHub release. It stops before tagging if Steam refuses the update.
6. If Steam accepted but a GitHub step failed, `just release --github-only` finishes it.

The upload folder is exported from the committed files, so the files the game generates and anything uncommitted never reach the Workshop, and the game may stay open. `just release` refuses to run when the live page matches no version this repository published (`live_page.py`), which means it was edited on Steam: copy the edit into `workshop/description.md` first.

## The Markdown subset

Steam does not understand Markdown, so the converter accepts a small subset and fails with a line number on anything else.

| Write | Becomes |
| ----- | ------- |
| `# A`, `## B`, `### C` | `[h1]`, `[h2]`, `[h3]` |
| `**bold**`, `*italic*`, `_italic_` | `[b]`, `[i]` |
| `` `code` `` | bold (Steam has no inline code) |
| `[text](url)`, `![alt](url)` | `[url=...]`, `[img]` (an image inside a link works) |
| `- item`, `* item`, `1. item` | `[list]` and `[olist]` with `[*]` |
| `- [x] item`, `- [ ] item` | an item starting with a check mark or an empty box |
| `---` | `[hr][/hr]` |
| `> quote` | `[quote]` |
| fenced block | `[code]` |
| `\*` `\[` `\]` | the literal character |

Line breaks are kept exactly as written, so there is no paragraph reflow. A blank line ends a list or a quote. Tables, nested lists and HTML are rejected.

## What the game's uploader does (verified in `WorkshopSubmitScreen.lua` and `SteamWorkshopItem`)

- `workshop.txt` is read for `id`, `title`, `description` (one `description=` line per line), `tags` (`;` separated), `visibility` (`public`, `friendsOnly`, `private`, `unlisted`) and `version`. Lines starting with `#` or `//` are comments.
- The uploader shows those values in editable fields and rewrites `workshop.txt` from them before uploading, in the order `version`, `id`, `title`, `description`, `tags`, `visibility`, which is the order `build.py` writes, so the file only differs after an upload if a field was edited in the dialog. Edit the sources instead and run `build` again.
- There is no change note key. The change note can only be typed or pasted into the dialog.
- On upload the game appends `Workshop ID: <id>` and `Mod ID: <id>` lines to the description. Do not write them in `description.md`.
- The uploaded folder is `<item>/Contents` and the preview is `<item>/preview.png`. Valid tags are the lines of `media/WorkshopTags.txt` in the game folder, and `build.py` rejects any other.
- Whether Steam renders BBCode in the change note field is not documented. If it shows the tags literally, use `changenote --plain`.

## Publishing without the game's dialog

The game's uploader asks for a confirmation through an operating system message box before it does anything (`TinyFileDialogs`, "WARNING: Steam Workshop upload requested!"). Inside the Steam Linux runtime that box most likely never appears, the call returns false and the screen says "error requesting Steam to update the item" without a single Steam request being made (reasoning and evidence in [ADR 0010](../../docs/adr/0010-workshop-page-from-single-sources.md)). `steam_publish.py` makes the same Steam calls through the game's own `libsteam_api.so` and the Steam session that is logged in (no password), then submits and prints Steam's `EResult` (1 is OK, anything else is Steam's reason).

`just release` runs it for you. By hand:

1. Put the files to upload in a folder and point `PZ_STAGING` at it. Without it the folder written by `sync-mods.sh release maelstroms-music` is used, and the script refuses one holding `GeneratedRadios.txt` or `_radios_manifest.txt`.
2. `python3 tools/workshop/steam_publish.py` is a dry run: it prints the item, the title and the sizes, prepares the update and submits nothing.
3. `python3 tools/workshop/steam_publish.py --submit` publishes the title, description (with the `Workshop ID` and `Mod ID` lines the game would append), tags, visibility, content, preview and the change note of the `mod.info` version. Only the changed files are transferred. It exits with an error when Steam refuses.

`PZ_NATIVES` points at the game's `natives` folder when the game is not in the default Steam library. SteamCMD is not used.

## The GitHub release

The page of a release keeps one strict layout, kept in `workshop/github-release.md` (four centred headings: the version and item title, the tagline, the star request, the Workshop link) with no changelog in the body. `build.py github-release` prints the body and `--title` prints the title (`v<mod.info version> - <item title>`). `just release` creates it from these, marked as the latest.
