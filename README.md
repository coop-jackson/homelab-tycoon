# Homelab Tycoon
trailer:
https://youtu.be/smqHVyXo-ag
---
A single-player linear progression style tycoon game. 
Game engine: Godot 4.7.2.
Fully made with Claude Opus 5.6

![The garage with two racks, and the services page open](docs/screenshots/garage.jpg)

![The data center in the evening](docs/screenshots/data-center.jpg)

## Play

Double-click `Play.bat`. The first start prepares files and takes a little longer.

The game saves every in-game day and when you quit. Each world is its own file in
`%APPDATA%\Godot\app_userdata\Homelab Tycoon\worlds`. Removed worlds move to the `removed` folder there. The save before that is kept as `save.json.bak`.
A save that cannot be read is kept as `save-damaged-...json` and the backup is loaded instead.

## Change the game

- `Edit.bat` opens the project in Godot.
- Prices, hardware, services, problems and achievements are plain text in `data/`.
- Places on the city map, and how you travel there are in `data/city.json`.
- Colors and light strips for racks and desks are in `data/colors.json`.
- Paintings (titles, colors, sizes) are in `data/art.json`, furniture and rugs in `data/decor.json`.
- Clothes and colors for people are in `data/looks.json`, their lines in `data/chatter.json`.
- Pets and their coats are in `data/pets.json`. What stands in a new place is in `data/rooms.json` (`things`).
- `docs/CODE_GUIDE.md` explains what every folder and file does, and where to look for what.
- `docs/DESIGN.md` holds the design and roadmap. `CHANGELOG.md` lists what changed.

## Tests

```
godot --headless --path . -s tests/run_tests.gd     rules
godot --headless --path . -s tests/ui_smoke.gd      real clicks through the interface
godot --headless --path . -s tests/pacing_bot.gd    a bot plays 150 days and prints milestones
godot --headless --path . -s tests/human_bot.gd     plays slowly like a person and reports in real minutes
```

## Sound

`tools/make_audio.py` builds every sound and music track from scratch (needs Python with numpy and
scipy, and ffmpeg). Run it after changing a sound, then open the project once so Godot imports the files.
Volumes and the music order are in `data/audio.json`.

## Credits

Music and sound effects: made for this game by `tools/make_audio.py`. No samples or outside recordings.

Fonts: Nunito, Patrick Hand (SIL Open Font License). Icons: Lucide (ISC).
Licence texts are next to the files in `assets/`.

## Build a standalone game

Install the export templates once in Godot (Editor, Manage Export Templates), then:

```
godot --headless --path . --export-release Windows
```

The result is one file, `build/windows/HomelabTycoon.exe`, that runs without Godot.
