# Homelab Tycoon: design document

Working title. Single player, PC, 3D overview camera, tycoon.

## Pitch

You have a spare laptop, an external drive and a bedroom. Turn them into a home lab, sell what it
can do, and spend the money on a bigger one. There is no finish line: the goal is always the next
room, the next rack and a larger daily income.

## Core loop

1. **Buy** hardware and place it in the room.
2. **Offer** services or lease raw capacity to tenants.
3. **Earn** passive income every hour the lab is healthy.
4. **Fix** what breaks, using money or time.
5. **Expand** into better hardware, then into the next room.

## Design rules

- **Real words, simple rules.** Hardware uses real names (NAS, UPS, 1U). Each has one plain sentence
  and one optional "nerd note". Nobody needs outside knowledge to play.
- **Five numbers run the lab:** cores, storage, network, power and heat, plus GPUs for one path.
- **No dead ends.** Debt slows the player down but never ends the game. Gigs always bring in cash.
- **Every problem has two answers:** pay now, or spend time.
- **No filler.** A card shows a name, numbers and a button. It has a line of text only when that line helps to decide
  (what it does, what is missing). Stories, jokes and explanations wait in the tooltip. No instructions on screen for
  things that a mouse pointer over an object already shows.
- **Things explain themselves.** Whatever can be clicked reacts to the mouse: a line of light, a small move, a hand as pointer
  and a quiet tick. Machines come a little out of the rack, the cat stretches, people look up, places on the map jump.
  What is held is green where it fits and red where it does not. A second click on the map button leads back.

## Resources

| Resource | Comes from | Limits |
|---|---|---|
| Cores | Computers and servers | Hosting, leasing |
| Storage (TB) | Drives, NAS, storage shelves | Backups, archives |
| GPUs | GPU rigs and servers | AI and rendering |
| Network (Mbps) | Internet plan, network switches | Everything sold |
| Power (W) | Room, circuit, substation | How much can be placed |
| Cooling (W) | Room, fans, AC, row coolers, chillers | Going over slows the lab and causes overheating |
| Your time | One job at a time | Gigs compete with repairs |
| Reputation | Uptime | How many customers want you |

If something fails and capacity drops below what was sold, affected services earn less and reputation falls.

## Seasons

A year has four seasons of 15 days, starting with spring. Each shows in the weather, on the ground, on
window sills and doors, brings its own story events and changes one small thing:

| Season | Effect |
|---|---|
| Spring | Hosting demand 10% higher |
| Summer | Cooling 15% weaker (announced 3 days before), AI and render demand 10% higher |
| Autumn | Storage demand 10% higher |
| Winter | Cooling 25% better |

Numbers and texts are in `data/seasons.json`.

## Character, clothes and visitors

The character never blocks anything: rules do not wait for it. Clothes are data in `data/looks.json`. An option with
`earn` opens with that award, and stays open in every world (saved in the settings). Locked clothes can be tried on.
Story events can bring `guests`: people of one kind who hop in, look around and leave after about a day. Fast time does
not send them away early, they stay at least half a minute.

## Decor and comfort

Decor is furniture without room for hardware. Each piece brings comfort, repeats count half. Every 6 comfort
make the player's own work and reputation growth 1% faster, up to 10%. It is never required. People and the cat
use what they find: they sit, play, read, water plants, feed fish, and ride the robot vacuum.
Items, numbers and texts are in `data/decor.json`.

The shop has six shelves: furniture, paintings, rugs, walls, floors and "one of a kind".

- **Paintings** are drawn by a shader: 20 motifs, 12 palettes, any number of variations. 24 of them have a fixed title.
  They hang on any wall at any height. `wall_space.gd` reads the finished wall and keeps windows, shelves and pipes free.
  Pictures hide together with their wall. Moving to another place puts them into the boxes.
- **Photos**: every picture in the album has a button "Frame it". It becomes a framed picture ("art:photo.7.12" is picture
  7 from day 12) and is never thrown out of the album from then on.
