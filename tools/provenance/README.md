# Provenance V3 et porte de publication (proposition, non branchée en CI)

- `provenance_v3.py` — migration rétrocompatible `provenance.json` v1/v2 → v3 (champs inconnus laissés `unknown`, aucune maturité attribuée).
- `provenance-v3.schema.json` — JSON Schema du format v3.
- `publication_gate.py` — profils `local_experiment`, `dev_build`, `fp_internal`, `external_publication`.
- `test_publication_gate.py` — fixtures et résultats attendus (12 fixtures × 4 profils).

Aucune règle bloquante n'est activée dans la CI commune. Ne pas modifier les `provenance.json` existants sans décision humaine.
