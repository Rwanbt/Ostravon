# P0 — shared character profile and playable integration checkpoint

Tracking: #75 (P0), #76 (P1), #77 (P2), #78 (P3), #79 (P4); #65/#69 remain open. Animation coordination: #64.

## Authoring and persistence

Character Lab now exposes Enregistrer le personnage, Charger le personnage, Importer anciens fichiers and Enregistrer et tester en jeu. The versioned profile at user://ostravon_character_profile_v1.json stores DNA schema 8 (legacy hair retained separately), advanced GroomDocument (optional), and validated material/render settings. Profile schema 1, 8 MiB file limit, whitelist, atomic same-directory temp/flush/rename; no external resource paths or meshes serialized. Explicit migration accepts legacy identity schemas and standalone advanced groom; original files never modified. The workshop imports current anatomy, advanced groom and material values on tab transitions/save. Animation Lab changes morphs only; legacy hair/skin/face and advanced groom are preserved. An anatomy refit in Groom Studio retains the live guide set/editor history; saved groom is loaded instead of generating new guides. Loading/importing a valid profile resets the workshop session; invalid data does not replace drafts. Standalone labs still retain their previous independent entry points.

New Avatar animé workspace prepares a bounded physical-scale representation once, with existing 53-bone rig and 30 donor clips; scrubbing and playback follow the head transform without rebuilding hair. Materials (common/advanced pigment values) applied from the profile. The actual authoring curves are identical; this preview is not an exact reproduction of all Studio renderer options (density fixed 3072, no advanced dynamic density/shadows or impostor integration). No live physical contacts. Legacy hair and advanced document both persist, but simultaneous advanced scalp + legacy beard/moustache rendering remains open.

## Stable integration contract for Scott

- `systems/character/human_character_profile.gd`: Profile.new(), Profile.from_dictionary(data), Profile.load_profile(path), profile.save(path), profile.snapshot(), profile.identity_for_groom(), profile.import_legacy_identity(data), profile.import_groom(data), profile.material_settings(). The authoring profile is data, not a scene or render dependency.
- `systems/character/human_preview_avatar.gd`: Avatar.new(), attach to Node3D in scene tree, avatar.initialize_profile(profile,4,true,true). Exposes skeleton/body/model, appearance, retarget, groom_backend, status(), select_clip(), sample(), advance(), rest(), scalp_anchor()/scalp_anchor_world(), clear(). CPU fiber fallback and explicit anatomy-only fallback. Prepared resident hair container follows head rigidly; no per-frame rebuild. For a live animation/IK consumer, update the skeleton then call avatar.publish_pose(delta); do not call appearance.publish_pose or groom_backend.publish_pose (those use the authoring reconstruction path). Cached backend posed_curves remain reference-pose.
- `systems/character/animation/human_live_pose_bridge.gd`: Bridge.new(), bind(source:Skeleton3D,target:Skeleton3D), apply(). Consumes already sampled source poses (including blend/lean), no animation controller replacement. Parent topology validated, fitted joint offsets preserved, pelvis offset height-scaled, staged finite transforms. Rebind for changed donor rest/topology. Caller handles facing/pivot/world transform.
- `labs/character_lab/character_playable_lab.tscn`: local isolated integration using actual FpsPlayer, LocalFpsInput, FpsPresentation and existing CharacterVisual skeleton driver. Attach avatar under ModelFacing, bridge.apply then avatar.publish_pose at physics priority 30. Mannequin render layers and shadows suppressed in TPV only; original sampling flags untouched. FPV restores mannequin masks; no replacement of gameplay collision capsule, weapon sockets or animation control. Return reloads the same saved profile. No default changes to Movement/Arena/network scenes.

## Validation

Godot 4.7.2, RTX3060 Forward+ real render. Profile CPU 37, avatar CPU 29, workshop profile CPU 94/GPU 96, live pose bridge CPU 4144, playable CPU 15/GPU 16, navigation CPU 24 = 4455 successful assertions across these runs. Import clean. GPU workshop: 60 Walk samples on personalized head/skin and saved groom, identical source token/node/mesh, reloaded exact document and material. Actual playable CPU: LocalFpsInput move_forward, 3.607m and 59 transferred poses; GPU test explicit controller intents, 3.677m and 60 poses, unchanged geometry and stats. First GPU run failed movement assertion while another lab rendered (focus suspected, not proven); final GPU test avoids focus-sensitive input and passes. Headless checks actual input route. TPV/FPV fallback and saved-profile return passed. Orientation dot 0.9990. These are isolated functional tests, not gameplay performance or contact qualification.