- **Rugs** lie under everything else and block nobody.
- **Walls and floors** change how the room looks and nothing else: skirting, windows and decoration stay. 17 looks for the
  walls, 13 for the floor, and the one the room came with is always free. Bought once, kept for good, chosen per room
  (`painted` in the save). While the mouse is over a card, the room wears it. Better rooms open better looks, up to a floor
  that costs almost two million. They are patterns in a shader, measured in meters, so they fit every room.
- **Neon signs** say what the player types, up to 16 letters. The words are part of the type ("art:neon.pink.48656c6c6f").
- **Colors and light** for racks, desks, shelves and coolers are on the page of the selected thing, not in the shop. A color
  costs a tenth of the thing, gold twice as much as the thing. `dress.gd` only swaps materials, the shapes stay shared.
- **One of a kind** is a gallery with four paintings and five pieces of furniture that never come back. It changes every
  three days, or at once for a small fee. Most are plain, a quarter is rare, a few are masterpieces with gold in them.
  Prices follow the room, so there is always something to want late in the game.
- The name of a made thing holds everything about it ("art:10.390.5.l.2.1.3"), so a save only stores that name.

## Income paths

Each path levels up from the money it earns. Levels unlock better work and add 6% income each, so
focusing pays off, while mixing spreads the risk.

| Path | Needs | Character |
|---|---|---|
| Hosting | Cores | Steady and forgiving |
| Storage | Terabytes | Low power, slow and safe |
| AI & Render | GPUs | Highest pay, highest heat and cost |
| Leasing | Anything | Fixed contracts for a set number of days |

**Side gigs** are the active option: small cash jobs that use your time.

## Progression

| Stage | Room | Hardware step | Status |
|---|---|---|---|
| 1 | Bedroom | Laptop, mini PC, NAS, mini rack | Playable |
| 2 | Garage | Open-frame rack, 1U and 2U servers, first employee | Playable |
| 3 | Basement | 42U cabinets, GPU servers, in-row cooling | Playable |
| 4 | Office suite | Blade chassis, dense storage, switches, generator, ready-made racks, staff | Playable |
| 5 | Warehouse | Liquid-cooled GPUs, chillers, night crew, solar roof | Playable |
| 6 | Data center | Own substation, research lab, quantum computer | Playable |

**Pace.** `tests/pacing_bot.gd` plays every strategy. The mixed one should reach the basement around day 50,
the office around day 85, the warehouse around day 140 and the data center around day 220.

**How it feels.** `tests/human_bot.gd` plays with 8 to 11 actions per real minute, notices things late and makes
mistakes. A careful player should reach the garage after 12 to 15 real minutes, the basement after 25, the office after 45,
the warehouse after 70 and the data center after about 100 minutes, with something new at least every two minutes in the first half hour.

**First steps.** The first goals have a `guide` in `data/goals.json`: `src/ui/guide.gd` points at the next button or spot
until it is done. It never blocks anything and can be switched off on the goal card. The character explains cores, power,
heat and so on once per world, when they first matter (`data/tips.json`). Goals done early count when they come up, and
`also` lists other ways to reach a goal.

**What limits each stage.** Early on it is cash. From the office on it is power: old hardware is cheap to buy
but draws three times more power for the same work, so the way forward is to replace it. Rent, wages and a
higher power price take 10 to 20% of the income there, and more right after a move.

**Few clicks at scale.** Buying, selling and launching work in steps of 1, 5 or 10. Ready-made racks arrive
filled. "Place all" fills every free spot.

**No end.** In the data center, offices in eight other cities each add a bonus (`data/sites.json`). After the last room, the research lab can be expanded forever, at a rising price, and the last goal
repeats with a higher target.

## The city map and moving

