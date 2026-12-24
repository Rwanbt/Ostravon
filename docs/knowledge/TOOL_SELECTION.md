# Sélection des outils et workflows reproductibles — V0.2

État : 2026-12-20. Procédure dérivée de
`REA-Game:research/tooling/technology-ecosystem-2026/README.md`. Elle complète
`ROUTING_MATRIX.md`, les workflows `workflows/asset-development.md`,
`workflows/animation-development.md` et `workflows/construction-development.md`
sans les remplacer. Aucune installation automatique, aucune modification du
runtime.

## 1. Règle d'entrée : pas d'outil sans manque nommé

Avant de proposer un outil, répondre par écrit :

1. **Quel problème concret ?** Décrire le symptôme observé ou la recette humaine
   qui échoue.
2. **Qu'est-ce qui existe déjà ?** Vérifier dans l'ordre : Godot natif → Blender
   headless/scripts du dépôt → outil déjà installé (Asset Factory, ComfyUI,
   RGB MoCap, Terrain3D) → référence REA-Game → nouvel outil.
3. **Quel est le coût complet ?** Installation, dépendances, VRAM/RAM/disque,
   temps de génération **et** temps de nettoyage/intégration/validation,
   maintenance, licences des poids/assets, sécurité.
4. **Quel est le critère d'arrêt ?** Résultat mesurable + revue humaine ; si le
   critère n'est pas atteint, on retire l'essai sans l'étendre.

Un besoin hors du jalon courant reste un candidat de backlog, pas un chantier
parallèle.

## 2. Entonnoir de sélection

```text
Besoin nommé
  ├─ Godot natif suffit ? (Jolt, Recast/NavigationServer3D, meshoptimizer via
  │  ImporterMesh.generate_lods, FastNoiseLite, GPUParticles3D, AnimationTree)
  │     → oui : utiliser nativement, mesurer, documenter
  ├─ Blender headless + script versionné suffit ?
  │     → oui : ajouter le script au pipeline existant, manifeste + validation
  ├─ Outil déjà installé (Asset Factory, ComfyUI/TRELLIS.2, Terrain3D, RGB MoCap)
  │  couvre le besoin dans son périmètre et sa licence ?
  │     → oui : réutiliser, sans nouvelle installation
  ├─ Référence technique / workflow manuel suffit (Material Maker, ActionForge,
  │  Effekseer, Wicked Engine, ozz) ?
  │     → oui : documenter comme référence, ne pas intégrer
  └─ Sinon : essai isolé (voir §4) avec porte de licence et porte humaine
```

## 3. Porte de licence, de provenance et de sécurité (bloquante)

Avant tout essai ou import, consulter `PROVENANCE_REGISTRY.md` et :

- **Territoire** : refuser tout composant excluant la France/l'UE (ex.
  Hunyuan3D 2.1 et poids dérivés). Aucun contournement.
- **Usage commercial** : refuser les poids non commerciaux ou de recherche
  (UltraTex / FLUX.2 Klein 9B, Qwen-Image 2.x, MoGe-2 amont) dans une chaîne de
  production commerciale. Les poids Pixal3D ont des signaux contradictoires :
  les traiter comme **à vérifier / expérimental** jusqu'à clarification écrite.
- **Encodeurs séparés** : un code MIT n'efface pas la licence de son encodeur
  (ex. DINOv3 dans TRELLIS.2/Direct3D-V3/Pixal3D : clause armement/ITAR à faire
  trancher par un humain avant usage commercial).
- **Code vs sortie** : GPL (ComfyUI, MCP, Blender) reste utilisable comme outil
  local séparé ; ne pas lier ni redistribuer son code dans le jeu sans conformité.
- **Sorties générées** : une dépendance restreinte ne rend pas automatiquement
  chaque sortie illégale, et une licence de code permissive ne blanchit pas les
  poids. Enregistrer les outils/poids/dates réellement utilisés ; ne supprimer
  aucun asset existant ; revue humaine au cas par cas.
- **Poids** : jamais dans Git ; enregistrer source, version, SHA-256, licence,
  taille et conditions de redistribution.
- **Assets** : chaque texture/modèle/sample importé a auteur, URL, licence,
  version, hash ; ne pas supposer qu'un dépôt MIT couvre ses assets de démo.
- **Sécurité MCP/skills** : socket localhost uniquement, pas d'exposition
  réseau, télémétrie coupée, mode sûr activé, scripts revus avant exécution,
  aucune génération payante ou téléchargement automatique sans accord.
- **Secrets** : jamais dans un fichier suivi, une capture ou un prompt.

## 4. Workflows proposés (rattachés aux factories existantes)

### 4.1 Production d'un asset Blender (Asset Factory / Construction / Forestry)

1. **Entrée** : besoin nommé, référence visuelle, contrat de dimensions/pivot/
   collisions/ancres, budget triangles/textures, licence de la référence.
