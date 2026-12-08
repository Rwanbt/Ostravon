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

## Follow-up — manual acceptance feedback (2026-12-08)

User observed flickering ground, missing hitscan trails, weak surface contrast,
no prone flotation and hard-to-notice gravity region; synthetic audio was
unacceptable. The lab floor top now sits 0.04 m above the original terrain and
metric grid; the access/deck seams meet without coplanar overlap. The hitscan
presentation renders a bounded, short-lived moving tracer along the confirmed
segment only. The gravity region extends vertically and has visible borders;
F4 displays actual gravity and flotation. Prone flotation uses a local
controller mode in the authored water volume, not full swimming. The original
locomotion coefficients are preserved for direct comparison, with surface
contact corrected by the geometry change.

Recorded audio replaces the synthesized shot, reload and footstep cues. 103
clips (1,439,611 bytes of audio, excluding import descriptors and credits) were
sourced from CC0 or CC BY sources, with per-folder credits and checksums.
Footstep banks are keyed by surface, with aliases where no appropriate clip
exists; the user should audition the samples and mixing. Shot clips are
sound-design stand-ins, not exact matches for the fictional weapon models.
Synthetic interface feedback remains intentional. Some impact categories
still use substitute recorded Foley; no acoustic occlusion/reverb system or
network footstep replication is claimed.

Targeted Godot 4.7.2 test: 44 assertions passed, 0 failed. Normal jump apex
1.071 m, reduced gravity 3.413 m; actual prone flotation and standing exit
verified. All 103 imported audio clips report a positive length; this does not
establish subjective listening quality. Live hitscan trace creation and expiry
verified without a logical projectile. The user-local `project.godot` edits
are excluded from the commit. Clean-checkout regression on `856fda0`: 1,246 assertions, all 30 local suites and
12 ENet scenarios passed. Forward+ Vulkan rendering on the NVIDIA RTX 3060
completed with three actual scene captures; visual review identified oversized
labels, subsequently reduced. A separate muted-output Godot Effects-bus
capture verified nonzero rendered samples for nine representative banks.
The mud source was much quieter than the others and received explicit 14 dB
runtime gain compensation. These are engineering checks, not a listening
acceptance or an exhaustive multi-frame flicker test.

Final follow-up targeted test: 45 assertions passed, 0 failed. Muted audio
render probe: 9/9 banks yielded nonzero samples; compensated mud peak was
approximately 0.314 in that run. Full regression was on the preceding code
commit, prior to the final visual-label and audio-gain-only follow-up.

## Follow-up — walking surface transitions, reactive targets and pool

Code commit `770e43f5c882f2e6f907afc09386fe4f9ff3417b`. The floor probe now
resolves the material below the player's current feet rather than depending on
cached slide contacts. Concrete lab deck and terrain use a new recorded hard
floor bank (subway recording; exact material unverified). Physical body and
metal target impacts replace the synthetic confirmation cue. The four short
range spheres hide and disable collisions on positive damage, return after
1.5 s, and reset with statistics. Two historical test fixtures explicitly
reset the now-reactive target before independent assertions; their assertions
were not weakened. The simulated-projectile test verifies deactivation too.

The pool has an 8 m entry ramp, 20 × 10 m basin and 2.6 m depth, and a direct
F1 access marker. Local experimental movement supports entering, swimming,
diving, surfacing, prone flotation and exiting. No swim animations, breath,
underwater acoustics, or network swimming replication are implemented.

Clean-checkout Godot 4.7.2 regression reported 1,264 passing checks (30 local
suites, 1,014 checks; 12 ENet scenarios, 250 checks). No scenario failures or
script errors in the 42 logs and import log. The remote process wrapper
reported an inconsistent status 1 despite the passing summary; a separate
log verification exited 0. Audio dummy-driver probe: 12/12 banks returned
nonzero signals. Pool inspected via a real Forward+ Vulkan render on RTX 3060.
Perceptual listening, animation and game feel remain user acceptance criteria.
117 recorded clips; sources and licenses in `assets/audio/CREDITS.md`, with
SHA-256 verification. The shared Obsidian vault catalogue was published on
main at `ecb4a66`. No merge or deployment performed. The user's local
`project.godot` edits remain unstaged. Do not start advanced audio until the
user accepts this iteration.

## Follow-up — contact-driven audio, swim posture and mixer

Code `9609af55810bf37b1bf300966b4e6177d08ce74d`. The distance accumulator was
replaced by two alternating contact markers for each of the four authored gait
cycles, calibrated from sampled foot-bone positions. Contacts follow the actual
AnimationTree playhead; the local hidden-body gait continues to advance when
footstep listeners are present. No duplicate event during loop wrap and no land
footsteps while swimming. A steady 3 s jog measured 5 contacts and 5 events.
Eight isolated CC0 concrete boot steps replace the subway proxy; the latter and
older banks remain selectable in the audition panel. A particular unwanted
suction sound has not been identified by listening; dry surface proxies changed.

Eight category buses feed Effects, with -1 dB safety limiter, independent live
trims (-48 to +6 dB), per-clip audition, local ConfigFile persistence and strict
JSON exchange. Dummy-driver signal probe 21/21: all eight buses produce signal;
first pistol/step samples measured peaks 0.48940 / 0.03234 (15.13 ratio), not
perceptual loudness. 125 clips, checksums verified. The armed sprint multiplier
0.87 is a proposed local-lab tuning choice; measured 6.525 vs 7.5 m/s.
Horizontal swim capsule changes tilt and heading with motion, the camera follows
its head end, and a procedural skeleton modifier animates arms and legs. Weapon
use is suppressed while swimming/floating. Forward+ Vulkan captures on RTX 3060
caught and corrected a model/capsule alignment issue; animation quality remains
human acceptance. No swim or equipment-speed network replication.

Godot 4.7.2 clean-checkout run: 31 local suites / 1,034 checks passed, 11/12
network scenarios passed (228 checks); full runner reported 1,262 checks and
exit 1 due to `network parity` (alpha two corrections, maximum 0.75 m). Isolated
rerun of parity passed all 22 checks, exit 0, both clients zero corrections.
Thus 1,284 expected checks have passing evidence across runs, not a fully green
single run. The intermittent parity failure is recorded, not claimed fixed.
Targeted lab audio/mobility test 20/20 included in local total. Vault catalogue
updated at `38c707d`. No merge, no deployment, local project.godot preserved.
