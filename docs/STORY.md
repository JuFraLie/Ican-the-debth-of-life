# Ican: The Depth of Life — Story Design

**Raka's Night (Fishing & Greed)** — aligned with the current build.

> This is the narrative layer for the game as it exists now (2D side-view,
> Godot 4.8, ten-minute hidden-clock dive). It keeps the story premise, concept
> art directions and audio cues, while every trigger and time reference matches
> `scripts/` and `resources/game_tuning.tres`.
>
> **Implemented in the current build:** the visual-novel style dialogue intro
> (`scripts/ui/intro.gd`, `scenes/ui/intro.tscn`), the persistent greed prompt
> (`GreedPrompt` in `scripts/ui/hud.gd`), the three ending screens with
> full-screen sketch illustrations (`scripts/main.gd`, `scripts/ui/hud.gd`),
> the rock and seaweed seabed decor (`scripts/world/seabed_decor.gd`), the
> spear gun and Ikan Raja Laut art (`scenes/player.tscn`,
> `scenes/world/monster.tscn`), fourteen fish illustrations
> (`scripts/world/fish.gd`), and the cutout diver ragdoll rig
> (`scripts/player/ragdoll_2d.gd`, `scripts/player/diver_visual.gd`) built from
> 11 rigid bodies and 10 angle-limited revolute joints with both hands IK-pinned
> to the spear gun. Swimming uses a target-driven thrust-and-drag model: a
> steering torso spring, stroke-timed surge and acceleration throttled against
> the body heading, glide/stun/tether/reel speed shaping, layered chest and
> pelvis lean with core/limb water drag and inertia, alternating flutter-kick IK,
> kick surge and recoil/tether bracing, cursor-tracking head, idle aim stance off
> the cursor line and stun droop (`scripts/player/swim_controller.gd`,
> `scripts/player/diver_visual.gd`).
> The palette pairs a smooth sunset sky gradient
> (dusk blue through mauve into a warm peach horizon) with a cooler teal-blue
> sea that deepens into indigo; a pale waterline and soft horizon haze keep
> sky and water distinct. Sun and moon circles are fixed in the world sky
> with a soft bloom (`scripts/world/sky_backdrop.gd`,
> `scripts/world/celestial_bodies.gd`), and the menus use a hand-drawn
> paper-and-ink sketch UI (`assets/UI/`, `resources/ui_theme.tres`) over the
> world HUD, with hand-drawn character portraits in the intro. Near the surface
> the camera pans up to reveal the sky while
> Raka floats at the waterline near the bottom of the frame. The fish roster
> uses the common names from the asset list (sardine to ghost shark), and the
> hunt monster is Ikan Raja Laut (Latimeria menadoensis).
> The boats still use placeholder shapes; the diver, fish, spear gun, Ikan Raja
> Laut, rock and seaweed art are already wired in. Audio is procedural SFX only
> (no music or ambient loops) in `scripts/systems/sfx.gd`; the remaining art
> notes below are mirrored in [ASSETS.md](ASSETS.md).

## 1. Core Premise & Theme

- **Protagonist:** Raka, an experienced local fisherman in his twenties.
- **Deuteragonist:** Raka's younger sister. She is never shown during the run;
  her condition is carried by the intro, the radio and the ending illustrations.
- **Core theme:** Fishing & Greed. Desperation forces Raka into dangerous
  water; the player's own greed — staying in the water after earning enough —
  decides whether he leaves alive or dies in the deep.
- **Ikan Raja Laut (Latimeria menadoensis):** the Indonesian coelacanth of
  Sulawesi waters, called Ikan Raja Laut by local fishermen. It is the
  "ancient creature" of the trench that hunts Raka once the night clock runs
  out or he dives too deep.
