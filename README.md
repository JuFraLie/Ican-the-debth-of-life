# Ican: The Depth of Life

A 2D side-view survival horror prototype made in Godot 4.7.2.

Repository: <https://github.com/JuFraLie/Ican-the-debth-of-life.git>

Raka has one dive to earn Rp 800.000 for his child's surgery. The dive starts
in warm blue water at noon, but the clock is hidden. At **6:00** the sea turns
to night, and at **9:30** something comes up from the dark. Earn the money and
leave before then.

> **Placeholder art warning:** every single visual is one plain block with no
> animation — the diver, the spear gun, fish, boat, rocks, ledges and surface.
> They are intentionally ugly and are meant to be replaced one at a time with
> real assets later.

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
warm and bright, the deep is near-black, and night falls at 6:00.

## The 10-minute dive

The run lasts about 10 real minutes. A hidden counter runs the whole time.

| Hidden time | Event |
| --- | --- |
| 0:00 | Noon. Warm, blue, cozy at the surface. |
| 6:00 | The sea turns to night; the water darkens quickly. |
| 9:30 | The monster begins to hunt. |
| 10:00 | The run is over. |

Swimming too deep (100 m or below) wakes the monster **early**. Once the hunt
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

- A much bigger ocean to explore: about **390 m wide** and **150 m deep**.
- 2D side-view swimming with inertia, drag, belt weight and camera follow.
- One hidden 10-minute clock: 6:00 night, 9:30 hunt, deep water wakes it early.
- Depth zones: Shallows, Reef, Drop-off, Abyss.
- **Mouse-aimed harpoon with a simulated cable.** The line has verlet physics:
  it sags when slack and snaps straight when taut. There is no automatic reload.
- A speared fish is **hooked, not caught**. It bolts away and pays the cable
  out. Hold **R / right click** to reel it in; the line drags on the diver and
  the fish is only landed when it reaches you.
- **The Sea King**, a huge flat-shaded monster, rises during the hunt and
  physically chases the diver. Touching it ends the run.
- 76 catchable fish across four depth bands, with size and depth value bonuses.
- Flat colour bands instead of gradients; chunky blocks and pillars for
  landmarks. No smooth shader glow.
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

## Project layout

```text
scenes/
  main.tscn              empty Node2D; main.gd builds the world
  player.tscn            CharacterBody2D, camera, torch, visual, gun, cable
scripts/
  main.gd                world assembly, light/night, boat exit, endings
  player/
    swim_controller.gd   2D movement, harpoon state, hook/reel, torch
    diver_visual.gd      one-block player placeholder
    spear_gun.gd         one-block mouse-aimed gun placeholder
    spear_cable.gd       verlet rope + spear tip (real cable physics)
  systems/
    controls.gd          runtime input map
    game_clock.gd        hidden 10-minute clock and noon/night phase
    threat.gd            threat mood + 9:30 hunt + deep-water trigger
    economy.gd           money, tiers, catch value, deposit
  ui/hud.gd              minimal HUD, intro, radio, endings, vignette
  world/
    fish.gd              one-block fish; flees, then runs once hooked
    monster.gd           the Sea King: flat-shaded chaser
    water_surface.gd     one-block surface
    boat.gd              static boat block
docs/GDD.md              living design document
```

## Debug validation

Smoke-tested with Godot 4.7.2 headless: hook, cable payout, reeling, landing,
missed-shot return, 6:00 night phase, deep-water hunt trigger, the Sea King
chase and contact ending, and all three endings. Visuals were checked through
desktop screenshots.

## Next step

Give the Sea King an attack beat and audio, add wounded-fish struggles and the
first sound pass. Art stays placeholder until the loop is proven.
