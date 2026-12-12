# P0 — anatomy preparation, equipment sockets and experimental FPV

Baseline 68092a9, issue #75, draft PR #80. No main-game or network default change.

## Anatomy preparation

HumanPreviewAvatar.status().prepare_stages exposes bind, anatomy, anchor, guide, snapshot/hair and retarget timing in ms (wall clock, not frame GPU timings). Advanced avatar reuses the fitted canonical root set already owned by GuidePreviewBackend; neutral roots no longer decode blend arrays unnecessarily. The async staging path shares one transient capture of active body morph arrays with canonical root fitting and the worker snapshot. No global decoded blend-array retention. The dedicated rigid avatar backend explicitly skips unused collision fitting, refuses simulation activation; Studio retains its full collision/solver path. Rigid hair does not claim collision correctness.

Actual RTX3060 Forward+ paired single runs on 3072-fibre fixture, height .15, head width .2: baseline async launch 3986.789 ms, optimized 1792.916 ms (55.0% lower); total cold 5125.005 -> 2419.242 ms; sync reference 4809.127 -> 2833.026 ms; warm async total 4725.361 -> 2603.893 ms. Baseline stages bind544.267, anatomy1.353, duplicate anchor1099.715, guides1433.409, snapshot859.220 ms. Optimized bind670.574, anatomy1.985, anchor0.001, guides666.778, snapshot407.662 ms. Worker591.754 ms, publication34.978 ms; actual GPU texture and source parity preserved. Single runs, no statistical performance guarantee. Main-thread launch still 1.79s; no full asynchronous body factory yet.

## Equipment sockets

HumanPreviewAvatar.equipment_sockets is a per-avatar HumanEquipmentSockets instance. publish_pose() invalidates prior values and publishes from the final fitted HumanPoseFrame, after animation/IK or live bridge. Names: hand_l/r, head, pelvis, spine (spine_02), back (spine_03), spine_01/02/03, neck, shoulder_l/r. Body socket = frame.pose[bone]*bone_local_offset, world = frame.body_world_transform*body. Identity offsets are bone origins, not authored weapon grips. set_offset(name, Transform3D) accepts proper rigid transforms with <=1m translation; body_transform/world_transform return null on unavailable output. Valid offset changes invalidate output until next pose. clear/reinitialization reset configuration. No gear node ownership, weapon alignment or IK solver added. Distinct from existing HumanPoseSocket neutral-body-local offset semantics.

## FPV

Experimental checkbox in the isolated playable lab, disabled by default. HumanFpvVisibility derives a fixed-morphology skinned lower-body mesh from actual triangle/skin data, keeping only all-lower-body influenced triangles below the pelvis boundary. On fixture: 6459 of 26756 triangles, 3645 referenced vertices, 9 joints. Shared fitted skin and material, original mesh intact. No head, neck, torso or arm triangles. Source vertex arrays remain un-compacted. Derived mesh is prepared synchronously on explicit toggle. Guard rejects invalid/stale rig, morphology, camera, disallowed pose or conservative near-plane intersection. Lab keeps donor sampling active, hides original body/face/hair, draws only derived legs in eligible true FPV ground/crouch/air states; reverts to original mannequin otherwise. TPV restores full body, toggle off releases derived mesh. No change to FPS controller, camera, locomotion clips or collision capsule. No personalized arms, weapon placement, torso, capped cut boundary or complete crouch/air/roll visual validation. Actual rendered capture shows a foot/partial leg at the bottom of the view; framing and full-body FPV quality are not accepted yet.

[Actual comparison](groom-review/p0-avatar-fpv.jpg). Raw images/logs in build/human/avatar-fpv-review.

## Validation

CPU: equipment sockets 386, avatar 37, canonical scalp 3867, source cache 23, prepared store 19, async source 27, playable 23, FPV partition 13, resident LOD 51, workshop 94, surface samples 148817. Total 153357 assertions; zero failures. Actual Forward+ async parity 28 and playable 25 (two captures), total 53 GPU assertions. Import clean. Scalp and surface suites contain per-root/per-sample assertions, not separate test cases. Worker socket tests cover actual morph/retarget/live frames, invalid inputs, world transforms, independent instances; avatar and playable tests verify published final pose. FPV tests cover partition integrity, fixed morphology, near guard, explicit motion rejection, real lab camera transition and live poses, restoration/cleanup. No GPU frame time or contact-quality claim for FPV.

Remaining P0: persistent prepared LOD resources and shared memory budgets, reduce the remaining main-thread initialization, personalized FPV arms/torso and camera framing, authored equipment offsets and IK alignment, simplified player creation UI, release/export qualification. P0 remains open. No merge.
