# Registre des technologies — synthèse opérationnelle V0.2

État : 2026-12-20. Ce registre est une synthèse dérivée du dossier
project-neutral `REA-Game:research/tooling/technology-ecosystem-2026/README.md`
(26 entrées, PR REA-Game #37 fusionnée) et des décisions publiées dans le dépôt
Ostravon. Il ne remplace ni REA-Game ni les décisions de conception et ne vaut
aucune autorisation d'installation, d'adoption ou de modification du runtime.
Pour une licence précise, consulter `PROVENANCE_REGISTRY.md` et la source
officielle.

## 1. Comment lire ce registre

- **EXPLOITER NATIVEMENT** : capacité déjà présente dans Godot 4.7.2 ou
  directement accessible sans nouvelle dépendance.
- **DÉJÀ UTILISÉ** : présent dans le dépôt ou l'installation locale ; le
  maintien ou l'encadrement est proposé, pas une nouvelle intégration.
- **EXPÉRIMENTATION CIBLÉE** : essai isolé, borné et réversible possible après
  validation humaine ; rien n'est installé par défaut.
- **RÉFÉRENCE TECHNIQUE** : à consulter ou à utiliser manuellement, hors chaîne
  de build et hors dépendance runtime.
- **BACKLOG LONG TERME** : à rouvrir seulement sur besoin démontré.
- **NON RECOMMANDÉ** : ne pas intégrer (licence, incompatibilité ou risque).
- **INFORMATIONS INSUFFISANTES** : ne rien conclure.

Niveau de preuve : `REA` = dossier sourcé REA-Game ; `OST-DOC`/`OST-CODE` =
document ou code Ostravon lu ; aucune ligne n'est un benchmark.

## 2. Automatisation et production 3D

| Technologie | Statut | Version / licence (REA) | Usage Ostravon | Source |
| --- | --- | --- | --- | --- |
| Blender headless + scripts Python | **DÉJÀ UTILISÉ / socle** | Blender 5.3, GPL (outil séparé) | Source de vérité reproductible : génération, nettoyage, LOD, collisions, rendu de contrôle, export GLB, validation | `REA-Game:research/tooling/technology-ecosystem-2026/analysis/01-automation-and-3d-production.md` |
| MCP for Blender (communautaire, ex-`blender-mcp`) | **EXPÉRIMENTATION CIBLÉE** (plus tard, optionnel) | 2.6.7 ; GPL-3.0-or-later depuis 2.4.0 | Inspection interactive et prototypage seulement ; jamais la source de build. Socket localhost sans auth, exécution Python, safe mode non sandbox, télémétrie à couper | idem |
| Blender Lab MCP (officiel) | **RÉFÉRENCE TECHNIQUE** | v1.0.3 ; GPL-3.0 | Alternative plus sobre, outils locaux sans marketplace ; mêmes précautions de socket | idem |
| Blender Skills (EL4CTEO / arjun988) | **RÉFÉRENCE TECHNIQUE** | EL4CTEO 2.1.1 (28 skills + 45 outils headless) ; arjun988 1.3.0 (95 skills) ; MIT | Ne rien importer en masse. EL4CTEO est le plus proche d'un flux headless Blender 5.3/OpenCode ; sélectionner quelques procédures après un besoin réel | idem |
| ComfyUI | **DÉJÀ UTILISÉ** | local 0.48.2 + backport D3D ; upstream 0.49.0 ; GPL-3.0 | Service local externe pour concepts, détourage, TRELLIS.2, post-traitement ; ne pas lier son code au jeu | idem |
| TRELLIS.2 | **DÉJÀ UTILISÉ** (périmètre borné) | code et poids MIT ; encodeur DINOv3 sous licence Meta séparée | Props, rochers, débris, textures grossières ; pas de pièces structurelles ni de héros sans retopologie. Revue DINOv3 requise avant usage commercial | idem |
| Pixal3D | **INFORMATIONS INSUFFISANTES** | Conflit non tranché : LICENSE Hugging Face actuelle lue MIT ; ancienne version académique/non commerciale avec exclusion UE ; gate UE toujours annoncé ; issues ouvertes | Expérimental au mieux ; hors chaîne commerciale en attendant une clarification écrite. Ne pas supprimer ni condamner automatiquement les assets existants | idem |
| Hunyuan3D 2.1 | **NON RECOMMANDÉ** | licence communautaire excluant UE/UK/Corée du Sud | À exclure de toute chaîne France/UE ; aucune variante de poids dérivée sans clarification | idem |
| UniRig / SkinTokens | **BACKLOG LONG TERME** / **INFORMATIONS INSUFFISANTES** | UniRig MIT, >8 Go VRAM, installation CUDA lourde ; SkinTokens non audité | Pas de remplacement du squelette canonique. Essai isolé seulement sur un besoin créature/objet démontré | idem |
| DreamLoop | **RÉFÉRENCE TECHNIQUE** | `achimala/dream-loop`, skill MIT ; identité ambiguë | Méthode « cible visuelle + critique » à connaître, sans intégration ni dépendance | idem |
| ActionForge | **RÉFÉRENCE TECHNIQUE** | propriétaire ; bibliothèque/rig CC0 | Édition manuelle dans le navigateur uniquement ; aucune API/CLI/self-host ; pas de dépendance de pipeline | idem |
| Mesh2Motion (alternative) | **RÉFÉRENCE TECHNIQUE** | code MIT, rigs/animations CC0 | Alternative auto-rig/animations self-hostable, GLB/GLTF ; non testée ici | idem |

## 3. Matériaux et effets visuels

| Technologie | Statut | Version / licence (REA) | Usage Ostravon | Source |
| --- | --- | --- | --- | --- |
| Material Maker | **EXPÉRIMENTATION CIBLÉE** | 1.8 (2026-10-25), MIT ; site officiel et code GitHub vérifiés le 22/12/2026 | Graphes nodaux procéduraux (200+ nœuds), export PBR Godot/Unity/Unreal ; un matériau forestier pilote (humide/boue), `.ptex` conservé et export CLI/GUI comparé au pipeline actuel ; complément de Blender (géométrie/UV/export) et ComfyUI (concepts/génération), pas un remplacement ; pas d'installation ni d'adoption générale | `REA-Game:research/tooling/technology-ecosystem-2026/analysis/02-materials-vfx-and-engines.md` ; https://www.materialmaker.org/ |
| Effekseer + EffekseerForGodot4 | **RÉFÉRENCE TECHNIQUE** | Effekseer 1.80.8 ; plugin Godot 1.80.5.1 ; MIT | GPUParticles3D/CPUParticles3D natifs d'abord ; plugin seulement si un manque VFX est mesuré | idem |
| Wicked Engine | **RÉFÉRENCE TECHNIQUE** | v0.72.156, MIT | Référence de méthodes de rendu uniquement ; aucune migration ni reprise de code | idem |

## 4. Terrain, environnement et eau

| Technologie | Statut | Version / licence (REA) | Usage Ostravon | Source |
| --- | --- | --- | --- | --- |
| Terrain3D | **DÉJÀ UTILISÉ** | 1.1.0 intégré ; compatible 4.7.2/4.8 ; MIT | Socle terrain à conserver ; pas de remplacement | `REA-Game:research/tooling/technology-ecosystem-2026/analysis/03-terrain-water-environment.md` |
| FastNoiseLite | **EXPLOITER NATIVEMENT** | embarqué 1.1.0 dans Godot 4.7.2 ; MIT | Masques de densité forestière, humidité, sol, biomes, ressources, microrelief ; le MNT réel reste la fondation du relief | idem |
| Voxel Tools | **BACKLOG LONG TERME** | v1.7 ; édition module = Godot custom, GDExtension récente ; MIT | Mines, grottes, tunnels, terraformage plus tard ; ne remplace pas Terrain3D ; pas de build custom sans décision | idem |
| Waterways | **EXPÉRIMENTATION CIBLÉE** (basse priorité) | v0.2.1 (2021) ; branches Godot 4.2/4.5 ; MIT | Rivières/flowmaps visuels seulement après coordination avec la recherche eau/forêt en cours et test isolé sur 4.7.2 | idem |
| GodotOceanWaves | **BACKLOG LONG TERME** | cible Godot 4.3 ; rendu signalé cassé en 4.4 ; MIT | Océan lointain seulement, aucune validation 4.7.2/4.8 | idem |
| Eau native Godot (shader + volume) | **EXPLOITER NATIVEMENT** | moteur | Baseline mares/lacs/ruisseaux ; séparer rendu, simulation et gameplay | idem |

## 5. Physique, navigation, animation et optimisation

| Technologie | Statut | Version / licence (REA) | Usage Ostravon | Source |
| --- | --- | --- | --- | --- |
| Jolt Physics | **EXPLOITER NATIVEMENT** | embarqué 5.5.0 en 4.7.2 ; 5.6.0 en 4.8 ; MIT | Physique 3D du projet. Véhicules = `VehicleBody3D` Godot (raycast), pas Jolt VehicleConstraint ; pas de déterminisme garanti ; impulsions de contact estimées | `REA-Game:research/tooling/technology-ecosystem-2026/analysis/04-physics-navigation-animation-optimization.md` |
| Recast Navigation | **EXPLOITER NATIVEMENT** | Recast 1.6.0 embarqué (bake seulement) ; Zlib | PNJ/faune plus tard : régions découpées, rebake local asynchrone, layers/links. Pas de Detour ni de godotdetour | idem |
| meshoptimizer | **EXPLOITER NATIVEMENT** | embarqué 1.1.1 en 4.7.2 ; 1.3 en 4.8 ; MIT | LOD d'import attribute-aware (`ImporterMesh.generate_lods`) et cache/sommets (`SurfaceTool`) ; ne règle pas imposteurs, transparence, draw calls ni sélection LOD | idem |
| ozz-animation | **RÉFÉRENCE TECHNIQUE** | 0.17.0, MIT ; pas de binding Godot | Seulement après mesure d'un goulot CPU d'animation ; Godot AnimationTree reste la base | idem |
| RGB MoCap | **DÉJÀ UTILISÉ** (essai encadré) | app 1.0.1 + GEM-X ; code MIT, poids tiers séparés | Capture de clips isolés ; pas de dépendance canonique avant boucle/contact/jambes figées validés. Poids et droits de redistribution à vérifier | idem |
| MoGe-2 | **À VÉRIFIER** (poids non commerciaux) | poids amont `microsoft/moge-2-vitl-normal` CC-BY-NC-SA-4.0 ; code MIT sauf DINOv2 Apache-2.0 | Poids hors chaîne commerciale ; les sorties existantes ne sont pas automatiquement condamnées et exigent une revue de provenance | `REA-Game:research/tooling/technology-ecosystem-2026/analysis/06-licenses-security-and-protocols.md` |

## 6. Audit natif Godot 4.7.2 — rappel

- **Jolt 5.5.0**, **Recast 1.6.0** (sans Detour), **meshoptimizer 1.1.1**,
  **FastNoiseLite 1.1.0** sont dans le moteur ; **Terrain3D 1.1.0** est une
  GDExtension déjà intégrée.
- Godot 4.8 : **Jolt 5.6.0**, **meshoptimizer 1.3**, Recast 1.6.0 et
  FastNoiseLite 1.1.0 inchangés.
- Détail des API, limites et éléments non exposés :
  `REA-Game:research/tooling/technology-ecosystem-2026/analysis/05-native-godot-4-7-2-audit.md`.

## 7. Ce que ce registre ne dit pas

- Aucune note n'est un résultat de benchmark ; les seules mesures locales
  citées par REA-Game sont des observations de rapports antérieurs.
- Aucune installation, aucun téléchargement de poids, aucune modification de
  ComfyUI, de l'environnement Python, du runtime ou des branches n'est autorisé
  par ce registre.
- Une licence n'est jamais déduite du seul caractère public d'un dépôt, ni
  transformée en interdiction automatique d'un asset généré.
