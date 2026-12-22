# Ostravon Quality Loop V0.1 — Procédure réutilisable

**Version :** 0.1 (expérimentale, non adoptée)
**Issue de :** OST-TECH-04, passerelle forestière OST-TECH-02, 21 décembre 2026.
**Principe :** boucle courte Observer → Critiquer → Planifier → Corriger → Vérifier → Observer → Évaluer → Décider, bornée en temps, en cycles et en captures. Quelques scripts et une procédure suffisent ; aucun framework.

---

## 1. Entrées nécessaires

| Entrée | Exigence |
| --- | --- |
| Asset de référence | Version gelée, identifiable par commit + chemin + empreinte (ici variante A OST-TECH-02, `5866d17`) |
| Contrat technique | Dimensions, ancres, collisions, budget triangles/matériaux, poids de référence |
| Script de construction reproductible | Seeds fixes, sortie `.blend` + `.glb` + `stats.json` (ici `quality_loop_v01.py`, `bridge_core.py` intact) |
| Scène d'observation | Rendu Blender par caméras fixes + scène Godot de comparaison avec éclairage et caméras strictement identiques |
| Textures/matériaux sources | Existants, tracés (licence + SHA-256) ; toute dérivation est scriptée et manifestée |
| Direction artistique | Cible courte et vérifiable (bois brut, fibres orientées, usure localisée, ferrures fonctionnelles, oxydation plausible) |
| Budget | Temps, cycles max, captures max, espace disque, outils autorisés |
| Outils | Blender headless (source de vérité), Blender MCP (inspection vivante facultative), Godot headless + capture réelle ; Material Maker seulement si un matériau procédural est justifié |

## 2. Outils disponibles (état OST-TECH-04)

- **Blender 5.3.0** headless : construction, export GLB, rendus Cycles (`render_views.py`).
- **Blender MCP durable** : `Ost-Tech-04/blender-mcp/` + scripts `tools/blender_qualification/ost_tech_04/blender_mcp/` ; `look` pour observer une scène vivante, `get_scene_info` pour les faits. Facultatif, jamais source de vérité : toute correction retenue est reportée dans le script headless.
- **Godot 4.7.2** : scène de comparaison, capture `--capture`, test structurel headless, sonde `--perf`.
- **Python 3.12 système** : Pillow + numpy pour dérivés de textures, planches comparatives, manifestes.
- **Material Maker 1.8** (OST-TECH-03) : facultatif, non utilisé ici.

## 3. Méthode d'observation

1. **Blender** : rendre les caméras fixes (`detail`, `hero`) sur le `.blend` de chaque cycle ; éventuellement `tools.blender.look` pour une vue vivante.
2. **Godot** : importer les GLB dans le projet de validation, capturer les mêmes caméras que le cycle 0 (`--capture`), toujours en 1280×720, même éclairage, même ciel, même pad.
3. **Observer les images** (le modèle les regarde réellement) et noter ce qui est visible, pas ce qui est supposé.
4. **Séquence** : si un déplacement est utile, échantillonner 3 images d'une trajectoire courte et le déclarer comme « séquence échantillonnée », jamais comme vidéo.
5. **Distinguer** analyse d'image, métadonnées, mesures techniques, séquence échantillonnée, vidéo continue.

## 4. Méthode de critique

Pour chaque cycle, retenir **au plus trois défauts** classés par impact visuel et distinguer leur nature : géométrie, matériaux/textures, UV, éclairage, import, mise en scène. Interdits : corriger l'éclairage pour masquer un défaut, ajouter du bruit procédural ou de la rouille « pour faire riche », multiplier les retouches sans justification.

## 5. Critères de comparaison

Grille pondérée (notes /10, estimations internes) : Réalisme du bois 20 %, Qualité des matériaux 15 %, Crédibilité des ferrures 10 %, Crédibilité structurelle 10 %, Vieillissement naturel 10 %, Cohérence artistique Ostravon 15 %, Qualité du rendu Godot 15 %, Qualité technique 5 %. Chaque note est justifiée par une observation. Contrôles techniques systématiques : géométrie, normales, UV, matériaux, collisions, dimensions, ancrages, triangles, poids. Quand c'est possible, faire juger des paires d'images sans étiquette ; sinon déclarer la comparaison comme non aveugle.

## 6. Gestion des versions

