# Ican — Asset List

What still needs to be made. The harpoon and boats still use flat placeholder
shapes, and audio is procedural placeholder SFX. The hand-drawn sketch UI,
character portraits, ending illustrations, cutout diver parts, spear gun, Ikan
Raja Laut, all fish illustrations and seabed rocks/seaweed have been delivered.

Character portraits live in `assets/character art/` (`raka.png`, `docter.png`,
`emma.png`). Cropped versions in `assets/character art/processed/`
(`raka_intro.png`, `doctor_intro.png`, `emma_intro.png`) are used in the
dialogue intro only; they are not yet wired into gameplay.

## Player & Gear

| Asset | Needed for |
| --- | --- |
| Raka (diver, in his twenties) | Side-view swimmer: idle, swim, sprint, aim, fire, reel, hurt/death. Wired as a cutout rig in `scenes/player.tscn` using the cut parts in `assets/player/processed/` (`torso`, `pelvis`, `head`, `leg_upper_1/2`, `leg_lower_1/2`, `arm_upper_1/2`, `arm_lower_1/2`). The rig is a Happy Wheels-style 2D ragdoll: 11 rigid bodies (circle head, box chest/pelvis, upper/lower arms and legs) joined by 10 angle-limited revolute joints, simulated in meters by `scripts/player/ragdoll_2d.gd` (PBD rigid-body solver, shared negative collision filter group per character, optional breakable joints, ground contact) and animated by `scripts/player/diver_visual.gd`. Parts draw back-to-front with far limbs behind the gun, torso/head/pelvis in the middle and near limbs in front, mirroring cleanly when aiming left. The redo drives every layer of movement: steering torso spring (`body_angle`, `turn_rate`), thrust-and-drag acceleration with counter-heading scaling, stroke-phase surge and glide/stun/carry/tether/reel speed shaping in `scripts/player/swim_controller.gd`; layered chest/pelvis lean and kick wave, split core/limb water drag and acceleration inertia, kick surge, recoil/tether bracing, alternating flutter-kick IK, cursor-tracking head and stun droop in `scripts/player/diver_visual.gd`; and two-bone arm IK pins both hands to the spear gun grip and support in every state. See [RAGDOLL_MANUAL.md](RAGDOLL_MANUAL.md) for a beginner-friendly step-by-step guide to reproducing the rig, solver, holds, mirroring and tests. |
| Spear gun | Handheld gun that aims with the mouse. Wired into `scenes/player.tscn` using `assets/speargun/processed/speargun.png` (cropped, straightened and flipped from `assets/speargun/speargun.png`); the sprite rolls smoothly to flip vertically when aiming left, with a vertical deadzone, exponential smoothing and spawn-rotation roll initialization (`scripts/player/spear_gun.gd`). |
| Harpoon spear | Flying, hooked and returning states. The cable is drawn in code. |
| Oxygen tank | Tank and regulator on Raka; drives the HUD oxygen bar. |
| Flashlight beam | Optional texture. The current cone is generated in code. |

## Fish

| Asset | Needed for |
| --- | --- |
| Sardine | Tiny, fast shallow-water schooling fish. |
| Rabbitfish | Small shallow-water reef fish. |
| Mackerel | Slim, fast shallow-water predator. |
| Red snapper | Medium reef fish. |
| Small grouper | Medium reef fish. |
| Yellowfin tuna | Large, fast reef fish. |
| Tiger grouper | Large drop-off fish. |
| Barracuda | Long, fast drop-off predator. |
| Giant trevally | Bulky drop-off fish. |
| Hollow fish | Pale abyss fish. |
| Ghost Fish | Conceal fish. |
| Abyssal angler | Deep anglerfish with a lure. |
| Coelacanth | Heavy armoured abyss fish. |
| Ghost shark | Large pale abyss shark. |

Fish names follow the updated asset list (`docs/Ican_Asset_List.docx`) and are
configured in `scripts/world/fish_spawner.gd`. Fourteen fish illustrations in
`assets/fish/` are cropped, oriented to face right and wired through
`FISH_TEXTURES` in `scripts/world/fish.gd` using processed copies in
`assets/fish/processed/` (`sardine`, `rabbitfish`, `mackerel`, `red_snapper`,
`small_grouper`, `yellowfin_tuna`, `tiger_grouper`, `barracuda`,
`giant_trevally`, `hollow_fish`, `ghost_fish`, `abyssal_angler`, `coelacanth`,
`ghost_shark`). The Abyssal Angler and Ghost Shark source art was rotated
upright before cropping. Every fish sprite is colour graded by depth
(`shallow_grade` to `deep_grade` in `scripts/world/fish.gd`) so the art sits in
the surrounding water instead of popping out flat.

## Monster

| Asset | Needed for |
| --- | --- |
| Ikan Raja Laut (Latimeria menadoensis) | Huge silhouette that rises during the hunt, chases and eats the diver. Wired into `scenes/world/monster.tscn` using `assets/monster fish/processed/monster_fish.png` (cropped from `assets/monster fish/monster fish.png`), flipped to face along its travel direction. |

