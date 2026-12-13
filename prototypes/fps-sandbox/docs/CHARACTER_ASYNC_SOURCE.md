# P0 — asynchronous initial scalp source preparation

Tracking #75 and draft PR #80. Baseline 10c328c. The new path moves bounded independent scalp sampling, morph evaluation, strand expansion and persistent source cache I/O/hash computation to a worker. It is not a fully asynchronous avatar factory.

## API and ownership

HumanPreviewAvatar.begin_profile_async(profile, fibers_per_root=4, cache_path=DEFAULT_PREPARED_CACHE) starts on a new staging avatar inside the tree. Forward+ and advanced independent curves without pins/accessories only, up to 6144 fibres. The caller retains the active representation until poll_profile_async() returns "ready". Check async_profile_status() for state and metrics. The main thread binds the real mesh/rig and captures the neutral mesh arrays, exact morph weights/active shape arrays, fitted roots, rest head transform and prepared curves. The worker accesses only value data; no scene tree, RenderingServer or GPU resources. It uses the same deterministic neutral sampling/parent assignment and compact morph/expansion operations. The exact typed input key must match when the internal one-shot source is consumed. Cache SHA256 uses the existing format and ABI; the common key_from_snapshot implementation is shared with the synchronous reader. No new persistent format or source paths in profiles.

Poll does not join a running worker; successful publication and retarget binding still occur on the main thread. Clear/free cancels cooperatively and joins; cancellation can block until a stage ends. A completed cache write is a disposable cache, not an authoring edit. Unsupported or rejected jobs do not publish partial hair. The original synchronous initialization API remains available. The Avatar animated workspace has an opt-in checkbox and Reprepare/Cancel action; keeps the previous avatar until successful publication. The isolated playable lab attempts async sources by default for supported advanced Forward+ profiles, keeps its mannequin or prior avatar while preparing, then binds the pose bridge and swaps. Unsupported jobs fall back to the existing synchronous path, failed worker results keep prior representation. No default main-game or networking change.

## Measured limits and validation

Actual RTX3060 Forward+, morphed fixture (height .15, head width .2), 3072 fibres, same source and material. Single final paired run:
- synchronous total 4685.353 ms;
- async cold launch 3817.051 ms (main-thread work, still a serious stall), worker 587.168 ms, pending polls max 0.011 ms across 37 poll frames, publication 60.042 ms, total 4419.500 ms;
- warm worker 22.237 ms, pending polls max 0.003 ms, publication 31.733 ms, total 3586.208 ms.
Earlier run with duplicated mesh blend-shape decode: launch 5114.644 ms, total 5748.714 ms. Avoiding that duplicate read improved the measured run; not a controlled statistical benchmark or a frame budget guarantee. The dominant initial cost is still main-thread model/rig/morph data preparation. No claim of elimination of startup stutter or full asynchronous loading. Cache stores sources, not persistent GPU buffers.

Tests compare complete source dictionaries and actual RGBAF texture bytes (including morphed geometry), original authoring/pigment, cold/warm reuse, synchronous reader compatibility, animation, cancellation and free, avatar workspace replacement/cancel, mannequin-to-avatar swap and live poses. Import clean; actual Forward+ test 28/28. Final CPU regression results recorded below. Local logs build/human/avatar-async-source-final/run.log and /tmp/*-async-final.log. No new visual quality claim: exact parity with reference is the goal.

Reproduce: godot --headless --path . --script tests/human_avatar_async_source_test.gd; godot --path . --rendering-method forward_plus --script tests/human_avatar_async_source_test.gd. Use isolated XDG_DATA_HOME to avoid replacing local disposable cache slots.

Next: profile the main-thread body/rig preparation and split/cache expensive immutable anatomy work, persistent prepared LOD resources and shared memory ownership. Keep P0 open for FPV/sockets/player UI. No merge.

Final CPU regression: 258 assertions (27 async, 19 store, 29 avatar, 51 resident LOD, 15 playable, 94 workshop, 23 scalp source cache). Total final CPU+GPU 286 assertions, zero failures. Final headless cold sync 1834 ms, async launch 1289.697 ms, worker 572.852 ms, publish 60.504 ms, total 1887.806 ms. Warm total 1332.267 ms.
