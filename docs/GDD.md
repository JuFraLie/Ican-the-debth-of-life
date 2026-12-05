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
more. At night, something that has been watching from the bottom starts to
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
3. Watch the light and the radio. The sun becomes the moon at 9:00; the hunt begins at 9:30.
4. When the target is reached, choose: leave now or stay for more money.
5. Leave by boat before the hunt reaches Raka, or be hunted.

The whole game is one dive of about 10 minutes. Replay value comes from
different decisions and endings, not from more dives.

## 4. Core Mechanics

### 4.1 Swimming (2D)

- **WASD** swims in eight directions with inertia and drag. No instant stops.
- Fast swimming makes noise. Slow kicks are quiet.
- Buoyancy: ascending is slower than descending when carrying fish (weight).
- **Hold-breath-still** (H) stops movement and lowers noise to near zero.
  Used to hide before the hunt.
- Camera follows with a slight horizontal look-ahead. A vignette closes in as
  the water gets deeper.

**No oxygen meter.** The hidden 10-minute clock is the only pressure. The
player cannot drown; only money or the monster ends the dive.

### 4.2 The tethered harpoon

- The spear gun is its own object, aimed with the **mouse**. It is a separate
  block in the prototype so it can get its own asset later.
- There is **no automatic reload**. The spear is tied to a cable that is
  simulated as a verlet rope: it sags when slack and snaps straight when taut.
- Range is about 11 m. Shooting makes noise (adds to Threat).

### 4.3 Hook, run and reel

| Result | What happens |
| --- | --- |
| Hit | The fish is **hooked, not caught**. It bolts away and pays line out. |
| Running fish | The cable is a hard limit; the fish drags the line and tugs the diver. |
| Reeling | Hold **R / right click** to win line back. The fish is pulled toward the diver. |
| Landed | When the fish reaches the diver it joins the belt and the spear comes back. |
| Miss | The empty spear flies out and returns on its own after a short moment. |

The core loop is physical: shoot, let the fish run, then reel against it. While
reeling the diver is slower and the Sea King can close in. Caught fish go on a
belt or net; weight slows swimming and Raka can drop fish to move faster.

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

The clock is **hidden** from the player. The light carries it.

| Time | Event |
| --- | --- |
| 0:00 | Noon. Warm, bright water, calm fish. |
| 9:00 | The sun becomes the moon. Light and water darken quickly. |
| 9:30 | The monster hunts everywhere, including the shallows and the surface. |
| 10:00 | The run ends. |

The hunt is at a fixed 9:30. **Swimming to 190 m or deeper wakes the monster
early.** Threat changes mood and sound, not the hunt time.

`Threat/sec = ZoneRate + NoiseInput + BloodInput + CarryInput − HidingRelief`

| Zone | Depth | ZoneRate (per sec) | Notes |
| --- | --- | --- | --- |
| 1 Shallows | 0–20 m | 0 | Hunt at 9:30. Safe before that. |
| 2 Reef | 20–45 m | 0.2 | Hunt at 9:00. First sound cues, distant shadows. |
| 3 Drop-off | 45–85 m | 0.6 | Darkness, uncanny fish. |
| 4 Abyss | 85 m+ | 1.5 | The monster's territory. Entering 190 m wakes the hunt. |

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

### 4.6 Oxygen (removed)

Oxygen was cut from the slice. There is no air gauge and no drowning. The
hidden clock and the monster are the only pressures. The HUD therefore shows
only money, belt, depth, zone and spear state.

### 4.7 Leaving the dive and endings

- The boat is the only exit. Hold **E** for about 8 seconds to pull the engine
  cord. Moving cancels the attempt.
- Before the hunt, leaving ends the dive safely and the money decides the ending.
- After the hunt starts, the player has about 40 seconds to reach the boat.
- Escaping by boat is the only way to survive a hunt. Hiding only works before it starts.
- **There are exactly three endings: money, not enough money, eaten.**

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
| 10 | Swordfish | 3 | 110.000 | Rare; rams the player (drops fish). |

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
- A huge flat-shaded silhouette: long body, tail, dorsal and lower fins, gills,
  and two warm eyes in the dark. Simplified, not a texture.
- It stays out of the run until the hunt. Then it rises from the Abyss and
  physically chases Raka, homing on his position.
- Touching Raka ends the run (Ending 3 — Eaten). The 40-second grace is a
  hard cap; the creature itself usually gets there first if Raka keeps fishing.
- It is slower than a sprint but faster than a normal swim, so the diver can
  kite it but cannot ignore it while reeling a fish.
- The design goal: “I knew and I went anyway.”

## 7. Progression and Economy

- **Money target:** Rp 800.000 (hospital bill). Tune so a careful player reaches
  it before 9:00, just before the sun gives way to the moon.
