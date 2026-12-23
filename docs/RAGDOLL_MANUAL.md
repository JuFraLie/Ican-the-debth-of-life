# Ragdoll & Barotrauma-Style Swimming Manual

This manual explains, from scratch, how Raka's cutout diver is built and
animated in the current game:

- a **Happy Wheels-style 2D ragdoll** made of 11 rigid bodies and 10
  angle-limited revolute joints, plus two extra grip constraints for the hands;
- **Barotrauma-style target-driven swimming** where the torso steers toward a
  swim target, the limbs follow IK targets through soft PD "muscles", and the
  legs flutter-kick in alternating phases;
- a **spear gun that is always visibly held** by both hands in every state
  (aiming all 360 degrees, facing either way, sprinting, stunned, firing and
  reeling), with smooth roll when the aim crosses vertical;
- a **left/right mirroring system** that keeps the art, the gun, and the
  physical hand targets consistent when Raka turns around.

The reference files are:

| File | Responsibility |
| --- | --- |
| `scripts/player/ragdoll_2d.gd` | Small PBD rigid-body solver: bodies, joints, angle limits, grip joints, optional ground contact and breakable joints, plus the 11-body/10-joint Happy Wheels rig builder. |
| `scripts/player/diver_visual.gd` | The `Visual` node: builds the rig, runs the fixed-step simulation, applies water/root forces, drives the muscles and flutter kick, places the gun, holds both hands on the gun, mirrors sprites and targets, and renders the 11 sprite parts. |
| `scripts/player/swim_controller.gd` | The `Player` controller: `body_angle` steering toward the swim/aim target, two-stage velocity smoothing, sprint, oxygen, stun, firing, reeling and upgrades. |
| `scripts/player/spear_gun.gd` | Aims at the mouse and rolls the gun sprite smoothly with hysteresis when aiming left. |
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

