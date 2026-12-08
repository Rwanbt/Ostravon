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

## Scope and follow-ups
Reticle uses existing hitscan reference, not a ballistic forecast. Debug trails
are local and bounded. Existing projectiles finish after mode change and are
cleared at lab respawn/stat reset. Live capacity is capped at 128; the weapon refuses a new shot before spending
ammunition when the cap is reached. The manager also guards direct calls. Impact feedback retains
the existing single burst slot. Network authority, latency compensation, inventory
contracts, per-surface audio and broader benchmarks need separate review before
moving the mode into multiplayer. No changes to Scott's branches.