Buying a place and moving there are two steps. `buy_place()` pays the price and hands over the keys (`owned_room`),
`travel()` moves the whole lab, and rent starts with the move. Only the next place can be bought, and there is no way back:
you live in one place at a time. What does not fit goes to the inventory. `homes` remembers the day of every move.
`move_room()` does both at once, for tests and bots.

M opens the map of the city. It shows where you live, what is for sale, what comes later and where you used to live, and a
dotted road along the streets for the journey so far. Time waits while it is open. From the data center on, a globe leads to
the offices in other cities. "Travel there" starts a short ride in a taxi, a van or a truck convoy, at the current hour and
weather, with the player's own character and cat in the window. It can be skipped at any time. The new room is built while the
screen is covered, then a slow look around, a card with everything that is new, and paper in the air.

| File | Role |
|---|---|
| `data/city.json` | Name of the city, places on the map, addresses, texts of the map, the ride and the welcome |
| `src/ui/moving.gd` | Runs map, ride and welcome in the right order. `main.open_map()` opens it from anywhere |
| `src/ui/city_map.gd`, `src/ui/travel.gd`, `src/ui/arrival.gd` | The three screens |
| `src/world/city_model.gd` | The city as a 3D model, laid out by rules from a fixed random number |
| `src/world/road_model.gd` | The road between two places, the vehicles and what is on their roofs |
| `src/world/city_parts.gd`, `shaders/city.gdshader` | Houses, towers and trees for both. Every kind of shape is drawn in one go |
| `src/world/stage.gd` | A 3D picture with its own light and weather |

## Own power

`src/core/energy.gd`, `data/power.json`. Every source has one number: its watts averaged over a year. That number raises the
limit of the room and never changes, so a cloudy week cannot switch anything off. Sun and wind count for 35% without
batteries and in full with enough of them. Season, weather and time of day only change how much of the bill is saved.
What is left over is sold for a third of the price. Everything moves along to the next room.

## Data sheets and parts

`src/core/bench.gd`, `data/parts.json`. The data sheet is for reading. Parts change numbers, and they are bought once per
model, so nobody opens forty servers by hand. They reward staying with one kind of machine.

## Prices, loans and reviews

Prices are set per line of business from level 2 on: low brings 40% more people for 20% less money, high the other way
around. High is right when the lab is full, low when machines stand idle. Loans (`src/core/bank.gd`) are for people who
want to move sooner: one at a time, sized by the income of the last days. Reviews (`src/core/reviews.gd`) say in plain
words what the meters say in numbers.

## Opening up step by step

`data/steps.json` decides when a button or a meter appears. A new game shows money, cores, power and the shop. Nothing
is ever taken away again.

## Staff

People are hired once and paid daily. They live in `data/staff.json`.

| Who | From | What they do |
|---|---|---|
| Part-time Helper | Garage | One repair at a time |
| Technician | Office suite | Two repairs at once, 50% faster |
| Front Desk | Basement | Signs every tenant who fits |
| Sales Lead | Office suite | Launches more units of services you already run, 15% more demand, 10% better lease offers |
| Facilities Manager | Office suite | Power costs 20% less, prevents forklift mishaps |
| Night Crew | Warehouse | Four repairs at once, 150% faster |

## Problems

Fast time slows to normal while a problem waits for an answer (a setting: go on, slow down or pause). A problem nobody
answers for half a day is picked up by the character, so looking away costs money but never the lab.

Random events with a cause the player can prepare for. A precaution stops most of them, and says so,
so that the money feels well spent. Larger rooms have more problems, and repairs there cost more
(`money_scale` in `data/rooms.json`, also used for prices in story events).