[Animated head](groom-review/p0-animated-profile-head.jpg) · [Playable TPV](groom-review/p0-playable-tpv.jpg). The preview has visible sparse hair and unqualified skin/animation contact; these images demonstrate integration, not photorealism or a final player asset.

## P0 remaining

- Persistent prepared near/mid/far geometry/atlas package, content-addressed asset cache and bounded async preparation; current scene entry builds once synchronously. No asset-path references yet.
- Production character bridge: true FPV lower body, weapon/socket alignment, adaptive gameplay collider decisions and all motion states/contact checks, dressed character; multiplayer/profile distribution later P4.
- Apply exact supported Studio source/material/LOD options and both scalp + facial hair when appropriate; simplified player preset controls and persistent renderer/asset references.
- End-to-end restart of exported client with shared profile and production asset budgets; integration with ongoing animation work via explicit API, not replacing current rig defaults.

P0 remains open. See #75. No merge to dev or changes to existing gameplay defaults.

## Prepared source cache and exported restart

See [CHARACTER_PREPARED_SOURCE_CACHE.md](CHARACTER_PREPARED_SOURCE_CACHE.md). Animated and playable profile avatars share a bounded single-slot binary source cache; cache hits skip sampling and expansion, still build GPU buffers. Linux PCK two-process restart with matching profile/cache/curve hashes passed. P0 remains open for asynchronous preparation, full resource packages and runtime LOD, FPV and sockets.

## Opt-in resident avatar LOD

See [CHARACTER_RESIDENT_HAIR_LOD.md](CHARACTER_RESIDENT_HAIR_LOD.md): prepare_hair_lods(), update_hair_lod(camera), hair_lod_status(), disable_hair_lods(). Worker prepares CPU candidates, main thread publishes one per poll. Near stays resident. Both experimental lab toggles default off. Cold avatar preparation and persistent GPU/LOD packages still open.

## Initial asynchronous scalp sources

See [CHARACTER_ASYNC_SOURCE.md](CHARACTER_ASYNC_SOURCE.md). Staging avatar API begin_profile_async / poll_profile_async / async_profile_status, exact existing source cache. The isolated playable lab attempts supported source jobs by default, with mannequin fallback; preview opt-in. Main-thread anatomy binding and GPU publication still synchronous.

## Anatomy preparation, sockets and FPV experiment

See [CHARACTER_ANATOMY_SOCKETS_FPV.md](CHARACTER_ANATOMY_SOCKETS_FPV.md): reused canonical anchors and morph capture, skipped unused rigid-avatar collisions, per-avatar 12 equipment sockets from final poses, optional legs-only true FPV with conservative fallback. No grip alignment, full FPV body or fully asynchronous initialization yet.

## Shared avatar resources and persistent reduced LOD selections

See [CHARACTER_SHARED_RESOURCES.md](CHARACTER_SHARED_RESOURCES.md). Opt-in share_prepared_hair before initialization, shared exact CPU sources and live immutable GPU geometry, independent materials/nodes/LOD. prepare_hair_lods(package_path) stores validated source knot selections. Not a global memory ceiling or persistent GPU upload cache.

## Player creation and concurrent source jobs

See [CHARACTER_PLAYER_CREATOR.md](CHARACTER_PLAYER_CREATOR.md): simplified player-facing creation from main menu, saved-profile playable roundtrip, shared source admission/coalescing, experimental upright unarmed torso FPV. Full FPV/gear and release qualification remain open.

## Equipment preview, body FPV and client export qualification

See [CHARACTER_EQUIPMENT_FPV_QUALIFICATION.md](CHARACTER_EQUIPMENT_FPV_QUALIFICATION.md). Actual equipment markers and positional IK experiment; unarmed body below neck optional, visual quality not accepted. Linux pack restart/navigation and native smoke pass, Windows export built (not executed). Explicit projectile profile fixes export-only resource loss.

## Création unifiée et aperçu automatique

See [CHARACTER_UNIFIED_WORKSHOP.md](CHARACTER_UNIFIED_WORKSHOP.md): single menu entry, five shared-profile tabs, automatic debounced preview with latest-wins publication, fixed pigment transfer and exported roundtrip.
