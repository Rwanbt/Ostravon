# Provenance V3 et porte de publication (proposition, non branchée en CI)

- `provenance_v3.py` — migration rétrocompatible `provenance.json` v1/v2 → v3 (champs inconnus laissés `unknown`, aucune maturité attribuée).
- `provenance-v3.schema.json` — JSON Schema du format v3.
- `publication_gate.py` — profils corrigés du 21/12/2026 : `local_experiment` (traçabilité minimale, signalement), `dev_build` (compatibilité technique, placeholders autorisés, signalement licence), `fp_internal` (assets fonctionnels, placeholders explicitement autorisés, pas d'obligation L4/L5 ni de validation artistique définitive), `external_publication` (licence compatible, provenance complète, validations, droits voix, disclosure IA, autorisation explicite). Les licences juridiquement incompatibles bloquent à tous les profils.
- `test_publication_gate.py` — 14 fixtures × 4 profils = 56 assertions.

Adoption progressive : préserver les fichiers V1/V2 existants ; migrer vers V3 uniquement lors de la création ou modification d'un asset ; aucune migration massive ; ne jamais inventer origine, licence ou validation. Aucune règle bloquante activée dans la CI commune.