| Problem | Effect | Prevention |
|---|---|---|
| Drive failure | One device offline | Automatic Backups |
| System crash | One device offline | None, it happens |
| Overheating | One device offline | Cooling |
| Tripped breaker | Whole lab offline | Stay under 85% power |
| Power flicker | Whole lab offline | UPS or generator |
| Internet outage | Network down | Clears by itself, or pay |
| Traffic attack | Half speed | Firewall |
| Bad update | One service down | Automatic Updates |
| Cat on the keyboard | One device offline | Leave the bedroom |
| Noise complaint | Reputation drops | Soundproofing |
| Water leak | One device offline | Leave the garage and basement |
| Fiber cut | Network down | Second Fiber Line |
| Cooling failure | Half the cooling | Backup Pumps, or spare cooling |
| Power grid fault | Whole lab offline | Diesel Generator |
| Failed audit | Reputation drops quickly | Compliance Binder |
| Forklift mishap | One device offline | Facilities Manager |

## Camera and controls

Overview camera. WASD pans, Q and E rotate, the mouse wheel zooms, M opens the city map. 1 to 5 open the buttons at the bottom,
+ and - change the speed. Everything else is point and click.

On the city map the wheel zooms toward the mouse and a held left button moves the map. The right button only puts a card away, so
nobody leaves the map by accident. Whatever costs money and cannot be sold again, like a color, is tried on first and needs a second click.

**Gamepad.** The left stick moves a pointer through the room, and the camera follows near the edge. In panels, menus and on the
map a frame jumps from button to button instead. The frame, the pointer and the small pictures of buttons only show after a
gamepad was used, and go away when the mouse moves or a key is pressed. The first press only shows where the frame is.

| Button | In the room | While placing | In panels and menus |
|---|---|---|---|
| Left stick | Pointer and camera | Moves it freely | Next button, scrolls lists |
| Right stick | Spin and tilt | Spin and tilt | Spin and tilt beside a panel, scrolls menus, turns the character |
| LT, RT | Zoom | Zoom | Previous and next part of a panel, like Racks in the shop. On the map: zoom |
| LB, RB | Open the last panel | Rotate | Previous and next panel, on the map the next place |
| D-pad | Up and down: game speed. Left and right: the buttons around the room, problems first | One tile, one spot, or 10 cm on a wall | Next button, sliders left and right |
| A | Select, click | Put down | Press |
| B | Deselect | Cancel | Back, close |
| X | Put away what is selected | Fill all free spots | Put away, on the page of a selected thing |
| Y | Pick up and move | Put down and buy another | Data sheet in the shop, Move on the page of a selected thing |
| L3, R3 | Pause, look at the selection | The same | The same |
| Menu | Menu | Menu | Back, or continue the game |
| View | City map | City map | City map, closes it too |

X puts away because the keyboard uses X for that and the buttons in the panels say so. A machine that was picked up with Y goes
back to its old place when the move is cancelled. A single soft vibration marks that something was put down (a setting).

## People

Someone the player dresses up lives in the lab, and employees join from the office on. They walk, type,
repair, drink coffee and pet the cat. They show what the sim is doing but never change it, and no click
ever waits for them. Options and staff outfits are in `data/looks.json`, what they say in `data/chatter.json`.

| File | Role |
|---|---|
| `src/core/looks.gd` | What a look is, checking it, random looks |
| `src/world/person_model.gd` | The body: shapes from `sculpt.gd`, joints, hands and feet that reach for a point |
| `src/world/person.gd` | What one person does and how it moves |
| `src/world/people.gd` | Free floor, ways, places to stand, employees, props |
| `src/ui/character_editor.gd` | Dressing up, used by the menu |
| `src/core/geo.gd`, `src/ui/map_view.gd` | The world map |

**The pet.** A cat, dog, rabbit, fox or penguin, each with several coats (`data/pets.json`). It is chosen for a new world and can be
changed later. It never changes a rule. All texts in `data/` are written about a cat, and `src/core/pets.gd` swaps the words. So a new
animal needs an entry in the data, a shape in `src/world/pet_model.gd` and three sounds in `tools/make_audio.py`.

## Art direction


**Cozy Diorama**: soft beveled shapes, warm light, a room that feels lived in. The other three drafts
from version 0.1 are kept as pictures in `docs/art-styles/` and as code at the Git tag `v0.2.0`.

