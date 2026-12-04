# Ican: The Depth of Life

A 2D side-view survival horror prototype made in Godot 4.7.2.

Repository: <https://github.com/JuFraLie/Ican-the-debth-of-life.git>

Raka has one dive to earn Rp 800.000 for his child's surgery. The dive starts
at the surface at noon, in blue water. The deeper he goes, the more the catch
is worth, the darker the water gets — and the sooner the thing in the Abyss
comes up to meet him.

> **Placeholder art warning:** every visual is a temporary block or rectangle
> (diver, boat, fish, rocks, ledges). They are intentionally ugly and easy to
> replace with real assets later.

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
| **A / D** | Swim left / right |
| **W / S** | Swim up / down |
| **Shift** | Fast kick (more oxygen, more noise) |
| **H** | Hold still and hide |
| **T** | Torch on/off (limited battery) |
| **Space / Left click** | Throw the spear |
| **E** | Unload catch at the boat, then board (hold ~8 s to pull the cord) |
| **R** | Dive again from an ending screen |

There is no digital clock. Watch the light and listen to the radio. The boat
prompt appears when you are near the surface under it.

## What is in the slice

- 2D side-view swimming with inertia, drag, weight and camera follow.
- Starts at the surface at noon, in blue water; the descent gets much darker
  with depth.
- One dive from noon to night: **7:00** sunset, hunt at **9:30** at the latest.
- Depth zones: Shallows, Reef, Drop-off, Abyss, each pulling the hunt earlier.
- Oxygen clock (90 s at rest), surface refill, tunnel vision and drowning.
- Threat: zone rate + sprint noise, hiding relief, earlier hunt time.
- Interruptible 8-second boat escape and two ending families (leave / caught).
- Radio story beats at 3:00 and 6:00, sunset message, hunt warning.
- Procedural seabed with a shallow shelf and drop-off, floating ledges, block
  boat with lantern.
- **Playable catch loop:** 20 fish across Zones 1–3, one tethered-range spear,
  2.4 s reload, catch value with size/depth bonus, belt weight slowing the
  swimmer, and unloading at the boat for money.
- Spear shots add threat; missing still makes noise.
- Minimal HUD: money, surgery target, belt, depth, zone, return estimate,
  oxygen and spear state.
- All art is placeholder blocks; see the warning above.

## Current scope limits

The Sea King, spear-line retrieval and wounded-fish states are **not playable
yet**. The monster's pressure is present through Threat and the hunt, but there
is no creature body or attack to see.

## Development keys

| Key | Effect |
| --- | --- |
| **F1** | Toggle debug overlay (clock, threat, exact hunt time, oxygen, torch) |
| **F2** | Debug: add Rp 100.000 to the boat (to test endings) |
| **F4** | Debug: force the hunt to start now |

These only work in debug builds and should be removed or gated before shipping.

## Project layout

```text
scenes/
  main.tscn              empty Node2D; main.gd builds the world
  player.tscn            CharacterBody2D, camera, torch, diver visual
scripts/
  main.gd                world assembly, clock/sky, boat exit, endings
  player/
    swim_controller.gd   2D movement, oxygen, depth zones, torch
    diver_visual.gd      procedural diver drawing
  systems/
    controls.gd          runtime input map
    game_clock.gd        dive clock and phases
    threat.gd            threat accumulation and hunt trigger
    economy.gd           money, tiers, catch value, deposit
  ui/hud.gd              minimal HUD, intro, radio, endings, vignette
  world/
    fish.gd              placeholder fish: data, flee behaviour, spear hit
    water_surface.gd     one flat animated surface line
    boat.gd              bobbing boat
docs/GDD.md              living design document (2D, v0.2)
```

## Debug validation

The slice was smoke-tested with Godot 4.7.2 headless: intro, dive to the reef,
forced hunt, boat escape, ending screen and drowning. Rendering was checked
through desktop screenshots.

## Next step

The money loop works, so the next layer is danger: the Sea King silhouette and
attack, wounded-fish struggles and blood, spear-line retrieval, and then the
first audio pass. Art stays placeholder until the loop is proven.
