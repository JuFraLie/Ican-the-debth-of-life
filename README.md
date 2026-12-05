# Ican: The Depth of Life

A 2D side-view survival horror prototype made in Godot 4.7.2.

Repository: <https://github.com/JuFraLie/Ican-the-debth-of-life.git>

Raka has one dive to earn Rp 800.000 for his child's surgery. The dive starts
in warm blue water at noon, but the clock is hidden. At **9:00** the sun drops
behind the sea and the moon takes over, and at **9:30** something comes up from
the dark. Earn the money and leave before then.

> **Placeholder art warning:** the diver, spear gun, fish and boat are still
> plain blocks with no animation. Rocks, coral and kelp are now natural
> seafloor scenery, but the real art pass is still to come.

## Run it

1. Open the project folder in Godot 4.7.2.
2. Press **F5** (the main scene is `scenes/main.tscn`).

Or from a terminal:

```bash
godot --path .
```

## Controls

| Input | Action |
| --- | --- |
| **WASD** | Swim |
| **Mouse** | Aim the spear gun |
| **Left click / Space** | Fire the harpoon |
| **R / Right click** | Reel the spear cable in |
| **Shift** | Fast kick (more noise) |
| **H** | Hold still and hide |
| **T** | Torch on/off (limited battery) |
| **E** | Unload catch at the boat, then board (hold ~8 s to pull the cord) |
| **R** | Dive again from an ending screen |

There is no oxygen meter and no digital clock. The light is the clock: noon is
warm and bright, the deep is near-black, and the sun becomes the moon at 9:00.

## The 10-minute dive

The run lasts about 10 real minutes. A hidden counter runs the whole time.

| Hidden time | Event |
| --- | --- |
| 0:00 | Noon. Warm, blue, cozy at the surface. |
| 9:00 | The sun becomes the moon; the water darkens quickly. |
| 9:30 | The monster begins to hunt. |
| 10:00 | The run is over. |

Swimming too deep (190 m or below) wakes the monster **early**. Once the hunt
starts you have about 40 seconds to reach the boat before Ending 3.

## The three endings

| Ending | Trigger |
| --- | --- |
| **Ending 1 — You Got the Money** | Reach the boat with at least Rp 800.000. |
| **Ending 2 — Not Enough** | Reach the boat with less than Rp 800.000. |
| **Ending 3 — Eaten** | The hunt catches you before you board. |

There is no drowning ending and no oxygen failure. Only money, the sea, and the
thing below.

## What is in the slice

- A much bigger ocean to explore: about **390 m wide** and **230 m deep**.
- 2D side-view swimming with inertia, drag, belt weight and camera follow.
- One hidden 10-minute clock: sun to moon at 9:00, hunt at 9:30, deep water wakes it early.
- Depth zones: Shallows, Reef, Drop-off, Abyss.
- **Mouse-aimed harpoon with a simulated cable.** The line has verlet physics:
  it sags when slack and snaps straight when taut. There is no automatic reload.
- A speared fish is **hooked, not caught**. It bolts away and pays the cable
  out. Hold **R / right click** to reel it in; the line drags on the diver and
  the fish is only landed when it reaches you.
- **The Sea King**, a huge flat-shaded monster, rises during the hunt and
  physically chases the diver. Touching it ends the run.
- 105 catchable fish across four depth bands, with size and depth value bonuses.
- The hunt blacks out the sea instantly, but **the flashlight keeps its full
  strength** — it is the only thing that still cuts through the dark.
- Flat colour bands instead of gradients; irregular rock, coral and kelp
  silhouettes instead of floating platform blocks.
- Belt weight slows the swimmer; catch is only money once unloaded at the boat.
- Interruptible 8-second boat escape.
- Three endings only: got the money, not enough, eaten.
- Warm, cozy surface light; dark, oppressive deep water and night.
- Threat still drives mood (fish scatter, vignette closes in) but no longer
  changes the hunt clock.

## Current scope limits

The Sea King has a placeholder body built from flat shapes: it chases and eats,
but has no attack animation or audio yet. Wounded-fish struggles, audio and the
real art pass are not implemented.

## Development keys

