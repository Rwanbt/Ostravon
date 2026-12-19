# State — First Playable V0.4.1 corrections

### DECISIONS
- Third-person aim rays start at the displaced active camera; reach and line of sight stay measured from the character eye, with the player RID excluded. | One coherent rule shared by pickups, tools, timber, mining, merchant and construction. | Rejected: projecting the body onto the aim line (started past near targets). | active
- Bare-hand bush strike no longer requires the first-person camera to be current. | The input is already gated by capture and empty active tool; the camera check silently dropped every TPS punch. | Rejected: separate TPS punch path. | active
- First Playable profile bag capacity set to 20 kg only in `systems/primitive/first_playable.json`. | Human recipe gathering needs headroom; other profiles stay at their existing capacity. | Rejected: changing InventoryContainer defaults. | active
- Third-person pickup assist keeps its 6 degree cone plus camera/eye line checks, allowing only floor grazing at the target itself. | Small resources rest on the ground and their center can sit at the floor surface. | Rejected: unchecked distance-only assist. | active

### UNCERTAINTIES
- P2: Human feel of the 6 degree TPS targeting cone is not measured beyond this automated recipe run. | Existing constant preserved. | Future human recipe observation.

### VERIFIED FINDINGS
- Pre-fix TPS punch failed because `PrimitiveSurvival._physics_process` returned when `first_person_camera.current` was false; reproduced headless before correction. | `systems/primitive/primitive_survival.gd` | probe output `state_after=1 hits=2` unchanged in TPS -> fixed, windowed `first_playable_rectte_test` 51 passed. | confirmed
- Pre-fix TPS fiber E failed because `_aim_hit` used first-person camera while reticle used the displaced third-person camera; HUD prompt for fibers was absent. | `systems/primitive/primitive_survival.gd`, `labs/world_lab_v02/world_lab_v02.gd` | probe `survival_hit=SpawnScreen`, `prompt=` -> fixed, fiber prompt + E gather PASS. | confirmed
- Pre-fix TPS near-feet stone/close branch pickup failed in `_aim_origin` projection / line-check; `WorldItemField` now casts from active camera and checks actor-eye reach/LOS. | `systems/inventory/world_item_field.gd` | probe stone d=0.6 aimed=0 -> fixed, `first_playable_rectte_test` branch/stone at 0.6 m PASS. | confirmed
- Prior tests missed TPS defects because `inventory_pickup_views_test` faked `camera.make_current()` without a displaced spring-arm camera and `first_playable_full_session_test` only ran first person; no prompt/instructions assertions existed. | `tests/inventory_pickup_views_test.gd`, `tests/first_playable_full_session_test.gd` | static reads plus targeted new TPS suites. | confirmed
- Regression run: 27 relevant suites, 1476 checks, 0 failed; windowed D3D12 Forward+ real-menu run of `first_playable_rectte_test` 51/0. | temp logs `rectte-regression`, `rectte-windowed` | executed Godot 4.7.2 headless/windowed. | confirmed
- Verified backups: pre-corrections `Sauvegardes-Ostravon/first-playable-v04-pre-rectte-20261219` (4414 files, 0 hash mismatch) and post-corrections directory next to it. | robocopy + SHA-256 comparison | executed. | confirmed

# State — First Playable V0.5.1 — La lisière du relais (2026-12-19)

### DECISIONS
- Patch `lisiere.patch` applied as-is (`git apply --check` then `git apply`, exit 0), then procedural flora, wind shader, lighting and cover hiding adjusted after real captures. | First captures showed pale thick blade-like plants, weak ferns and a one-axis wind; the user explicitly allowed artistic and technical correction. | Rejected: keeping the raw patch visuals. | active
- Undergrowth cells at 24 m (116 batches for 3205 plants) with one AABB per batch and summed saved transforms. | +8 % of plants versus the patch's 2969 / 106 batches, while keeping lots near the patch count. | Rejected: 16 m cells (more batches for a denser cover). | active
- `physics_interpolation_mode = OFF` on undergrowth MultiMeshInstance3D nodes. | The project enables `physics/common/physics_interpolation=true`; real-renderer test showed cover hiding/restoring smeared over several frames without it. | Rejected: waiting several frames before assertions. | active
- Cover hidden under ground construction pieces (foundation, floor, walls, posts, door, stairs, workbench, opening) with 0.22 m margin and restored on dismantle; refuge footprint added to `_reserved`. | Required by the mission if plants crossed constructions; verified in the real renderer. | Rejected: relying only on the 13 m clearing reserve. | active
- `first_playable_timber_test` made opening-aware: historical 48 trees (3101..3148), 9 m spacing of the 42 converted pines and 338 decorative pines stay checked; the 20 edge pines get their own 3149..3168, >= 4 m gap, >= 3 m resource clearance checks. `first_playable_construction_tps_test` waits on 15 s of game time instead of 600 frames. | `scenarios.txt` runs that suite at 180 fixed fps, so 600 frames were only 3.3 s for a 4 s craft; neither change weakens an invariant. | Rejected: changing the suite's fixed fps or lowering spacing. | active
- Raw patch captures kept as round-1 evidence; shipped captures are the final adjustment (compare/, raw/v05, raw/v051, raw/v041, walk-v051.mp4). | Only the final version is shipped; the raw state is reproducible from the archive patch. | Rejected: shipping raw-patch captures as the new look. | active

