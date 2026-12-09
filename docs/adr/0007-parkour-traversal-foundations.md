# ADR-0007 — Parkour traversal foundations (proposed)

Status: **proposed**, design only. No gameplay code changes in this record.

## Context

The Movement Lab already implements eleven postures
(`IDLE, WALKING, SPRINTING, CROUCHED, AIRBORNE, SLIDING, PRONE, LOWERING,
RISING, VAULTING, MANTLING`), a vault band (0.40–1.10 m), a mantle ceiling
(2.0 m), slide presets and movement profiles. What it does not have is the
traversal vocabulary a parkour game needs: wall run, wall climb, ledge grab and
hang, swing, zipline, balance walk, ledge walk, coil, lateral dodge.

A reference study now exists (`REA-Game`, `games/mirrors-edge/`) covering how a
shipped first-person parkour game structures those states. It establishes, with
evidence:

- traversal as **one object per state** with per-state speed/friction modifiers,
  a re-entry window, aim modifiers and explicit **chain permissions**;
- **one world-trace primitive** for every geometry query, with an explicit layer
  mask per query and two different acceptance thresholds (≈26° for "walkable",
  45° for "grabbable");
- animation state **derived** from the active move, with contact events authored
  per state rather than computed in code;
- level-authored traversal nodes mirrored on the AI nav graph.

It does **not** establish the per-tick force model, the move-selection logic, or
any runtime feel: those remain behind virtual dispatch and an opaque script
package. The dossier therefore supplies architecture, not equations.

## Decision (proposed)

1. **Move definitions are data, not a state enum.** One resource per traversal
   state carrying: speed modifier, friction modifier, retry window, chain
   permissions (grab / vault / climb / edge-in-velocity), animation entry, camera
   treatment. The controller keeps one active move and a set of instantiated
   definitions.
2. **One trace primitive.** All movement geometry goes through a single helper
   with an explicit layer mask; `is_blocked`, `sweep`, `box_between`, `find_ledge`
   and `probe_floor` are built on it. No feature may call the physics server
   directly.
3. **Two acceptance thresholds, named.** A walkable-surface normal threshold and
   a grabbable-ledge normal threshold, both configurable, both expressed as
   angles in the resource rather than as magic dot products.
4. **Chain permission is per state; the stringing window is global.** A state
   that forbids a follow-up never offers it; a single maximum gap bounds chaining.
5. **Contact events are authored per state and surface.** Foot and hand contact
   cues are declared by the animation/state, not inferred from velocity.
6. **All numbers are original.** The reference values are used only as an
   envelope sanity check (order of magnitude, ratio between states), never copied
   as tuning.

## Rejected alternatives

- **Keep the enum and add `if` branches.** Rejected: eleven states already
  require ~30 branches; adding nine more states multiplies the matrix and makes
  "which move may follow which" untestable.
- **Adopt a physics character controller for traversal.** Rejected: the reference
  shows a kinematic trace-based model is sufficient and far cheaper to replay and
  to test deterministically; a physical controller also fights animation-driven
  contact.
- **Copy the reference tuning.** Rejected on rights and on engineering grounds:
  the values encode another game's art scale, animation timing and difficulty
  curve.
- **One class per move.** Rejected: the reference's 51+24 classes are a historical
  artifact; data records plus one runtime achieve the same separation with a
  fraction of the surface.

## Consequences

- The controller gains a data layer and loses a switch. Migration is incremental:
  one posture at a time, with the existing behaviour preserved until the last
  state is converted.
- Nine new states become *possible* before they become *good*: each needs a
  clip, a contact cue and a tuning pass.
- Testability improves: the acceptance criteria below are state-level and
  frame-rate independent, so they can run headless.
- Risk: over-abstraction. If the data layer cannot express a state without
  special cases, stop and revisit — the goal is fewer branches, not more
  indirection.
- No multiplayer or authority decision is taken here; the lab remains local.

## Acceptance criteria

These are the gates for the migration. Each is a headless test; none requires
the reference's numbers.

| # | Criterion | Pass condition |
| --- | --- | --- |
| T1 | Floor classification | a surface at or below the configured walkable threshold is standable; steeper is not |
| T2 | Ledge probe | a ledge within reach yields a contact with a normal; outside reach yields none |
| T3 | Wall-run entry | entering inside the configured cone above the minimum speed starts the state; outside it does not |
| T4 | Wall-run exit | losing the wall, dropping below the stop speed, or jumping ends the state deterministically |
| T5 | Chain permission | a state that forbids a follow-up never offers it (the test asserts the absence) |
| T6 | Chain window | a follow-up inside the window keeps the chain counter; outside it does not |
| T7 | Vault selection | height and vertical speed select exactly one clip row; adjacent bands never overlap ambiguously |
| T8 | Grab impact tiers | impact vertical speed selects the expected tier boundary (rising / soft / hard) |
| T9 | Slide abort | speed and time thresholds end the slide; slope above the limit is refused |
| T10 | Frame independence | every state produces the same trajectory at 30/60/120 Hz within tolerance |

T10 is the criterion most likely to fail and the one no research can pre-answer.

## Evidence and limits

- Source dossier: `REA-Game/games/mirrors-edge/` — in particular
  `analysis/02` (architecture), `analysis/03` (state machine and chain
  permissions), `analysis/04` (trace primitive, thresholds), `analysis/13` (rig,
  clips, contact events) and `analysis/12` (readiness and gates).
- Rights: architecture patterns only. No code, asset, table or identifier is
  reused; the shipped values are not cleared for reuse and must be re-derived.
- Limits carried forward: the per-tick force model is not recovered (gate G1 in
  the dossier); move-selection logic is not recovered (G2); nothing was measured
  at runtime. Any parity claim would be unsupported.

## Follow-ups

1. Ratify or reject this record; it stays `proposed` until a maintainer decides.
2. If ratified: write the ten tests first (they are the safety net), then migrate
   one posture, then add wall run as the first new state.
3. Keep the movement lab local; multiplayer authority and prediction are a
   separate record.
