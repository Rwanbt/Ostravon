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
