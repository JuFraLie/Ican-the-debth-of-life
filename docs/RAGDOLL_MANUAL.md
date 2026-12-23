# Ragdoll & Swimming Movement Manual

This manual explains, from scratch, how Raka's cutout diver is built and
animated in the current game:

- a **Happy Wheels-style 2D ragdoll** made of 11 rigid bodies and 10
  angle-limited revolute joints, plus two extra grip constraints for the hands;
- **target-driven thrust-and-drag swimming**: the torso steers toward a swim
  target with a spring-damper, strokes drive a surge-timed target velocity
  with acceleration throttled against the body heading, and idle movement
  glides out on water drag; the limbs follow IK targets through soft PD
  "muscles", the chest and pelvis carry separate leans, and the legs
  flutter-kick in alternating phases;
- a **spear gun that is always visibly held** by both hands in every state
  (aiming all 360 degrees, facing either way, sprinting, stunned, firing and
  reeling), with smooth roll when the aim crosses vertical;
- a **left/right mirroring system** that keeps the art, the gun, and the
  physical hand targets consistent when Raka turns around.

The reference files are:

| File | Responsibility |
| --- | --- |
| `scripts/player/ragdoll_2d.gd` | Small PBD rigid-body solver: bodies, joints, angle limits, grip joints, optional ground contact and breakable joints, plus the 11-body/10-joint Happy Wheels rig builder. |
| `scripts/player/diver_visual.gd` | The `Visual` node: builds the rig, runs the fixed-step simulation, applies layered chest/pelvis pose leads, split core/limb water drag and inertia, kick surge and recoil/tether bracing, drives the muscles and flutter kick, places the gun, holds both hands on the gun, mirrors sprites and targets, and renders the 11 sprite parts. |
| `scripts/player/swim_controller.gd` | The `Player` controller: `body_angle` steering spring toward the swim/aim target, thrust-and-drag acceleration with stroke surge and counter-heading scaling, glide/stun/carry/tether/reel speed shaping, weapon recoil and tether feedback, oxygen, stun, firing, reeling and upgrades. |
| `scripts/player/spear_gun.gd` | Aims at the mouse, initializes its roll sign from the spawn rotation, and rolls the gun sprite smoothly with hysteresis when aiming left. |
| `scenes/player.tscn` | Node hierarchy and textures that wire the four scripts together. |
| `assets/player/processed/*.png` | The 11 cut body-part sprites (`torso`, `pelvis`, `head`, `leg_upper_1/2`, `leg_lower_1/2`, `arm_upper_1/2`, `arm_lower_1/2`). |
| `assets/speargun/processed/speargun.png` | The spear gun sprite. |

If you only remember one idea, remember this: **the sprites are not the
physics**. The physics lives in 11 invisible rigid bodies in the Player's local
frame, with `x` pointing right and `y` pointing down. `bodies[i].pos` and
`bodies[i].angle` are the truth. Sprites, the gun, and hand targets are all
derived from those bodies every frame.

---

## 1. Set up the scene tree first

Create `scenes/player.tscn` with this hierarchy:

```text
Player (CharacterBody2D, swim_controller.gd, collision_layer = 2, collision_mask = 1)
├─ Collision (CollisionShape2D, CapsuleShape2D radius 10 height 46, rotation PI/2)
├─ Visual (Node2D, diver_visual.gd)
├─ SpearGun (Node2D, spear_gun.gd)
│  ├─ Sprite (Sprite2D, speargun.png, centered = false, offset = (-5, -20), scale 0.375)
│  └─ Flashlight (PointLight2D, hidden by default)
├─ SpearCable (Node2D, top_level = true, spear_cable.gd)
└─ Camera (Camera2D, zoom 0.85, position smoothing)
```

Why this layout matters:

1. **Keep `Visual` unrotated and unscaled.** Do not rotate, flip, or scale the
   `Visual` node for swimming or for facing left. Gravity must always point
   toward the bottom of the screen, and the gun must stay in a stable frame.
   Everything is simulated in Player-local/world axes and rendered through a
   mirror transform instead.
2. **Keep `SpearGun` as a sibling of `Visual`, not its child.** `Visual` places
   the gun by writing `_gun.position` in Player coordinates. The gun keeps its
   own rotation (aim) and `scale.y` (roll), so it must be a separate Node2D.
3. **Make `Visual` process after `SpearGun`.** In `Visual._ready()` set
   `process_priority = 1`. `SpearGun` uses the default priority `0`, so in each
   frame it first updates `rotation` and `scale.y` from the mouse; then
   `Visual` reads that final gun transform to place the gun and compute the
   hand targets. If you reverse this order, the hands and gun use a
   one-frame-old aim during fast movement.
4. **Draw order is controlled by `z_index` on the runtime sprites**, not by
   reparenting nodes. See section 3.

The physical bodies are created at runtime inside `Visual` by
`_build_rig()`. `Visual` adds 11 `Sprite2D` children in `_build_sprites()` and
updates them in `_render_rig()`.

---

## 2. Build a tiny PBD ragdoll solver

Open `scripts/player/ragdoll_2d.gd`. It is a small position-based dynamics
(PBD) solver. You do not need a physics engine node for each limb.

### 2.1 Body

Each `Body` stores:

- `shape`: `0` = box, `1` = circle;
- `half` (box half-width and half-height in meters) or `radius`;
- `pos`, `angle`, `vel`, `ang_vel`;
- `mass`, `inv_mass`, `inertia`, `inv_inertia`;
- `force`, `torque`, damping, gravity scale, and `filter_group`.

`add_box()` computes mass from `density * width * height` and box inertia from
`mass * (w*w + h*h) / 12`. `add_circle()` uses `density * PI * r*r` and
`mass * r*r / 2`. Units are meters and radians. The visual layer later converts
meters to pixels with `PX_PER_M = 80.0`.

### 2.2 Joints

A `Joint` has two flavors in the current build:

- `kind = 0`, created by `add_revolute(body_a, body_b, world_anchor, lower,
  upper, break_force)`: a pin joining two bodies at a world point. The local
  anchors and `ref_angle` are computed from the spawn pose. `limit_enabled`
  is automatically turned on when `lower > -PI + 0.0001` or
  `upper < PI - 0.0001`.
- `kind = 1`, created by `add_grip(body_a, world_anchor, ...)` or
  `add_grip_local(body_a, local_anchor, world_anchor, ...)`: a pin from a
  specific point on one body to a fixed world point. `b = -1` marks a grip.
  The hand grips use this with `local_anchor = Vector2(0, 0.15)` on each
  forearm.

A revolute joint limit is always checked relative to the spawn reference
angle:

```gdscript
var angle := wrapf(b.angle - a.angle - joint.ref_angle, -PI, PI)
```

If `angle < lower` or `angle > upper`, the solver rotates both bodies in
proportion to their inverse inertia to push the joint back inside the range.
The position solver also repeats a limit-only pass 6 times after the 24 main
constraint iterations, so the limits stay stable.

### 2.3 One simulation step

`step(dt)` does this in order:

1. Clear per-joint impulses and reaction forces.
2. For every body: add gravity (only when `gravity_scale != 0`), integrate
   forces and torques into velocities, apply linear/angular damping, save
   `prev_pos` / `prev_angle`, then integrate position and angle.
3. Run `SOLVER_ITERS = 24` iterations over all enabled joints, solving
   position constraints. Grip joints project only body A; revolute joints
   solve the two-body 2x2 system and enforce angle limits.
4. Run 6 extra limit-only iterations.
5. Derive velocities from the actual position change:
   `vel = (pos - prev_pos) / dt`, `ang_vel = wrapf(angle - prev_angle, -PI, PI) / dt`,
   and wrap `angle` to `[-PI, PI]`.
6. If `ground_enabled`, apply ground velocity response.
7. Optional joint breaking: `reaction_force = step_impulse.length() / (dt * dt)`.
   If `joint.break_force > 0` and the reaction exceeds it, `joint.enabled`
   becomes false.

The `Ragdoll2D` class supports optional ground contact and breakable joints
for other callers. Raka's rig calls `build_happy_wheels(..., break_force=0.0)`
and leaves `ground_enabled = false`, so the diver's joints never break and the
body floats in water without touching the seabed solver.

**Collision groups:** every body in one character's rig receives the same
negative `filter_group` (`-1 - (abs(get_instance_id()) % 1000)`). This keeps
the Happy Wheels-style "one shared negative group per character" convention
for any external collision layer. The built-in solver only resolves joints
and optional ground contact; it does not run self-collision between parts.

### 2.4 The 11 bodies and 10 joints