| Key | Effect |
| --- | --- |
| **F1** | Toggle debug overlay (hidden clock, threat, hunt time, depth, torch) |
| **F2** | Debug: add Rp 100.000 to the boat (to test endings) |
| **F4** | Debug: force the hunt to start now |

These only work in debug builds and should be removed or gated before shipping.

## Editing the world in the editor

The world is now assembled from real scene nodes instead of being built in
code. Open `scenes/main.tscn` and you can select everything directly:

| Node | What you edit there |
| --- | --- |
| `Rocks` | Editable rock scatter: seed, count, size range and colours. Visual only and rooted to the seabed. |
| `SeafloorLife` | Kelp and coral counts, depth ranges, colours and heights. Also visual only. |
| `BottomFog` | Seabed haze height, colour and opacity. Follows the floor shape automatically. |
| `Boat` | The hull block and its warm light live in `scenes/world/boat.tscn`. |
| `FishSpawner` | The full fish **roster**, spawn **seed**, count per species and depth ranges. Turn **spawn_on_ready** off to place fish by hand. |
| `Player` | Speed, drag, spear range, cable length, reel speed, flashlight battery and more are exported on `player.tscn`. |
| `BeamLayer/Beam` | Flashlight glow strength and colour. It stays visible when night or the hunt turns the sea black. |
| `SeaKing` | Chase speed, contact radius, spawn offset and body size/colour are exported. |
| `Seabed` | Floor shape and collision, driven by the shared `WorldSettings` resource. |
| `HUD` | Every label and panel is a node in `scenes/ui/hud.tscn`; move or restyle them freely. |

Shared tuning is in two resources you can open in the inspector:

- `resources/world_settings.tres` — world bounds, seabed depth profile, pixels
  per metre.
- `resources/game_tuning.tres` — night time, hunt time, deep-water trigger,
  threat rates, money tiers and depth value bonuses.

`main.gd` now only runs the dive rules (exit, endings, night light). It no
longer creates world geometry.

## Project layout

```text
scenes/
  main.tscn               the whole world as editable nodes
  player.tscn             CharacterBody2D, camera, torch, visual, gun, cable
  ui/hud.tscn             editable HUD labels and panels
  world/
    boat.tscn             boat hull + warm light
    monster.tscn          the Sea King
    fish.tscn             one fish block (also hand-placeable)
resources/
  world_settings.tres     shared world size + floor profile
  game_tuning.tres        shared clock/threat/economy tuning
scripts/
  main.gd                 dive rules, night light, boat exit, endings
  player/
    swim_controller.gd    2D movement, harpoon state, hook/reel, torch
    diver_visual.gd       one-block player placeholder
    spear_gun.gd          one-block mouse-aimed gun placeholder
    spear_cable.gd        verlet rope + spear tip (real cable physics)
  systems/
    controls.gd           runtime input map
    game_clock.gd         hidden clock and noon/night phase
    game_tuning.gd        shared tuning resource type
    threat.gd             threat mood + 9:30 hunt + deep-water trigger
    economy.gd            money, tiers, catch value, deposit
  ui/hud.gd               HUD behaviour for the hud.tscn nodes
  world/
    world_settings.gd     shared world-size resource type
    seabed.gd             floor polygon + collision from WorldSettings
    rock_scatter.gd       irregular seabed rocks, rooted to the floor
    seafloor_life.gd      kelp and coral scenery, no collision
    bottom_fog.gd         seafloor haze layer, follows the floor profile
    fish_spawner.gd       scatters the editable fish roster
    fish.gd               one-block fish; flees, then runs once hooked
    monster.gd            the Sea King: flat-shaded chaser
    water_surface.gd      one-block surface
    boat.gd               static boat block
docs/GDD.md               living design document
```

## Debug validation

Smoke-tested with Godot 4.7.2 headless: hook, cable payout, reeling, landing,
missed-shot return, sun-to-moon phase at 9:00, deep-water hunt trigger, the Sea King
chase and contact ending, and all three endings. Visuals were checked through
desktop screenshots.

## Next step

Give the Sea King an attack beat and audio, add wounded-fish struggles and the
first sound pass. Art stays placeholder until the loop is proven.