- **Tier 2:** Rp 1.600.000 (recovery, clears the debt).
- **Spear replacement:** Rp 15.000.
- No upgrades during the dive. Optional starting gear choice before the dive.
- The child's condition updates by radio at 3:00 and 6:00. She never appears on
  screen; pressure comes through voice and text.
- The gap between Tier 1 and Tier 2 is where the greed choice lives.

## 8. Story Structure and Endings

1. **0:00–9:00:** warm noon, normal fish, Zones 1–3 open, cozy surface.
2. **9:00:** the sun becomes the moon; the water darkens rapidly.
3. **9:30:** the monster hunts. Swimming to 190 m or deeper wakes it early.
4. **Ending 1 — You Got the Money:** Raka reaches the boat with at least
   Rp 800.000. The bill is paid; something moves under the boat.
5. **Ending 2 — Not Enough:** Raka reaches the boat with less than Rp 800.000.
   The surgery will not happen.
6. **Ending 3 — Eaten:** the hunt catches Raka before he boards.

There are no other endings. No drowning, no oxygen failure.

## 9. Audio and Visual Direction (2D)

- **Audio is the main horror tool:** muffled breathing, heartbeat, creaking,
  sudden silence. (Audio is still placeholder in the slice.)
- **Light:** warm, cozy noon and sun at the surface; the moon takes over at
  9:00; light fades hard with depth; a torch with limited battery; near-black
  abyss. The water colour and the sky are the clock; there is no digital timer.
- **Art:** the diver, spear gun, fish and boat are still simple blocks with no
  animation. Rocks, coral and kelp are natural seafloor scenery now, but the
  real art pass is still to come.
- **UI:** minimal. No oxygen gauge. Money, belt, depth, zone and spear state
  only. No big HUD bars and no visible clock.

## 10. Technical Scope

- **Engine:** Godot 4.7.2, Forward+.
- **View:** 2D side-view, 1280×720, 32 pixels = 1 metre.
- **Systems already in the slice:**
  - 2D swimming controller with inertia, drag, sprint and hold-still.
  - Depth zones with no oxygen and no drowning.
  - Hidden 10-minute clock: noon → moon at 9:00 → hunt at 9:30.
  - Threat mood driven by zone, depth, sprint noise and hiding.
  - Deep-water trigger: 190 m or below wakes the monster early.
  - Boat exit with an interruptible 8-second engine pull.
  - Fish roster across four depth bands with flee and hooked-run behaviour.
  - Mouse-aimed harpoon with a verlet cable: hook, payout, reel, land.
  - The Sea King: a large silhouette that chases and eats the diver.
  - Unloading catch at the boat for money; deposit only on the boat.
  - Exactly three endings: money, not enough, eaten.
  - Radio messages, intro, ending screens and restart.
  - Procedural seabed and drop-off, irregular rocks, coral and kelp, fish and boat.
  - Debug overlay (F1), debug money (F2) and forced hunt (F4).
- **Next:** the Sea King attack beat and audio, wounded-fish struggles and
  blood, then the real art pass.

## 11. Risks

| Risk | Mitigation |
| --- | --- |
| Underwater movement feels bad | Swim prototype first, before any fish. |
| Spear and line physics are buggy | Verlet rope with clamped payout; tune reel vs pull speeds. |
| 15 unique fish is too much art | Reuse shapes, vary colour, scale and silhouette. |
| Monster feels cheap | Always give 3 warning signs before the attack. |
| Player never feels tempted to go deeper | Tune the money curve so the target is reached at a moment the player still wants more. |

## 12. Decisions Made for the Slice

- **Engine:** Godot 4.7.2.
- **View:** 2D side-view. Depth is vertical.
- **Start:** the run begins at the surface at noon; the player swims down from the boat.
- **Vibes:** warm and cozy at the surface, dark and oppressive at the bottom.
- **Night:** at 9:00 the sun becomes the moon and the sea darkens fast.
- **Art:** every fish, the diver and the world are flat blocks. The Sea King is a
  larger flat-shaded silhouette. No sprites, no animation. Gameplay first.
- **Money target:** Rp 800.000 (Tier 1). Tier 2 is not used by the endings yet.
- **Child:** off screen, through radio only.
- **Clock:** hidden; light and water colour carry time. No digital timer in the HUD.
- **Dive length:** one dive, about 10 minutes; the dive is the whole game.
- **Hunt:** fixed at 9:30; 190 m or deeper wakes the monster early.
- **Hunt escape window:** 40 seconds from hunt start to reach the boat.
- **Endings:** exactly three — money, not enough, eaten.
- **Monster:** one visible Sea King that rises at the hunt, chases and eats.
- **Harpoon:** tethered with a simulated cable; reeling replaces auto-reload.

## 13. Open Questions

- Final money target and currency scale after fish are playable.
- Whether the Sea King is one creature or a presence the player never fully sees.
- How long a hunt in the shallows should last before escape is impossible.
- Whether the hidden bottom ending is worth the scope.
