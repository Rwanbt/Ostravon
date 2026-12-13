# P0 — persistent prepared scalp source for animated avatars

Baseline cf38f77. Tracking #75 and draft PR #80, animation coordination #64.

## Contract

HumanPreviewAvatar.initialize_profile(profile,4,true,true) now uses a disposable single-slot local cache at user://ostravon_avatar_prepared_source_v1.bin. Optional fifth argument overrides that caller-owned cache path; empty path disables disk reuse. initialize(dna,...) remains uncached by default. No asset paths are loaded from profile data. The workshop and isolated playable lab use the same default slot. Only the bounded 1–8 fibres/root (up to 6144), complete independent unpinned reference source, physical geometry and existing GPU ribbon path are eligible. Studio authoring and CPU/legacy fallback are unchanged. Cache is not an authoritative profile or portable production package.

The source-generation key is SHA256 of the existing exact typed input bytes (fitted and neutral roots, rest head transform, morph weights, curves, options, density, etc.), generator ABI, Godot version, canonical mesh fingerprint, blend shape mode and actual active shape vertex arrays. A change to the generation algorithm requires bumping the cache ABI. Material-only changes reuse geometry. The fixed little-endian binary format uses an 80-byte header, 32-byte integrity digest, sequential source IDs, 40-byte record headers, root positions/normals, parent IDs, float64 width and float32 XYZ knots. No object/Variant deserialization. Max file size 8 MiB, max 6144 roots and 64 points per curve; lengths, finite values, radii, width, counts, root/normal consistency, exact record extent and digest validated. Checksum detects accidental corruption, not authenticity. Invalid/stale files are misses; successful reconstruction may replace the slot via same-directory temp/flush/rename. No cross-process lock, guaranteed fsync, multi-identity eviction or asynchronous worker yet.

A hit republishes source with a new local token, skips scalp sampling, evaluation and expansion, and still builds/uploads the GPU ribbon resources via the original path. This is not a cache of resident GPU buffers or a VRAM optimization. All pose updates remain geometry-resident. No runtime LOD or gameplay default change. Unsupported sources bypass the disk store.

## Measurements and validation

Actual 3072-fibre fixture, 4 knots/source, file 270448 bytes (264.1 KiB). One cold/warm pair per run, same identity, no statistical performance claim:
- CPU headless initial run: source 543.128 -> 21.432 ms, complete avatar 1283.820 -> 737.994 ms (cache read/key 20.801 ms).
- Actual RTX3060 Forward+ run: source 1151.985 -> 212.958 ms, full avatar 3792.264 -> 2954.205 ms (cache read/key 212.257 ms), identical actual RGBAF texture bytes. Timing includes main-thread work and resource initialization; do not compare absolute timings across environments.
- Exported Linux Client PCK, two independent headless processes outside the project: custom height/head width, skin and pigment, saved profile, first source build 1201.902 ms, subsequent exact warm source 287.395 ms; avatar 2359.462 -> 1270.625 ms (separate process timings). Same SHA256 profile/cache/serialized curves, valid 3072 fibres and animation without rebuild. Write 10/10, read 7/7. Initial read probe failed dictionary equality due to JSON numeric representation; explicit hash-field and integer-count comparison passed against the original fixture. This is a package-level restart probe, not native Windows export validation or a full interactive production restart.

19 CPU / 20 Forward+ source-store assertions (exact roundtrip, checksum/truncation/invalid-record rejection, material reuse, morphology/density/curve invalidation, recovery after corruption, resident pose; actual GPU texture equality). 5502 successful assertions across 14 final CPU suites including the new cache test and prior profile, avatar, live pose, studio and source regressions. Nine previous CI suites had exited 0 but emitted nonstandard summaries; retain detailed reports and add runner-compatible pass/fail summaries (no test conditions weakened). All nine passed locally; full remote CI still requires completion. Import clean.

Reproduce from project root:
- godot --headless --path . --script tests/human_groom_prepared_source_store_test.gd
- godot --path . --rendering-method forward_plus --script tests/human_groom_prepared_source_store_test.gd
- godot --headless --path . --export-pack "Linux Client" <absolute>/client.pck
- Copy tests/human_character_restart_probe.gd outside the project and run two independent processes from that directory: godot --headless --main-pack <absolute>/client.pck --script <absolute>/restart.gd -- write <existing empty scratch directory>, then repeat with read instead of write.

Next: prepared geometry/LOD package and runtime resource ownership, bounded async preparation, FPV and attachments/sockets, simplified player controls; P0 remains open. PR #80 draft, no merge.
