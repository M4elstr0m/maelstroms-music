# Game harness

Runs the real game unattended and measures what the mod actually plays, so a change can be checked without playing.

```bash
python3 tools/game-harness/run.py --view vanilla
```

A run takes a few minutes. It builds a throwaway user folder (`~/.cache/maelstroms-music-lab`, passed to the game with `-cachedir`), starts the game on a virtual KWin display, sends only the game's audio streams to a silent PulseAudio null sink, and records that sink. A test mod (`mod/mmharness`) starts a new sandbox world, spawns a car and goes through each audio system; a test addon plays a different pure tone for each, so they are easy to find in the recording. `~/Zomboid` is only read.

| Phase | What happens | Expected |
| - | - | - |
| `menu` | main menu theme | heard |
| `background` | adaptive soundtrack with no radio on | heard |
| `car_inside`, `car_again` | driver seat, car radio on | heard |
| `car_outside` | a few tiles from the car | heard with stereo safe positioning; without it, can be silent on PulseAudio (ADR 0009) |
| `held` | portable radio in hand | heard |
| `radio_on`, `radio_tuned` | radio placed in the world, switched on then retuned through the radio actions | heard |
| `tv_on`, `tv_tuned` | television placed in the world, the same way | heard |
| `death` | game over music | heard |

The `_stereo` phases repeat the device ones with stereo safe positioning on. The radio window is also opened on the placed devices and their presets are printed. Not covered: walls and floors (muffling), multiplayer, and range.

| Option | Values |
| - | - |
| `--view` | `vanilla` (no Viewpoint), `first`, `third`, `isometric` (Viewpoint views) |
| `--stereo` | `off`, `on`, `both` |
| `--mods` | `minimal`, `real` (the list enabled in `~/Zomboid`), or extra mod ids |
| `--without` | mod ids to leave out |
| `--contents` | another `Contents` folder, for example an exported older commit |

Needs Linux with a running Steam client, `kwin_wayland`, `pactl`, `parec`, `xdotool`, `ffmpeg` and `numpy`. `PZ_DIR` points at the game when it is not in the default library. ZombieBuddy mods run with the approvals already given in `~/.zombie_buddy`; a mod that still waits for approval stalls the run, leave it out with `--without`, the harness never approves anything.