## Environment

| Asset | Needed for |
| --- | --- |
| Sky | Smooth day and night sunset gradients above the water with horizon haze; revealed when the camera pans up near the surface. |
| Water surface | Pale waterline between the warm sky and cool sea; the diver can float with head above it but cannot swim into the air. |
| Sun and moon | One fixed world-space sky circle each with a soft bloom: sun sets on the right, moon rises on the left. |
| Trench seabed | Deep centre, shallow shelves on both sides. |
| Rocks | Seabed rock sprites wired in `SeabedDecor` (`scripts/world/seabed_decor.gd`): `assets/invorement/rock a.png` and `rock b.png` cropped into `assets/invorement/processed/rock_a.png` and `rock_b.png`, plus `rock c.png` and `rock d.png`. |
| Coral | Seabed coral pieces (not delivered yet). |
| Kelp | Swaying seafloor plants wired in `SeabedDecor`: `assets/invorement/seawed a.png`, `seawed b.png` and `seawed c.png`; grows on the shallow shelves only, not on the trench floor. |
| Boat | Side-view fishing boat; unload catch and escape point. Small lantern marks it at night. |
| Market boat | Random surface trader; currently a plain block placeholder. |

`SeabedDecor` (`scenes/world/seabed_decor.tscn`, `scripts/world/seabed_decor.gd`)
deterministically scatters rocks and gently swaying seaweed along the seabed
profile with no collision: rocks on the trench floor under the boat where the
dive starts, and rocks plus seaweed across the shallow shelves on both sides
(no seaweed on the trench floor). Most rocks are embedded sideways into the
trench walls from the shelf edge down to the trench floor, tilted along the
wall normal and drawn behind the seabed polygon so only roughly 10–42% of each
rock shows. Sprite scale and tint adapt to local depth.

## UI

The hand-drawn sketch UI in `assets/UI/` is processed into `assets/UI/processed/`
and wired through `resources/ui_theme.tres`:

| File | Used for |
| --- | --- |
| `panel_9slice.png` | 9-slice paper panel for the belt menu, market shop, dialogue text box and ending screen. |
| `nameplate.png` | Speaker plate for Raka, Emma and the Doctor. |
| `nameplate_small.png` | Name tags for locations (`HOSPITAL`, `THE TRENCH`), shop item names and belt rows. |
| `confirm_arrow.png` | Confirm/advance button at the bottom-right of the dialogue text box. |

## Ending Art

Full-screen monochrome sketch illustrations in `assets/ending/` are wired into
the ending panel (`scripts/ui/hud.gd`, `scenes/ui/hud.tscn`). Each has a
compact paper card with the title, centered text and retry hint placed in the
illustration's open space:

| File | Ending | Card position |
| --- | --- | --- |
| `ending 1.jpeg` | Ending 1: You Got the Money | Right side |
| `ending 2.png` | Ending 2: Not Enough | Bottom centre |
| `ending 3.jpeg` | Ending 3 | Bottom-left |

Still needed:

| Asset | Needed for |
| --- | --- |
| HUD icons | Money/surgery, depth, oxygen, belt, flashlight battery, harpoon state. |

## Audio

All audio is procedural SFX generated at runtime by
`scripts/systems/sfx.gd` (no audio files, no background music, no ambient
loops, no voice). Cues are monophonic 16-bit 22.05 kHz WAV buffers pooled
through `AudioStreamPlayer` / `AudioStreamPlayer2D` on an `SFX` bus with a
light underwater low-pass and small reverb.

| SFX cue | In-game use |
| --- | --- |
| `ui_open`, `ui_close`, `ui_click`, `buy`, `deny`, `deposit` | Belt/shop panels, purchase feedback, unload money and target-paid chime. |
| `dialogue`, `radio` | Intro line advance and radio static burst on story messages. |
| `light_click` | Flashlight toggle. |
| `swim_stroke`, `splash`, `surface_breath` | Swimming/sprinting strokes and bubbles, dive start, surface air refill. |
| `spear_fire`, `reel_click`, `fish_hook`, `fish_catch` | Harpoon launch, reeling ticks, hooking and landing a fish. |
| `fish_dash`, `player_hurt` | Aggressive fish charge and Raka getting hit. |
| `oxygen_low`, `heartbeat` | Low-air warnings and rising tension near the monster or deep water. |
| `monster_roar`, `monster_growl` | Ikan Raja Laut hunt start and periodic chase growl. |
| `boat_engine`, `rope_creak`, `boat_escape` | Market boat arrive/leave, pulling the escape cord, boat escape. |
| `night_fall` | Sun turns to moon at 9:00. |
| `ending_good`, `ending_not_enough`, `ending_eaten` | Endings 1, 2 and 3 cues. |
