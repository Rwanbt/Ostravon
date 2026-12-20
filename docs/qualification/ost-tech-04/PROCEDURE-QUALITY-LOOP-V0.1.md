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
