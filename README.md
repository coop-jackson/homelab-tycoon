# Homelab Tycoon

A single-player tycoon game about growing a home lab from a spare laptop into a data center.
Built with Godot 4.7.2.

## Play

Double-click `Play.bat`. The first start prepares files and takes a little longer.

| Control | Action |
|---|---|
| Left click | Select, place |
| Right click | Cancel, deselect |
| W A S D | Pan |
| Q, E | Rotate the camera |
| Mouse wheel | Zoom |
| Middle mouse drag | Look around |
| R | Rotate furniture while placing |
| Space | Pause |
| 1, 2, 3 | Game speed |
| F1 to F4 | Switch art style draft |
| Esc | Close panel, menu |

The game saves every in-game day and when you quit.

## Change the game

- `Edit.bat` opens the project in Godot.
- Prices, hardware, services, problems and achievements are plain text in `data/`.
- `docs/DESIGN.md` holds the design and roadmap. `CHANGELOG.md` lists what changed.

## Tests

```
godot --headless --path . -s tests/run_tests.gd     rules
godot --headless --path . -s tests/ui_smoke.gd      real clicks through the interface
godot --headless --path . -s tests/pacing_bot.gd    a bot plays 150 days and prints milestones
```

## Sound

`tools/make_audio.py` builds every sound and music track from scratch (needs Python with numpy and
scipy, and ffmpeg). Run it after changing a sound, then open the project once so Godot imports the files.
Volumes and the music order are in `data/audio.json`.

## Credits

Music and sound effects: made for this game by `tools/make_audio.py`. No samples or outside recordings.

Fonts: Nunito, Chakra Petch, Bangers, Jersey 15 (SIL Open Font License). Icons: Lucide (ISC).
Licence texts are next to the files in `assets/`.

## Build a standalone game

Install the export templates once in Godot (Editor, Manage Export Templates), then:

```
godot --headless --path . --export-release Windows
```

The result is one file, `build/windows/HomelabTycoon.exe`, that runs without Godot.