### UNCERTAINTIES
- P2: Artistic quality is not validated. | Agent observation of real captures and video only. | Awaiting Scott's human recipe feedback.
- P2: Why V0.5.1 frames faster than V0.5 was not profiled on GPU. | Tiled pine cells with tight AABBs reduce off-screen pine work more than the added undergrowth costs. | GPU capture tooling outside this pass.

### VERIFIED FINDINGS
- Pre-change backup `Sauvegardes-Ostravon/first-playable-v05-pre-lisiere-20261219-121932`: 18 tracked changed + 211 untracked, 0 hash mismatch, 211/211 zip entries re-read, patch reverse-check 0. | `verified_backup.py` output / `VERIFY.txt` | confirmed
- Post-change backup `Sauvegardes-Ostravon/first-playable-v051-lisiere-20261219-135236`: 19 tracked changed + 298 untracked, 0 hash mismatch, 298/298 zip entries re-read, patch reverse-check 0, `BACKUP_OK=True`. | `VERIFY.txt` | confirmed
- `git apply --check` and `git apply` of `lisiere.patch` from the worktree root exit 0, 5 files. | shell output | confirmed
- Godot 4.7.2 import (isolated APPDATA) exit 0, 0 script/shader error. | `docs/first-playable-v051-captures/verification/import-4.7.2.log` | confirmed
- Final default regression: 31 suites, 1629 checks, 0 failed (includes `first_playable_v051_lisiere_test` 52/52 and `first_playable_timber_test` 266/266). | `verification/regression-31-suites.txt` | confirmed
- Modes: `--v05-opening` 316 checks, `--legacy-opening` 296 checks, both flags together 296 checks (legacy wins), 0 failed; `forest_edge_test` PASS=true in all three modes (3205 plants, 116 batches, 68 trees, 9 within 20 m, clearance 5.07 m, gap 4.45 m, slope 0.236). | `verification/modes-summary.txt`, `forest-edge-3-modes.txt` | confirmed
- Real renderer D3D12 Forward+ windowed run of `first_playable_v051_lisiere_test`: 52 passed, 0 failed, exit 0 (includes real MultiMesh buffer readback after hide/restore). | `verification/v051-lisiere-windowed-52.log` | confirmed
- Screen-space path timing (RTX 5070, 1280x720, vsync off, 720 frames): V0.5.1 median 1.347 / 1.222 / 1.188 ms (p95 1.813 / 1.644 / 1.637) versus V0.5 2.718 / 2.371 / 2.556 ms (p95 3.209 / 2.933 / 3.073) on trail / edge / refuge; build 7.30-7.35 s versus 6.35-6.40 s. | `performance/*.json` | confirmed
- Static-camera wind probe: mean abs diff 0.2865 over 0.8 s, 0 changed pixels in sky and bottom strip, changes concentrated on vegetation bands. | temp wind probe output | confirmed
- Network probes basic 22 PASS, host-mode 12 PASS, duel 28 PASS, 0 failure per role; PS 5.1 harness exit code empty (`$process.ExitCode`), logs clean. | `verification/modes-summary.txt` | confirmed

# State — Vertical Slice 01 — Phase 1 Environnement (2026-12-19)

