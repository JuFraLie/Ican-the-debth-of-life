# Ican — Asset List

What still needs to be made. World objects (fish, boat, gear, environment)
still use flat placeholder blocks and procedural placeholder audio. The
hand-drawn sketch UI and character portraits have been delivered (see the UI
section below).

Character portraits live in `assets/character art/` (`raka.png`, `docter.png`,
`emma.png`). Cropped versions in `assets/character art/processed/`
(`raka_intro.png`, `doctor_intro.png`, `emma_intro.png`) are used in the
dialogue intro; they are not yet wired into gameplay.

## Player & Gear

| Asset | Needed for |
| --- | --- |
| Raka (diver, in his twenties) | Side-view swimmer: idle, swim, sprint, aim, fire, reel, hurt/death. |
| Spear gun | Handheld gun that aims with the mouse. |
| Harpoon spear | Flying, hooked and returning states. The cable is drawn in code. |
| Oxygen tank | Tank and regulator on Raka; drives the HUD oxygen bar. |
| Flashlight beam | Optional texture. The current cone is generated in code. |

## Fish

| Asset | Needed for |
| --- | --- |
| Lemuru | Tiny, fast shallow-water schooling fish. |
| Baronang | Small shallow-water reef fish. |
| Tenggiri | Slim, fast shallow-water predator. |
| Kakap Merah | Medium reef fish. |
| Kerapu Lumpur | Medium reef fish. |
| Tuna Madidihang | Large, fast reef fish. |
| Kerapu Macan | Large drop-off fish. |
| Alu-Alu | Long, fast drop-off predator. |
| Bobara | Bulky drop-off fish. |
| Kembung | Pale abyss fish. |
| Tude | Small glowing abyss fish. |
| Belut Laut | Long abyss eel. |
| Ikan Pemancing | Deep anglerfish with a lure. |
| Kerapu Sunu | Heavy armoured abyss fish. |
| Hiu Tutul | Large pale abyss shark. |

Fish names use Indonesian names, mainly Sulawesi species and local Manado names
such as Tude, Bobara and Alu-Alu.

## Monster

| Asset | Needed for |
| --- | --- |
| Ikan Raja Laut (Latimeria menadoensis) | Huge silhouette that rises during the hunt, chases and eats the diver. |

## Environment

| Asset | Needed for |
| --- | --- |
| Sky | Smooth day and night sunset gradients above the water with horizon haze; revealed when the camera pans up near the surface. |
| Water surface | Pale waterline between the warm sky and cool sea; the diver can float with head above it but cannot swim into the air. |
| Sun and moon | One fixed world-space sky circle each with a soft bloom: sun sets on the right, moon rises on the left. |
| Trench seabed | Deep centre, shallow shelves on both sides. |
| Rocks | Scattered seabed rocks. |
| Coral | Seabed coral pieces. |
| Kelp | Swaying seafloor plants. |
| Boat | Side-view fishing boat; unload catch and escape point. Small lantern marks it at night. |
| Market boat | Random surface trader; currently a plain block placeholder. |

## UI

The hand-drawn sketch UI in `assets/UI/` is processed into `assets/UI/processed/`
and wired through `resources/ui_theme.tres`:

| File | Used for |
| --- | --- |
| `panel_9slice.png` | 9-slice paper panel for the belt menu, market shop, dialogue text box and ending screen. |
| `nameplate.png` | Speaker plate for Raka and the Doctor. |
| `nameplate_small.png` | Name tags for locations (`HOSPITAL`, `THE BOAT`, `THE TRENCH`), shop item names and belt rows. |
| `confirm_arrow.png` | Confirm/advance button at the bottom-right of the dialogue text box. |

Still needed:

| Asset | Needed for |
| --- | --- |
| HUD icons | Money/surgery, depth, oxygen, belt, flashlight battery, harpoon state. |
| Ending screen art | One illustration per ending screen; the paper panel leaves space around the centered text. |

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