A new world starts with three choices, saved with that world and changeable later in the menu:

| Room design | Light | Interface |
|---|---|---|
| Warm Study | Golden Hour | Floating Cards |
| Rainy Den | Rainy Evening | Lab OS |
| Fresh Loft | Fresh Morning | Notebook |
| Clay Toybox | Rosy Afternoon | Slim Bar |
| | Autumn Breeze | |
| | Snowy Night | |
| | Changing weather (default) | |

Room designs and lights are defined in `src/world/styles.gd`, bedroom decoration in `src/world/rooms.gd`,
weather in `src/world/atmosphere.gd`, interfaces in `src/ui/designs.gd` and `src/ui/layouts.gd`.

**Rooms.** Each one has its own floor, walls and jokes: the office has a skyline and a coffee corner, the
warehouse a forklift, the data center a wall of screens and the first laptop behind glass. Decoration sits on the
two back walls and on tiles listed in `data/rooms.json`, because walls that face the camera are hidden.

**What comes with a place** belongs to the player, too: every bed, poster, plant and forklift can be moved or put away. Only windows,
doors, beams, pipes and fuse boxes stay. In the room builders `Kit.fix()` and `kit.own()` mark such a thing. Its id must stay the same between
versions, because saves refer to it. Notes about what was moved are kept per place (`src/core/fixtures.gd`), and nothing of it
moves to the next place.

**Outside.** Every room stands in its own surroundings: a house in a quiet street, the garage next door, a cellar
below the street, a high floor in the city, an industrial yard with a railway, and a data center at the edge of the city.
Cars, people, dogs and trains pass by, windows and street lamps light up in the evening. The room stays the star: the
surroundings are calmer and paler, and whatever would stand between the camera and the room sinks into the ground.

| File | Role |
|---|---|
| `src/world/outside.gd` | Builds the surroundings, hides what is in the way, evening light, `roof_spots()` and `yard_spot()` |
| `src/world/outside_places.gd` | What stands where, for each room |
| `src/world/outside_models.gd` | Houses, trees, cars and street furniture, made with `outside_paint.gd` |
| `src/world/traffic.gd`, `src/world/passerby.gd` | Everything that moves |
| `data/outside.json` | How much traffic, and when people are out |

## Architecture

| Folder | Role |
|---|---|
| `data/` | All balance numbers and text as JSON. Change the game without touching code |
| `src/core/` | Rules only, no graphics. Runs without a window, so it can be tested |
| `src/world/` | 3D rooms, models, camera, placement, art styles |
| `src/ui/` | Interface |
| `src/world/rooms_late.gd` | Interiors of the office, warehouse and data center |
| `tests/` | Automated tests, a bot that plays the game to check pacing, and a screenshot tool |

Two things keep large labs fast. The rules keep totals over all hardware and count again only after a change
(`sums()` in `sim.gd`). The 3D view merges the parts of each model into one mesh that all copies share
(`model()` in `kit.gd`), so a server is one object instead of thirty.

## Roadmap

| Version | Content | Status |
|---|---|---|
| 0.1 | Foundation: full loop, three rooms, four art drafts | Done |
| 0.2 | Cozy style, interface designs, sound, story events | Done |
| 0.3 | Office, warehouse, data center, staff, specialties, character, worlds and room designs | Done |
| 0.4 | Seasons, nights, decor, photo album, guided first steps, more story chains, faster start | Done |
| 0.5 | Room designs for all rooms | Done |
| 0.6 | More clothes, some earned with awards, more activities, visitors, world map | Done |
| 0.7 | Calmer and simpler after real play, world outside, city map, own power, data sheets and parts, prices, loans | Done |
| 0.8 | Paintings, rugs, new furniture, gallery, fewer words, more late events, balance of the late game | Done |
| 0.9 | Gamepad, walls and floors, framed photos, everything reacts to the mouse | Done |
| 1.0 | Final balance and fixes after more real play | Next |
