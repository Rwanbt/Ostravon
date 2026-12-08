# ADR-0006 — Experimental projectile foundations

Status: proposed, local lab implementation for review.

## Decision
Keep the existing combined Movement/Gunplay Lab as the development environment.
Preserve instant hitscan by default and for all network sessions; an explicit
lab-only toggle selects finite-lifetime logical projectiles. Godot/Jolt queries
provide swept segment collisions; no rigid body or RPC per projectile. Immutable
per-shot tuning snapshot, bounded live states and bounded diagnostic history.
Weapon runtime owns ammo, cadence and departure; the manager emits one terminal
event per simulated shot; presentation reacts to departure and impact separately.

## Damage and surfaces
CombatDamageResolver is shared by hitscan and projectiles. GunplayHitbox delegates
to its receiver's receive_hit(amount) contract as before. Generic receivers can
reuse this boundary; no inventory or NPC changes. CombatSurface tags give solid
surfaces identity and effect tint. This does not implement penetration, breakage,
friction tuning, or new armor/health rules. No real-world ballistic calibration.

## Review pass — motion and surfaces

Ordinary projectiles share gravity 9.81 m/s², with fictional independent speed,
linear damping and range parameters in each weapon resource. The flight cap
is separate from legacy hitscan range and the damage falloff. Free flight uses
the analytical constant-gravity/linear-damping solution; each fixed tick uses
a swept chord and terminal time within that chord is interpolated. No terminal
event may be emitted twice. F1 provides profile reset and bounded tuning.
Surface catalogue supplies solid sample physics materials and visual and audio
presentation. Values are gameplay defaults, not measured coefficients. Player
movement friction, destructibility, water, penetration and ricochet are not
implemented. The existing lab labels are not collidable targets.

## Scope and follow-ups
Reticle uses existing hitscan reference, not a ballistic forecast. Debug trails
are local and bounded. Existing projectiles finish after mode change and are
cleared at lab respawn/stat reset. Live capacity is capped at 128; the weapon refuses a new shot before spending
ammunition when the cap is reached. The manager also guards direct calls. Impact feedback retains
the existing single burst slot. Network authority, latency compensation, inventory
contracts, multi-impact audio/visual pooling and broader benchmarks need separate review before
moving the mode into multiplayer. No changes to Scott's branches.

## Follow-up — local implementation and experimental arena transport

The authored flight data is now a separate `ProjectileProfile` resource. Each
runtime weapon and each launch own an independent snapshot. The existing lab
has a 100–250 m extension and a scrollable F1 category. A recorded flight can
be replayed visually for three seconds without stepping the simulator or
applying damage. Metrics expose query counts, maximum active states and CPU
percentiles (simulation only; not total frame time).

The surface catalogue includes 20 solid samples plus water. Locomotion uses
explicit game traction/speed coefficients, not raw rigid-body friction. A
bounded footstep presentation uses distance and posture. The lab world has
rigid samples, shallow-water buoyancy, a generic breakable crate and a gravity
region shared by Godot and logical projectiles. World integrity is a separate
result contract and does not increase character hit/kill statistics. Impact
presentation pools eight burst/audio slots and 32 temporary static marks.

Optional arena transport: the server alone launches, advances and resolves
projectiles. Reliable departure and terminal events are separate; clients only
extrapolate visual state after confirmed departure. The life-scoped pending map
makes terminal application idempotent and removes outdated states. Server
projectiles are currently per-avatar bounded managers, not an MMO-wide shared
service; authoritative headless rendering is disabled. Hitscan remains default.
Movement surface state, water, integrity and gravity-region replication are not
part of the arena protocol. No pre-acknowledgement projectile prediction or
historical lag compensation is claimed; those require a separate protocol and
latency study before production. A new probe exercises two clients in normal and
degraded network conditions. Test and review details live in the validation
report.
