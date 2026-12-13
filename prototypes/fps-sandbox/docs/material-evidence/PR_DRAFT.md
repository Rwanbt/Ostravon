# Draft review — P0.7.5-C / #68

Status: partial implementation, not ready to close #68. Target: dev. Base: 7de28ab. Working branch: feat/material-shader-foundation.

## Scope
Stable logical catalog backed by existing combat and acoustic surface families; CC0 master assets and deterministic CLI; native rendering adapter with planar wetness; independent A/B lab and menu entry; isolated server pack; tests and documentation.

## Evidence
- 85 headless suites / 32,255 checks passed across two runs; network probes excluded.
- Actual Linux Server PCK: catalog loaded outside source folder, visual masters and wet shader absent.
- RTX 3060 Forward+ real render: 17 masters; six dry/wet benchmark cases. Raw JSON adjacent; screenshots local in ignored .godot/material-proof.
- Source hashes verified, 42 import sidecars verified, no new dependency.

## Open acceptance criteria
Artistic qualification across all lighting, broader shader families and variants, terrain and architecture integration, multi-resolution and stress benchmarks, load/pipeline counters, Windows/RTX 4070, mobile/macOS proof, integration with Asset Factory and AI creation workflow. Do not mark as done.

## Review sequence proposal
1. Logical catalog and headless tests.
2. Source verification, import tooling and CC0 assets.
3. Rendering adapter and wetness shader, visual tests.
4. Isolated lab and menu, UI tests; split further if needed to respect the 400-line PR budget.
5. Qualification, documentation and evidence.

Each PR must be buildable and keep acceptance criteria intact. No automatic merge or code publication. Human approval required before commits.

## 2026-12-11 — superseding original-material direction

M0/M1 and first M2/M3 implementation: schema 2 migration, historical CC0 references separated, three original CPU candidates and source/runtime hash verification, original structured macro and organic triangular stochastic UV shaders, lab mosaic/large wall/explicit reference. Current detailed evidence and remaining blockers: ../ORIGINAL_MATERIAL_PIPELINE.md. The previous benchmark is historical only. Cobbles exceed provisional seam ratios, all candidates need artistic and GPU qualification; not ready to close #68.
