# Ican: The Depth of Life

**Game Design Document v0.2**  
**Genre:** 2D side-view survival horror  
**Platform:** PC (Godot 4.7)  
**Scope:** solo, small

> v0.2 changes the project from first-person 3D to a 2D side-view game. The
> systems and fiction are unchanged; the camera, movement and presentation are
> now two-dimensional. Depth is the vertical axis of the screen.

## 1. High Concept

Raka needs Rp 800.000 to pay for his sick child's treatment. The only way he
knows is to dive into deep water with his fishing spear, where the most
valuable fish live. The deeper he goes, the bigger the payout and the more
dangerous the water. He has one dive, from noon until night. When the money
target is reached, Raka and the player must choose: leave now, or stay for
more. At sunset, something that has been watching from the bottom starts to
hunt, and the deeper Raka is, the sooner it comes.

**Core pillar:** Greed is the player's choice, not the story's punishment. The
horror comes from a decision the player made.

## 2. Design Pillars

1. **Risk vs. reward in every metre.** Depth always pays more and always costs more.
2. **Fear of the unseen.** The monster is heard, felt and glimpsed before it is ever shown.
3. **Vulnerability.** Raka is slow, has limited air and one shot. He never feels like a hunter in control.
4. **Choice over cutscene.** The player kills Raka, not a scripted event.

## 3. Core Loop

1. Start on the boat at noon. See the hospital bill and the money target.
2. Dive, hunt fish, and surface whenever needed to breathe and drop fish on the boat.
3. Watch the light and the radio. Sunset begins at 7:00; the hunt begins at 9:30 at the latest.
4. When the target is reached, choose: leave now or stay for more money.
5. Leave by boat before the hunt reaches Raka, or be hunted.

The whole game is one dive of about 10 minutes. Replay value comes from
different decisions and endings, not from more dives.

## 4. Core Mechanics

### 4.1 Swimming (2D)

- **WASD** swims in eight directions with inertia and drag. No instant stops.
- Fast swimming drains oxygen faster and makes noise. Slow kicks are cheapest.
- Buoyancy: ascending is slower than descending when carrying fish (weight).
- **Hold-breath-still** (H) stops movement, lowers noise to near zero and
  slightly reduces oxygen use. Used to hide before the hunt.
- Camera follows with a slight horizontal look-ahead. A vignette closes in as
  air runs low.

### 4.2 Spear shooting and reloading

- One spear loaded at a time. Reload takes about 3 seconds and is a manual
  multi-step animation (pull line, load spear, lock). Reloading cannot be cancelled.
- The spear is tethered by a line. Line length is limited; range is about 8–10 m.
- Aim needs a short hold to steady. Water refraction offsets aim slightly at long range.
- Shooting makes noise (adds to Threat).

### 4.3 Hit, miss and retrieving

| Result | What happens |
| --- | --- |
| Head / vital hit | Clean kill. Full value, low noise. |
| Body hit | Fish survives, thrashes on the line. Wounded: reduced value, blood and loud struggle. Needs a finishing blow or release. |
| Tail / fin hit | Fish tears free with the spear tip, the line snaps, and the spear is lost. Costs money to replace. |
| Miss | Spear hits the seabed or drifts. Reel in (3–4 s). If stuck on rock, cut the line and lose the spear. |

Caught fish go on a belt or net. Capacity is limited (weight slows swimming).
Raka can drop fish to move faster.

### 4.4 Catch value calculation

`Value = BaseValue × SizeMultiplier × ConditionMultiplier × DepthBonus`

- **SizeMultiplier:** 0.8–1.3 (random per fish, visible by eye).
- **ConditionMultiplier:** clean kill 1.0, wounded 0.6, damaged by monster/lost parts 0.3.
- **DepthBonus:** Zone 1 ×1.0, Zone 2 ×1.3, Zone 3 ×1.8, Zone 4 ×2.5.
- Money counts only when fish are dropped on the boat. Fish still carried when Raka dies are lost.

### 4.5 Depth, time and monster trigger

The dive runs on a fixed clock: one real second is one in-game minute.
Time sets when the monster hunts, depth moves that time earlier, and the Threat
meter (0–100) pulls it earlier again based on behaviour.

| Time | Event |
| --- | --- |
| 0:00 | Noon. Bright water, calm fish, easy hits. |
| 7:00 | Sunset begins. Light and water darken. Uncanny fish appear. |
| 9:30 | The monster hunts everywhere, including the shallows and the surface. |

In deeper zones the hunt starts earlier. Each run adds a random shift of up to
20 seconds so the numbers cannot be memorised.

`Threat/sec = ZoneRate + NoiseInput + BloodInput + CarryInput − HidingRelief`

`HuntTime = BaseHuntTime(zone) − (Threat / 100 × 60 s)`

