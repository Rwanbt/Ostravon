# Review — Ballistics and world physics lab

## Scope and decisions

Branch `feat/ballistics-foundations`, based on `dev_erwan`. Existing combined Movement/Gunplay Lab reused; no new gameplay scene, no changes to Scott's branches. The original local working directory is preserved. New behavior is experimental and not deployed to production. All weapon flight values and contact coefficients are game design inputs, not measured weapon/material data.

| Review item | Implementation | Remaining boundary |
| --- | --- | --- |
| Flight data | `ProjectileProfile` resource, isolated runtime + shot snapshots | Ammo/item catalog contract with Scott |
| Test range | 100, 150, 200, 250 m longitudinal markers; independent lane | True world-scale level and performance tests |
| Visualization | Bounded live trails and independent recorded replay | Manual review of the rendered presentation |
| Moving bodies | Godot swept chord per physics tick | Moving-body continuous-time collision and boundary sampling |
| Load | Active cap, query counts, rolling P95/P99 CPU diagnostics | Actual OVH/server-wide soak and profiling |
| Networking | Optional authoritative ENet events, ghost extrapolation after departure, life-scoped dedup | Pre-ack prediction, history rewind, late join state, shared world service |
| Materials | 20 solid profiles + water, friction, restitution, PBR and sound family | Production assets and measured material calibration |
| Character surfaces | Contact-based traction, target speed and slide behavior | Network prediction state and environmental locomotion |
| Audio/FX | Distance/posture footsteps, pooled impact audio and VFX, temporary marks | Real audio asset library, spatial/visual playtest |
| World integrity | Generic crate test with isolated integrity | Fracture, structure support, repair, persistence |
| Environment | Shallow water, simple buoyancy for opted-in props, gravity box | Swimming, detailed fluid, vegetation interaction and network volumes |

## Review corrections caught with actual Godot

- The original projectile test searched `Targets/Mark5` instead of `Mark5`; fixed and a watchdog added.
- Gravity-region query required an explicitly typed array; corrected after runtime error.
- Water cleanup attempted to erase a static body from an array of rigid bodies; corrected.
- Import checks caught type-inference errors in the new feedback and visual extrapolation code; corrected before validation.
- Profile resources are duplicated at weapon initialization and departure, so calibration cannot mutate shared defaults.
- World integrity does not enter the character damage/kill counters and a broken prop cannot break again until reset.
- The first full run caught a regression in the F1 historical parameter row layout (FPS Feel and P0.3.1). Ballistic controls now have a separate scroll container. Both original suites pass unmodified.

## Measured local validation

Engine: Godot 4.7.2 stable official, Linux, headless. These are real engine/physics tests, not rendered gameplay or a claim of real-world ballistic calibration.

- Projectile lab: 46 passed, 0 failed.
- World physics lab: 32 passed, 0 failed.
- Stress test: 128 simultaneous logical projectiles, 3,968 counted collision queries; simulation-only P95 2,026 µs, P99 2,884 µs; final mesh update 185 µs. Observations from one local run, not a budget guarantee. No persistent damage on visual replay.
- ENet probe: dedicated server + two clients, normal and simulated RTT 100 ms / jitter 8 ms / loss 5%; no probe failures in targeted runs. The test deliberately uses a slow synthetic game profile to observe event phases.

## Final regression

On code commit `04aad739b16436e93c21cf68a4bdfa0c5642cd61`, `tests/run_all.sh` exited 0: **1,234 checks passed** (984 across 30 local suites, 250 across 12 ENet scenarios). All three deliberate failure runner self-tests were correctly rejected. The original F1 suites passed with 70 and 52 checks respectively. Local logs: `build/test-logs/04aad73-20261208T164721Z`.

Graphical/audio manual acceptance and server-wide OVH profiling remain outstanding. Do not merge until the user playtest and branch review.