- `gravity_scale = WATER_GRAVITY_SCALE = 0.05` (a slight downward bias; the
  solver's own gravity is always `Vector2(0, 10)` screen-down);
- `linear_damp = 4.5`, `angular_damp = 5.0`;
- root forces pull the rig toward its swim pose, not hard-set it.

### 4.2 Root springs: the "torso floats, limbs lag" feel

Every fixed step, `_apply_root_controls()` pulls the chest and pelvis toward
targets rotated by `body_angle`:

| Control | Position KP / KD | Orientation KP / KD | Notes |
| --- | --- | --- | --- |
| `chest` | `110 / 16` | `130 / 16` | Main torso spring. |
| `pelvis` | `55 / 10` | `130 * 0.55 / 16 * 0.55` | Softer position and orientation than chest, so the hips visibly trail the torso. |

Position is a PD spring (`mass * (kp * pos_err - kd * vel) * strength`) and
orientation is a torque PD (`inertia * (kp * angle_err - kd * ang_vel) * strength`).
Because this is a force/torque, the torso and pelvis have inertia and settle
with a natural overshoot/lag instead of snapping to the rest pose.

You can see this lag clearly when the character accelerates, turns, or gets
hit: the chest catches up first, the pelvis follows, and the legs trail from
the hips and knees.

### 4.3 Water drag, flow drag and inertia

The root springs do not replace the water; they sit on top of:

- **Linear/angular damping** on every body (`4.5`, `5.0`) so motion is
  viscous rather than springy forever.
- **Flow drag** (`_apply_flow_drag`): if the player is moving, every body gets
  a small backward force `-player_velocity / PX_PER_M * FLOW_DRAG * mass`
  (`FLOW_DRAG = 1.6`). This makes the rig trail slightly behind the Player
  origin when swimming.
- **Inertia** (`_apply_inertia`): when the Player's velocity changes between
  steps, the rig receives an opposite acceleration force
  `-delta_v / dt * mass * INERTIA_FORCE_SCALE` (`0.30`), with the acceleration
  clamped to `MAX_ACCEL = 30 m/s²`. Starting and stopping therefore makes the
  body sway in the water.

### 4.4 Stun

`swim_controller.stun_timer > 0` makes `_muscle_scale` blend toward
`STUN_MUSCLE = 0.07` at `STUN_BLEND = 10.0 / s`. Root strength has a floor of
`STUN_ROOT_FLOOR = 0.10`, and muscle strength scales down with
`_muscle_scale`, so limbs go limp and the body droops while still floating.
The hand grip joints remain active, so Raka still visibly holds the gun while
stunned.

---

## 5. Barotrauma-style steering in `swim_controller.gd`

Two independent things create the Barotrauma feel: the body heading follows a
spring, and velocity follows a slow two-stage filter that is especially slow
when you try to move against your current body heading.

### 5.1 Torso heading (`body_angle`)

`_update_body_heading(delta, wish)`:

1. If a movement key is held (`wish.length() > 0.05`), target angle is
   `wish.angle()`.
2. Otherwise (idle/aiming), `_aim_stance_angle()` picks `aim_angle ± 45°`,
   whichever is closer to the current `body_angle` (ties pick the lower one).
   So the diver idles at a diagonal, gun-ready stance instead of rotating
   rigidly with the mouse.
3. Apply a PD spring:

```gdscript
var error := wrapf(target_angle - body_angle, -PI, PI)
var strength := body_turn_strength_fast if sprinting else body_turn_strength
strength *= speed_scale()
var torque := strength * error - body_turn_damping * _body_angular_velocity
_body_angular_velocity = clampf(
    _body_angular_velocity + torque * delta, -12.0, 12.0
)
body_angle = wrapf(body_angle + _body_angular_velocity * delta, -PI, PI)
```

Defaults: `body_turn_strength = 30`, sprint `42`, damping `9`. `speed_scale()`
is the ratio of the current upgraded swim/sprint speed to the base speed,
clamped to `[0.5, 3.0]`, so faster fins also strengthen the swimming muscles.
The angular velocity clamp (`±12 rad/s`) prevents instantaneous spins even
under extreme input changes.

### 5.2 Two-stage velocity smoothing

In `_physics_process()` the movement code is:

```gdscript
_intended_velocity = _intended_velocity.lerp(target, _close_fraction(move_intent_close, delta))
var close := velocity_close
if moving:
    var align := wish.normalized().dot(Vector2.from_angle(body_angle))
    if align < off_heading_dot:
        if align >= 0.0:
            close = lerpf(reverse_close_max, velocity_close, align / off_heading_dot)
        else:
            close = lerpf(reverse_close_min, reverse_close_max, align + 1.0)
velocity = velocity.lerp(_intended_velocity, _close_fraction(close, delta))
```

with `move_intent_close = 0.216`, `velocity_close = 0.40`,
`reverse_close_max = 0.10`, `reverse_close_min = 0.01`, and
`off_heading_dot = 0.35`. `_close_fraction(per_tick, delta)` turns a per-tick
blend factor into a frame-rate independent one:
`1 - pow(1 - clamp(per_tick, 0.0001, 0.9999), delta * 60)`.

The result: pressing a new direction changes your *intention* first, then the
actual velocity catches up; if the new direction is far from where the body is
facing, the velocity closes only 1–10% of the gap per tick, so turnarounds are
heavy and floaty like Barotrauma. Sprinting uses the faster `swim_speed` /
`sprint_speed` and a stronger heading spring, while `moving`, `sprinting`,
`stun_timer` and `speed_scale()` are read by `diver_visual.gd` to choose kick
tempo, amplitude and muscle strength.

The controller also handles carry-weight slowdown, oxygen drain, the spear
fire/reel states, flashlight battery and camera behavior; those do not change
the ragdoll architecture.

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
   clamps it to `i_eff * MAX_JOINT_ACCEL` (`180 rad/s²` equivalent).
4. Applies equal and opposite torques to bodies A and B.

Important detail: when `joint.limit_enabled` is true, the code does **not**
`wrapf` the error. If the joint is already past a limit, wrapping the error
would make the muscle push the long way around and fight the limit stopper.
Only unlimited joints wrap the error.

### 6.2 Flutter kick

`_update_kick_cycle()` advances `_leg_cycle` at a rate selected by state:

| State | `KICK_RATE` (Hz) | Sway (m) | Reach fraction | Retract (m) | Waist wave (rad) |
| --- | --- | --- | --- | --- | --- |
| Idle / tread | `0.47` | `0.10` | `0.965` | `0.045` | `0.02` |
| Moving (slow) | `1.17` | `0.16` | `0.975` | `0.04` | `0.04` |
| Sprinting | `1.85` | `0.22` | `0.972` | `0.085` | `0.06` |

For each leg with `phase = _leg_cycle + (PI if side == 0 else 0)`:

```gdscript
var swing := sin(phase)
var sway := swing * sway_amp
var lift := maxf(0.0, -swing)
var reach := (LEG_UPPER_LEN + LEG_LOWER_LEN) * (reach_frac - retract * lift)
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
with `LEG_KP = 90`, `LEG_KD = 10`, and strength multiplied by
`clamp(speed_mult, 0.6, 1.7) * muscle`. Opposite phases on the two sides give
an alternating flutter kick; the retract term pulls the foot in during the
power stroke, which bends the knee naturally instead of swinging a straight
leg. The `waist` target adds a small body wave synced to `_leg_cycle`.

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
- The shoulder and elbow joint targets are then driven by `ARM_KP = 120`,
  `ARM_KD = 12`.

The same `_arm_ik` result is also used for the instant "re-pose" on flip or
very fast aim jumps described in the next section.

### 6.4 Neck and head

The head keeps looking along the aim direction. With `aim_angle =
_aim_angle()`, the chest-to-head target is `aim_angle + BASE_TORSO_ANGLE`
when facing right, or mirrored as `2 * _body_angle + BASE_TORSO_ANGLE -
aim_angle` when flipped. The difference from the current chest angle becomes
the `neck` muscle target with `NECK_KP = 55`, `NECK_KD = 9`, so the head lags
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
feasibility margin of about `17.8°`, and the integration and stress tests
stayed above `14°` even under instant 180° aim jumps. If you move the hold
midpoint farther forward, shorten the arms, or widen the hand separation,
check reachability over a full aim circle again.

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
it peaked at about `2.06 px`. The hand gap stays at `0.000 px`. If you try to
"fix" that by snapping the gun to the post-step chest without also moving the
hand targets and re-solving the grips, the hands will trail the gun by the
same amount. Keep the gun and targets computed from the same pose.

### 7.3 Why the closed-form 34 px midpoint is safe

The arm midpoint is not recomputed from the gun's visible position in some
approximate IK pass; it is a deterministic function of the chest and current
aim. The original rig was checked with a dynamic-programming reachability
search over all aim angles, both support signs, and the arm joint limits. The
result was that a fixed `34 px` forward midpoint stays feasible everywhere,
with a worst-case joint margin of about `17.8°` in the pose study. The current
headless integration and stress runs confirmed:

- smooth aim up to `2880°/s` (48°/frame), full heading flips, sprint, slow and
  idle: `0.000 px` hand gap, minimum arm margin about `16.8°`;
- instant aim jumps of `10°` up to `180°` every `0.2 s` (and `90°/180°` every
  `0.05 s`): `0.000 px` hand gap, minimum arm margin `14.8°`, no joint-limit
  violations;
- 888-frame real-player integration including stun, fire and reel:
  `max_gap = 0.000`, `min_arm_margin = 14.9°`, `max_gun_mid_err = 2.058 px`.

### 7.4 Smooth gun roll in `spear_gun.gd`

The gun texture is drawn with its grip below the barrel. When aiming left,
the sprite must flip vertically so the gun does not look upside down. Do not
flip at `cos(angle) == 0`: that makes the grip and support points jump across
the gun at the exact frame you cross vertical, which makes the hand targets
jump and can yank the arms.

Instead `spear_gun.gd` keeps a sign with hysteresis and exponentially smooths
`scale.y`:

```gdscript
const ROLL_DEADZONE := 0.12   # about 6.9 degrees either side of vertical
const ROLL_RESPONSE := 24.0

var _roll_sign := 1.0

func _process(delta: float) -> void:
    var to_mouse := get_global_mouse_position() - global_position
    if to_mouse.length() > 0.5:
        rotation = to_mouse.angle()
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
- A direct test of the real `_process()` produced exact per-frame step
  `0.6594` (the theoretical bound `2 * (1 - exp(-24/60))` from +1 to -1),
  zero aim error, and held valid sign through jitter at 87°/93°.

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
   a. Read stun_timer, sprinting, moving, speed_scale from Player.
   b. Blend _muscle_scale toward STUN_MUSCLE when stunned.
   c. Set solver gravity screen-down; advance _leg_cycle by state.
   d. Apply inertia and flow drag forces.
   e. Apply chest/pelvis root springs toward rotated rest pose.
   f. _update_gun_hold(): place gun from pre-step chest pose, compute hand targets.
   g. If flip changed or aim jumped > AIM_SNAP_ANGLE, _pose_physics_arms(targets).
   h. _update_grips(targets): pin forearm hand points to targets.
   i. _apply_muscles(targets, sprinting, moving, speed_mult):
      waist wave, neck/head aim, arm IK PD, alternating leg flutter IK PD.
4. _doll.step(FIXED_DT): PBD integrate + 24 joint/limit iterations + velocity update.
5. _render_rig(): place all 11 sprites using body pose, rot_offset, BODY_SCALE,
   and _flip_xf.
```

`Visual._process()` accumulates real frame delta (clamped to `0.033 s`) and
runs at most `MAX_SUBSTEPS = 4` fixed substeps per rendered frame, then renders
once. This keeps the physics deterministic at 60 Hz even if a frame hitches.
At normal 60 fps it runs exactly one substep per frame.

`SwimController._physics_process()` runs separately at the physics rate and
updates `body_angle`, `velocity`, `sprinting`, `moving`, `stun_timer` and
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
4. **Add the water controls** to `_control_step()`: root chest/pelvis PD
   springs, linear/angular damping, flow drag, velocity-change inertia, and
   stun muscle/root scaling.
5. **Add `SwimController` steering**: `body_angle` spring toward movement or
   idle aim stance, then two-stage velocity smoothing with the off-heading
   slow-down. Expose `sprinting`, `moving`, `stun_timer`, `speed_scale()` and
   `velocity` for the visual script to read.
6. **Add limb IK and muscles**: `_arm_ik` with limit-aware elbow choice,
   `_leg_ik` with knee on the belly side, `_muscle_joint` with clamped limits,
   alternating kick phases, waist wave, and head tracking.
7. **Add the gun hold**: define the three gun points, compute
   `_chest_mid_local` from the shoulder anchor, implement `_update_gun_hold`,
   create grips with `add_grip_local` on the forearms, update those grips every
   substep, compute offsets through `_flip_xf` and the gun transform, and
   re-pose arms on flip changes or aim jumps over `0.85 rad`.
   Start with `HOLD_FORWARD_PX = 34` and verify the hand targets stay within
   arm reach for all 360°.
8. **Add `spear_gun.gd`**: mouse aim, `scale.y` roll with deadzone `0.12` and
   exponential response `24`, and `aim_direction()`.
9. **Wire firing/reeling/upgrades** only through the controller; visual play
   only needs the existing input/readiness states. Reeling and firing do not
   need to detach the hands or change the rig.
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
  Target: `< 0.05 px`, current build: `0.000 px`.
- **physical grip gap (px):** distance between the forearm hand point and
  `doll.joint_world_anchor(grip_joint)` times `80`. Target: `< 0.05 px`,
  current: `0.000 px`.
- **arm joint margin (deg):** for both shoulders and elbows,
  `min(rel - lower, upper - rel)` in degrees. Target: never negative, and
  comfortable if above about `5°`. Current build stays around `14–19°`.
- **other joint margin (deg):** same formula for waist, neck, hips and knees.
  Current tests show `~0.0°` at worst (touching limits briefly during deep
  poses is fine; staying negative means a constraint is being violated).
- **gun midpoint error (px):** distance between the gun midpoint
  (`gun.transform * GUN_MID_POINT`) and the post-step chest hold point.
  Expect up to roughly `2 px` during violent turns and under `1 px` normally.
  This is the expected one-substep lag; hand gap must remain zero.

The exact test results from the current build:

```text
Headless stress harness (fixed 60 fps):
  smooth aim 90..2880 deg/s, flips, sprint: max_gap 0.000px, min_arm 16.8..18.9deg
  instant 10..180deg jumps at 0.2s cadence: max_gap 0.000px, min_arm 17.2..24.8deg
  instant 90/180deg jumps at 0.05s cadence: max_gap 0.000px, min_arm 14.8deg

Headless real player scene + input steering + fire/reel integration:
  888 frames, all heading flips: max_gap 0.000px, min_arm 14.9deg,
  max_gun_mid_err 2.058px, gap_frames 0, fails 0

Final mixed scene check (875 frames: continuous aim sweep, all heading flips,
sprint/slow/idle, stun, fire/reel, 90deg instant jumps):
  max_gap 0.000px, max_gap_phys 0.000px, min_arm 14.3deg,
  min_joint ~0.0deg, max_gun_mid_err 1.939px, fails 0

Direct SpearGun._process test (real mouse input events):
  sweep up: 1 flip at 98deg, deadzone holds + at 90deg, max step 0.6594
  sweep down: 1 flip at 82deg, sign@90=-1, sign@84=-1, sign@82=+1
  deadzone jitter 87..93deg: sign unchanged
  180deg instant flip: scale.y 1 -> 0.34063 -> -0.10135 exact exponential
```

### 10.2 Tuning table

| Constant(s) | Where | Effect / guidance |
| --- | --- | --- |
| `CHEST_POS_KP/KD`, `PELVIS_POS_KP/KD`, `ORIENT_KP/KD`, `PELVIS_ORIENT_SCALE` | `diver_visual.gd` | Root spring stiffness and lag. Higher = tighter body, lower = floatier. Keep pelvis softer than chest for the Barotrauma torso/pelvis lag. |
| `WATER_LINEAR_DAMP`, `WATER_ANGULAR_DAMP`, `FLOW_DRAG`, `INERTIA_FORCE_SCALE`, `MAX_ACCEL` | `diver_visual.gd` | Water drag and flow/inertia feel. More damping makes limbs stop sooner; larger drag/inertia makes the rig trail the Player more. |
| `WAIST_KP/KD`, `NECK_KP/KD`, `ARM_KP/KD`, `LEG_KP/KD`, `MAX_JOINT_ACCEL` | `diver_visual.gd` | Softness and top torque of each muscle group. Raise for tighter, snappier tracking; lower for floppier limbs. `MAX_JOINT_ACCEL` caps how violent a correction can be. |
| `KICK_RATE_*`, `KICK_SWAY_*`, `KICK_REACH_*`, `KICK_RETRACT_*`, `WAIST_WAVE_*` | `diver_visual.gd` | Flutter speed and shape per state. Keep the reach target inside the leg length (`0.84 m`) minus the small clamp margin; excessive reach forces a straight knee and loses the kick shape. |
| `AIM_SNAP_ANGLE` (`0.85 rad`) | `diver_visual.gd` | Single-step aim jump threshold that triggers arm re-pose. Lower = more snaps on quick flicks (more stable, less continuous); higher = more continuous until the IK target becomes unreachable. Test 90°/180° jumps after changing it. |
| `HOLD_FORWARD_PX` (`34 px`) | `diver_visual.gd` | Distance of the gun midpoint ahead of the shoulder line. Moving it out requires re-checking full-circle reachability and arm margins (see 7.3). |
| `FLIP_DEADZONE` (`0.12 rad`) | `diver_visual.gd` | Facing hysteresis around vertical. Too small = flickers when hovering near vertical; too large = stays facing the old side too long while turning. |
| `JOINT_MARGIN` (`0.02 rad`) | `diver_visual.gd` | Keeps muscle targets slightly inside joint limits so they do not push on the stoppers. |
| `STUN_MUSCLE`, `STUN_BLEND`, `STUN_ROOT_FLOOR` | `diver_visual.gd` | Limpness and floating support while stunned. `STUN_MUSCLE` near 0 = ragdoll limp; root floor stops the whole rig from sinking away. |
| `move_intent_close`, `velocity_close`, `reverse_close_*`, `off_heading_dot` | `swim_controller.gd` | Two-stage Barotrauma movement smoothing. Lower `velocity_close` or `reverse_close_*` = heavier turnarounds; higher = more responsive. |
| `body_turn_strength`, `body_turn_strength_fast`, `body_turn_damping` | `swim_controller.gd` | How quickly `body_angle` follows the swim target. Lower = slower, more deliberate turning. |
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
Check that `body_angle` is produced by the spring-damper controller (not set
directly every frame), and that the root springs and water damping are not
cranked too high. Also check that you simulate in Player-local/world axes:
rotating the `Visual` node with `body_angle` would rotate gravity and break
the water feel.

**Missing body-part lag or limbs curl up strangely during flutter kick.**
Check that the limb targets are computed by IK and driven through PD muscles,
not hard-set; that the kick target distance stays within the clamped leg
reach; and that hip/knee limits are respected. The body wiggle from kick
reaction is expected; if it is excessive, raise the pelvis orientation spring
or lower `KICK_SWAY`/sprint amplitude.

**Gun midpoint looks slightly behind the chest during a violent turn.**
That is the intentional pre-step placement in section 7.2 (max observed
`2.06 px`). The hands are pinned to the gun so the gap remains zero. If you
change this order, move the gun and hand targets together and re-test both
the gap and chest stability.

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
  `_control_step`, `_apply_root_controls`, `_apply_muscles`, `_arm_ik`,
  `_leg_ik`, `_muscle_joint`, `_render_rig`.
- `scripts/player/swim_controller.gd`: `_physics_process`,
  `_update_body_heading`, `_aim_stance_angle`, `_close_fraction`,
  `aim_direction`, `bump`, `_shoot_spear`, `_update_spear`.
- `scripts/player/spear_gun.gd`: `_process` (mouse rotation + roll smoothing),
  `aim_direction`.
- `scenes/player.tscn`: Player / Collision / Visual / SpearGun / SpearCable /
  Camera hierarchy and texture references.