- Une branche expérimentale dédiée dans le worktree existant, jamais `dev`/`main`.
- Un dossier par cycle (`cycleN/glb`, `cycleN/source`, `cycleN/report`) ; le script accepte `--loop-cycle N` et reconstruit chaque version à l'identique.
- La meilleure version pointe vers un fichier stable (`ql_c3.glb`) ; restaurer une version antérieure = repointer `--best=` vers `ql_c1.glb` ou reconstruire le cycle.
- Captures conservées nommées `01_…` à `12_…` ; les intermédiaires restent temporaires puis sont supprimés.

## 7. Conditions d'acceptation

Un cycle est accepté si : (a) l'amélioration est visible sur les images Blender **et** Godot dans les mêmes conditions ; (b) la grille pondérée progresse ; (c) tous les contrôles techniques passent (dimensions ± tolérance, ancres, collisions, budget triangles) ; (d) aucun défaut nouveau n'apparaît. Un écart assumé (ici 7 matériaux pour un budget de 5) est documenté.

## 8. Conditions d'arrêt

- Trois cycles atteints, ou gain visuel marginal, ou budget temps/captures menacé.
- Régression → rejeter le cycle et restaurer la meilleure version précédente.
- Difficulté technique qui compromet le budget → réduire le périmètre et présenter l'acquis.

## 9. Gestion des ressources

Compter par cycle : temps, appels MCP, exports, captures, échecs/reprises, poids GLB, triangles, ms/image Godot. Plafond de captures conservées (12) ; aucune vidéo sauf nécessité démontrée ; pas de téléchargement massif ; environnement durable hors `%TEMP%` ; sauvegardes ciblées (Git + config modifiée).

## 10. Validation humaine

Les notes et décisions de l'agent ne sont **pas** une validation. La mission se termine par une scène Godot facilement accessible (original vs meilleur cycle), une recette courte et une décision humaine. La Quality Loop n'est adoptée qu'après cette validation.

---

## 11. Réutilisation envisagée (non développée ici)

| Domaine | Entrée | Observation | Critique typique |
| --- | --- | --- | --- |
| Construction | Pièce modulaire + contrat 2 m | Godot scène de comparaison + test structurel | Jonctions, ancrages, lisibilité des assemblages |
| Végétation | Arbre/buisson + LOD | Blender + Godot à distances 1/3/10/30 m | Silhouette, feuillage, variation, répétition |
| Rochers | Bloc + matériau | Blender + Godot | Formes, échelle, intégration au sol |
| Matériaux | `.ptex`/textures PBR + plan de test | Rendu Godot même lumière | Échelle, répétition, relief, canaux |
| Machines industrielles | Machine + parties amovibles | Godot + vue joueur | Fonction lisible, usure aux contacts, collisions |
| Environnements | Assemblage de pièces | Vues larges + joueur + perf | Composition, densité, cohérence, budget |
| Animations | Clip courte | Séquence échantillonnée (si vidéo non disponible) | Timing, glissements, transitions |
| Gameplay | Scénario scripté | Captures comparées + mesures | Lisibilité de l'état, feedback, régression |

Chaque extension devra définir ses propres seuils de capture et ses mesures ; ne pas importer la grille sans l'adapter.

---

## 12. Évolution 0.2 — garde-fous déterministes (21/12/2026)

Évolution de l'implémentation existante (pas de framework concurrent, pas de nouveau laboratoire, aucun Dream Loop/Aura/Godogen). Scripts : `tools/blender_qualification/ost_tech_04/quality_loop_gate.py` et `quality_loop_contract.example.json` ; test local `test_quality_loop_gate.py`.