- **Time window:** Noon until nightfall. One real second is one in-game minute.
  - `0:00` (12:00 noon): the dive starts in warm, bright water.
  - `9:00` (`night_time = 540`): the sun becomes the moon; the sea darkens.
  - `9:30` (`hunt_time = 570`): Ikan Raja Laut begins to hunt.
  - There is **no midnight timeout or "survived until midnight" trigger**. The
    run ends when Raka completes the boat escape, Ikan Raja Laut touches him,
    or his oxygen runs out.
  - Swimming at **190 m or deeper** (`deep_hunt_depth = 190`) wakes Ikan Raja
    Laut early.
- **Currency / goal:** **Rp 2.000.000** (`tier_one` in
  `resources/game_tuning.tres`), configurable in that resource. Tier 2
  (`4.000.000`) exists in tuning but is not used by any ending.
- **Oxygen:** the HUD shows an oxygen tank that drains underwater (faster when
  sprinting, and faster the deeper Raka goes), refills near the surface and
  ends the dive in Ending 3 when it empties. A bigger tank from the market boat
  adds capacity and eases the depth drain.
- **Market boat:** sometimes hails Raka on the radio and waits at the surface.
  Swim up and press **E** to spend unloaded boat money on upgrades that last
  for the dive (spear, light, oxygen tank, fins, stealth, reel).
- **Money rule:** fish only become money when unloaded on the boat
  (`Economy.deposit_all`). Fish still on Raka's belt are lost if he is eaten.
  Endings check `Economy.boat_money`.
- **No visible clock and no drowning:** the surface is a soft ceiling. Raka can
  float at the waterline with his head and upper body above water, and cannot
  swim into the air. Near the surface the camera pans up to show the sky until
  the top of the sky stops it, leaving Raka near the bottom of the frame.
  Depth, light, oxygen, the radio and Ikan Raja Laut are the pressure. The
  player starts beside the boat and swims down from the surface.

## 2. Scene 0: Intro Sequence (Dialogue)

**Trigger:** once when `scenes/main.tscn` loads, before the dive starts.
There is no title screen. The run clock is stopped and the diver is locked
while the intro plays.

**Presentation (visual-novel style):**

- Full-screen scene backdrop with two scenes only (hospital → trench) and a
  small nameplate location label (`HOSPITAL`, `THE TRENCH`).
- Hand-drawn character portraits appear for the cast in each scene: Emma and
  Raka in the hospital, the Doctor joining them when Emma's condition worsens,
  and Raka alone at the trench. The active speaker is highlighted while
  listeners are dimmed, and the cast stays on screen for the whole scene.
- A sketch paper dialogue box at the bottom with a nameplate speaker label,
  typewriter text, and a hand-drawn arrow confirm button at its bottom-right.
- First click / Space / Enter — or clicking the arrow button — finishes the
  current line; the next advances to the next line. A short screen shake marks
  Emma's turn for the worse. After the last line the intro fades into the live
  dive.
- Pressing **R** on an ending screen reloads the scene and replays the intro.
- The Rp amount comes from `Economy.TIER_ONE`, so changing `tier_one` in
  `resources/game_tuning.tres` updates the dialogue automatically.

**Dialogue script:**

| Scene | Speaker | Line |
| --- | --- | --- |
| Hospital | Emma | "Raka... you came." |
| Hospital | Raka | "Of course I came. How are you feeling?" |
| Hospital | Emma | "Tired. But I'm glad you're here." |
| Hospital | Emma | "Wait... Raka... I... I can't breathe..." |
| Hospital | Raka | "Emma? Emma, stay with me!" |
| Hospital | Doctor | "Her condition just worsened. She needs surgery before morning, or she won't survive." |
| Hospital | Raka | "How much is it?" |
| Hospital | Doctor | "Rp 2.000.000. It has to be paid before morning, or we have to cancel." |
| Hospital | Raka | "Two million... I don't have that kind of money. But I'll find it." |
| The trench | Raka | "They say huge fish live deep in the trench. I'll have to dive down for them myself." |
| The trench | Raka | "It's dangerous... but this is my only way to get that much money. I have until nightfall." |

