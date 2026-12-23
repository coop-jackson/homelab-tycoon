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

## Resources

| Resource | Comes from | Limits |
|---|---|---|
| Cores | Computers and servers | Hosting, leasing |
| Storage (TB) | Drives, NAS, storage shelves | Backups, archives |
| GPUs | GPU rigs and servers | AI and rendering |
| Network (Mbps) | Internet plan | Everything sold |
| Power (W) | Room and circuit | How much can be placed |
| Cooling (W) | Room, fans, AC | Going over slows the lab and causes overheating |
| Your time | One job at a time | Gigs compete with repairs |
| Reputation | Uptime | How many customers want you |

If something fails and capacity drops below what was sold, affected services earn less and reputation falls.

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
| 2 | Garage | Open-frame rack, 1U and 2U servers | Playable |
| 3 | Basement | 42U cabinets, GPU servers, in-row cooling | Playable |
| 4 | Office suite | Staff, network switches, backup generator | Planned |
| 5 | Warehouse | Rack rows, hot and cold aisles, solar | Planned |
| 6 | Data center | Multiple halls, regions, enterprise deals | Planned |

## Problems

Random events with a cause the player can prepare for.

| Problem | Effect | Prevention |
|---|---|---|
| Drive failure | One device offline | Automatic Backups |
| System crash | One device offline | None, it happens |
| Overheating | One device offline | Cooling |
| Tripped breaker | Whole lab offline | Stay under 85% power |
| Power flicker | Whole lab offline | UPS |
| Internet outage | Network down | Clears by itself, or pay |
| Traffic attack | Half speed | Firewall |
| Bad update | One service down | Automatic Updates |
| Cat on the keyboard | One device offline | Leave the bedroom |
| Noise complaint | Reputation drops | Soundproofing |
| Water leak | One device offline | Planned |

## Camera and controls

Overview camera. WASD pans, Q and E rotate, the mouse wheel zooms. Everything else is point and click.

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
| | Changing weather | |

Room designs and lights are defined in `src/world/styles.gd`, bedroom decoration in `src/world/rooms.gd`,
weather in `src/world/atmosphere.gd`, interfaces in `src/ui/designs.gd` and `src/ui/layouts.gd`.

## Architecture

| Folder | Role |
|---|---|
| `data/` | All balance numbers and text as JSON. Change the game without touching code |
| `src/core/` | Rules only, no graphics. Runs without a window, so it can be tested |
| `src/world/` | 3D rooms, models, camera, placement, art styles |
| `src/ui/` | Interface |
| `tests/` | Automated tests, a bot that plays the game to check pacing, and a screenshot tool |

## Roadmap

| Version | Content |
|---|---|
| 0.1 | Foundation: full loop, three rooms, four art drafts |
| 0.2 | Cozy style with moods, interface designs, sound, story events, settings |
| 0.3 | Office suite: staff, network switches, generator |
| 0.4 | Warehouse and data center, enterprise contracts |
| 0.5 | Rivals, seasons, more achievements and story chains |
| 0.9 | Balance pass, controller support, Windows build |