2. **Source de vérité** : script Python versionné (ou profil procédural) +
   manifeste JSON ; le `.blend` de travail reste isolé.
3. **Exécution** : Blender 5.3 headless (`--background --python`) ; rendu de
   contrôle, export GLB.
4. **Nettoyage** : échelle/orientation/pivot, UV, matériaux PBR, collisions
   séparées, aucune donnée de gameplay dans le maillage visuel.
5. **Validation automatique** : zéro triangle dégénéré, dimensions/pivot/ancres
   conformes, collisions présentes, GLB relu par le script Godot existant.
6. **Revue humaine** : captures de contrôle, cohérence visuelle, jouabilité ;
   s'arrêter après proposition, sans auto-approbation.
7. **Sortie** : GLB + source reproductible + manifeste + `validation.json` +
   empreintes + provenance/licence + capture.
8. **MCP/skills** : tolérés seulement pour inspecter/aider en session ; toute
   modification utile est rejouée par le script headless avant acceptation.

### 4.2 Génération image → 3D (chaîne IA existante, Asset Factory)

- Réutiliser l'Asset Factory/ComfyUI ; ne pas créer de seconde installation ni
  modifier l'environnement Python principal.
- **Porte licence d'abord** : pas de graphe avec poids exclus ou encodeur non
  tranché pour un asset destiné à la commercialisation.
- **Coût complet** : temps de génération + VRAM/RAM + nettoyage + retopologie +
  UV + collisions + licences + taux de rejet. Un temps de génération court ne
  suffit pas à conclure.
- **Périmètre** : TRELLIS.2 convient aux props/rochers/débris ; ne pas l'utiliser
  pour les pièces structurelles, véhicules ou héros sans retopologie humaine.
- **Traçabilité** : archiver prompt, graine, image de référence, graphe/workflow,
  version ComfyUI, commit/nœuds, hash et licence des poids, sortie brute et
  nettoyée.

### 4.3 Matériau procédural (essai Material Maker, pipeline matériaux existant)

Source officielle : https://www.materialmaker.org/ (consultée le 22/12/2026 :
graphes nodaux, 200+ nœuds, export PBR Godot/Unity/Unreal, bibliothèque
communautaire). Complémentarité : Material Maker produit des matériaux
procéduraux ; Blender reste l'outil de géométrie/UV/export headless et ComfyUI
la chaîne de concepts/génération d'images ou de 3D. Ne pas installer ni adopter
généralement : statut **EXPÉRIMENTATION CIBLÉE** (KB-16), licence MIT 1.8 à
vérifier avant usage. Pour des valeurs PBR de référence (réflectance,
métaux/diélectriques), consulter https://physicallybased.info/ comme point de
départ/validation, jamais comme direction artistique.

1. Nommer le matériau manquant (ex. sol forestier humide/sec) et le comparer
   au matériau/aux cartes CC0 actuels et aux travaux matériaux existants.
2. Créer un graphe `.ptex` paramétrable, l'exporter GUI **et** CLI
   (`--export-material --target Godot -o <dir> <fichier>`).
3. Vérifier convention normale (OpenGL Y+), canaux PBR, répétition, densité de
   texel, mémoire/VRAM après import, rendu dans la scène réelle.
4. Conserver `.ptex`, commande d'export, hash et provenance des images externes.
5. Rejeter si aucun gain visuel ou de production n'est démontré.

### 4.4 Capture et animation (Animation Factory / Human Rig / RGB MoCap)

1. **Ne pas remplacer le rig existant** ; toute sortie doit être mappée vers le
   contrat de squelette humanoïde de référence.
2. Capturer un clip court, personne unique, cadre fixe, 30 fps ; conserver la
   vidéo source et la capture brute hors Git.
3. Retargeter, corriger orientation/échelle/contact au sol, boucler si cycle,
   puis tester dans Godot (locomotion + action, FPV/TPV, outil tenu).
4. Vérifier : pieds au sol, pas de déformation, jambes libres pendant l'action
   si le gameplay le permet, transitions et retour au repos.
5. Statut actuel : le clip de minage RGB MoCap reste un **essai** ; diagnostiquer
   les jambes figées en déplacement avant toute nouvelle série.
6. Toute redistribution d'outil/poids doit être revue composant par composant
   (code MIT ≠ poids GEM-X/NVIDIA ≠ détecteur HumanArt ≠ runtimes optionnels non
   commerciaux).

### 4.5 Environnement, LOD et eau (World Factory / Forestry Factory)

- **Terrain** : conserver Terrain3D 1.1.0 et les données MNT réelles ; utiliser
  FastNoiseLite pour les masques (densité, humidité, sol, biomes, microrelief).