**Concept art direction (future):** dim hospital room with a slow
heartbeat monitor; a huge shadow gliding far below the surface in the trench.
The sketch character portraits for Raka, Emma and the Doctor are in the build;
the intro scene backdrops are still flat colours. Audio is procedural SFX only
(dialogue tick and the splash into the dive) with no music or voice.

## 3. The Greed Mechanic

**Trigger:** `Economy.boat_money >= Economy.TIER_ONE` after unloading catch at
the boat (the `Economy.target_reached` signal and the HUD money/target check).

- **Current build:** once the bill is covered, `SURGERY PAID` appears in the
  money box and a persistent glowing prompt sits at the top centre of the HUD:

  > **ENOUGH MONEY. RETURN TO THE BOAT**  
  > or keep hunting

- **Radio line on reaching the target:** "The surgery is paid. The sea is still
  paying."

- **Choice A — Return to the boat (survive & pay):** there is no automatic
  teleport or instant ending. Raka must physically swim back to the boat
  (within 235 px and shallower than 5 m), unload any remaining catch with
  **E**, then hold **E** for about 8 seconds to pull the cord. Moving cancels
  the attempt. On completion the carried catch is deposited and Ending 1
  plays if `boat_money >= tier_one`.
- **Choice B — Keep hunting:** simply ignore the prompt and stay in the water.
  The hidden clock keeps moving toward 9:00 darkness and the 9:30 hunt.
  Swimming to 190 m or deeper wakes Ikan Raja Laut immediately. Once the hunt is
  active, the creature chases Raka permanently; the only escape is still
  reaching the boat and holding **E** for the full 8 seconds. It is faster than
  a normal swim but slower than a sprint, so it can be kited but not ignored.

The greed choice is physical, not a menu: the player decides by where they
swim and when they stop.

## 4. Endings

Ending numbers follow the current code (`scripts/main.gd`). Each ending is a
full-screen monochrome sketch illustration in `assets/ending/` with a compact
paper card holding its title, centered text and "Press R to dive again". The
card sits in the illustration's open space: right side for Ending 1, bottom
centre for Ending 2, and bottom-left for Ending 3. Ending 1 and 2 show a short
description; Ending 3 shows a closing quote.

### Ending 1: You Got the Money (Good Ending)

- **Trigger:** Raka completes the boat escape with
  `Economy.boat_money >= Economy.TIER_ONE`. This works before nightfall or
  during the hunt if he still reaches the boat; the surgery is paid, not
  merely "survived until midnight".
- **On-screen description:** "Raka reached the boat with [money]. The bill is
  paid. The operation succeeds. In the morning, Raka is beside his sister's
  bed when she wakes."
- **Illustration (implemented):** `assets/ending/ending 1.jpeg` — monochrome
  sketch of Raka hugging his sister against a soft smoke backdrop, with the
  text card on the open right side.
- **Audio cue (implemented SFX):** soft water wash and distant gull calls
  (`ending_good`); procedural SFX only, no music or voice.

### Ending 2: Not Enough (Grief Ending)

- **Trigger:** Raka completes the boat escape with
  `Economy.boat_money < Economy.TIER_ONE`. Leaving early with too little
  triggers this ending; there is no "time runs out at midnight" condition. If
  Ikan Raja Laut catches Raka instead, Ending 3 plays.
- **On-screen description:** "Raka reached the boat with [money]. The bill is
  [target]. Morning arrives without the money. The operation never happened."
- **Illustration (implemented):** `assets/ending/ending 2.png` — high-contrast
  sketch of two hands holding each other through grief, with the text card
  along the bottom.
- **Audio cue (implemented SFX):** muted rain-like wash and sparse soft clicks
  (`ending_not_enough`); procedural SFX only, no music or voice.

### Ending 3 (Bad Ending)

- **Trigger:** Ikan Raja Laut touches Raka during the hunt
  (`monster.caught_player` -> `main._on_monster_caught`), or Raka's oxygen tank
  empties (`player.oxygen_depleted` -> `main._on_oxygen_depleted`). The hunt
  starts at 9:30 (`hunt_time = 570`) or immediately when Raka reaches 190 m
  depth (`deep_hunt_depth = 190`). There is no timer-based death; the creature
  must physically catch him. If Raka reaches the boat first, he can still
  escape with Ending 1 or Ending 2 depending on the money on the boat.
