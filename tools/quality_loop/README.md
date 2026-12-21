# Quality Loop deterministic guard-rails (Quality Loop 0.2 proposal, 21/12/2026)

- `quality_loop_gate.py` — evolved from the qualified `prefilter_gate.py`: deterministic prefilter (`prefilter`), pre-intervention success contract (`check-contract`), Godot `--check-only` prefilter with script-immutability proof (`godot-check`).
- `quality_loop_contract.example.json` — success contract template (criteria written before intervention, budget, human validator).
- `test_quality_loop_gate.py` — local fixture test.

Rules: visual difference is not improvement; AI visual critique stays optional and bounded (<=3 images, 2 rounds, blind order); human validation is distinct and never filled by an agent; for Godot, `--check-only` first and no script modification during a test battery. No framework, no new lab, no Dream Loop/Aura/Godogen.

Status: implemented on the existing experimental branch `exp/ost-tech-04-quality-loop`; Quality Loop V0.1 itself is not adopted yet.
