# Qualification de la chaîne de production — 21/12/2026

Note opérationnelle de rattachement des recherches et pilotes du 21/12/2026 au Knowledge Bridge.
**Aucun outil n'est adopté en bloc, aucune règle bloquante n'est activée en CI, aucun labo actif ni la First Playable ne sont modifiés.**

## 1. Sources REA-Game rattachées

- `REA-Game:research/tooling/ai-production-tools-2026/` — qualification des outils IA, protocoles P1–P6 (branche `research/ai-production-tools-2026`, commit `a354e59`).
- `REA-Game:research/tooling/industry-ai-production/` — pratiques industrielles, gouvernance des assets, règles Steam, provenance (branche `research/industry-ai-production-2026`, commit `4566440`).
- `REA-Game:research/tooling/agent-quality-loops-2026/` — Quality Loop V0.2 (branche `research/agent-quality-loops-2026`, PR #38 ouverte, non fusionnée).
- Tétralogie existante : `REA-Game:research/tooling/technology-ecosystem-2026/`.

## 2. godot-cli 0.32.0 — pilotes P1 et P2 (copies jetables, Godot 4.7.2)

Licence MIT, dépendances : binaire autonome (archive Windows x86_64 vérifiée SHA-256, installée uniquement dans un dossier temporaire isolé, sans MCP). Même modèle pour les deux bras, sessions neuves, 3 exécutions par bras. **Tokens = totaux de session OpenCode locaux (`tokens_input + tokens_output`), coût payant 0 $.**

| Protocole | Bras A (méthode actuelle) | Bras B (godot-cli CLI) | Acceptation | Médiane tokens | Écart |
| --- | --- | --- | ---: | ---: | ---: |
| **P1** — changer `font_size` 64→56 sur `Walk/Sign` d'un `.tscn` de 179 lignes | lecture/édition texte + `check.gd` | `scene node get` + `set-property` (dry-run) + `scene validate` | A 3/3, B 3/3 | A 3 756 · B 19 751 | **B +426 %** |
| **P2** — vérifier que la touche Droite change `Hud/CameraLabel` de `Caméra 1/6` à `Caméra 2/6` | test GDScript `SceneTree` temporaire | `project run --frames 25 --key right@10..12 --read/--expect` | A 3/3, B 3/3 | A 34 049 · B 22 503 | **B −34 %** |

- P1, corrections : 0 pour les deux bras. Diff : A = 1 ligne ; B = 1 ligne avec `--no-prepare-save` (runs 2–3), mais **33 lignes modifiées** au premier run par défaut (ajout de `unique_id` sur tous les nœuds).
- P2, corrections : A 0 échec d'assertion (ré-import Godot dans 2 runs) ; B 0, 0 puis 1 (faute de frappe dans une attente du bras B au run 3, corrigée). Aucun fichier temporaire laissé ; B n'écrit rien hors `.godot/`.
- **Décision : GO sous conditions** — recommandé pour les **assertions d'exécution et lectures structurées** (gain mesuré −34 % de tokens, aucun fichier de test à maintenir) ; **pas de gain démontré pour l'édition ponctuelle** (préférer l'édition texte) ; toujours `--no-prepare-save` + relecture du diff ; CLI isolée uniquement, MCP non testé ; pas d'intégration CI sans décision.

## 3. Contrôles Blender ciblés (Blender 5.3, copies uniquement, aucune réparation)

Outils : Blender Agent Skills 2.1.1 (MIT) — `qa_check --profile game` et `check_export`. Blender Game Skills (MIT) : veille, non exécuté.

| Échantillon | `qa_check` | Défauts détectés | Non détectés / faux positifs |
| --- | --- | --- | --- |
| Rochers OST-ENV-01 d'origine (`boulder_01`, `rock_face_02`) | `pass=false` | `boulder_01` : fragments détachés/flottants, z-fighting (24 paires coplanaires), 1 face UV d'aire nulle, 15 141 îlots, 23 324 sommets dupliqués | `rock_face_02` : coque ouverte **non signalée comme erreur** (1 615 arêtes de bord, 37 îlots) en profil `game` ; à lire dans les compteurs |
| Rocher sain (contrôle, `ostravon-roc-anguleux-v01.blend`) | `pass=true` | aucun | avertissements UV superposées ~100 % et sommets dupliqués (acceptés/à interpréter) |
| Hache industrielle (`ostravon-industrial-axe.blend`) | `pass=true` | aucun | point bas hors plan z=0 = attendu (pivot 18 % du contrat) ; 3 436 arêtes de bord non bloquantes |
| Personnage (`quaternius_mining_v02.glb` importé) | `pass=false` | 26 634 triangles, 65 os, 32 animations ; z-fighting entre Mannequin/GunArms/LowerBody/FpsChest ; UV à aire nulle massives | **faux positifs probables** : couches FPS volontairement superposées + 2 UV ; `FpsChest` sans UV intentionnel |

`check_export` : hache ré-importée conforme (1 maillage, 12 000 triangles, 3 images, 0 image manquante, dimensions source = importées) ; personnage : 4 maillages, 65 os, 32 animations, échec de l'exigence `uv` uniquement à cause de `FpsChest` (sans UV).
**Décision : GO sous conditions** — extraire 2–3 contrôles (`qa_check`, `check_export`) comme garde-fous non bloquants sur copies ; lire les compteurs (coques ouvertes) ; ne pas traiter les maillages FPS/couches comme défauts ; aucun import global des skills, aucun asset réparé.

## 4. Critique visuelle bornée (P4) et limites

- Deux comparaisons à l'aveugle, 3 images chacune (rochers C.1/C.1x pré-correction/C.1x post-correction ; sous-bois C.1/C.1x/pré/post), critiques à contexte neuf, même modèle, ~4 200 tokens par comparaison, aucune génération d'image payante.
- Les critiques ont pu lire les images mais n'ont **pas identifié de différence fiable entre variantes** : rochers « possibles éclats creux » non confirmés, aucune bande de transition temporelle jugeable sur image fixe, A/B jugés quasi identiques.
- **Conclusion** : P4 plafonne le coût mais **ne remplace ni les contrôles structurels (`qa_check`, compteurs de maillage), ni la vidéo de recette, ni la validation humaine**. La recette humaine négative OST-ENV-01 (2 OK, 6 KO, rochers déformés encore visibles, transitions de végétation insatisfaisantes, fluidité validée) reste l'autorité.

## 5. Quality Loop — préfiltre déterministe et règles d'arrêt (proposition testée sur fixtures)

Prototype `prefilter_gate.py` (Pillow/NumPy, zéro token) évalué sur captures OST-ENV-01 existantes :

| Cas | Verdict |
| --- | --- |
| Candidat identique au meilleur précédent | `STOP_NO_CHANGE` |
| Rocher post-correction vs pré-correction (8,6 % pixels changés) | `ESCALATE_TO_CRITIC` |
| Sous-bois C.1x vs C.1 (44,3 % pixels changés) | `ESCALATE_TO_CRITIC` |
| 3 itérations consommées / 2 échecs consécutifs | `STOP_BUDGET` |
| Image noire / taille différente | `REJECT_TECHNICAL` |

Un changement perceptible n'est **pas** une preuve d'amélioration (le sous-bois C.1x passait le préfiltre alors que la recette humaine l'a jugé insatisfaisant) : le préfiltre sert uniquement à éviter les itérations sans changement et à plafonner le paquet de critique.
Quality Loop V0.1 conserve déjà cible gelée, caméras fixes, grille, 3 cycles max, rollback par pointeur. Ajouts proposés (non intégrés, pilotes non validés) : contrat de réussite écrit avant tour, préfiltre, comparaison avant/après + non-régression, critique à contexte neuf, arrêt après 2 échecs, conservation du meilleur démontré, recette humaine distincte.

## 6. Provenance V3 et porte de publication (proposition testée)

- État constaté : 31 `provenance.json` d'assets (22 en schéma v2, 9 en v1) ; `validation.json` donne les contrôles techniques.
- `tools/provenance/provenance_v3.py` migre v1/v2 → v3 sans rien inventer : `origin=unknown`, `licence.status=unknown`, `maturity=unclassified`, validations `unknown`, `unknowns` listés ; clés v2 conservées.
- `tools/provenance/publication_gate.py` : 12 fixtures × 4 profils = **48 assertions, 0 échec** (`test_publication_gate.py`). Vérifie placeholders, licences bloquantes/inconnues, validations manquantes, autorisation de publication, disclosure IA, droits voix ; un niveau déclaré supérieur aux validations est ramené au niveau soutenu (fail-closed).
- Profils : `local_experiment` (aucun blocage), `dev_build` (placeholders autorisés admis, seules les licences bloquantes bloquent), `fp_internal` (L4 + validations + licence + autorisation), `external_publication` (L5 + disclosure + droits voix). **Non branché en CI ; aucun niveau attribué aux assets existants.**

## 7. Gains : mesurés vs potentiels

| Poste | Mesuré le 21/12/2026 | Potentiel non mesuré |
| --- | --- | --- |
| godot-cli P2 (assertions d'exécution) | **−34 % tokens** (médiane), acceptation égale, 0 fichier de test | Économies sur des scènes/projets plus lourds ; non testé |
| godot-cli P1 (édition ponctuelle) | **−426 %** (coût plus élevé), pas de gain | Gain seulement sur opérations multiples/déclaratives ou validation structurée |
| Blender `qa_check` / `check_export` | Détection déterministe de défauts réels sur rochers ; temps local non budgété ; tokens non comparés | Réduction des cycles de capture/critique si intégré à une boucle |
| Préfiltre Quality Loop | Verdicts déterministes sur 8 cas ; aucun appel modèle | Économies de tokens proportionnelles aux itérations sans changement évitées |
| Critique bornée P4 | ~4 200 tokens par comparaison ; pouvoir de détection limité sur images fixes | Utile seulement avec métriques et images ciblées, jamais seule |
| Provenance V3 / porte | 48 assertions, 0 échec | Coût de renseignement humaine ; aucune économie de tokens revendiquée |

## 8. Limites et rollback

Tout le matériel de pilote est isolé dans un dossier local hors dépôt (rapports et scripts de qualification) et dans un dossier temporaire de session ; la suppression de ces dossiers constitue le rollback. Aucune modification de la First Playable, des labos OST-ENV-01, de la CI commune ou de la configuration OpenCode.