- **On-screen quote (caught):** "The dark came up and took Raka whole. The
  bill is still on the table. The sea does not negotiate."
- **On-screen quote (oxygen):** "Raka's air ran out before he reached the
  surface. He never saw the boat again. The bill is still on the table."
- **Illustration (implemented):** `assets/ending/ending 3.jpeg` — Raka's
  sunken boat, bag and a lone starfish drifting on the seabed, with the text
  card in the bottom-left.
- **Audio cue (implemented SFX):** low thud, growl and bubbles
  (`ending_eaten`); procedural SFX only, no music or voice.

## 5. In-Run Narrative Cues

These already play through the HUD radio (with a short procedural static
burst) and keep the story present during the dive without cutscenes:

| Trigger | Radio line |
| --- | --- |
| `GameClock.elapsed >= 180` (3:00) | "Radio: Her fever is up again. The doctor says we cannot wait long." |
| `GameClock.elapsed >= 360` (6:00) | "Radio: They need the money by morning. Do you hear me?" |
| `GameClock.phase` becomes `NIGHT` (9:00) | "The light is gone. The sea is black now." |
| `Economy.target_reached` (tier 1) | "The surgery is paid. The sea is still paying." |
| Oxygen tank empties | Ending 3 plays. |
| Unloading catch at the boat | "Unloaded N fish for Rp X." |

## 6. Alignment Notes: Draft → Current Build

| Draft said | Current build / remade version |
| --- | --- |
| Title "Raka's Night"; time window "dusk until midnight". | Game is *Ican: The Depth of Life*; dive starts at **noon** (`12:00`), night falls at 9:00, the hunt starts at 9:30. No midnight timeout. |
| Intro triggers from "Title Screen → Play"; narrative beats with quotes. | No title screen. A visual-novel dialogue intro plays when `main.tscn` loads: Raka talks with Emma in the hospital, her condition worsens and the Doctor says she needs surgery, then Raka stands before the trench. **R** after an ending reloads and replays the intro. |
| Goal `Rp. [Target Amount]` in variables. | `tier_one = 2000000` in `resources/game_tuning.tres`; intro and HUD read it from `Economy.TIER_ONE`. |
| Greed Option A "return to shore" triggers Ending 1 immediately. | The choice is physical: swim to the boat, unload with **E**, hold **E** ~8 s; moving cancels. A persistent HUD prompt reminds the player after the target is met. |
| Ending 1 requires surviving the night. | Ending 1 triggers on completing the boat escape with `boat_money >= tier_one`; it can happen before nightfall. |
| Draft's "Ending 2 — Bad Ending (Killed by Ancient Fish)". | This is **Ending 3** in the code. The creature catches Raka during the hunt (9:30 or depth ≥ 190 m) and physically chases him; he can still escape by boat. The same ending also plays if the oxygen tank empties. |
| Draft's "Ending 3 — Grief Ending (survive until midnight, money < target)". | This is **Ending 2 — Not Enough** in the code. It triggers on completing the boat escape with `boat_money < tier_one`, at any time; there is no midnight survival check. |
| Dock at moody sunset / "ancient fish lurking in those depths tonight". | Starts on the boat at noon in warm light; Ikan Raja Laut wakes with the night clock at 9:30 and earlier only if Raka goes 190 m deep. |
| Quotes and closing captions on endings; concept art and audio cues. | Each ending now has a full-screen monochrome sketch illustration behind a compact paper text card; Ending 1 and 2 show a short description, Ending 3 shows its title and closing quote. Rocks and swaying seaweed from `assets/invorement/` dress the seabed via `SeabedDecor`. Audio is procedural SFX only (no music or ambient loops) in `scripts/systems/sfx.gd`, listed in [ASSETS.md](ASSETS.md). |