`build_happy_wheels()` spawns the exact Happy Wheels-style spec in meters. The
canonical "spec frame" is upright with the head near `y = 0` and feet near
`y = 1.74`; `spawn_angle` rotates that whole specification. Raka spawns it
with `spawn_angle = BASE_TORSO_ANGLE + body_angle`, where
`BASE_TORSO_ANGLE = PI * 0.5`.

Bodies (density 100):

| Body | Shape and size | Spec center |
| --- | --- | --- |
| `head` | circle, radius `0.14` | `(0, 0.14)` |
| `chest` | box, half `(0.15, 0.20)` | `(0, 0.48)` |
| `pelvis` | box, half `(0.14, 0.11)` | `(0, 0.79)` |
| `upper_arm_far` / `upper_arm_near` | box, half `(0.055, 0.15)` | `(0, 0.49)` |
| `forearm_far` / `forearm_near` | box, half `(0.045, 0.17)` | `(0, 0.81)` |
| `thigh_far` / `thigh_near` | box, half `(0.07, 0.20)` | `(0, 1.10)` |
| `shin_far` / `shin_near` | box, half `(0.06, 0.22)` | `(0, 1.52)` |

Joints (anchors are in the spec frame, limits in degrees):

| Joint | Bodies (A -> B) | Anchor y | Limits |
| --- | --- | --- | --- |
| `waist` | pelvis -> chest | `0.68` | `-20 .. 45` |
| `neck` | chest -> head | `0.28` | `-30 .. 40` |
| `shoulder_far` / `shoulder_near` | chest -> upper arm | `0.34` | `-180 .. 60` |
| `elbow_far` / `elbow_near` | upper arm -> forearm | `0.64` | `-140 .. 0` |
| `hip_far` / `hip_near` | pelvis -> thigh | `0.90` | `-120 .. 30` |
| `knee_far` / `knee_near` | thigh -> shin | `1.30` | `0 .. 140` |

Count: 1 head + 1 chest + 1 pelvis + 2 upper arms + 2 forearms + 2 thighs
+ 2 shins = **11 bodies**, and waist + neck + 2 shoulders + 2 elbows + 2 hips
+ 2 knees = **10 revolute joints**.