- **LOD** : mesurer d'abord (scènes/caméras fixes, JSON de mesures). Préférer les
  LOD d'import `ImporterMesh.generate_lods` en séparant les surfaces (tronc,
  branches, cartes de feuillage, collisions hors LOD). Ne pas attendre de la
  simplification qu'elle corrige transparence, imposteurs, draw calls ou
  sélection LOD.
- **Eau** : commencer par un shader/volume natif ; coordonner toute étude
  Waterways avec la recherche eau/forêt en cours ; ne pas lancer deux prototypes
  eau en parallèle.
- **Voxel** : backlog long terme ; aucun build Godot custom ni GDExtension voxel
  sans besoin confirmé.

### 4.6 Outils et contrôles qualifiés (adoptés le 21/12/2026)

- **godot-cli 0.32.0 (MIT, pin `dd800c6e`)** — **adopté pour les vérifications ciblées** (CLI uniquement, aucun MCP, installation isolée réversible dans l'outillage local hors dépôt, non imposé à toutes les missions).
  - Autorisé : `project run --frames --key --read/--expect` (vérifications ciblées en jeu, assertions d'interfaces, non-régression : médiane −34 % de tokens vs test GDScript temporaire), `scene validate` / `project validate`, lecture structurée lorsque pertinente.
  - Édition ponctuelle : **conserver l'édition textuelle** (godot-cli plus coûteux en tokens, aucun gain démontré). Toujours `--no-prepare-save` et relecture du diff (sinon ajout de `unique_id` sur tous les nœuds : 33 lignes modifiées au lieu d'une).
  - Limites : outil jeune, Windows hors matrice round-trip amont, MCP non testé, pas d'intégration CI sans revue spécifique.
- **Blender QA — Blender Agent Skills 2.1.1 (MIT, pin `164b01d0`)** — **adopté** comme contrôles ciblés non bloquants intégrés à l'Asset Factory : `qa_check` + `check_export` vendorisés (`pipeline/vendor/blender_agent_skills/`, licence et notice conservées), adaptateur `pipeline/blender_qa.py`, commande `factory.py qa <production> --output <json>` (lecture seule), rapport `qa/blender_qa.json` pour tout nouvel asset (`--no-qa` pour l'omettre). Aucun asset réparé ou modifié ; les 26 autres skills ne sont pas importés.
  - Limites observées : coques ouvertes non rejetées automatiquement (lire `boundary_edges`/`islands`), faux positifs sur maillages FPS/couches superposés, UV multiples et pièces sans UV, contrôles d'animation par frames non qualifiés, géométrie ouverte parfois intentionnelle.
- **Quality Loop 0.2** — garde-fous déterministes ajoutés à l'implémentation existante (`tools/blender_qualification/ost_tech_04/quality_loop_gate.py` + contrat) : critères avant intervention, preuve initiale, préfiltre zéro token, avant/après, non-régression, candidats identiques, budget, arrêt après 2 échecs, Godot `--check-only` sans modification de script pendant les tests, critique IA facultative et bornée, validation humaine distincte. Différence visuelle ≠ amélioration.
- **Veille (aucune installation, aucune nouvelle expérimentation)** : NVIDIA Audio2Face-3D, Parakeet, NobodyWho, Audio Studio MCP, Blender Game Skills, Aura Autopilot, Godogen, Dream Loop, HumainRig. Voir `REA-Game:research/tooling/industry-ai-production/` et `REA-Game:research/tooling/ai-production-tools-2026/`.

## 5. Contrats de sortie et critères de qualité

Tout livrable d'essai doit fournir :

| Élément | Contenu minimal |
| --- | --- |
| Objectif | problème nommé et critère d'arrêt |
| Entrées | hash des références, version outil, licence des entrées |
| Commande/workflow | script versionné ou graphe exporté + version backend |
| Mesures | temps, VRAM/RAM, triangles, défauts, taille, import Godot |
| Qualité | capture avant/après, défauts visuels listés sans les masquer |
| Nettoyage | temps et opérations humaines nécessaires |
| Licences | code, poids, assets, sortie, obligations |
| Décision | poursuivre / arrêter / revenir à la solution native |
| Preuve | `REA-PUBLIC`, `REA-CONFIRMED`, `OST-CODE`, `OST-DOC`, `TESTÉ-LOCAL` distincts |

**Règle d'or** : ne jamais transformer une fiche documentaire en résultat de
benchmark ; ne jamais annoncer un gain sans mesure reproductible et revue
humaine.

## 6. Quand arrêter

- Le besoin disparaît ou change de priorité (First Playable d'abord).
- La licence bloque sans réponse humaine.
- L'installation exige de modifier l'environnement principal, le runtime ou
  d'interrompre un chantier actif.
- Le coût de nettoyage dépasse le gain mesuré.
- L'outil créerait une nouvelle factory/labo concurrent au lieu de réutiliser
  l'existant.
