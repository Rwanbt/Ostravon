# P0 — resident animated avatar LOD, asynchronous candidate preparation

Tracking #75, draft PR #80. Baseline 5966204. This is an opt-in runtime experiment, not a production hair LOD default.

## Contract

After initialize_profile(), call avatar.prepare_hair_lods() on the main thread. The complete GPU ribbon remains visible. A bounded worker selects and packs two lower-density representations from a private value-only source snapshot (no scene tree, RenderingServer, GPU or Resource changes on worker). Call avatar.update_hair_lod(camera) once per rendered frame, preferably after pose publication; it polls without waiting while the worker is running, publishes at most one candidate per call on the main thread, and switches visibility only after both candidates are available. Call avatar.hair_lod_status() for state, level, visible count, worker/upload timing, and raw bytes. Call avatar.disable_hair_lods() to release candidates and restore full. Reinitialization and tree exit clear the worker and owned nodes. Cancellation is cooperative between stages; joining on disable/exit can block until an active stage finishes. First avatar initialization remains synchronous.

Source limit 6144 unpinned fibres; extra packed texture and instance buffer budget 16 MiB per avatar. The near representation remains resident. No packed asset serialization, pooled worker, cross-identity reuse or VRAM budget claim. Worker input uses the exact current rest source, physical scale and deterministic 0.5 variation from the existing bounded avatar path. Materials are copied at publication; the supported use is immutable profile until explicit reinitialization. Mid and far share the same rigidly posed head container. No change to source token, original near renderer or authoring DNA during switching or pose publication. Invalid camera or unavailable level falls toward near. No shadow or coverage supplement. Source curves with attachment constraints are unsupported. Both experimental UI toggles are off by default; CPU/legacy fallback retains its original path.

Automatic thresholds use the existing projected full-source bounds in logical camera pixels: nominal near 220 px, far 100 px, hysteresis 15%. Thus near exit 187 / entry 253, far entry 85 / exit 115. Density targets 100/50/25 percent; mandatory parents can raise the actual count. The method is a bounded thinning/coarsening prototype, not coverage-preserving aggregation or a qualified production LOD. Visible density loss in close paired captures is expected. No atlas, relighting, full simulation or network integration.

## Validation

307 CPU assertions across eight final suites: resident LOD 51, ribbon packing 37, LOD selector 35, cache 27, prepared source 19, preview avatar 29, playable lab 15, profile workshop 94. Actual Forward+ RTX3060 test 59/59 including eight PNG captures. Godot 4.7.2 import succeeded. The probe verifies worker lifecycle, both publications, actual camera transitions, one visible node, material, animation/head transform, unchanged near renderer and source, invalid-camera fallback, disable/cancel/free, and the actual playable UI toggle/pump. Existing workshop regression remains unchanged. Paired screenshot uses intentionally sparse synthetic fixture and a fixed camera, not a visual quality benchmark.

Single rendered run, 3072 fibres with four knots, 1280x720 logical root: near/mid/far = 3072/1536/768. 311296 raw extra bytes (304 KiB). Launch 3.337 ms; worker 137.079 ms elapsed; main-thread creation of both levels 0.580 ms total; maximum observed poll + camera update during preparation 0.954 ms. These are CPU wall-clock measurements, not GPU render time or general frame time guarantees. Final headless run: launch 1.651 ms, worker 90.757 ms, upload 0.397 ms, max poll 1.323 ms. Four actual camera-driven transitions across five distances 0.35/1.5/5.5/1.5/0.35 m, with sampled animation between transitions; near/mid/far/mid/near. Source and authoring data unchanged.

[Same-camera comparison](groom-review/p0-avatar-resident-lod.jpg). Local raw captures and logs in build/human/avatar-resident-lod-review relative to repository.

Reproduction:
- godot --headless --path . --script tests/human_avatar_resident_hair_lod_test.gd
- OSTRAVON_HUMAN_CAPTURE_DIR=<existing absolute directory> godot --path . --rendering-method forward_plus --script tests/human_avatar_resident_hair_lod_test.gd

P0 remains open: prepared resource packages and fully asynchronous cold avatar initialization, multi-identity budgets, FPV/sockets/player UI. P2 quality-preserving LOD remains open. PR #80 had all six checks green at 5966204 before this checkpoint; new revision needs its own CI. No merge or gameplay default change.