Side index `0` is **far** (behind the gun, holds the gun's support point) and
side index `1` is **near** (in front of the gun, holds the grip). Use this
ordering consistently in the rig, sprites, IK and gun targets.

---

## 3. Turn bodies into cutout sprites

In `diver_visual.gd`:

```gdscript
const PX_PER_M := 80.0
const BODY_SCALE := 0.08
```

`_render_rig()` builds a local transform for each body:

```gdscript
var local_xf := Transform2D(
    body.angle + rot_offset,
    body.pos * PX_PER_M
)
local_xf.x *= BODY_SCALE
local_xf.y *= BODY_SCALE
sprite.transform = _flip_xf * local_xf
```

So `pos` is converted from meters to pixels, `angle` becomes the sprite
rotation (plus a per-part `rot_offset`), and the processed textures are scaled
by `BODY_SCALE` to match the pixel-space rig.

`_build_sprites()` creates the parts with these z-indices and offsets:

| Part | Texture | Rotation offset | z |
| --- | --- | --- | --- |
| upper arm far | `arm_upper_1` | `0` | `-1` |
| forearm far | `arm_lower_1` | `0` | `-1` |
| thigh far | `leg_upper_1` | `0` | `-1` |
| shin far | `leg_lower_1` | `0` | `-1` |
| pelvis | `pelvis` | `0` | `2` |
| chest | `torso` | `0` | `2` |
| head | `head` | `-PI * 0.5` | `2` |
| thigh near | `leg_upper_2` | `0` | `3` |
| shin near | `leg_lower_2` | `0` | `3` |
| upper arm near | `arm_upper_2` | `PI * 0.5` | `3` |
| forearm near | `arm_lower_2` | `0` | `3` |

The spear gun sits at `z = 1` from `scenes/player.tscn`, so the visual order
is **far limbs (-1) < gun (1) < pelvis/chest/head (2) < near limbs (3)**.
That is what makes the near hand visibly wrap in front of the gun and the far
hand sit behind it.

### 3.1 Mirroring when Raka faces left

Never flip the `Visual` node with `scale.x = -1`. Instead keep a `Transform2D`
called `_flip_xf` and apply it at the end of rendering and when converting
gun-local points into the physical rig frame.

In `_apply_flip(torso_angle)`:

```gdscript
var c := cos(torso_angle)
if c > FLIP_DEADZONE:        # FLIP_DEADZONE = 0.12 rad (~6.9 degrees)
    _flip_sign = 1.0
elif c < -FLIP_DEADZONE:
    _flip_sign = -1.0

if _flip_sign < 0.0:
    var rot := Transform2D(torso_angle, Vector2.ZERO)
    var rot_inv := Transform2D(-torso_angle, Vector2.ZERO)
    var refl := Transform2D(0.0, Vector2(1.0, -1.0), 0.0, Vector2.ZERO)
    _flip_xf = rot * refl * rot_inv
else:
    _flip_xf = Transform2D.IDENTITY
```

This is a reflection across the body's heading axis. The deadzone gives
hysteresis so that passing through a vertical heading does not rapidly toggle
the facing side. Sprites are drawn with `_flip_xf * local_xf`, and hand
targets use the same `_flip_xf` when converting gun points into physical
space, so rendering and physics always agree.

When `_flip_sign` changes, the physical arms are re-posed to the new mirrored
IK solution before grips update (`_pose_physics_arms(targets)` in
`_control_step`). That avoids dragging the arms through joint limits or
letting the grip constraints yank the torso when the character turns around.

---

## 4. Put the rig in the water and let it lag

### 4.1 Rig placement

`_build_rig()` computes a spawn origin so that the resting chest sits at
`REST_CHEST_PX` and the pelvis at `REST_PELVIS_PX` in the body-aligned frame:

```gdscript
const REST_CHEST_PX := Vector2(-12.0, 0.0)
const REST_PELVIS_PX := Vector2(-36.8, 0.0)
const BASE_TORSO_ANGLE := PI * 0.5
```

The chest's spec center is `0.48 m` from the original spec origin; rotating
that offset by `BASE_TORSO_ANGLE` and subtracting it from `REST_CHEST_PX`
gives `origin_base`, which is then rotated by `_body_angle` and passed to
`build_happy_wheels()` in meters, with spawn angle
`BASE_TORSO_ANGLE + _body_angle`.

Every body is then configured for water:

- `gravity_scale = WATER_GRAVITY_SCALE = 0.055` (a slight downward bias; the
  solver's own gravity is always `Vector2(0, 10)` screen-down);
- `linear_damp = WATER_LINEAR_DAMP = 4.2`, `angular_damp = WATER_ANGULAR_DAMP = 4.8`;
- root forces pull the rig toward its swim pose, not hard-set it.

### 4.2 Root springs and layered chest/pelvis leads

Every fixed step, `_update_pose_leads(dt)` feeds rotations and side offsets
into `_apply_root_controls()`, which pulls the chest and pelvis toward targets
rotated by `body_angle`:

| Control | Position KP / KD | Orientation KP / KD | Notes |
| --- | --- | --- | --- |
| `chest` | `118 / 17` | `145 / 18` | Main torso spring. |
| `pelvis` | `64 / 11` | `145 * 0.62 / 18 * 0.62` | Softer position and orientation than chest, so the hips visibly trail the torso. |

Position is a PD spring (`mass * (kp * pos_err - kd * vel) * strength`) and
orientation is a torque PD (`inertia * (kp * angle_err - kd * ang_vel) * strength`).
Because this is a force/torque, the torso and pelvis have inertia and settle
with a natural overshoot/lag instead of snapping to the rest pose.

The pose leads add a second layer above those springs:

- `_update_pose_leads()` converts the aim error, `turn_rate` and lateral
  controller acceleration into `_chest_lead` (clamped `-0.16 .. 0.22 rad`,
  responded at `9 /s`) and `_pelvis_lead` (clamped `±0.10 rad`, responded at
  `8 /s`). Gains: `AIM_LEAD_GAIN = 0.14`, `TURN_LEAD_GAIN = 0.045`,
  `ACCEL_LEAD_GAIN = 0.022`. The chest leans into aim, turn and acceleration;
  the pelvis counter-leans against the turn and adds a kick wave
  (`sin(stroke_phase * 2) * wave_amp * drive`, with `WAIST_WAVE_TREAD = 0.018`,
  `SLOW = 0.035`, `FAST = 0.055`).
- The target positions add a side-to-side body wave:
  `BODY_CHEST_WAVE_M = 0.012`, `BODY_PELVIS_WAVE_M = 0.018`, plus a small
  idle-breath drift of `0.0008 m * sin(ambient_time * 1.6)` when effort is
  low. The wave terms are scaled by `effort_gate = effort * muscle_scale`, so
  an idle diver breathes quietly while a sprinting one visibly undulates.

You can see this layering clearly when the character accelerates, turns, or
gets hit: the chest catches up first with its lean, the pelvis follows and
counter-leans, and the legs trail from the hips and knees.

### 4.3 Split core/limb water drag, inertia, kick surge and bracing

The root springs do not replace the water; they sit on top of:

- **Linear/angular damping** on every body (`4.2`, `4.8`) so motion is
  viscous rather than springy forever.
- **Motion-relative flow drag** (`_apply_water_forces`): every body receives
  `-_parent_velocity_m * flow_k * mass`. Core bodies (`chest`, `pelvis`,
  `head`) use `FLOW_DRAG_CORE = 1.55`; limbs use the higher
  `FLOW_DRAG_LIMB = 2.15`, so hands and feet visibly trail the torso while
  swimming.
- **Acceleration inertia** in the same pass: every body also receives
  `-_controller_accel_m * inertia_k * mass`, with `INERTIA_CORE = 0.24` and
  `INERTIA_LIMB = 0.42`. The controller publishes its actual per-step
  acceleration (after `move_and_slide()` and world-bound clamping, capped at
  `ACCEL_CAPTURE_LIMIT = 2600 px/s²`); the rig converts it to metres and caps
  it at `MAX_ACCEL = 32 m/s²`. Starting, stopping and turning therefore pull
  the limbs behind the core.
- **Kick surge** (`_apply_kick_drive`): while `_effort > 0.001` and the diver
  is not mostly stunned, a two-per-cycle pulse
  (`0.5 - 0.5 * cos(2 * stroke_phase)`) drives the pelvis forward along
  `body_angle` and pushes the shins back:
  `pelvis += forward * drive * mass`, `shin -= forward * drive * 0.55 * mass`,
  where `drive = effort * muscle_scale * (0.30 + 0.70 * pulse) * 1.35 * (1 + 0.35 * sprint_blend)`
  (`KICK_SURGE_ACCEL = 1.35`, `KICK_SURGE_SHIN_SCALE = 0.55`). This is the
  subtle forward lurch with every stroke that complements the controller's
  `stroke_surge`.
- **Recoil and tether bracing**: when `fire_recoil` or `reel_tension` is
  active, the chest and pelvis receive
  `pull_dir * 1.8 * tether - aim_dir * 4.6 * recoil` per unit mass
  (`TETHER_BRACE_ACCEL = 1.8`, `RECOIL_BRACE_ACCEL = 4.6`). `pull_dir` is the
  smoothed `tether_direction` from the controller (pointing at the hooked
  fish, falling back to the aim direction), so a taut line leans Raka toward
  the fish while firing kicks him back along the barrel.

### 4.4 Stun

`swim_controller.stun_timer > 0` makes `_muscle_scale` blend toward
`STUN_MUSCLE = 0.06` at `STUN_BLEND = 9.0 / s`. Root strength has a floor of
`STUN_ROOT_FLOOR = 0.10`, and muscle strength scales down with
`_muscle_scale`, so limbs go limp and the body droops while still floating.
The controller also zeroes effort, stops advancing `stroke_phase` while
stunned, and lets the heading angular velocity decay with `stun_turn_damp`
while air drag slows the knockback (section 5). The hand grip joints remain
active, so Raka still visibly holds the gun while stunned.

---

## 5. Swimming control in `swim_controller.gd`

The movement model is thrust-and-drag with a steering spring: the body heading
follows a PD spring, the feet drive a target velocity with a stroke-rate surge,
acceleration is throttled when input opposes the body heading, and releasing
input lets the diver glide out on brake plus exponential drag. Every motion
detail is published as a signal for the rig and audio.

### 5.1 Torso heading (`body_angle`)

`_update_body_heading(delta, wish)`:

1. If the diver is stunned, `_body_angular_velocity` decays exponentially at
   `stun_turn_damp = 5.5 / s`; `body_angle` keeps coasting and `turn_rate` is
   still published (the stance spring is off while stunned).
2. If a movement key is held (`wish.length() > 0.05`), target angle is
   `wish.angle()`.
3. Otherwise (idle/aiming), `_aim_stance_angle()` picks `aim_angle ± 45°`
   (`idle_stance_offset = PI / 4`), whichever is closer to the current
   `body_angle` (ties pick the lower one). So the diver idles at a diagonal,
   gun-ready stance instead of rotating rigidly with the mouse.
4. Apply a PD spring:

```gdscript
var error := wrapf(target_angle - body_angle, -PI, PI)
var strength := body_turn_strength_fast if sprinting else body_turn_strength
strength *= speed_scale()
if not wants_to_swim:
    strength *= idle_turn_scale
var torque := strength * error - body_turn_damping * _body_angular_velocity
_body_angular_velocity = clampf(
    _body_angular_velocity + torque * delta, -max_turn_rate, max_turn_rate
)
body_angle = wrapf(body_angle + _body_angular_velocity * delta, -PI, PI)
turn_rate = _body_angular_velocity
```

Defaults: `body_turn_strength = 40`, sprint `body_turn_strength_fast = 56`,
damping `12`, `max_turn_rate = 9.5 rad/s`, idle `idle_turn_scale = 0.82`.
`speed_scale()` is the ratio of the current upgraded swim/sprint speed to the
base speed, clamped to `[0.5, 3.0]`, so faster fins also strengthen the
swimming muscles and steering. The angular velocity clamp prevents
instantaneous spins even under extreme input changes.

### 5.2 Thrust-and-drag acceleration

`_integrate_swimming(delta, wish)` replaces the old two-stage filter:

```gdscript
if stun_timer > 0.0:
    velocity = velocity.move_toward(Vector2.ZERO, water_brake * 0.7 * delta)
    velocity *= exp(-stun_drag * delta)
    target_velocity = Vector2.ZERO
else:
    var speed := _current_swim_speed()
    var desired := wish * speed
    if wish.length() > 0.05:
        desired = _apply_stroke_surge(desired)
        var align := wish.normalized().dot(Vector2.from_angle(body_angle))
        var steer_gain := lerpf(counter_accel_scale, 1.0, smoothstep(-0.35, 0.55, align))
        var accel := swim_accel * steer_gain
        if sprinting:
            accel *= 1.0 + sprint_accel_bonus
        accel *= clampf(speed_scale(), 0.75, 1.35)
        velocity = velocity.move_toward(desired, accel * delta)
    else:
        velocity = velocity.move_toward(Vector2.ZERO, water_brake * delta)
        velocity *= exp(-glide_drag * delta)
    target_velocity = desired
move_and_slide()
# clamp position to world_bounds and zero blocked velocity components
acceleration = (velocity - previous_velocity) / maxf(delta, 0.0001)
# capped at ACCEL_CAPTURE_LIMIT = 2600 px/s²
```

Defaults: `swim_speed = 132`, `sprint_speed = 225`, `swim_accel = 520`,
`counter_accel_scale = 0.34`, `sprint_accel_bonus = 0.24`,
`water_brake = 255`, `glide_drag = 1.65`, `stun_drag = 2.35`. The alignment
term runs from `counter_accel_scale` (34% acceleration when pushing against
the body heading) up to full acceleration once the input is aligned with the
torso, so turnarounds feel heavy and the body leads into the new direction.
Sprinting adds thrust acceleration as well as top speed. Releasing input
first brakes at `water_brake` then exponentially drags to rest, giving a
smooth glide. After `move_and_slide()` the actual velocity change is saved in
`acceleration` (including collisions and world-bound clamps) so the rig's
inertia force reflects real motion, not intent.

`_current_swim_speed()` composes every speed modifier:

```gdscript
var speed := sprint_speed if sprinting else swim_speed
speed *= clampf(1.0 - carry_weight * 0.06, 0.55, 1.0)
if move_input.y < -0.05 and carry_weight > 0.0:
    speed *= 0.85
var tension := _current_tether_tension()
if tension > 0.0:
    speed *= 1.0 - tension * 0.34
if reeling and spear_state == SpearState.HOOKED and hooked_fish != null:
    speed *= 0.88
```

Carry weight (`carry_weight_slowdown = 0.06` per kg, floor `0.55`) slows
swimming and slows upward swimming an extra 15% when loaded; taut tether
(`tether_slowdown = 0.34`) slows proportionally to tension; reeling a hooked
fish costs another 12% (`reel_move_scale = 0.88`). During stun, input is
ignored, braking is `0.7 * water_brake`, and `stun_drag` bleeds off knockback
from `bump()`.

Stroke surge multiplies the target velocity twice per kick cycle:

```gdscript
var power := 0.5 - 0.5 * cos(2.0 * stroke_phase)
var effort_gate := 0.35 + 0.65 * clampf(_effort_smooth, 0.0, 1.0)
var factor := 1.0 + stroke_surge * (2.0 * power - 1.0) * effort_gate
return desired * factor
```

With `stroke_surge = 0.16`, the target oscillates ±16% at full effort around
the nominal speed (mean factor 1), giving a visible pulse on top of the
average speed.

### 5.3 Stroke cycle and published signals

`_update_stroke(delta, moving, sprinting)` owns the kick cadence:

- **Kick rates** (`kick_rate_tread = 0.50`, `kick_rate_swim = 1.15`,
  `kick_rate_sprint = 1.85` Hz) blend at `stroke_rate_response = 6 /s`.
- **Effort** blends at `effort_attack = 8 /s` when rising and
  `effort_release = 4.5 /s` when falling: target is `0` while stunned or
  idle, `0.55` while moving, `1.0` while sprinting, and `0.22` while reeling
  a hooked fish without movement input.
- `stroke_phase` advances by `TAU * stroke_rate * delta`, wrapped to
  `[0, TAU)`; it freezes while stunned.
- `bump()`, `_locked_tick()` and `_integrate_swimming()` keep the published
  `move_input`, `target_velocity`, `acceleration` and movement flags in sync
  with the actual state.

Fields exposed by `SwimController` for the rig, audio and HUD:

| Field | Meaning |
| --- | --- |
| `body_angle`, `turn_rate` | Torso heading (rad) and angular velocity (rad/s). |
| `move_input`, `target_velocity`, `acceleration` | Current wish vector, desired velocity and measured acceleration (px/s²); consumed by `diver_visual.gd`. |
| `stroke_phase`, `stroke_rate`, `swim_effort` | Kick cycle phase (rad), smoothed cadence (Hz) and effort `0..1`. |
| `fire_recoil` | `1.0` at firing, decays exponentially at `recoil_decay = 12 /s`. |
| `reel_tension` | Smoothed `0..1` tether tension readout (`8 /s` response). |
| `tether_direction` | Unit vector from gun muzzle toward the hooked fish, or zero when not hooked. |
| `moving`, `sprinting`, `reeling`, `stun_timer`, `locked` | State flags read externally (fish/monster AI, HUD, rig). |
| `velocity`, `depth`, `zone`, `oxygen`, `oxygen_max`, `light_battery` | Movement/run state used by world systems and HUD. |

### 5.4 Weapon feel, tether feedback and camera

- **Firing:** `_shoot_spear()` is blocked while locked, stunned, while the
  spear is not `READY`, or when the muzzle is above the water surface. On a
  valid shot it sets `spear_state = FLYING`, pushes the player back with
  `velocity -= aim * recoil_impulse` (`42 px/s`), and sets
  `fire_recoil = 1.0`; `_decay_feedback()` relaxes it to zero every physics
  step. The rig reads `fire_recoil` for its recoil brace and arm stiffening.
- **Tether:** `_update_hooked()` grows `line_length` by the fish's
  `line_pull * pull_multiplier`, lets reeling shorten it at `reel_speed`, and
  clamps the fish to the line. `_update_tether_readout()` computes raw
  tension `(distance / line_length - 0.72) / 0.28` clamped to `0..1`, adds the
  `0.25` base and a `0.88` floor while reeling, smooths at `8 /s`, and points
  `tether_direction` from the muzzle at the fish. The rig uses this for its
  tether brace and lean.
- **Camera:** `_update_camera()` looks ahead along actual velocity:
  `look = (clamp(vx / base_sprint, -1, 1) * camera_look_ahead_x,
  clamp(vy / base_sprint, -1, 1) * camera_look_ahead_y)` with `34 px` and
  `18 px` defaults, smoothed at `3.2 /s` horizontally and `2.6 /s`
  vertically. Near the surface the vertical offset blends from
  `camera_offset_y = -46` to `camera_lookup_offset_y = -320` across
  `camera_lookup_distance = 190`. Sprinting zooms toward
  `camera_zoom_sprint = 0.82` from the base `0.85` at
  `camera_zoom_response = 2.4 /s`.
- `locked` stops movement, input, firing and bump, brakes velocity quickly in
  `_locked_tick()`, and keeps rig signals updated so the pose still settles.
- Carry weight, oxygen drain/refill/depth multipliers, zones, flashlight
  battery/flicker, spear flight/hook/return/landing, audio cues and upgrades
  keep their existing gameplay contracts; only the motion model and feedback
  signals were redesigned.

---

## 6. Make the limbs swim: IK targets plus PD muscles

`diver_visual.gd` never sets limb angles directly during normal swimming.
Instead it computes target joint angles with IK and drives the joints with PD
"muscles". That is what gives the limbs their soft, lagging follow-through.

### 6.1 Muscle helper

`_muscle_joint(joint_index, target, kp, kd, strength)`:

1. Clamps `target` inside the joint limits with a small safety margin
   (`JOINT_MARGIN = 0.02 rad`).
2. Computes relative angle and relative angular velocity
   `b.ang_vel - a.ang_vel`.
3. Computes a PD torque `strength * i_eff * (kp * err - kd * rel_vel)` and
   clamps it to `i_eff * MAX_JOINT_ACCEL` (`190 rad/s²` equivalent).
4. Applies equal and opposite torques to bodies A and B.

Important detail: when `joint.limit_enabled` is true, the code does **not**
`wrapf` the error. If the joint is already past a limit, wrapping the error
would make the muscle push the long way around and fight the limit stopper.
Only unlimited joints wrap the error.

### 6.2 Flutter kick

The controller owns the cadence: `stroke_phase` advances at `stroke_rate`
(`0.50 / 1.15 / 1.85 Hz` for tread/swim/sprint, section 5.3) and
`diver_visual.gd` only chooses the shape from `swim_effort` and
`_sprint_blend`:

| State | Sway `KICK_SWAY_*` (m) | Reach `KICK_REACH_*` | Retract `KICK_RETRACT_*` (m) | Extend `KICK_EXTEND_*` (m) | Waist wave `WAIST_WAVE_*` (rad) |
| --- | --- | --- | --- | --- | --- |
| Idle / tread | `0.10` | `0.93` | `0.07` | `0.005` | `0.018` |
| Moving (slow) | `0.16` | `0.942` | `0.05` | `0.012` | `0.035` |
| Sprinting | `0.22` | `0.932` | `0.095` | `0.02` | `0.055` |

`_apply_muscles()` interpolates those rows with `swim_blend =
smoothstep(0.0, 0.55, drive)` and then `_sprint_blend`. For each leg with
`phase = stroke_phase + (PI if side == 0 else 0)`:

```gdscript
var swing := sin(phase)
var power := maxf(swing, 0.0)
var recovery := maxf(-swing, 0.0)
var sway := swing * sway_amp
var reach := LEG_TOTAL_LEN * (reach_frac + extend * power - retract * recovery)
reach -= LEG_TOTAL_LEN * 0.018 * _tether * recovery
var leg_angles := _leg_ik(Vector2(sway, reach))
```

`_leg_ik()` interprets the vector `(x, y)` in the pelvis-aligned target frame
where `x` is toward the belly and `y` is backward along the leg. It clamps
the target distance to `[|0.40 - 0.44| + 0.005, 0.40 + 0.44 - 0.005]`, solves
the two-circle intersection for the knee, and places the knee on the belly
side (`x > 0`) so the knee bends in its `0..140°` limit range. It converts the
thigh and shin directions into relative angles:

```gdscript
var hip_rel := atan2(-thigh_dir.x, thigh_dir.y)
var shin_rel := atan2(-shin_dir.x, shin_dir.y)
var knee_rel := wrapf(shin_rel - hip_rel, -PI, PI)
```

Those two angles are fed to `_muscle_joint` for `hip_side` and `knee_side`
with `LEG_KP = 98`, `LEG_KD = 11`. Leg strength is
`muscle * clamp(_controller_speed_scale, 0.6, 1.7) * (0.62 + 0.38 * max(drive, 0.25)) * (1 + 0.20 * sprint_blend + 0.10 * tether)`.
Opposite phases on the two sides give an alternating flutter kick; the
`power` term stretches the reach on the downstroke, the `recovery` term
retracts the foot to bend the knee on the upstroke, and a taut tether
shortens the recovery reach by a further 1.8% for a braced, less splashy
kick. The controller's surge and the visual's kick drive (section 4.3) add
the matching body pulse.

### 6.3 Arms and hands

For each side, `_apply_muscles()` calls `_arm_ik(shoulder_anchor,
target, chest.angle, shoulder_j, elbow_j)`:

- Arm lengths are `ARM_UPPER_LEN = 0.30` and `ARM_HAND_LEN = 0.32` (meters);
  target is clamped to `[0.025, 0.615]` meters from the shoulder.
- Law of cosines gives the shoulder angle `alpha`; both elbow-bend solutions
  (`dir.angle() + alpha` and `dir.angle() - alpha`) are tested.
- For each solution it computes `shoulder_rel` and `elbow_rel`, measures the
  total limit violation with `_joint_limit_violation()`, and picks the
  solution with the least violation. If both are equally feasible, it picks
  the one whose elbow points more toward the belly.
- The shoulder and elbow joint targets are then driven by `ARM_KP = 132`,
  `ARM_KD = 13`, with strength boosted by
  `1.0 + 0.32 * recoil + 0.16 * tether + 0.08 * sprint_blend` so the arms
  visibly brace on recoil and tether tension and tighten slightly in a sprint.

The same `_arm_ik` result is also used for the instant "re-pose" on flip or
very fast aim jumps described in the next section.

### 6.4 Waist, neck and head

The waist muscle target is `_chest_lead - _pelvis_lead` clamped to
`±0.34 rad`, driven with `WAIST_KP = 104`, `WAIST_KD = 13`. This links the
layered chest/pelvis leads into the actual waist joint so the torso bend is
visible in the body, not only in root springs.

The head keeps looking along the aim direction. With `aim_angle =
_aim_angle()`, the chest-to-head target is `aim_angle + BASE_TORSO_ANGLE`
when facing right, or mirrored as `2 * _body_angle + BASE_TORSO_ANGLE -
aim_angle` when flipped. The difference from the current chest angle becomes
the `neck` muscle target with `NECK_KP = 62`, `NECK_KD = 10`, so the head lags
softly behind the cursor instead of snapping.

---

## 7. Keep both hands on the spear gun

This is the part that most often breaks in cutout rigs. The system below was
chosen because it keeps the visual gap at zero for all aim angles while still
letting the torso move physically.

### 7.1 Gun anchor points

In gun-local pixel coordinates:

```gdscript
const GUN_MID_POINT := Vector2(20.25, -2.25)
const GRIP_POINT := Vector2(10.5, 0.0)      # near hand (side 1)
const SUPPORT_POINT := Vector2(30.0, -4.5)  # far hand (side 0)
```

Relative to `GUN_MID_POINT`, the two hands sit at `(-9.75, +2.25)` and
`(+9.75, -2.25)`: a small diagonal separation along and across the gun.

The hold midpoint is always placed `HOLD_FORWARD_PX = 34.0` pixels in front of
the shoulder line, along the chest's forward axis. `_chest_mid_local` is
computed once in `_build_rig()` as:

```gdscript
var shoulder_anchor := _doll.joints[int(_ids["shoulder"][0])].local_a
_chest_mid_local = shoulder_anchor + Vector2(0.0, -HOLD_FORWARD_PX / PX_PER_M)
```

The arm length (`0.30 + 0.32 = 0.62 m`) and shoulder placement were chosen so
that both hand points remain reachable from this fixed midpoint for every
360° aim angle and both mirror signs. The pose study found a worst-case
feasibility margin of about `17.8°`; the current stress and mixed-state
harnesses stay above `12.6°` even under instant 180° aim jumps, rapid flips,
stun, firing and reeling. If you move the hold midpoint farther forward,
shorten the arms, or widen the hand separation, check reachability over a
full aim circle again.

### 7.2 The per-step hand-hold sequence

Each fixed control step runs these steps in this order:

1. **Read the pre-step chest pose** (`_update_gun_hold`):
   `mid_phys_px = (chest.pos + _chest_mid_local.rotated(chest.angle)) * PX_PER_M`.
2. **Place the gun so its midpoint lands there visually**:
   `mid_vis_px = _flip_xf.basis_xform(mid_phys_px)`, then
   `_gun.position = mid_vis_px - _gun.transform.basis_xform(GUN_MID_POINT)`.
   `_gun.transform` includes the gun's aim rotation and current `scale.y`
   roll, so `basis_xform()` correctly rotates and flips the anchor differences
   even when aiming left.
3. **Compute the two physical hand targets** in the rig's physical (unflipped)
   frame:
   ```gdscript
   _hold_offsets[side] = (
       _flip_xf.basis_xform(_gun.transform.basis_xform(point - GUN_MID_POINT))
       / PX_PER_M
   )
   targets[side] = mid_phys_px / PX_PER_M + _hold_offsets[side]
   ```
   `side 0` uses `SUPPORT_POINT`; `side 1` uses `GRIP_POINT`.
4. **Handle discontinuities** (`_control_step`):
   - On a flip-sign change (`_flip_sign != _arm_flip_sign`), the hand targets
     have jumped to the mirrored side of the body. The code immediately
     re-poses the upper arms and forearms to the new IK solution
     (`_pose_physics_arms(targets)`) and zeroes their velocities. Without
     this, the PBD grip joints yank the arms across the body through the
     joint limits and pull the chest off pose.
   - On a huge single-step aim jump (`aim_jump > AIM_SNAP_ANGLE = 0.85 rad`,
     about 48.7 degrees in one 1/60 s step), the same re-pose happens. Smooth
     aim motion up to 48°/frame (2880°/s), just under the threshold, uses only
     the normal muscle/grip path; this snap protects against faster mouse
     flicks where the IK target would jump across the body's reachable space
     between two solver steps. `_hold_aim_angle` is updated every step.
5. **Attach the grips** (`_update_grips`): for each side call
   `_doll.update_grip(grip_joint, targets[side])`, where the grip joint was
   created once in `_add_grips()` as:

   ```gdscript
   _grip_joints.append(_doll.add_grip_local(
       fore_i, Vector2(0.0, HAND_LOCAL_Y), targets[side], 0.0
   ))
   ```

   `HAND_LOCAL_Y = 0.15` meters along the forearm. The PBD solver enforces
   `forearm.pos + local.rotated(forearm.angle) == target` every substep.
6. **Drive the arm muscles** toward the same IK pose, then call
   `_doll.step(FIXED_DT)` and finally `_render_rig()`.

Because `_update_grips()` and the gun placement use the *same* `targets` and
the *same* pre-step chest pose, the rendered hand points and the gun's
rendered grip/support points coincide exactly, including after flipping. The
grip is a hard positional constraint, while the arm muscles are soft, so the
arms follow the gun without the gun being pulled around by the torso.

One timing consequence is intentional: the gun midpoint uses the chest pose
from before `_doll.step()`, while the rendered chest uses the post-step pose.
In calm motion the difference is under a pixel; during the fastest tested turns
it peaked at about `4.23 px` (and `3.17 px` across the 944-frame mixed run).
The hand gap stays around `0.00008 px`. If you try to "fix" that by snapping
the gun to the post-step chest without also moving the hand targets and
re-solving the grips, the hands will trail the gun by the same amount. Keep
the gun and targets computed from the same pose.

### 7.3 Why the closed-form 34 px midpoint is safe

The arm midpoint is not recomputed from the gun's visible position in some
approximate IK pass; it is a deterministic function of the chest and current
aim. The original rig was checked with a dynamic-programming reachability
search over all aim angles, both support signs, and the arm joint limits. The
result was that a fixed `34 px` forward midpoint stays feasible everywhere,
with a worst-case joint margin of about `17.8°` in the pose study. The current
headless integration and stress runs confirmed:

- smooth aim up to `2880°/s` (48°/frame), full heading flips, sprint, slow and
  idle: `0.00009 px` hand gap, minimum arm margin `12.63°`;
- instant aim jumps of `10°` up to `180°` every `0.1 s`: `0.00008 px` hand
  gap, minimum arm margin `17.20°`, no joint-limit violations;
- rapid reversals with 38 flips over 480 frames while aiming all over:
  `0.00008 px` hand gap, minimum arm margin `16.54°`;
- 944-frame mixed-state real-player run (stun, instant jumps, sprint, idle,
  fire/reel/tether, locked): `max_gap = 0.000084 px`,
  `max_gap_phys = 0.000080 px`, `min_arm_margin = 13.777°`,
  `min_joint_margin = -0.003°`, `max_gun_mid_err = 3.171 px`.

### 7.4 Smooth gun roll in `spear_gun.gd`

The gun texture is drawn with its grip below the barrel. When aiming left,
the sprite must flip vertically so the gun does not look upside down. Do not
flip at `cos(angle) == 0`: that makes the grip and support points jump across
the gun at the exact frame you cross vertical, which makes the hand targets
jump and can yank the arms.

Instead `spear_gun.gd` keeps a sign with hysteresis and exponentially smooths
`scale.y`; `_update_roll(delta)` is split out so tests can drive it without
mouse events, and `_ready()` initializes the sign from the spawn rotation so a
gun spawned facing left does not spend its first frames rolling over:

```gdscript
const ROLL_DEADZONE := 0.12   # about 6.9 degrees either side of vertical
const ROLL_RESPONSE := 24.0

var _roll_sign := 1.0

func _ready() -> void:
    var c := cos(rotation)
    if c < -0.001:
        _roll_sign = -1.0
    elif c > 0.001:
        _roll_sign = 1.0
    scale.y = _roll_sign

func _process(delta: float) -> void:
    var to_mouse := get_global_mouse_position() - global_position
    if to_mouse.length() > 0.5:
        rotation = to_mouse.angle()
    _update_roll(delta)

func _update_roll(delta: float) -> void:
    var c := cos(rotation)
    if c > ROLL_DEADZONE:
        _roll_sign = 1.0
    elif c < -ROLL_DEADZONE:
        _roll_sign = -1.0
    scale.y = lerpf(scale.y, _roll_sign, 1.0 - exp(-ROLL_RESPONSE * delta))
```

Behavior:

- Between `83.1°` and `96.9°` (`cos` within `±0.12`), `_roll_sign` holds its
  previous value.
- Flipping from right to left happens at about `96.9°` once moving up, and
  flips back at about `83.1°` once moving down, so small jitter around vertical
  does not chatter.
- `scale.y` moves exponentially toward the sign (about 95% in 8 frames at
  60 fps); a full 180° cursor jump never snaps `scale.y` in a single frame.
- The direct `spear_gun.gd` harness drives both `_update_roll()` and real
  mouse events through `_process()`: sweeping up in 2° steps flips once at
  `98°`, holds the sign at exact vertical and through `87..93°` jitter, and
  flips back once at `82°` on the way down; the maximum roll step equals the
  theoretical bound `2 * (1 - exp(-24/60)) = 0.65936`; an instant 180° flick
  steps `1.0 -> 0.34064 -> -0.10134` (exact exponential); real mouse motion
  aims right/down/left/up within `0.01°`; and spawned left/right guns start
  with signs `-1` and `+1` respectively.

`aim_direction()` returns `Vector2.RIGHT.rotated(rotation)`. Because the gun
is a sibling of `Visual` and placed by `Visual` each step, `swim_controller`
can keep using `gun.global_position + aim * 42` for muzzle position, spear
spawning and flashlight effects without any special-case for aiming direction.

---

## 8. End-to-end control flow

For one fixed `1 / 60 s` simulation substep in `Visual._process()`:

```text
1. Read body_angle from Player (fallback: gun rotation).
2. _apply_flip(body_angle) -> update _flip_sign and _flip_xf.
3. _control_step(FIXED_DT):
   a. _read_controller(): read stun_timer, sprinting, moving, speed_scale,
      velocity, turn_rate, fire_recoil, reel_tension, tether_direction,
      stroke_phase, stroke_rate, swim_effort and acceleration; blend
      _muscle_scale, _effort and _sprint_blend; smooth tether direction.
   b. _update_pose_leads(): aim/turn/acceleration chest lead, counter-lean
      pelvis lead and kick wave.
   c. Set solver gravity screen-down; _apply_water_forces(): split core/limb
      flow drag and inertia, plus recoil/tether brace.
   d. _apply_kick_drive(): two-per-cycle pelvis/shins surge along body_angle.
   e. _apply_root_controls(): chest/pelvis root springs toward rotated rest
      pose plus side wave and idle breath, scaled by muscle/root floor.
   f. _update_gun_hold(): place gun from pre-step chest pose, compute hand targets.
   g. If flip changed or aim jumped > AIM_SNAP_ANGLE, _pose_physics_arms(targets).
   h. _update_grips(targets): pin forearm hand points to targets.
   i. _apply_muscles(targets): waist/neck lead, arm IK PD (boosted by
      recoil/tether/sprint), alternating leg flutter IK PD with kick shape.
4. _doll.step(FIXED_DT): PBD integrate + 24 joint/limit iterations + velocity update.
5. _render_rig(): place all 11 sprites using body pose, rot_offset, BODY_SCALE,
   and _flip_xf.
```

`Visual._process()` accumulates real frame delta (clamped to `0.033 s`) and
runs at most `MAX_SUBSTEPS = 4` fixed substeps per rendered frame, then renders
once. This keeps the physics deterministic at 60 Hz even if a frame hitches.
At normal 60 fps it runs exactly one substep per frame.

`SwimController._physics_process()` runs separately at the physics rate and
updates `body_angle`, `turn_rate`, `velocity`, `acceleration`, stroke/effort
state, recoil/tether feedback, `sprinting`, `moving`, `stun_timer` and
upgrade effects. `Visual` reads those properties; it never writes back to the
controller. The gun's `_process()` runs before `Visual` in the frame because
of `process_priority = 1` on `Visual`.

---

## 9. Reproduce it step by step

This is the practical build order for a new character or a fresh project:

1. **Create the scene tree** from section 1. Do not rotate, flip or parent the
   gun under `Visual`. Set `Visual.process_priority = 1`.
2. **Copy or recreate `Ragdoll2D`** with `Body`, `Joint`, `add_box`,
   `add_circle`, `add_revolute`, `add_grip`, `add_grip_local`, `update_grip`,
   `step`, `_solve_joint_position`, `_enforce_joint_limit`, and
   `build_happy_wheels`. Verify the counts: 11 bodies, 10 revolute joints.
3. **Create the 11 sprites** from the processed part textures in
   `_build_sprites()`. Assign z-indices and `rot_offset` exactly as listed in
   section 3. Use `_render_rig()` with `PX_PER_M = 80`, `BODY_SCALE = 0.08`
   and `_flip_xf`; never set `scale.x = -1` on the rig root.
4. **Add the water controls** to `_control_step()`: layered chest/pelvis leads,
   root PD springs, linear/angular damping, split core/limb flow drag and
   acceleration inertia, kick surge, recoil/tether bracing, and stun
   muscle/root scaling.
5. **Add `SwimController` movement**: `body_angle` steering spring toward
   movement or idle aim stance, thrust-and-drag target velocity with
   counter-heading acceleration scaling, stroke cadence/surge and glide drag,
   stun/carry/tether/reel speed shaping, and recoil/tether feedback. Expose
   `sprinting`, `moving`, `stun_timer`, `speed_scale()`, `velocity`,
   `acceleration`, `turn_rate`, `stroke_phase`, `stroke_rate`, `swim_effort`,
   `fire_recoil`, `reel_tension`, `tether_direction` and `body_angle` for the
   visual script to read.
6. **Add limb IK and muscles**: `_arm_ik` with limit-aware elbow choice,
   `_leg_ik` with knee on the belly side, `_muscle_joint` with clamped limits,
   alternating kick phases and shape per effort/sprint, waist lead, and head
   tracking.
7. **Add the gun hold**: define the three gun points, compute
   `_chest_mid_local` from the shoulder anchor, implement `_update_gun_hold`,
   create grips with `add_grip_local` on the forearms, update those grips every
   substep, compute offsets through `_flip_xf` and the gun transform, and
   re-pose arms on flip changes or aim jumps over `0.85 rad`.
   Start with `HOLD_FORWARD_PX = 34` and verify the hand targets stay within
   arm reach for all 360°.
8. **Add `spear_gun.gd`**: mouse aim, spawn-rotation roll initialization,
   `scale.y` roll with deadzone `0.12`, exponential response `24` and
   `aim_direction()`.
9. **Wire firing/reeling/upgrades** only through the controller; visual play
   only needs the published signals and read states. Reeling and firing do not
   detach the hands or change the rig, but feed the recoil/tether braces and
   arm stiffening.
10. **Test with the checks in section 10** before tuning anything.

---

## 10. Testing, tuning and troubleshooting

### 10.1 What "correct" looks like

Run the game at a fixed 60 fps (`--fixed-fps 60` is what the project's
headless tests use) and check visually and numerically:

- **Hands:** at every aim angle over a full circle, both hand points sit on
  the gun grip/support points. Zoom in at 1280×720 or higher; there should be
  no visible gap and no arm popping.
- **Flips:** while turning the body through every vertical crossing (by
  swimming around), the gun stays in front and the mirror change does not
  pull the arms through the torso or twist the chest.
- **Fast flicks:** flick the mouse quickly across 90–180°; arms should snap
  to the new pose only for that instant and never leave a gap or hit a joint
  limit.
- **Idle/aim:** with WASD released, the body drifts toward the nearest
  diagonal stance relative to the cursor; the head follows the cursor softly.
- **Water feel:** starting, stopping, and reversing direction leave visible
  torso/pelvis/leg lag; legs flutter faster when moving and faster again when
  sprinting; the body does not look like a rigid plank.
- **Stun:** swim into a fish hit; limbs and head go limp while the gun remains
  held in both hands.
- **Fire/reel:** shoot and reel while aiming and swimming; the gun stays held
  and the spear/cable origin follows the muzzle.
- **Gun roll:** move the cursor smoothly through all four vertical directions
  and jitter it around vertical; the gun should roll smoothly without
  flickering, and the grip should stay on the correct side.

Useful numeric metrics to add to your own test scene or debug print:

- **visual gap (px):** max over both sides of
  `distance(hand_visual, gun_point_visual)`, where
  `hand_visual = _flip_xf * ((fore.pos + Vector2(0, 0.15).rotated(fore.angle)) * 80)`
  and `gun_point_visual = gun.transform * (SUPPORT_POINT or GRIP_POINT)`.
  Target: `< 0.05 px`, current build: `~0.000084 px`.
- **physical grip gap (px):** distance between the forearm hand point and
  `doll.joint_world_anchor(grip_joint)` times `80`. Target: `< 0.05 px`,
  current: `~0.000080 px`.
- **arm joint margin (deg):** for both shoulders and elbows,
  `min(rel - lower, upper - rel)` in degrees. Target: never negative, and
  comfortable if above about `5°`. Current build stays above `12.6°` in the
  stress runs and `13.8°` in the mixed-state run.
- **other joint margin (deg):** same formula for waist, neck, hips and knees.
  Current tests show `-0.006°` at worst (touching limits briefly during deep
  poses is fine; staying negative means a constraint is being violated).
- **gun midpoint error (px):** distance between the gun midpoint
  (`gun.transform * GUN_MID_POINT`) and the post-step chest hold point.
  Expect up to roughly `4.3 px` during violent turns and under `1 px`
  normally. This is the expected one-substep lag; hand gap must remain zero.

The exact test results from the current build:

```text
Headless stress harness (fixed 60 fps, 1500 frames over 3 scenarios, fails 0):
  scenario 1 (720 frames: 48deg/frame continuous aim sweep, right/sprint/
    left/up/down/idle state changes, 1 flip): max_gap 0.000088px,
    min_arm 12.63deg, min_joint -0.0021deg, max_mid_err 4.233px
  scenario 2 (300 frames: instant 10..180deg aim jumps every 0.1s):
    max_gap 0.000083px, min_arm 17.20deg, min_joint -0.0039deg,
    max_mid_err 2.136px
  scenario 3 (480 frames: reversals every 0.2s + sweeping aim, 38 flips):
    max_gap 0.000084px, min_arm 16.54deg, min_joint -0.0065deg,
    max_mid_err 2.836px

Headless mixed-state rig integration (944 frames, 22 checks, fails 0):
  continuous aim sweep, sprint/slow/idle, stun bump, instant 90/180deg jumps,
  live shot + recoil + dummy-fish hook + tether + reel/land, locked state
  4 facing flips; max_gap_vis 0.000084px, max_gap_phys 0.000080px,
  min_arm 13.777deg, min_joint -0.0032deg, max_mid_err 3.171px,
  max_body_speed 7.08, max_body_ang 26.70rad/s

Headless movement/controller test (79 checks, fails 0):
  idle stance -44.9deg, tread 0.50Hz, effort 0; normal 85% speed in 13 frames,
  avg 132.10 vs 132.00, effort 0.550, kick 1.15Hz; sprint avg 223.24 vs 225,
  effort 1.000, kick 1.85Hz; glide 203.54 -> 89.79px/s in 15 frames and
  settles to 0.00; reverse gain 23.6 vs same-direction 69.3px/s in 8 frames,
  turnaround turn_rate -7.68rad/s, completes at -117.3px/s; stun knockback
  -160 -> -84.0px/s after 10 frames then control resumes; shot recoil
  vx=-42.0, fire_recoil 1.0 -> 0.301 after 6 frames; hooked tether target
  85.54px/s, actual avg 78.01; carry 5kg speed 92.40, upward 78.54; oxygen,
  zones, upgrades, flashlight, locked/bounds and Upgrades autoload all pass

Headless smoke check:
  bodies=11, joints=12 (10 revolute + 2 grip), initial gap 0.000078px;
  after 60 frames swimming right: pos=(116.856, 0), vel=(141.194, 0),
  body_angle=-0.0020, gap 0.000077px

Direct SpearGun harness (22 checks, fails 0):
  _update_roll 2deg sweeps: up flips once at 98deg, holds at 90deg and
    87..93deg jitter, down flips once at 82deg; max step 0.65936 = bound;
    180deg flick scale.y 1 -> 0.34064 -> -0.10134 exact exponential
  real mouse events through _process: right/down/left/up aim within 0.01deg;
    real mouse 180deg flick first frame scale.y 0.34064, second -0.10134
  spawn rotation: left starts sign -1/scale -1, right starts sign +1/scale +1
```

### 10.2 Tuning table

| Constant(s) | Where | Effect / guidance |
| --- | --- | --- |
| `CHEST_POS_KP/KD`, `PELVIS_POS_KP/KD`, `ORIENT_KP/KD`, `PELVIS_ORIENT_SCALE` | `diver_visual.gd` | Root spring stiffness and lag. Higher = tighter body, lower = floatier. Keep the pelvis softer than the chest for torso/pelvis lag. |
| `AIM_LEAD_GAIN`, `TURN_LEAD_GAIN`, `ACCEL_LEAD_GAIN`, `LEAD_RESPONSE`, `PELVIS_LEAD_RESPONSE`, `CHEST_LEAD_MIN/MAX`, `PELVIS_LEAD_LIMIT` | `diver_visual.gd` | Layered chest/pelvis lean from aim, turn rate and lateral acceleration. Raise gains for more expressive leaning; keep clamps so the waist stays inside its limits. |
| `WATER_LINEAR_DAMP`, `WATER_ANGULAR_DAMP`, `FLOW_DRAG_CORE/LIMB`, `INERTIA_CORE/LIMB`, `MAX_ACCEL` | `diver_visual.gd` | Water drag and flow/inertia feel. More damping makes limbs stop sooner; larger flow drag/inertia makes the rig trail the player and exaggerates limb lag. |
| `KICK_SURGE_ACCEL`, `KICK_SURGE_SHIN_SCALE` | `diver_visual.gd` | Per-stroke forward lurch: pelvis moves with the body direction, shins push back. Higher = stronger body pulse in sync with the controller's `stroke_surge`. |
| `RECOIL_BRACE_ACCEL`, `TETHER_BRACE_ACCEL` | `diver_visual.gd` | Body brace per unit `fire_recoil` / `reel_tension`. Higher = more visible kickback and line lean. |
| `BODY_CHEST_WAVE_M`, `BODY_PELVIS_WAVE_M`, `WAIST_WAVE_*` | `diver_visual.gd` | Kick wave and body undulation amplitude. Raising these makes swimming wigglier; the waist wave is scaled by effort. |
| `WAIST_KP/KD`, `NECK_KP/KD`, `ARM_KP/KD`, `LEG_KP/KD`, `MAX_JOINT_ACCEL` | `diver_visual.gd` | Softness and top torque of each muscle group. Raise for tighter, snappier tracking; lower for floppier limbs. `MAX_JOINT_ACCEL` caps how violent a correction can be. |
| `KICK_SWAY_*`, `KICK_REACH_*`, `KICK_RETRACT_*`, `KICK_EXTEND_*` | `diver_visual.gd` | Flutter shape per state. Keep the reach target inside the leg length (`0.84 m`) minus the small clamp margin; excessive reach forces a straight knee and loses the kick shape. |
| `AIM_SNAP_ANGLE` (`0.85 rad`) | `diver_visual.gd` | Single-step aim jump threshold that triggers arm re-pose. Lower = more snaps on quick flicks (more stable, less continuous); higher = more continuous until the IK target becomes unreachable. Test 90°/180° jumps after changing it. |
| `HOLD_FORWARD_PX` (`34 px`) | `diver_visual.gd` | Distance of the gun midpoint ahead of the shoulder line. Moving it out requires re-checking full-circle reachability and arm margins (see 7.3). |
| `FLIP_DEADZONE` (`0.12 rad`) | `diver_visual.gd` | Facing hysteresis around vertical. Too small = flickers when hovering near vertical; too large = stays facing the old side too long while turning. |
| `JOINT_MARGIN` (`0.02 rad`) | `diver_visual.gd` | Keeps muscle targets slightly inside joint limits so they do not push on the stoppers. |
| `STUN_MUSCLE`, `STUN_BLEND`, `STUN_ROOT_FLOOR` | `diver_visual.gd` | Limpness and floating support while stunned. `STUN_MUSCLE` near 0 = ragdoll limp; root floor stops the whole rig from sinking away. |
| `swim_speed`, `sprint_speed`, `swim_accel`, `sprint_accel_bonus`, `water_brake`, `glide_drag`, `stun_drag` | `swim_controller.gd` | Top speeds, acceleration feel, braking/glide and stun damping. Higher `swim_accel` = snappier start; lower `water_brake`/`glide_drag` = longer floaty glide. |
| `counter_accel_scale` | `swim_controller.gd` | Acceleration multiplier when pushing directly against the body heading (default `0.34`). Lower = heavier turnarounds; higher = quicker direction changes. |
| `body_turn_strength`, `body_turn_strength_fast`, `body_turn_damping`, `max_turn_rate`, `idle_turn_scale`, `idle_stance_offset` | `swim_controller.gd` | How quickly `body_angle` follows the swim target and how stiffly the idle stance holds. Lower strength/damping = more deliberate turning; `idle_stance_offset` sets the idle diagonal angle. |
| `kick_rate_tread/swim/sprint`, `effort_attack`, `effort_release`, `stroke_rate_response`, `stroke_surge` | `swim_controller.gd` | Kick cadence and effort dynamics, and the target-velocity pulse amplitude. Higher `stroke_surge` = stronger speed oscillation per stroke; keep the average factor at 1. |
| `carry_weight_slowdown`, `carry_min_speed_multiplier`, `tether_slowdown`, `reel_move_scale` | `swim_controller.gd` | Load, tether tension and reeling speed penalties. |
| `recoil_impulse`, `recoil_decay`, `stun_turn_damp` | `swim_controller.gd` | Shot knockback, how fast `fire_recoil` fades, and how fast stun bleeds off body spin. |
| `camera_look_ahead_x/y`, `camera_zoom_sprint`, `camera_zoom_response` | `swim_controller.gd` | Movement look-ahead and sprint zoom. |
| `ROLL_DEADZONE`, `ROLL_RESPONSE` | `spear_gun.gd` | Gun roll hysteresis and smoothing. Larger response = faster roll; larger deadzone = longer hold around vertical. Keep the deadzone wide enough to cover mouse jitter at vertical. |

### 10.3 Troubleshooting

**Hands float off the gun or alternate between attached/detached.**
Check that (1) grips were created with `add_grip_local` on the forearm at
`Vector2(0, HAND_LOCAL_Y)`, not on the upper arm or shoulder; (2) the grip
targets are recomputed every fixed substep from the same
`mid_phys_px + offset` used to place the gun; (3) the gun offsets use
`_flip_xf.basis_xform(_gun.transform.basis_xform(point - GUN_MID_POINT))`;
and (4) `_update_grips()` runs before `_doll.step()`. Do not use pixel-perfect
sprite-tip coordinates as the physical anchor; the anchor is the forearm's
local `(0, 0.15 m)` point.

**Arms stick at a joint limit, pop across the body, or bend backwards when
turning around.**
Make sure the IK chooser scores both elbow-bend solutions with
`_joint_limit_violation()` and picks the least-violating one; clamp muscle
targets with `JOINT_MARGIN`; call `_pose_physics_arms(targets)` on flip-sign
changes and on aim jumps above `AIM_SNAP_ANGLE`; and never `wrapf` the error
inside `_muscle_joint` when `joint.limit_enabled` is true.

**The gun flips or jitters at vertical aim.**
Do not set `scale.y = -1 if cos(rotation) < 0 else 1`. Use the stored
`_roll_sign` with the `±ROLL_DEADZONE` ring and the exponential `scale.y`
lerp from section 7.4. Also check that `Visual.process_priority = 1` so the
hand targets use the gun's final roll for the frame.

**The body rotates instantly or feels like a stiff plank.**
Check that `body_angle` is produced by the steered spring-damper (not set
directly every frame), that `turn_rate` is published, and that the root
springs, pose leads and water damping are not cranked too high. Also check
that you simulate in Player-local/world axes: rotating the `Visual` node with
`body_angle` would rotate gravity and break the water feel.

**Movement feels either sluggish or weightless.**
Inspect `_integrate_swimming()`: the old two-stage smoothing constants no
longer exist. Acceleration comes from `swim_accel * steer_gain`, where
`steer_gain` drops to `counter_accel_scale` against the heading, and stopping
comes from `water_brake` plus exponential `glide_drag`. Check
`_current_swim_speed()` for accidental tether, reel or carry-weight penalties,
and check that `acceleration` is recorded after `move_and_slide()` so the
rig's inertia forces match the real motion.

**Missing body-part lag or limbs curl up strangely during flutter kick.**
Check that the limb targets are computed by IK and driven through PD muscles,
not hard-set; that the kick target distance stays within the clamped leg
reach; that `stroke_phase` is being published by the controller (otherwise
the visual advances its own fallback phase); and that hip/knee limits are
respected. The body wiggle from kick reaction and kick surge is expected; if
it is excessive, raise the pelvis orientation spring or lower
`KICK_SWAY_*`, `BODY_*_WAVE_M` or `KICK_SURGE_ACCEL`.

**Recoil kick or tether lean is not visible on the rig.**
Verify `SwimController` is publishing `fire_recoil`, `reel_tension` and
`tether_direction` (hook the fish and reel so `reel_tension` rises), and that
`diver_visual._read_controller()` reads them by those exact names. The brace
uses `RECOIL_BRACE_ACCEL` / `TETHER_BRACE_ACCEL`, while arm stiffening uses
the same recoil/tether values; both should react within one fixed step.

**Gun midpoint looks slightly behind the chest during a violent turn.**
That is the intentional pre-step placement in section 7.2 (max observed
`4.23 px`, `3.17 px` in the mixed-state run). The hands are pinned to the gun
so the gap remains zero. If you change this order, move the gun and hand
targets together and re-test both the gap and chest stability.

**Facing left makes the gun upside down or switches which hand is which.**
Use `_flip_xf` for rendered sprites and for converting gun points into
physical targets; keep side 0 on `SUPPORT_POINT` and side 1 on `GRIP_POINT`
in both facings. Do not mirror by negating `Visual.scale.x`.

**Visual motion is frame-rate dependent or jittery.**
Keep the fixed `FIXED_DT = 1/60`, accumulate delta clamped to 0.033, run at
most `MAX_SUBSTEPS = 4` steps per rendered frame, and compute velocity from
position deltas inside `Ragdoll2D.step()`. Use the project's `--fixed-fps 60`
flag when comparing test runs.

---

## 11. Quick reference: file and symbol map

- `scripts/player/ragdoll_2d.gd`: `Body`, `Joint`, `add_box`, `add_circle`,
  `add_revolute`, `add_grip`, `add_grip_local`, `update_grip`, `step`,
  `_solve_joint_position`, `_enforce_joint_limit`, `build_happy_wheels`.
- `scripts/player/diver_visual.gd`: constants at the top, `_ready`, `_process`,
  `_apply_flip`, `_build_rig`, `_update_gun_hold`, `_solve_arm_pose`,
  `_pose_physics_arms`, `_add_grips`, `_update_grips`, `_build_sprites`,
  `_control_step`, `_read_controller`, `_update_pose_leads`,
  `_apply_water_forces`, `_apply_kick_drive`, `_apply_root_controls`,
  `_apply_muscles`, `_arm_ik`, `_leg_ik`, `_muscle_joint`, `_render_rig`.
- `scripts/player/swim_controller.gd`: `_physics_process`, `_locked_tick`,
  `_update_body_heading`, `_aim_stance_angle`, `speed_scale`,
  `_integrate_swimming`, `_current_swim_speed`, `_apply_stroke_surge`,
  `_update_stroke`, `_decay_feedback`, `_update_tether_readout`,
  `_update_camera`, `aim_direction`, `bump`, `_shoot_spear`, `_update_spear`,
  `upgrade_*`, `reset_oxygen`.
- `scripts/player/spear_gun.gd`: `_ready` (spawn roll initialization),
  `_process` (mouse rotation + `_update_roll`), `_update_roll`, `aim_direction`.
- `scenes/player.tscn`: Player / Collision / Visual / SpearGun / SpearCable /
  Camera hierarchy and texture references.