| Zone | Depth | ZoneRate (per sec) | Notes |
| --- | --- | --- | --- |
| 1 Shallows | 0–15 m | 0 | Hunt at 9:30. Safe before that. |
| 2 Reef | 15–35 m | 0.2 | Hunt at 9:00. First sound cues, distant shadows. |
| 3 Drop-off | 35–60 m | 0.6 | Hunt at 8:00. Darkness, uncanny fish. |
| 4 Abyss | 60 m+ | 1.5 | The monster's territory. Hunt at 7:00. |

- **NoiseInput:** spear shot +4, thrashing wounded fish +1.5/s, fast swimming +0.5/s.
- **BloodInput:** each wounded fish on the belt +0.4/s.
- **CarryInput:** uncanny fish carry their own curse.
- **HidingRelief:** holding breath still, lights off, dropping wounded fish.
- Threat decays slowly (0.3/s) in Zones 1 and 2 only.

**Monster states by Threat:**

1. 0–25: Nothing visible. Ambient sound shifts (fish go quiet).
2. 25–50: Signs. A large shadow passes at the edge of vision, pressure sound, fish scatter.
3. 50–75: Stalking. The monster circles, closer each pass. The player can still hide.
4. 75–100, or the hunt time reached: Attack. Fast, lethal. Escape only by reaching the boat or releasing all carried fish.

**Hard rule:** the monster cannot kill Raka before its hunt time, and every
hunt starts with at least 30 seconds of warning (fish go silent, a shadow
passes). In the slice, the hunt grants 40 seconds to reach the boat.

### 4.6 Oxygen

Oxygen is the clock that makes depth costly. Base 90 seconds at rest. Raka can
surface and refill at any time, so oxygen limits each descent, not the whole
dive. Warning stages: heartbeat, tunnel vision, blackout. The HUD shows a thin
wrist gauge and a rough return estimate, never an exact clock.

| State | Drain |
| --- | --- |
| Rest | 1.0 /s + 0.012 /m depth |
| Slow swim | 1.4 /s |
| Fast kick | 2.4 /s |
| Hold still | 0.7 /s |

### 4.7 Leaving the dive

- The boat is the only exit. Hold **E** for about 8 seconds to pull the engine
  cord. Moving cancels the attempt.
- Before the hunt, leaving ends the dive safely and the money decides the ending.
- After the hunt starts, the monster rises from the Abyss to the surface in
  about 25–40 seconds. Raka can still reach the boat, but there is no time to fish.
- Escaping by boat is the only way to survive a hunt. Hiding only works before it starts.

## 5. Fish Roster

All values are base prices in Rp (placeholder, tune after the money target is set).

### 5.1 Small / normal fish (Zones 1–2)

| # | Fish | Zone | Value | Behaviour |
| --- | --- | --- | --- | --- |
| 1 | Sardine school | 1 | 5.000 | Moves as a school, scatters on noise. |
| 2 | Rabbitfish | 1 | 10.000 | Grazes near reef, slow, forgiving. |
| 3 | Mackerel | 1–2 | 12.000 | Fast, passes in lines. |
| 4 | Red snapper | 2 | 18.000 | Hides in crevices, peeks out. |
| 5 | Small grouper | 2 | 22.000 | Stationary until approached, then bolts. |

### 5.2 Large fish (Zones 2–3)

| # | Fish | Zone | Value | Behaviour |
| --- | --- | --- | --- | --- |
| 6 | Yellowfin tuna | 2–3 | 60.000 | Very fast, needs a lead shot. |
| 7 | Tiger grouper | 3 | 75.000 | Heavy; wounded ones nearly tear the line. |
| 8 | Barracuda | 3 | 70.000 | Curious, follows the player, can bite when wounded. |
| 9 | Giant trevally | 3 | 90.000 | Aggressive; charges if shot and missed. |
| 10 | Swordfish | 3 | 110.000 | Rare; rams the player (loses oxygen and drops fish). |

### 5.3 Uncanny fish (Zones 3–4)

These are the foreshadowing of the monster. They pay 3–5 times a normal large
fish, but carrying them has a cost. The curse should be felt, not explained.

| # | Fish | Value | Curse / behaviour |
| --- | --- | --- | --- |
| 11 | Smiling fish | 150.000 | Human-like teeth. Faces the player constantly. +0.5 Threat/s. |
| 12 | Balloon fish | 170.000 | Looks like it has plastic attached to it. |
| 13 | Hollow fish | 190.000 | Swims normally, dies when caught; its face looks eaten. |
| 14 | Lantern fish | 210.000 | Its light mimics Raka's torch and lures him off path. Attracts the monster. |
| 15 | Crying fish | 250.000 | A distant whale-like crying when nearby. |

**Scope note:** build 5–6 fish models and reuse with variants. Use 3 behaviour
templates: school, ambush, aggressive. Uncanny fish get one scripted trait each.

## 6. Monster Design

- **Name:** Sea King.
- Never fully visible until the attack state. Reveal through sound, silence of
  fish, pressure waves and large silhouettes.
