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

## Follow-up — swim articulation, accessible sprint calibration and headroom

User acceptance: concrete footsteps improved and suction-like sounds no longer
heard; keep all samples unchanged. User preferred gunshot trim +6 dB, could
not locate unarmed sprint speed, and rejected arm penetration and right-angle
ankles in the swim pose.

Sprint: expose the unarmed speed and armed multiplier together in the normal
movement panel and persisted profiles. Proposed multiplier 0.75 instead of 0.87;
reference 7.5 m/s gives 5.625 m/s equipped. F4 shows equipment and sprint target.
Actual action injection during a continuous sprint on clear ground measured
6.0 -> 8.0 m/s using a test profile. The lab-only modifier is not replicated;
slide feel at the new speed is still a user acceptance criterion.

Swim references:
- Quaternius Universal Animation Library (https://quaternius.com/packs/universalanimationlibrary.html)
  and KinemIQ (https://kinemiq.app/animations/move-swimming/).
  Inspected the original UAL1 GLB and CC0 License.txt from the public
  WaviestSun/atelier-packs characters-1 archive. SHA-256 of archive:
  cc73fc4e495b82958207316596317a3f40b9fa38065bde1027937452da537724.
  The rig matches our mannequin; Swim_Fwd_Loop is a symmetric breaststroke,
  not alternating crawl, and Swim_Idle_Loop is vertical treading. Neither
  imported; preserve the approved alternating leg motion.
- High elbow and stroke phases: https://pmc.ncbi.nlm.nih.gov/articles/PMC3438875/
  and https://pubmed.ncbi.nlm.nih.gov/37440758/.
- Ankle plantarflexion and lower-limb coordination:
  https://pubmed.ncbi.nlm.nih.gov/19855342/ and https://pubmed.ncbi.nlm.nih.gov/17127596/.
- Godot SkeletonModifier3D:
  https://docs.godotengine.org/en/stable/classes/class_skeletonmodifier3d.html.
- Local REA-Game Subnautica 2 water/locomotion analysis (09) informs depth,
  swim state, speed and tilt; Veloren physics analysis (04) informs distinct
  fluid locomotion. Neither provides reusable crawl animation data.

Original procedural stroke: eight cyclic wrist waypoints, interpolated
periodically, two-link elbow IK with outward pole, side derived from the
actual shoulder position, open bind-pose fingers, ankle extension following
shin direction, gentle sculling at idle. Physics capsule and water controls
unchanged. Real Vulkan Forward+ RTX 3060 renders inspected in two passes
(side, three-quarter, overhead/front). 240 sampled post-modifier poses:
torso clearance proxy passed, ankle deviation from shin max 17.30 degrees,
elbow flexion max 90.17 degrees. Proxy is not a mesh-level collision proof;
subjective movement and transitions need user testing.

Mix: preferred +6 dB gunshot trim is now the default, maximum +12 dB for
gunshots only. Uniform -7 dB event headroom preserves relative mix and
existing config/JSON trim semantics, reduces absolute levels. No samples
changed. Dummy-driver render probe 23/23, reference pistol peak 0.43978,
+12 dB peak 0.87748 (2.00x), six overlapping voices peak 0.89126, limiter
ceiling -1 dBFS (0.89125, rounding). These are signal measures, not loudness
or listening acceptance.

Targeted Godot 4.7.2 suites: lab audio/mobility 28/28, FPS feel 70/70,
P0.3.1 movement 52/52, character animation 55/55, world physics 60/60.
Do not start advanced audio until the user's listening acceptance.
No merge/deployment; preserve pre-existing local project.godot changes.

Full regression: clean checkout of code commit `d5793a34e54dd6393291aedef1213616d729dceb`,
Godot 4.7.2, runner exit 0. 31 local suites / 1,042 checks and 12 ENet
scenarios / 250 checks passed in one run (1,292 total), plus 23/23 separate
audio probe checks. The parity and degraded parity probes both passed 22/22;
this successful run does not establish that the previously observed
intermittence is eliminated. All recorded asset checksums match.

## PR #42 — deterministic shoulder-aim probe teardown

GitHub Actions run 48151152007: policy and server smoke passed; all 31
local suites passed, as did 11 of 12 ENet scenarios (1,280 checks in the
runner's passing suites). The `aim-hotfix` probe failed when bravo exited
before alpha inspected the last cover-shot result, freeing the remote
avatar. The server and victim assertions had passed. This was a test
lifetime race, not evidence of a failed damage or cover calculation.

Use the unique `--probe-sync` path already supplied by both launchers
to acknowledge completion of alpha's cover check. Bravo stays connected
until it sees that marker; a missing path, invalid avatar or marker
creation failure is not accepted. The existing timeout and all original
assertions remain active. No gameplay, CI policy or timeouts changed.
Two additional assertions verify the acknowledgement and departure order.

Godot 4.7.2: unmodified probe reproduced the same freed-avatar exception
(exit 1) with a 600 ms delay injected after alpha received the third
shot confirmation; the corrected probe passed all 14 assertions with
the identical delay. The corrected probe also passed four ordinary
runs (14/14 each). Delay injection was temporary and not committed.
A fresh disposable import crashed in Godot; reproduction and repeated
checks used the previously imported isolated checkout instead.
Windows launcher supplies the same marker path but was not executed.

## Audio presentation headroom follow-up

Base `dev` à `5582227` ; lot correctif isolé. Le chemin réel de lecture
`GunplayFeedback._play` prenait directement `LabAudioMix.BASE_DB` pour
les tirs, les manipulations et la mêlée, omettant les -7 dB de réserve
commune. Les tests précédents de niveau construisaient leur propre lecteur,
donc ne détectaient pas l'écart. Le calcul est maintenant centralisé par
`event_gain_db` pour le lecteur local et le lecteur observé. En headless,
la configuration de voix est inspectable, sans déclencher la lecture.

`gunplay_audio_gain_test.gd` : ancienne équation réintroduite temporairement,
13/21 (8 échecs de gain) ; équation corrigée, 21/21. La sonde Dummy
`recorded_audio_render_probe.gd` mesure désormais les vraies voix de
présentation pour tirs, manipulations et mêlée : 23/23, crête locale
nominale 0.44085, trim +12 dB 0.87961 (ratio 2.00), six voix superposées
0.89126 pour un plafond 0.89125. Les banques et le format du profil sont inchangés.

Nouvelle sonde optionnelle `spatial_audio_baseline_probe.gd` : 16/16
vérifications, atténuation monotone de 1 à 59 m, silence à 61 m, canaux
gauche/droit distincts. La crête à 1 m atteint néanmoins le limiteur au trim
de référence. Ce constat est une base de calibration, pas une validation
des portées ni de la qualité perçue. Voir
[`docs/rfcs/lab-spatial-acoustics.md`](../rfcs/lab-spatial-acoustics.md).
Les effets acoustiques avancés ne sont pas implémentés.

Régression complète locale Godot 4.7.2, base `5582227` plus le correctif :
32 suites locales et 13 scénarios ENet, 1 338 assertions réussies, sortie 0.
Les sondes audio optionnelles ajoutent séparément 23 + 16 assertions.
Les deux variantes de parité passent sur cette exécution ; cela ne prouve
pas l'élimination d'une intermittence historique. Tests Windows et recette
humaine non exécutés.

## Spatial audio A1 — local experimental calibration

Eight category profiles, inverse attenuation, relative near-gain cap.
Godot clamps attenuation plus event volume; the first fixed cap (-3 dB)
reached the limiter at boosted trim and failed the headroom test. The
revised cap follows each event level and does not flatten quiet events.
One fixed recorded pistol sample at 1 m: 0.323298 (+6 dB), 0.645064
(+12 dB), ratio 1.995; signal remains measurable at 200 m and zero
at 251 m. Legacy mode 26/26, calibrated mode 27/27. Spatial profile
integration 21/21, event gains 21/21, audio/mobility 29/29.
See the [calibration proposal](../rfcs/lab-spatial-acoustics.md)
for full A/B measurements and provisional values. No changes to the
recorded assets, mix trim format, collision, network protocol or
gameplay. No occlusion, reverb, underwater or advanced acoustic work.
Windows and human listening remain unverified.

Full A1 regression on Godot 4.7.2: 33 local suites and 13 ENet
scenarios, 1,360 checks passed, exit 0. No assertion suppressed.

## Acoustic occlusion A2 — direct-path experiment

Local `LabOcclusionVoice` samples world geometry before starting the
first queued cue, then every 100 ms during active playback, using a
120 ms exponential transition. One ray per sample ordinarily, at most
three when skipping intermediate character bodies. The pending cue is
cancelled on impact reuse/reload cancellation. Headless game playback
remains suppressed. F1 A/B bypass preserves mix trims and reaches new
impact pool slots. Own local gunshot and footsteps remain unchanged.

Geometry and lifecycle suite 14/14; real-signal Dummy probe 10/10.
At 10 m: fixed pistol clear peak 0.242908, concrete 0.018663, bypass
0.242908. Tone amplitude-energy ratios at 250 Hz and 6000 Hz:
0.1790 and 0.0090, relative high-frequency ratio 0.0502.
23 queries, 57 microseconds cumulative query time in one simple
geometry test, not a production performance benchmark. A fixed-FPS
test initially emitted leaked playback warnings; a mixer shutdown
delay before process exit removed the warning. Integration profiles
23/23, audio/mobility 32/32. See
[calibration proposal](../rfcs/lab-spatial-acoustics.md) for limitations.
No physical material coefficients claimed; global load, listening,
Windows, and complex geometry remain unverified. A3–A5 not implemented.

Full A2 regression: Godot 4.7.2, 34 local suites and 13 ENet
scenarios, 1,379 assertions passed, exit 0. Optional acoustic render
probe 10/10 separately. Prior network intermittence is not declared
eliminated by this run.

## A3 preparation — geometry-based propagation

User requests reflections around obstacles, diffusion and environmental
propagation, not just room presets. Revised RFC separates direct transmission,
early reflected paths, approximate diffraction, diffuse late reverberation,
energy accounting and bounded client-side work.

Experimental `LabReflectionGeometry` validates first-order image-source
paths on finite collision surfaces. Godot 4.7.2 geometry suite 10/10.
A direct 10 m route is blocked; a side-wall path of 14.1421 m remains
valid, with 12.076 ms extra delay at 343 m/s. Blocking a reflected leg or
shortening the wall rejects it. Empty space gives no reflection.
Six discovery rays, at most 18 queries per invocation; incomplete candidate
sampling, not a general solver. The module is not connected to playback.
No new audio effect or full A3 regression claimed.

## A3.2 — audible first-order gunshot reflection experiment

`LabEarlyReflections` renders up to two validated paths per gunshot.
Each shares the direct sample, pitch and event gain, pans from the
bounce point, and attenuates once over full path length. The 7 shot
imports now use PCM (raw WAVs unchanged). A delayed copy prefixes
silence in the sample domain, correcting for pitch. Both dry and wet
start from synchronized native 3D readers; local dry is centered
and compensated by +3.0103 dB. The existing mix buses and limiter
are unchanged. Pipeline 13/13. Three real-time Dummy captures
26/26: 10 m blocked pistol 0.018681 direct vs 0.090898 with reflection;
remove wall restores dry, move wall reverses stereo. Relative pulse
delays 11.848/11.020 ms and 144.756/142.766 ms (computed/measured).
The timer-based attempt and unsynchronized 2D/3D attempt failed
sub-block delay tests before the synchronized PCM solution.

Fixed scene reflection budget: 16 queued events, 2 sampled per tick,
36 rays, 24 preallocated wet readers, 2 paths/event and combined
relative amplitude <= 0.5. Dry pool 12 per feedback; overflow
falls back to dry, bypass preserves reserved dry events. A/B separate
from occlusion, reset cancels all related voices. Optional real-time
probes cover the captured signal and legacy/centered dry equivalence.
Direct A2 ray counts may grow with the per-shot pool. Human listening,
native Windows/real hardware, full load and dynamic path updates
remain open; only one specular bounce, no diffraction or late field.
See [calibration proposal](../rfcs/lab-spatial-acoustics.md).

Final A3.2 validation: all 36 local suites passed, 12/13 network
scenarios passed on the first full run (1,377 assertions in passing
suites). Normal duel timed out after respawn; isolated replay on
port 17862 passed 28/28, bringing total covered checks to 1,405.
Cause of the initial timeout has not been established; no clean
single-run regression or resolution of network intermittence claimed.
Optional Dummy probes: reflections 26/26 in three successive runs,
dry equivalence 7/7, recorded render 23/23, occlusion render 10/10,
calibrated spatial baseline 27/27. Raw assets SHA256 125/125.
The dry equivalence comparison was performed in bypass on the same
PCM sources, not a listening test. No production code publication.

## A3.3 — bounded indirect paths through openings

`LabIndirectGeometry` samples a single waypoint around a blocked
direct route, checks both free-space legs, and reports total path
length, arrival direction, bend and relative delay. A clear direct
route produces no artificial detour. The four-axis search is
incomplete and not a quantitative diffraction solver. Geometry
12/12, indirect pipeline 11/11, UI/audio-mobility 38/38. Doorway
capture 13/13: 10 m direct obstructed, 11.661903 m indirect route
(4.8452 ms calculated extra delay). Peak direct 0.018681,
open 0.061592, closed 0.018681, reopened 0.061592; dominant right
channel. 2200 Hz single-pole filter RMS ratios at 250 Hz/6000 Hz:
0.993655/0.353308. Three cutoff buckets and bend-dependent
amplitude are authored heuristics.

Independent bypass and shared A3.2 pool: 2 total indirect paths
per event, 24 readers, sum <=0.5, 36 reflection plus 34 detour
rays per tick (A2 separate). Cache 12 filtered PCM variants,
256 KiB each max. Cold filter 9163 µs vs repeated 8 µs in one
test; cold path CPU cost remains an explicit optimization issue.
No new audio assets, network or gameplay changes. Single-bend
paths only; sampling can miss narrow openings; no dynamic update
within a playing cue or late field. Windows and human listening
not yet validated.

Final A3.3 regression: 38 local suites and all 13 ENet scenarios
passed in a single run, 1,431 assertions, exit 0. Optional probes:
indirect render 13/13, isolated reflection render 26/26 and dry
equivalence 7/7. The previous intermittent duel timeout did not
recur in this run; its cause has not been established.

## A3.4 — material-dependent spectral absorption and scattering

`LabAcousticMaterial` defines 23 independent provisional acoustic
profiles, including a generic fallback. A pressure reflectivity r
and a scattering energy fraction s split the specular and sampled
scattered factors into r*sqrt(1-s) and r*sqrt(s*w), where the bounded
incidence/departure weight w cannot create reflected energy. Each
path uses its own validated finite-surface point and travel length.
This is a sparse first-order approximation, not a room energy solver.

Five native low-pass buses feed Gunshots and Effects, replacing the
A3.3 cold filtered-PCM cache for both reflection and detour paths.
The recorded clips and category trims are unchanged. The material
bypass restores historical specular rendering independently of detours.
The combined query bound is now 82 indirect rays per tick (48 reflection,
34 detour; A2 separate), with the original 2 paths/event, 24 voices and
0.5 amplitude-sum limit. The PCM delay allocation remains bounded.

Local Linux Godot 4.7.2 validation: material geometry/pipeline 16/16;
39 local suites and all 13 network scenarios, 1450 checks, exit 0.
The additional real-time Dummy spectral/render probe passed 20/20:
peak dry/metal/stone/fabric 0.018681/0.105785/0.056034/0.018680;
wet-only 6000 Hz to 250 Hz energy-amplitude ratios metal 0.829430,
fabric 0.054483. The latter uses equal-amplitude tones through actual
selected geometric paths. Human listening, Windows, late reverberation,
multi-bounce propagation and production-scale profiling remain open.

## A3.5 — geometric late-field prototype

The A1–A3.4 checkpoint is published on the audio branch at `8903f99`.
The experimental late field uses six reverse rays from the listener,
at most two reflecting surfaces per sampled ray and one verified
source connection. It estimates retained energy and sampled escape,
then selects one of three wet-only native reverb buses from a decay
proxy. Higher reflection orders are approximated by DSP, not traced.
No zone assignment, new asset, networking or simulation change.

The F1 Audio switch is session-only and off by default until human
calibration. One additional late input per event shares the existing
24-voice pool and 0.5 amplitude-sum budget; early paths are scaled
proportionally when required. At most 118 indirect rays per tick
(48 early reflection, 34 detour, 36 late; A2 separate). Late PCM
predelay is 50–250 ms, gain <= 0.15; contributions below 0.005
are discarded. Existing native tails decay after input stops.
The three reverb buses are global DSP resources; tail overlap,
scene transitions and their CPU cost remain profiling topics.

Linux Godot 4.7.2 geometry/pipeline 16/16 on the final targeted
run (including blocked source connection and the long route in
a larger metallic room); audio/mobility 44/44.
The real-time wet-only Dummy probe passed 8/8. A 20 ms pulse gave
the following captured energy norms and durations above -40 dB
relative to peak: closed concrete 0.155618 / 742 ms, wood
0.054185 / 516 ms, open concrete 0.023500 / 516 ms. Fabric
falls below the contribution threshold; empty space returns
no wet input. Category trim -6 dB and independent bypass verified.
These are not measured RT60 values or perceptual validation.
40 local suites, 1,202 checks, exit 0 in a separate local run.
Full regression: 40 local suites and all 13 ENet scenarios, 1,467
checks, exit 0 (14 geometry checks at the time). The two additional
geometry assertions passed in the targeted final run; no runtime
code changed between those runs.

## A3.6 — acoustic cache and budgets

Exact per-physics-batch ray memoization across early reflection,
detour and late-field solvers. Capacity 118, key includes both exact
endpoints and the exclusion RID list, hits and misses discarded after
the batch; no cross-tick geometry reuse. Twelve-entry LRU of exact
integer PCM predelays, checking original data/rate/channel layout.
Conservative payload limits 6 MiB cached + 6 MiB pooled delayed
streams, not total process memory. Rank two admitted wet events by
estimated audibility, preserve dry submission order. A2 has a
separate 96-ray/viewport/tick reserve, retry next tick on overload;
initial direct cues can briefly play unoccluded if no sample fits.

Linux Ryzen 7 2700, 120 active ticks each, 16 identical submitted
events/tick, two resolved, late field on: 10320 vs 4440 native rays,
1824 vs 1088 µs elapsed callback P95, 717 PCM hits, 367176 retained
bytes. Workload is deliberately repetitive; no GPU or audio mixer
CPU included. Geometry/cache 30/30, 104 direct voices all start,
10 deferred, max 94 actual rays/tick. A/B render: same peak
0.056034 and energy norm 0.786504; 24/24 material probe including
cache A/B, late 8/8, detour 13/13, reflection 26/26, dry 7/7,
occlusion 10/10. Audio/mobility 48/48 targeted final. F1 cache
toggle and manual diagnostics. Real-world performance and audible
overload behavior, total DSP memory, Windows and human calibration
remain open.

Separate heterogeneous probe 2/2 (16 distinct emitters, moving
listener, varied sample and pitch): 10116 vs 8676 rays, 2472 vs
1835 µs P95; 720 rendered paths in both modes. Max 13947 vs
13210 µs; no PCM hits in this workload, 1474374 bytes retained.
Full regression: 41 local suites and all 13 ENet scenarios,
1502 checks, exit 0. The additional UI diagnostics assertion
passed in the separate 48/48 final targeted run.

## A3.7 — controlled listening recipe

Standalone acoustic lab via the main menu, nine geometries and eight
processing modes, seven existing fixed recorded shots, real observed
feedback renderer. No server, auto-play, or persisted mix change.
Capture appended after Effects limiter and removed at scene exit;
1.6 s window, 0.5 s settling and residual warning, JSON measurements.
Manual procedure in `docs/runbooks/acoustic-calibration.md`.

Godot 4.7.2 Linux: scene 28/28, real-time capture 33/33 with Dummy;
same 33/33 with Vulkan Forward+ RTX 3060, 960 × 540, 60 FPS cap,
Dummy audio (not human listening). Distance peaks 0.324815 at 1 m,
0.243953 at 10 m, 0.050122 at 40 m, 0.014167 at 100 m, 0.002355
at 200 m, zero at 251 m. Side energy reverses; blocked direct
0.018681 vs side reflection 0.105785 vs removed 0.018681;
door open/closed/reopened 0.053412/0.018681/0.053412.
Full regression 42 local suites and all 13 ENet scenarios,
1532 checks, exit 0.

Forward+ process maximum RSS 907180 KiB, user/system CPU
11.87/2.26 s over 52.97 s elapsed; includes the whole lab,
GPU driver, assets, captures, and mixer, not isolated DSP cost.
Initial Linux listening feedback from Erwan: acceptable to continue;
no per-scenario sign-off, Windows validation or production approval.
No new calibration values. Continuous player movement, competitive
overload behavior and real multiplayer audio load remain open.