1. **Critères de réussite avant intervention** : remplir un contrat `quality_loop_contract` (objectif, critères visuels observables, invariants techniques de non-régression, règle d'acceptation, budget d'itérations, validateur humain nommé) AVANT le premier cycle ; `quality_loop_gate.py check-contract <fichier>` refuse un contrat incomplet.
2. **Preuve initiale** : geler et hacher (SHA-256) la référence, la baseline et les captures/caméras avant toute modification ; conserver les hash dans le dossier de boucle.
3. **Préfiltrage déterministe (zéro token)** : `quality_loop_gate.py prefilter <référence> <meilleur> <candidat>` → `STOP_NO_CHANGE` (candidat identique ou sans changement perceptible vs meilleur/référence), `STOP_BUDGET` (budget d'itérations atteint ou 2 échecs consécutifs), `REJECT_TECHNICAL` (image noire/surexposée/taille différente), sinon `ESCALATE_TO_CRITIC`.
4. **Comparaison avant/après et non-régression** : conserver le même scénario, les mêmes caméras et les mêmes invariants techniques ; le test structurel et la sonde de performance restent obligatoires avant/après.
5. **Détection des candidats identiques** : `STOP_NO_CHANGE` évite de payer un critique ou des captures pour un candidat identique.
6. **Budget maximal d'itérations** : 3 cycles (défaut V0.1) ; plafond inscrit dans le contrat.
7. **Arrêt ou changement de stratégie après deux échecs** : deux échecs consécutifs → `STOP_BUDGET` (`two_failures_stop_rule`) ; changer de classe de mécanisme une seule fois ou demander à Scott/Erwan.
8. **Meilleur résultat démontré** : le pointeur `--best=` reste sur la dernière version acceptée par les contrôles et la revue ; un rejet restaure le meilleur démontré, pas le dernier essai.
9. **Pour Godot** : préfiltre `quality_loop_gate.py godot-check <projet> <godot> <scripts...>` = `--headless --check-only --script` sur chaque script puis preuve que **aucun script n'a été modifié pendant la batterie de tests** (hash avant/après ; verdict `GODOT_SCRIPT_MODIFIED_DURING_TESTS` sinon). Une vérification réelle depuis le parcours utilisateur reste nécessaire quand le scénario touche l'interface ou l'état vivant.
10. **Critique visuelle IA facultative et bornée** : jamais systématique ; au plus 2 rounds et 3 images par round, ordre aveugle, à contexte neuf ; un écart visuel n'est **pas** une amélioration ; la critique ne remplace ni les contrôles structurels ni la recette humaine.
11. **Validation humaine distincte** : Scott ou Erwan valide l'aspect et le ressenti ; aucune note d'agent n'est une validation artistique. Le verdict humain est consigné séparément (OK / À améliorer / KO / Non testé).

---

## 13. Évolution 0.2 — compléments du 22/12/2026 (EXP-ASSET-01, arbitrages 4 et 5)

Compléments **additifs** à l'implémentation existante (aucun framework concurrent, aucun nouveau laboratoire ; `quality_loop_gate.py` du 21/12 est inchangé). Scripts dans `tools/blender_qualification/ost_tech_04/` :

### 13.1 Revue indépendante, A/B aveugle et registre — `quality_loop_review.py`

- **Trois niveaux d'utilisation** (`level`) — ne pas imposer neuf juges à chaque asset :
  - `deterministic` : contrôles déterministes seuls (tâches simples/non visuelles ; 0 juge) ;
  - `targeted` (défaut) : 1 juge à contexte neuf, 1 ordre, ≤ 3 images (tâches visuelles courantes) ;
  - `critical` : 2 ordres inversés + paire nulle = 3 juges frais au plus (productions importantes ou ambiguës).
- **Paquet anonymisé** (`init` puis `packet`) : `judge/order1/` (A = parent, B = candidat), `judge/order2/` (A = candidat, B = parent), `judge/null/` (parent vs parent, fichiers identiques octet pour octet), `TARGET.png` et `INSTRUCTIONS.md` neutre (identité de méthode inconnue, le tie est valide, « ne pas récompenser la nouveauté par défaut »). La clé de correspondance reste dans `rounds/rN/key.json`, **hors** du dossier `judge/`.
- **Adjudication** (`adjudicate`) : promotion **uniquement** si le candidat gagne au moins un ordre, ne perd dans aucun, la paire nulle est un `tie` (juge calibré) et le résultat n'est pas un biais de position (les deux ordres préfèrent la même lettre). Sinon : `REJECT_POSITION_BIAS`, `REJECT_JUDGE_UNRELIABLE`, `REJECT_NO_GAIN` (tie/tie), `REJECT_REGRESSION`, `REJECT_INCONSISTENT`. Un rejet ne change jamais `CURRENT` (meilleur candidat conservé).
- **Registre** : `rounds.jsonl` append-only (une ligne par tour : classe de changement, issue par ordre, préférences, décision, raison, pointeur après) ; `CURRENT.json` explicite (`current`, `current_sha256`, `iterations_used`, `consecutive_non_gains`, `strategy_change_required`, `stopped`, `stop_reason`). **Deux non-gains consécutifs** ⇒ `strategy_change_required` + arrêt ; plafond d'itérations du contrat respecté. `packet` refuse après arrêt. `stop-check` combine ces règles avec le verdict du garde de consommation.
- **Origine des mécanismes** : adaptés des idées du fork `kvnloo/dream-loop` (MIT, commit `fcce4865`, cf. OST-TECH-04.1 et étude REA-Game PR #42) — juge frais, A/B anonymisé, ordres inversés, paire nulle, préfiltre avant critique, rejet des non-améliorations, registre, arrêt après deux non-gains. Réimplémentation locale stdlib (aucun code, recette, dépendance POSIX ou Hermès du fork importé).

### 13.2 Garde de consommation OpenCode — `consommation_garde.py`

- Budget JSON par mission (`consommation_budget.example.json`) : `session_ids`, `token_budget` (jamais universel), seuils configurables `alert` / `prepare_stop` / `stop`, `next_step_reserve_tokens`, `estimated_tokens_per_step`, `fail_closed_on_unknown`, `include_subagents`.
- **Mesure** : lecture seule du stockage local OpenCode (`session_v2` SQLite) — `tokens_input + tokens_output` de la session racine et de ses sous-agents descendants quand `include_subagents` ; `tokens_cache_read`, `tokens_cache_write`, coût financier rapporté et quota Go sont **distingués** et ne comptent pas dans le budget. Si la télémétrie est indisponible : `TELEMETRY_UNAVAILABLE` (refus par défaut) ou estimation explicite (`--steps`, marquée `estimated`). Jamais de zéro inventé.
- **Porte** (`evaluate` / `gate`) : `OK`/`ALERT` autorisent le lancement si le restant couvre `next_step_reserve_tokens` ; `PREPARE_STOP` et `STOP` refusent tout nouveau lancement de critique ou d'itération (code de sortie 2). `stop-report` écrit un rapport d'arrêt exploitable : mesure, seuils, pointeur du meilleur candidat, preuves hachées (CURRENT, rounds, contrat, cible, meilleur candidat), actions suivantes.
- **Interruption** : la porte garantit l'arrêt **entre les étapes** ; elle n'interrompt pas une génération en cours. `interrupt` tente une interruption seulement via un transport configuré (`--command`, modèle `{session_id}`) et refuse honnêtement sinon (`no_interrupt_transport_configured`, action manuelle : appeler `session.interrupt` via l'orchestration OpenCode).
- **Portée** : outil d'orchestration/testé sur sessions courtes (Python 3.12, Windows) ; **non branché** dans OpenCode global ni en CI ; aucune règle bloquante activée.

### 13.3 Tests locaux (22/12/2026)

- `test_quality_loop_gate.py` : 0 échec (6 cas de préfiltre, contrat, Godot check-only).
- `test_quality_loop_review.py` : 0 échec — clé hors paquet juge, anonymisation, paire nulle identique octet pour octet, acceptation (gain + tie, double gain), rejet tie/tie, biais de position A/A et B/B, paire nulle non tie, régression, deux non-gains ⇒ arrêt, plafond d'itérations, `CURRENT` conservé sur rejet, registre append-only, niveaux d'usage, codes de sortie CLI.
- `test_consommation_garde.py` : 0 échec — télémétrie mesurée (racine + sous-agents imbriqués, exclusion des sessions étrangères, cache/coût non comptés), budget normal/alerte/arrêt imminent/dépassement, réserve insuffisante, seuils configurables, télémétrie indisponible (refus par défaut) + estimation explicite, transport d'interruption, rapport d'arrêt avec conservation et hachage du meilleur candidat.
- Essais réels sur sessions OpenCode courtes et budgets artificiellement faibles : voir `Exp-Asset-01/lots-d/RESULTATS-TESTS-COUPE-CIRCUIT.md` (session normale 6 909 tokens ; session avec sous-agent 14 217 tokens dont 6 496 du sous-agent ; session interrompue par `session.interrupt` à 15 s sur 90 s demandées, 6 996 tokens enregistrés ; rapport d'arrêt `STOP` conservant le meilleur candidat).

### 13.4 Statut (à distinguer)

| Niveau | État au 22/12/2026 |
| --- | --- |
| Adopté par décision | Oui — arbitrages Scott du 22/12/2026 : (4) enrichir Quality Loop avec les mécanismes du fork, (5) ajouter un coupe-circuit de consommation |
| Implémenté | Oui — `quality_loop_review.py`, `consommation_garde.py`, exemple de budget, tests |
| Testé | Oui — tests locaux 0 échec + essais réels sessions courtes (Lot D) ; `quality_loop_gate.py` existant toujours 0 échec |
| Effectivement intégré | Partiellement — commité sur la branche expérimentale `exp/ost-tech-04-quality-loop` (poussée) ; **non fusionné dans `dev`**, non branché dans OpenCode global ni en CI, non utilisé encore sur un cycle d'asset réel |
| Reste à qualifier | Usage sur un prochain cycle réel, transport d'interruption automatique côté orchestration OpenCode, consolidation dans `dev` avec la PR #107 (revue Erwan), éventuel garde-fou CI (hors périmètre, aucune activation automatique) |
