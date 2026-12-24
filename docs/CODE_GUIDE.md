# Code guide

What every folder and file does, and how they work together. No Godot knowledge needed.

Contents: [The big picture](#the-big-picture) · [What happens when you click](#what-happens-when-you-click) ·
[Folders](#folders) · [Files](#files) · [Where do I find ...?](#where-do-i-find-) ·
[Reading the code](#reading-the-code) · [Trying a change](#trying-a-change)

## The big picture

The game has three layers and one file that connects them.

```
                    src/main.gd
          starts everything, runs the clock
          /              |               \
   src/core           src/world         src/ui
   THE RULES          THE ROOM          THE BUTTONS
   money, services,   3D models,        panels, menus,
   problems, saves    people, camera    pop-ups
         \               |               /
          `---- both read the rules ----'
                         |
                       data/
           prices, names and texts as plain text
```

- **The rules know nothing about pictures.** `src/core/sim.gd` is the entire game as numbers. It can be
  played without a window, which is how the tests and the test bots work.
- **The room and the interface never change numbers themselves.** They call a function of the rules, for
  example `sim.buy("nas")`, and draw what comes out.
- **Numbers and texts are not in the code.** They are in `data/`, so balancing the game means editing text files.
- **Almost nothing is an image file.** Furniture, rooms, people, streets and patterns are built from simple shapes by code.

## What happens when you click

Buying a NAS and putting it on the desk:

1. `src/ui/drawer.gd` draws the Shop. Its button calls `buy` in `src/ui/hud.gd`.
2. `hud.gd` calls `sim.buy("nas")`. `src/core/sim.gd` looks up the price in `data/hardware.json`, checks the
   money, takes it, and puts a NAS into your boxes.
3. `hud.gd` tells `src/world/world.gd` to start placing. The free spots begin to glow.
4. You click a spot. `world.gd` works out which one and calls `sim.mount(...)`.
5. `sim.gd` sends the signal `layout_changed`. Everyone who listens reacts: `world.gd` builds the model with
   the help of `src/world/models.gd`, `src/audio.gd` plays a sound, and the panels show new numbers.

Time passing works the same way: `main.gd` calls `sim.advance(hours)` every frame, and `sim.gd` adds income,
moves customers, runs down repairs and rolls the dice for problems.

## Folders

| Folder | What is in it |
|---|---|
| `src/core/` | The rules: money, hardware, customers, problems, goals, saving |
| `src/world/` | Everything in 3D: rooms, furniture, people, the cat, weather, camera |
| `src/ui/` | Everything flat on top: panels, buttons, menus, messages |
| `data/` | Prices, names, texts and probabilities as JSON text files |
| `shaders/` | Small programs for the graphics card: surfaces, water, blinking lights |
| `scenes/` | One nearly empty scene that starts `src/main.gd` |
| `assets/` | Sounds, music, fonts and icons |
| `tests/` | Automatic checks, bots that play the game, and a tool that takes pictures |
| `tools/` | The script that makes all sounds and music |
| `docs/` | This guide, the design document, and pictures of the looks |
| `build/` | The finished `.exe`, when you make one. Not in Git |
| `.godot/` | Godot's own working files. Not in Git, comes back by itself |

Next to many files there is a second one ending in `.uid` or `.import`. Godot makes these. Leave them alone.

## Files

### Top folder

| File | What it does |
|---|---|
| `Play.bat` | Starts the game |
| `Edit.bat` | Opens the project in the Godot editor |
| `project.godot` | Project settings: name, version, window size |
| `export_presets.cfg` | How the Windows and Linux versions are built |
| `README.md` | Controls and short instructions |
| `CHANGELOG.md` | What changed in every version |

### `src/` : the connection

| File | What it does |
|---|---|
| `main.gd` | Start here. Creates the rules, the room and the interface, runs the clock, saves and loads, switches looks |
| `audio.gd` | Music, effects and the hum of the lab. Watches the lab and plays what fits |
| `photographer.gd` | Takes the album pictures of big moments, without the interface in them |

### `src/core/` : the rules

| File | What it does |
|---|---|
| `sim.gd` | The whole game as numbers. Its sections, in order: Time, Capacity, Money, Customers and services, Leases and gigs, Problems, Shop and placement, Upgrades and rooms, Goals and achievements, Saving, Time away |
| `story.gd` | Story events with choices, and the effects that last for some days |
| `energy.gd` | Your own power: panels, turbines, generators, batteries, and what they do to the bill |
| `bench.gd` | The data sheet of every machine, and better parts for it |
| `bank.gd` | Loans |
| `reviews.gd` | What customers write about the lab |
| `content.gd` | Reads the files in `data/` and hands them out |
| `surfaces.gd` | Wallpaper, wall paint and floors: what is owned, and what each room shows |
| `pets.gd` | Which pet lives in the lab, and the texts in `data/` for animals other than a cat |
| `fixtures.gd` | Things a place comes with (bed, workbench, posters): where they are now, what was put away |
| `colors.gd` | The color and the light strip of racks, desks and coolers |
| `makers.gd` | Paintings and unique furniture: turns a short code into a thing with a name, a maker and a price |
| `looks.gd` | What a person can look like, and random people |
| `worlds.gd` | The list of saved worlds and their backups |
| `album.gd` | The pictures that belong to a world |
| `geo.gd` | The dotted world map and where cities are on it |

### `src/world/` : the room in 3D

| File | What it does |
|---|---|
| `world.gd` | The 3D view: builds the lab from the rules, moves the camera, turns clicks into placing and selecting |
| `glow.gd` | The light around the thing under the mouse, the selected one, and what is being placed. Also lets them move a little |
| `dress.gd` | Puts those colors and light strips on the finished shapes |
| `kit.gd` | Building blocks for models: boxes, cylinders, materials, screens |
| `sculpt.gd` | Building blocks for round and colorful shapes, used for people and decor |
| `models.gd` | Every computer, shelf and rack |
| `rooms.gd` | Walls, floor and windows of all rooms, and the decoration of the bedroom, garage and basement |
| `rooms_late.gd` | Decoration of the office suite, the warehouse and the data center |
| `rooms_styled.gd` | What the room designs (Den, Loft, Toybox) change in the later rooms |
| `city_model.gd` | The city on the map as a 3D model |
| `city_parts.gd` | Houses, towers and trees for it |
| `road_model.gd` | The road of the ride, the taxi and the trucks |
| `stage.gd` | A 3D picture with its own light, for the map and the ride |
| `outside.gd` | Everything around the room, and what hides when it would be in the way |
| `outside_places.gd` | What stands around each of the six rooms: streets, houses, trees |
| `outside_models.gd` | The shapes of houses, trees, fences and cars |
| `outside_paint.gd` | Puts thousands of small shapes into a few large ones, so it stays fast |
| `traffic.gd` | Cars, buses, bikes, the train and birds |
| `passerby.gd` | People on the sidewalk |
| `power_models.gd` | Solar panels on the roof, turbines and batteries in the yard |
| `styles.gd` | The list of room designs and lights with their colors |
| `atmosphere.gd` | Rain, dust, sunbeams, snow, fog and picture quality |
| `daylight.gd` | Evening, night and morning |
| `pet_model.gd` | Builds the pet: cat, dog, rabbit, fox or penguin, in its coat |
| `builtin.gd` | The same things in the 3D view: picking, moving, what is in the way |
| `people.gd` | Everyone in the room together: free floor, ways to walk, who does what |
| `person.gd` | One person: decides what to do next and acts it out |
| `person_model.gd` | The body of a person and how it bends |
| `cat.gd` | What the pet does: sleep, wander, sit on machines |
| `robot.gd` | Dusty, the robot vacuum |
| `decor.gd` | One piece of decor and its moving parts |
| `decor_models.gd` | What every piece of decor looks like |
| `pieces.gd` | Furniture just for looks, rugs, framed paintings, and pieces from the gallery that are built from a number |
| `wall_space.gd` | Finds out where a wall is free, so pictures do not cover windows and shelves |
| `decor_use.gd` | What people and the cat can do with decor |

### `src/ui/` : the interface

| File | What it does |
|---|---|
| `hud.gd` | The screen during the game: money, meters, main buttons, problem cards, messages |
| `drawer.gd` | The side panel with all its pages: Shop, Services, Offers, Upgrades, Finances, Awards |
| `spec_sheet.gd` | The data sheet of a machine and its better parts |
| `decor_page.gd` | The decor section of the shop: furniture, paintings, rugs, one of a kind |
| `turntable.gd` | A small stage that turns, for the character page and the pet page |
| `pet_page.gd` | Choose the pet and its coat |
| `swatches.gd` | The dots for color and light on the page of a selected thing |
| `surface_page.gd` | Walls and floors in the decor section, held up against the room while the mouse is over them |
| `power_page.gd` | The page about power: grid, solar panels, batteries |
| `menu.gd` | Title screen, pause menu, list of worlds, new world, album |
| `layouts.gd` | Where the parts sit in each of the four interface designs |
| `designs.gd` | The list of interface designs |
| `ui_kit.gd` | How panels, buttons and labels look. Everything flat is made here |
| `bar.gd` | One meter |
| `guide.gd` | The arrow for the first goals, and the character's explanations |
| `event_card.gd` | The card in the middle of the screen for story events |
| `bubbles.gd` | Speech bubbles |
| `effects.gd` | Money pops, name tags at the mouse, fading between rooms |
| `moving.gd` | Runs the city map, the ride and the welcome in the right order |
| `city_map.gd` | The city map: places to buy, and offices in other cities |
| `travel.gd` | The ride to a new place |
| `arrival.gd` | The welcome in a new room |
| `confetti.gd` | Paper in the air |
| `character_editor.gd` | Dressing the character |
| `settings_panel.gd` | Sound and picture settings |
| `gamepad.gd` | Playing with a gamepad: the pointer in the room, the frame that jumps between buttons, what every button does |
| `pad_view.gd` | What can be seen of it: frame, pointer, small pictures of its buttons, explanations |
| `pad_art.gd` | Draws the buttons, and the picture of the gamepad in the settings |
| `map_view.gd` | The world map with your offices in other cities |
| `thumbs.gd` | Draws the small pictures in the Shop |

### `data/` : numbers and texts

| File | What is in it |
|---|---|
| `hardware.json` | Computers, drives and GPUs: price, cores, storage, watts |
| `parts.json` | What is inside every machine, the better parts, and what the words mean |
| `power.json` | Solar panels, turbines, generators and batteries |
| `furniture.json` | Desks, racks, fans, air conditioning |
| `decor.json` | Decor and how much comfort it gives |
| `colors.json` | Colors and light strips for furniture |
| `surfaces.json` | Walls and floors: colors, pattern, price |
| `art.json` | Paintings with their titles, colors, sizes, and the words for names in the gallery |
| `services.json` | What you can sell: services, leases and gigs, with prices and demand |
| `specialties.json` | The choices when a line of business levels up |
| `city.json` | Places on the city map, addresses, and what is said on moving day |
| `rooms.json` | The six rooms: size, price, power, cooling, how often things break |
| `upgrades.json` | Internet plans and lab upgrades |
| `staff.json` | Employees and their wages |
| `sites.json` | Offices in other cities |
| `incidents.json` | Problems: what they stop, how long a repair takes, what it costs |
| `events.json` | Story events, their choices and results |
| `goals.json` | The list of goals, in order, with rewards |
| `achievements.json` | Awards |
| `rivals.json` | The competitors in the ranking |
| `seasons.json` | What spring, summer, autumn and winter change |
| `pets.json` | The animals and their coats |
| `looks.json` | Skin, hair and clothes, with colors |
| `chatter.json` | What people say |
| `reviews.json` | What customers write |
| `tips.json` | Explanations the character gives once |
| `steps.json` | When the buttons and meters of the interface appear in a new game |
| `outside.json` | How many cars and people are out, and when |
| `audio.json` | Volumes, the music, and what is heard outside of each place |

### `shaders/` : surfaces

| File | What it does |
|---|---|
| `surface.gdshader` | Furniture and nearly everything else |
| `pattern.gdshaderinc` | The patterns the others use: planks, bricks, tiles, carpet |
| `room.gdshader` | The walls and the floor of the room |
| `room_flat.gdshader` | The same on the cards in the shop |
| `wallpaper.gdshaderinc` | How the wallpapers and floors from the shop are drawn |
| `outside.gdshader`, `outside_glow.gdshader`, `outside_puff.gdshader` | The world outside: walls and grass, light at night, smoke and leaves |
| `person.gdshader` | Skin, hair and clothes |
| `strip.gdshader` | Light strips on furniture |
| `screen.gdshader` | Computer screens |
| `led.gdshader` | Blinking lights |
| `art.gdshaderinc` | How the 20 kinds of paintings are drawn |
| `art.gdshader` | Paintings on the wall and rugs on the floor |
| `art_flat.gdshader` | The same paintings in the shop |
| `decor_glow.gdshader` | Lamps and the arcade game |
| `decor_water.gdshader` | The fish tank and other water |
| `ground.gdshader` | The soft background under the room |
| `marker.gdshader` | The glowing free spots while placing |
| `halo.gdshader`, `mark.gdshader`, `gleam.gdshader` | The line of light around a thing, the mark that keeps the line outside, and the shine on the thing itself. Used by `glow.gd` |
| `city.gdshader`, `city_water.gdshader` | Houses, streets and the river of the city |
| `backdrop.gdshader` | The sky behind the ride |
| `iris.gdshader` | The circle that opens and closes between two scenes |
| `shine.gdshader` | Light of street lamps and headlights |
| `sketch.gdshader` | The pencil look of the map in the notebook design |
| `finish.gdshader` | The last touch on the picture: darker corners, color balance |

### `assets/`, `scenes/`, `tools/`, `docs/`

| File | What it does |
|---|---|
| `scenes/main.tscn` | The scene Godot opens first. It only holds `src/main.gd` |
| `assets/audio/` | Sound effects (`.wav`) and music (`.ogg`), all made by `tools/make_audio.py` |
| `assets/fonts/`, `assets/icons/` | Fonts and icons with their licence texts |
| `tools/make_audio.py` | Makes every sound and song from scratch, in Python |
| `tools/spec.png` | A picture of the frequencies in the music, from checking it |
| `docs/DESIGN.md` | The idea, the rules in words, and the roadmap |

### `tests/` : checks and helpers

| File | What it does |
|---|---|
| `run_tests.gd` | Checks the rules: over a thousand small questions like "does selling pay half the price?" |
| `ui_smoke.gd` | Plays the first minutes with real clicks and looks for anything that does not react |
| `pacing_bot.gd` | A bot plays 150 days as well as it can. Shows how fast the game can go |
| `monkey.gd` | Clicks and presses keys at random and looks for script errors |
| `human_bot.gd` | A bot plays slowly and makes mistakes like a person. Shows how the game feels in real minutes |
| `outside_check.gd` | Used by `run_tests.gd`: makes sure no house or tree ever covers the room |
| `screenshots.gd` | Takes pictures of any room, panel or time of day |

## Where do I find ...?

| I want to ... | Look in |
|---|---|
| change a price or a name | the matching file in `data/` |
| make problems rarer | `problem_rate` in `data/rooms.json`, and `incident_rate()` in `src/core/sim.gd` |
| make days longer or shorter | `HOURS_PER_SECOND` in `src/main.gd` |
| see how income is calculated | `income()` in `src/core/sim.gd` |
| see how many customers come | `market()` in `src/core/sim.gd` |
| add a computer | an entry in `data/hardware.json`, and its shape in `src/world/models.gd` |
| add a better part for a machine | an entry in `data/parts.json`. No code needed |
| add a pet or a coat | an entry in `data/pets.json`. A new kind of animal also needs a shape in `src/world/pet_model.gd` and sounds |
| add a wallpaper or a floor | an entry in `data/surfaces.json`. A new pattern goes into `shaders/wallpaper.gdshaderinc` |
| add a solar panel or generator | an entry in `data/power.json`, and its shape in `src/world/power_models.gd` |
| change what stands around a room | `src/world/outside_places.gd` |
| change when a button appears | `data/steps.json` |
| add a story event | an entry in `data/events.json`. No code needed |
| change a goal | `data/goals.json` |
| change what a button does | search its text in `src/ui/drawer.gd` or `src/ui/hud.gd` |
| change the camera | the section "Camera" in `src/world/world.gd` |
| change what happens under the mouse | `_look_under_mouse()` in `src/world/world.gd` for the room, `_step_spring()` in `src/ui/city_map.gd` for the map |
| change what a button of the gamepad does | `_down()` in `src/ui/gamepad.gd`, and its words in `src/ui/pad_art.gd` |
| change colors of the interface | `src/world/styles.gd` and `src/ui/designs.gd` |
| see what is saved | the section "Saving" in `src/core/sim.gd` |

## Reading the code

The language is GDScript, Godot's own. It looks a lot like Python.

| You see | It means |
|---|---|
| `var money := 60.0` | A value that changes. `:=` works out the type by itself |
| `const MAX_JOBS := 4` | A value that never changes |
| `func buy(type):` | A function |
| `signal layout_changed` | An announcement. Others can listen with `.connect(...)` |
| `layout_changed.emit()` | The announcement is made |
| `preload("res://src/...")` | Uses another file. `res://` is the project folder |
| `_name` | For use inside this file only |
| `## text` | An explanation of the line or function below it. Every file starts with one |

A good order for a first read: `data/hardware.json`, then `src/core/content.gd` (short), then `income()` and
`buy()` in `src/core/sim.gd`, then `src/main.gd`.

Any text editor works. In Godot (`Edit.bat`) the files are in the panel at the lower left, and Ctrl + click on
a name jumps to where it is defined.

## Trying a change

1. Edit a file and save it.
2. Start `Play.bat`.
3. If something is wrong, Git shows what changed (`git diff`) and brings a file back (`git restore path/to/file`).

A comma too many in a JSON file stops the game from starting. The Godot editor shows the file and the line.