- Patrols the Abyss, follows sound and blood; before the hunt it loses interest
  if Raka is still and silent. Once the hunt starts it never gives up.
- Attack is fast and unfair on purpose, but always preceded by clear signs.
  The player should feel: “I knew and I went anyway.”

## 7. Progression and Economy

- **Money target:** Rp 800.000 (hospital bill). Tune so a careful player reaches
  it between 6:00 and 7:30, close to sunset.
- **Tier 2:** Rp 1.600.000 (recovery, clears the debt).
- **Spear replacement:** Rp 15.000.
- No upgrades during the dive. Optional starting gear choice before the dive.
- The child's condition updates by radio at 3:00 and 6:00. She never appears on
  screen; pressure comes through voice and text.
- The gap between Tier 1 and Tier 2 is where the greed choice lives.

## 8. Story Structure and Endings

1. **0:00–7:00:** calm tone, normal fish, Zones 1–3 open, easy hits.
2. **7:00:** water darkens, uncanny fish appear, the radio says the child is worse.
3. **Target reached:** leave now, or stay for Tier 2.
4. **Ending A (leave):** Raka reaches the boat before the hunt, pays the bill,
   child lives. Final shot: the sea at night, something moves under the boat.
5. **Ending B (stay too long):** the hunt starts and Raka does not reach the
   boat. The child's fate is left unresolved. It should feel earned, not scripted.
6. **Optional hidden ending:** Raka reaches the bottom with no uncanny fish
   carried and discovers what the monster guards.

## 9. Audio and Visual Direction (2D)

- **Audio is the main horror tool:** muffled breathing, heartbeat, creaking,
  sudden silence. (Audio is still placeholder in the slice.)
- **Light:** bright noon at the start, sunset from 7:00, light fading by depth, a
  torch with limited battery, extreme darkness in Zone 4. The water colour and
  surface light are the clock; there is no digital timer.
- **Art:** everything is deliberately placeholder: the diver, boat, fish, rocks
  and ledges are blocks or simple rectangles drawn in code. No art assets are
  required yet; real assets will replace the placeholders later. Heavy negative
  space and a dark blue gradient carry the mood.
- **UI:** minimal. Oxygen is a thin wrist gauge. Depth and a rough return
  estimate sit in the corner. No big HUD bars.

## 10. Technical Scope

- **Engine:** Godot 4.7.2, Forward+.
- **View:** 2D side-view, 1280×720, 32 pixels = 1 metre.
- **Systems already in the slice:**
  - 2D swimming controller with inertia, drag, sprint and hold-still.
  - Depth zones and an oxygen clock with surfacing and drowning.
  - Dive clock (noon → sunset → hunt) with sky/water colour shifts.
  - Threat meter driven by zone, depth, sprint noise and hiding.
  - Boat exit with an interruptible 8-second engine pull.
  - Fish roster across Zones 1–3 with flee behaviour and spear hits.
  - One-range spear with 2.4 s reload, catch value and belt weight.
  - Unloading catch at the boat for money; deposit only on the boat.
  - Radio messages, intro, ending screens and restart.
  - Procedural seabed, drop-off, ledges, fish and boat, all blocks.
  - Debug overlay (F1), debug money (F2) and forced hunt (F4).
- **Next:** the Sea King silhouette and attack, wounded-fish struggles and
  blood, spear-line retrieval, audio, then the real art pass.

## 11. Risks

| Risk | Mitigation |
| --- | --- |
| Underwater movement feels bad | Swim prototype first, before any fish. |
| Spear and line physics are buggy | Fixed line length, no rope simulation. |
| 15 unique fish is too much art | Reuse shapes, vary colour, scale and silhouette. |
| Monster feels cheap | Always give 3 warning signs before the attack. |
| Player never feels tempted to go deeper | Tune the money curve so the target is reached at a moment the player still wants more. |

## 12. Decisions Made for the Slice

- **Engine:** Godot 4.7.2.
- **View:** 2D side-view. Depth is vertical.
- **Start:** the run begins at the surface at noon; the player swims down from the boat.
- **Darkness:** the water starts blue and darkens aggressively with depth; the
  torch is required in the lower zones.
- **Placeholder art:** blocks and rectangles only until the real asset pass.
  Gameplay systems get built first; art is deliberately disposable.
- **Money target:** Rp 800.000 (Tier 1), Rp 1.600.000 (Tier 2).
- **Child:** off screen, through radio only.
- **Clock:** no digital timer in the HUD; light, water colour and radio carry time.
- **Dive length:** one dive, about 10 minutes; the dive is the whole game.
- **Hunt escape window:** 40 seconds from hunt start to reach the boat.
- **Monster:** one presence, the Sea King; not shown fully in the slice.

## 13. Open Questions

- Final money target and currency scale after fish are playable.
- Whether the Sea King is one creature or a presence the player never fully sees.
- How long a hunt in the shallows should last before escape is impossible.
- Whether the hidden bottom ending is worth the scope.
