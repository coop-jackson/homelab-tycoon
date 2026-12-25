# Homelab Tycoon

A single-player tycoon game about growing a home lab from a spare laptop into a data center.
Built with Godot 4.7.2.

![The garage with two racks, and the services page open](docs/screenshots/garage.jpg)

![The data center in the evening](docs/screenshots/data-center.jpg)

## Play

Double-click `Play.bat`. The first start prepares files and takes a little longer.

| Control | Action |
|---|---|
| Left click | Select, place, stroke the pet, say hello |
| Shift + left click | Place, then buy and place another |
| Right click | Cancel, deselect |
| Right or middle mouse drag | Spin and tilt the camera |
| W A S D | Pan |
| Q, E (hold) | Spin the camera. The two round arrows on screen do the same |
| Mouse wheel | Zoom |
| R | Rotate furniture while placing. Paintings follow the mouse along the walls |
| Enter | While placing hardware: put all of it into free spots |
| F | Look at the selected object, or at the whole room |
| X or Delete | Put the selected object in the inventory. Works for everything that came with a room, too |
| B, I, V, J, U, T, C | Shop, boxes, services, offers, upgrades, awards, finances |
| M | City map: buy the next place and travel there. Wheel zooms, drag moves the map. Left, right and Enter work there too |
| Space | Pause |
| 1 to 5 | The five buttons at the bottom: shop, services, offers, upgrades, map |
| +, - | Faster, slower |
| F1 to F6 | Light: Golden Hour, Rainy Evening, Fresh Morning, Rosy Afternoon, Autumn Breeze, Snowy Night |
| H | Hide or show the interface |
| F11 | Full screen |
| F12 | Take a picture for the album and your Pictures folder |
| Esc | Cancel placing, close panel, menu |

A gamepad works too, from the title screen on. The settings show what its buttons do.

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