### DECISIONS
- Work only in the verified isolated copy `_worktrees/ostravon-vs01-env`; the source V0.5.1 worktree stays untouched. | Mission requires a real uncommitted V0.5.1 copy; a plain worktree from dev would lose local changes. | Rejected: worktree from dev. | active
- Station 07 sits west of the trail at spawn-relative (-12, 23.5), outside every harvestable edge-pine/resource footprint, seen through a dedicated forest opening and muddy approach. | First placement overlapped edge pines at (4, 21), (-1, 20) and (9, 24); moving west preserves all gameplay trees and clears the hero view. | Rejected: moving/removing harvestable pines. | active
- Decorative trees live in `Vs01Forest` / `Vegetation` metadata (`tree_role=decorative_visual`, empty `harvest_contract`, `convertible=true`); harvestable trees remain `PhysicalTimber` under `Resources`. | Explicit conversion seam without touching tree contracts or stock ids. | Rejected: adding decorative visual meshes to PhysicalTimber. | active
- Real Poly Haven ferns replace procedural fern silhouettes in `Vs01GroundCover`; the old shared `ForestFloor` shader layer becomes fine grass/sedge tufts to pass existing batch/plant invariants without plastic fronds. | Existing screenshots showed palm-like procedural ferns; tests count batches/plants, not species. | Rejected: new lab or disabling ForestFloor. | active
- Lush card conifers built from the CC0 fir twig atlas instead of relying on decimated 4 M-triangle source trees. | Naive decimation stripped needles; card trees stay 250–1350 triangles. | Rejected: shipping skeletal decimated firs as the main canopy. | active

### UNCERTAINTIES
- P2: Artistic quality awaits Scott's human validation. | Final captures and 48 s walk video inspected by agent only. | Human review with concepts A/B.
- P2: Loading time is 13.67 s and VRAM 2.33 GB at 1080p versus 8.77 s / 0.97 GB for V0.5.1. | 2K embedded GLB textures retained for close-up fidelity; no loading target was specified. | Future texture compression/streaming pass.

### VERIFIED FINDINGS
- Pre-change backup `Sauvegardes-Ostravon/first-playable-v051-pre-vslice01-20261219`: 5 754 files, 0 SHA-256 mismatch, 19 tracked dirty, 300 untracked entries in zip (CRC OK), reverse patch check 0, `verified=True`. | `VERIFY.json`, `VERIFY.txt` | confirmed
- Isolated dev copy has exactly 5 754 source files with 0 hash mismatch. | `VS01_WORKSPACE_VERIFY.txt`, `verify_dev.py` output | confirmed
- Poly Haven download: 40 assets, 0.99 GiB, 2K; required models/textures + extras + 2 HDRIs; manifest with authors, CC0, URLs, hashes. | `Assets-Ostravon/VS01/polyhaven_manifest.json` | confirmed
- Blender pipeline produced 9 nature packs, 6 card-conifer meshes, 18-piece kit and 55 816-triangle Station 07; previews inspected. | `vs01_pipeline_manifest.json`, `industrial_kit_manifest.json`, `industrial_ruin_manifest.json` | confirmed
- Terrain3D data rebuilt with palette forest_leaves_02 / mud_forest / mossy_rock, narrow trail, approach and yard; heights come from the same analytic heightfield. | `VS01_TERRAIN_OK ms=41047 textures=3` | confirmed
- Headless regression: 23 numeric suites 1 236 checks 0 failure (10 support + 12 First Playable + new `vs01_environment_test` 34/34); `forest_edge_test` PASS=true, 3 205 plants / 116 batches. | `docs/vs01-environment-captures/verification/regression-summary.txt` | confirmed
- Windowed D3D12 Forward+ tests: `vs01_environment_test` 34/34 and `first_playable_v051_lisiere_test` 52/52, 0 failure, including real MultiMesh readback. | `win-*.log` | confirmed
- Legacy mode absence: `vs01_environment_test -- --v05-opening` and `-- --legacy-opening` each 9/9. | executed commands | confirmed
- Performance RTX 5070, 1080p Forward+, vsync off: VS01 median/p95 2.696/3.028 ms (trail), 2.662/3.036 (edge), 1.947/2.283 (refuge), 2.549/2.890 (station) vs baseline 2.196/2.498, 1.916/2.198, 1.921/2.181, 2.326/2.644; worst p95-low 329 FPS > 60 FPS target. Loading 13.665 s vs 8.774 s; VRAM 2 329.2 vs 972.6 MB. | `docs/vs01-environment-captures/measurement/*.json` | confirmed
- Final review set: 13 PNG 1920×1080 captured, 48.0 s / 2 880-frame H.264 1080p60 walk video (83.3 MB decimal), docs and review archive. | `docs/vs01-environment-captures/` | confirmed
