# Qualification de la chaîne de production — 21/12/2026 (finalisation)

Note opérationnelle de rattachement des recherches et pilotes du 21/12/2026 au Knowledge Bridge.
**Décisions Scott du 21/12/2026 enregistrées dans le Vault privé. Aucune règle bloquante n'est activée en CI, aucun labo actif ni la First Playable ne sont modifiés.**

## 1. Sources REA-Game rattachées (fusionnées dans `main`)

- `REA-Game:research/tooling/ai-production-tools-2026/` — qualification des outils IA, protocoles P1–P6 (PR #39, `3cc1d8d`).
- `REA-Game:research/tooling/industry-ai-production/` — pratiques industrielles, gouvernance des assets, règles Steam, provenance (PR #40, `38db653`).
- `REA-Game:research/tooling/agent-quality-loops-2026/` — Quality Loop V0.2 (PR #38, `46467bd`).
- `REA-Game:research/tooling/world-production-pipeline/` — production du monde, géodonnées, identités (PR #41, `8445a57`).
- `REA-Game:research/tooling/technology-ecosystem-2026/` — écosystème 2026 (déjà présent).

## 2. godot-cli 0.32.0 — adopté pour les vérifications ciblées

MIT ; archive Windows x86_64 vérifiée SHA-256 (`2fcb61f9…f58c7`), installée de façon isolée et réversible dans l'outillage local hors dépôt (`Outils-Ostravon/godot-cli/0.32.0/`). **CLI uniquement, aucun serveur MCP, non imposé à toutes les missions.**

| Protocole (3 runs/bras, Godot 4.7.2, copies jetables) | Acceptation | Médiane tokens A | Médiane tokens B | Écart |
| --- | --- | ---: | ---: | ---: |
| **P1** édition ponctuelle (`font_size` 64→56 sur `.tscn` 179 lignes) | 3/3 vs 3/3 | 3 756 | 19 751 | B +426 % |
| **P2** vérification d'exécution (touche Droite → `CameraLabel` `Caméra 2/6`) | 3/3 vs 3/3 | 34 049 | 22 503 | **B −34 %** |

**Usages autorisés** : vérifications ciblées en jeu (`project run --frames --key --read/--expect`), assertions sur les interfaces, lecture structurée lorsque pertinente, tests de non-régression, `scene validate` / `project validate`. **Conserver l'édition textuelle pour les modifications simples** (pas de gain démontré en P1). Toujours utiliser `--no-prepare-save` (sinon `godot-cli` ajoute des `unique_id` sur tous les nœuds : 33 lignes modifiées au lieu d'une) et relire le diff. Limites : outil jeune, Windows hors matrice round-trip amont, MCP non testé, pas d'intégration CI sans revue spécifique.

## 3. Blender QA — contrôles ciblés intégrés à l'Asset Factory

Sous-ensemble vendorisé de Blender Agent Skills 2.1.1 (MIT, pin `164b01d0`, licence et notice conservées) : `qa_check` et `check_export` uniquement, dans `Asset Factory/pipeline/vendor/blender_agent_skills/` ; adaptateur non bloquant `pipeline/blender_qa.py`, commande `factory.py qa <production> --output <json>` (lecture seule) et rapport automatique `qa/blender_qa.json` pour tout nouvel asset (`--no-qa` pour l'omettre). Aucun asset réparé ou modifié ; les 26 autres skills ne sont pas importés.

Résultats du pilote (copies, Blender 5.3.0) :
- Rochers OST-ENV-01 : `qa_check` détecte fragments flottants/détachés, z-fighting (24 paires), face UV d'aire nulle ; **coque ouverte de `rock_face_02` non rejetée automatiquement** (1 615 arêtes de bord, 37 îlots) — lire les compteurs.
- Rocher sain et hache industrielle : acceptés (avertissements UV/sommets dupliqués ; point bas hors sol attendu pour un pivot à 18 %).
- Personnage : **faux positifs probables** sur maillages FPS/couches superposés, UV multiples, `FpsChest` sans UV. `check_export --frames` (animation) non qualifié.
- Limites documentées : géométrie ouverte parfois intentionnelle, interprétation humaine requise, contrôle non bloquant et adapté à la catégorie d'asset.

## 4. Quality Loop — évolution de l'implémentation existante (0.2)

Ajouts sur la branche expérimentale existante `exp/ost-tech-04-quality-loop` (`6b33c99`) : `tools/blender_qualification/ost_tech_04/quality_loop_gate.py` (issu du prototype `prefilter_gate.py`), `quality_loop_contract.example.json`, `test_quality_loop_gate.py` (0 échec) ; procédure V0.1 complétée (§12). Aucun framework concurrent, aucun Dream Loop/Aura/Godogen.
- Contrat de réussite avant intervention (`check-contract`) ; preuve initiale hachée ; préfiltre déterministe (`STOP_NO_CHANGE`, `STOP_BUDGET`, `REJECT_TECHNICAL`, `ESCALATE_TO_CRITIC`) ; comparaison avant/après ; non-régression ; détection de candidats identiques ; budget max 3 itérations ; arrêt/changement de stratégie après 2 échecs ; conservation du meilleur démontré ; **validation humaine distincte**.
- Godot : préfiltre `--check-only` (`godot-check`) avec preuve d'immutabilité des scripts pendant la batterie de tests ; vérification réelle depuis le parcours utilisateur lorsque nécessaire.
- Critique visuelle IA **facultative et bornée** (≤ 3 images/round, 2 rounds, ordre aveugle) ; **une différence visuelle n'est pas une amélioration**.
- Quality Loop V0.1 reste à valider par les pilotes avant adoption ; l'évolution 0.2 est implémentée et testée sur fixtures/captures existantes, pas adoptée.

## 5. Provenance V3 et porte de publication — adoption progressive

- Schéma rétrocompatible (`tools/provenance/provenance-v3.schema.json`) et migration `provenance_v3.py` (v1/v2 → v3 sans rien inventer : `origin=unknown`, `maturity=unclassified`, validations `unknown`, `unknowns`). **Fichiers V1/V2 existants préservés** ; migration uniquement lors de la création ou modification d'un asset ; aucune migration massive ; ne jamais inventer origine, licence ou validation. Validations indépendantes : technique, artistique, en jeu, autorisation de publication.
- **Porte corrigée** (`tools/provenance/publication_gate.py`, **14 fixtures × 4 profils = 56 assertions, 0 échec**) :

| Profil | Exigences |
| --- | --- |
| `local_experiment` | Traçabilité minimale et signalement des problèmes connus ; aucune exigence de maturité/validation/placeholder. **Licence juridiquement incompatible ou insuffisante = blocage (tous profils).** |
| `dev_build` | Compatibilité technique (échec technique bloquant, inconnu signalé), placeholders déclarés/autorisés admis, problèmes de licence signalés ; licences incompatibles/insuffisantes bloquantes. |
| `fp_internal` | Assets fonctionnels pour le périmètre testé ; placeholders identifiés et **explicitement autorisés pour `fp_internal`** ; **aucune obligation de maturité L4/L5 ni de validation artistique définitive** ; licence incompatible/insuffisante bloquante, autres problèmes signalés. |
| `external_publication` | Licences compatibles, provenance complète (origine, outil, disclosure), validations technique + artistique + en jeu requises, droits voix, disclosure IA applicable (garde-fous si live), autorisation explicite de publication. |

- **Aucune règle bloquante activée dans la CI commune.** Aucun niveau attribué automatiquement aux 31 assets existants (22 v2, 9 v1).

## 6. Gains mesurés vs potentiels

| Poste | Mesuré (21/12/2026) | Potentiel non mesuré |
| --- | --- | --- |
| godot-cli P2 (assertions d'exécution) | **−34 % tokens** (médiane), acceptation égale | Scènes/projets plus lourds non testés |
| godot-cli P1 (édition ponctuelle) | Coût supérieur (+426 %) | Pas de gain ; conserver l'édition textuelle |
| Blender `qa_check` / `check_export` | Défauts réels détectés sur rochers ; temps local ; pas de comparaison de tokens | Réduction des cycles capture/critique si utilisé dans une boucle |
| Préfiltre Quality Loop | 6 cas fixtures + 4 cas captures OST-ENV-01 ; verdicts déterministes | Économies proportionnelles aux itérations sans changement évitées |
| Critique visuelle bornée (P4) | ~4 200 tokens/comparaison ; aucune différence fiable A/B/C sur images fixes | Tri de coût uniquement, jamais preuve |
| Provenance V3 / porte | 56 assertions, 0 échec | Coût de renseignement humaine ; aucune économie de tokens revendiquée |

## 7. Limites et rollback

Matériel de pilote isolé dans `Jeux vidéo/Ost-qualif-20261221/` (hors Git) + outillage local `Outils-Ostravon/godot-cli/0.32.0/` ; suppression de ces dossiers = rollback. Aucune modification de la First Playable, des labos OST-ENV-01, de la CI commune ou de la configuration OpenCode.
