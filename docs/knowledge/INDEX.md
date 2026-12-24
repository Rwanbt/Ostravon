# Knowledge Bridge Ostravon — index d'entrée

> **Rôle.** Ce dossier est la porte d'entrée documentaire pour les agents qui
> interviennent sur Ostravon. Il **indexe, synthétise et contextualise** les
> connaissances techniques déjà produites ; il ne remplace pas les sources.
>
> - `REA-Game` reste la **source de vérité technique** (recherches par jeu,
>   preuves, limites). Chemins notés `REA-Game:<chemin>` dans les fiches.
> - Le dépôt Ostravon reste la **source de vérité du code et des contrats
>   publiés**. Le Vault Ostravon reste privé : ses décisions, veilles et travaux
>   internes ne sont pas recopiés ici (voir `SOURCE_REGISTRY.md`).
> - Le présent dossier ne donne **aucune autorisation de modifier**
>   l'architecture, le gameplay, les assets ou les animations. Une REA est une
>   connaissance, pas un mandat.

## Démarrage rapide (3 étapes)

1. Identifier le **domaine** de la mission dans le tableau de routage ci-dessous.
2. Lire **uniquement** la ou les fiches du domaine et le workflow associé.
3. Si nécessaire, ouvrir les sources originales citées (`REA-Game:…`, code
   Ostravon, contrat ou ADR) puis examiner l'implémentation actuelle.

Ne pas charger tout `docs/knowledge/`, encore moins tout `REA-Game` : le corpus
technique dépasse 7,9 M de tokens estimés (~31,9 Mo de texte/données). Pour une
mission relevant d'une factory, d'un outil ou d'une licence, ouvrir directement
la ligne utile de [`ROUTING_MATRIX.md`](ROUTING_MATRIX.md) (Knowledge Bridge
V0.2) avant de charger le reste.

## Routage par mission

| Mission | Fiches à charger | Workflow | Documents Ostravon à vérifier |
| --- | --- | --- | --- |
| Construction, placement, snapping, toiture, appuis, démontage, construction modulaire | `domains/construction.md` | `workflows/construction-development.md` | Contrats construction, lab courant, branches `exp/construction-*` si présentes |
| Squelette, rig, personnage, retarget, IK, prise à deux mains, équipement FPS/TPV | `domains/character-rigging.md` | `workflows/character-development.md` | Docs `CHARACTER_*`, `HumanEquipmentSockets`, `human_adaptive_rig.gd`, `human_limb_ik.gd`, `human_retarget.gd` |
| Animation, piochage/hache, AnimationTree, masques, couches, locomotion du haut du corps | `domains/animation.md` + `domains/locomotion.md` + `domains/character-rigging.md` | `workflows/animation-development.md` | `labs/animation_lab`, travaux `feat/animation-mining-v01` et `exp/human-rig-factory-v02` localement |
| Déplacement, sprint, glissade, saut, accroupissement, pentes, escaliers, réplication | `domains/locomotion.md` + `domains/animation.md` + `domains/camera.md` (et `domains/networking.md` si réseau) | `workflows/movement-development.md` | `player/fps_controller.gd`, `network/arena_movement_prediction.gd`, `docs/MOBILITY_REFINEMENT.md` |
| Caméra, head bob, sway, recul, ADS, impacts, gun feel | `domains/camera.md` + `domains/gunplay.md` | `workflows/movement-development.md` | `player/fps_camera_effects.gd`, `systems/gunplay/*`, configs d'arme |
| Récolte, arbre, entaille, abattage, minage, dépôt, transformation physique | `domains/harvesting.md` + `domains/animation.md` + `domains/character-rigging.md` (+ `inventory.md`, `construction.md`) | `workflows/animation-development.md` ou `construction-development.md` | `systems/harvesting/*`, `docs/TREE_CONTRACT.md`, `docs/HARVESTABLE_TREES.md`, `systems/crafting/*` |
| Forêt, densité, terrain, végétation, instanciation, LOD, budget CPU/GPU | `domains/environment.md` + `domains/performance.md` | `workflows/asset-development.md` | `labs/world_lab_v02/*`, `docs/HARVESTABLE_TREES.md`, `assets/environment/forestry/*` |
| Inventaire, craft, commerce, boucle de jeu | `domains/inventory.md` (+ domaine métier concerné) | `workflows/construction-development.md` ou `asset-development.md` | `systems/inventory/*`, `systems/crafting/*`, `systems/merchant/*`, `docs/PRIMITIVE_SURVIVAL.md` |
| Réseau, autorité, prédiction, persistance | `domains/networking.md` + domaine métier | workflow du domaine | `network/*`, contrats/DEC/ADR, serveur headless |
| Nouvel objet constructible / nouvelle pièce | `domains/construction.md` + `domains/inventory.md` | `workflows/construction-development.md` | Profils JSON de construction, catalogue d'objets, Asset Factory, tests de recette |
| Asset, import, provenance, licences, pipeline | `workflows/asset-development.md` + domaine cible | `workflows/asset-development.md` | `assets/**/CREDITS.md`, contrats d'assets, `docs/PRIMITIVE_ASSET_CONTRACTS.md` |
| Sujet non couvert ou doute | `GAPS.md` + `CAPABILITY_MATRIX.md` | — | Déclarer l'incertitude, ne pas inventer |

### Routage étendu V0.2 (factories, outils, licences)

| Mission | Point d'entrée V0.2 | Compléments ciblés |
| --- | --- | --- |
| World Factory, forêt crédible, arbre récoltable, sous-bois, continuité du paysage | `ROUTING_MATRIX.md` lignes World Factory / Forestry Factory | `domains/environment.md`, `domains/performance.md`, `domains/harvesting.md`, `TECHNOLOGY_REGISTRY.md` |
| Asset Factory, objet, rocher, débris, équipement, icône | `ROUTING_MATRIX.md` ligne Asset Factory | `workflows/asset-development.md`, `TOOL_SELECTION.md`, `PROVENANCE_REGISTRY.md` |
| Construction Factory, pièce modulaire, toiture, appuis | `ROUTING_MATRIX.md` ligne Construction Factory | `domains/construction.md`, `domains/inventory.md`, `workflows/construction-development.md` |
| Animation Factory, Human Rig, Action Forge, correction de clip | `ROUTING_MATRIX.md` lignes Animation Factory / Human Rig / Action Forge | `domains/animation.md`, `domains/character-rigging.md`, `domains/locomotion.md`, `workflows/animation-development.md`, `OPENCODE_SKILLS.md` |
| Matériaux, PBR, sol forestier, variantes procédurales | `ROUTING_MATRIX.md` ligne Matériaux | `workflows/asset-development.md`, `TOOL_SELECTION.md` §4.3, `PROVENANCE_REGISTRY.md` |
| Eau, rivière, lac, zone humide, hydrographie | `ROUTING_MATRIX.md` ligne Eau | `domains/environment.md`, `TOOL_SELECTION.md` §4.5, `TECHNOLOGY_REGISTRY.md` |
| Physique, navigation, effets visuels, optimisation | `ROUTING_MATRIX.md` lignes Physique / Navigation / Effets visuels / Optimisation | `domains/performance.md`, `domains/networking.md`, `TOOL_SELECTION.md` §4.5 |
| Production industrielle, machine, chaîne de production | `ROUTING_MATRIX.md` ligne Production industrielle | `domains/construction.md`, `domains/inventory.md`, `workflows/construction-development.md` |
| Production audio, voix, TTS, pings, sound design | `ROUTING_MATRIX.md` lignes Production audio / Asset Factory | `domains/audio.md`, `TOOL_SELECTION.md` §4.6, `PROVENANCE_REGISTRY.md` |
| Assurance qualité, boucle visuelle, préfiltre, provenance V3, porte de publication | `ROUTING_MATRIX.md` ligne Assurance qualité / boucle visuelle | `QUALIFICATION_2026-12-21.md`, `workflows/asset-development.md` §7, `tools/provenance/` |

## Carte du dossier

| Document | Usage |
| --- | --- |
| [`SOURCE_REGISTRY.md`](SOURCE_REGISTRY.md) | Versions, branches, commits et périmètre exact des sources auditées |
| [`ROUTING_MATRIX.md`](ROUTING_MATRIX.md) | **V0.2** — matrice de routage par factory/domaine et missions d'exemple |
| [`TECHNOLOGY_REGISTRY.md`](TECHNOLOGY_REGISTRY.md) | **V0.2** — registre des technologies, bibliothèques natives, outils et statuts |
| [`TOOL_SELECTION.md`](TOOL_SELECTION.md) | **V0.2** — entonnoir de sélection, porte licence/sécurité, workflows et contrats de sortie |
| [`PROVENANCE_REGISTRY.md`](PROVENANCE_REGISTRY.md) + [`provenance-registry.json`](provenance-registry.json) | **V0.2** — registre initial de provenance et licences (outils, poids, assets) |
| [`OPENCODE_SKILLS.md`](OPENCODE_SKILLS.md) | **V0.2** — inventaire des compétences OpenCode et décisions de création |
| [`VALIDATION_V02.md`](VALIDATION_V02.md) | **V0.2** — cinq exercices documentaires, documents retrouvés et volumes de contexte |
| [`REPORT_V02.md`](REPORT_V02.md) | **V0.2** — rapport de modification, validation, limites et suite |
| [`INVENTORY.md`](INVENTORY.md) | Inventaire des connaissances disponibles (dossiers binaires, références distantes, domaines) |
| [`CAPABILITY_MATRIX.md`](CAPABILITY_MATRIX.md) | Matrice jeux × domaines × niveau de preuve, meilleures sources, résultats négatifs |
| [`APPLICATION_MAP.md`](APPLICATION_MAP.md) | Confrontation avec Ostravon : déjà implémenté, applicable, expérimental, incompatible, long terme |
| [`BACKLOG.md`](BACKLOG.md) | Backlog d'exploitation hiérarchisé (candidats, non obligatoires) |
| [`OPENCODE_INTEGRATION.md`](OPENCODE_INTEGRATION.md) | Intégration native OpenCode (AGENTS.md, skill, commande) et limites |
| [`VALIDATION.md`](VALIDATION.md) | Scénarios de validation simulés et volumes de contexte chargés |
| [`GAPS.md`](GAPS.md) | Connaissances manquantes et recherches sans information exploitable |
| [`OPERATIONAL_VALIDATION_V01.md`](OPERATIONAL_VALIDATION_V01.md) | Validation opérationnelle V0.1 : scénarios Construction Factory, Animation Factory, Boucle économique |
| [`MAINTENANCE.md`](MAINTENANCE.md) | Procédure légère de mise à jour et détection des références obsolètes (`tools/check_knowledge_bridge.py`) |
| [`REPORT.md`](REPORT.md) | Rapport des modifications, décisions, conflits de politique et suite |
| `domains/` | Fiches techniques concises par domaine |
| `workflows/` | Procédures de développement par type de mission |

## Fiches domaine

- [`domains/construction.md`](domains/construction.md)
- [`domains/character-rigging.md`](domains/character-rigging.md)
- [`domains/animation.md`](domains/animation.md)
- [`domains/locomotion.md`](domains/locomotion.md)
- [`domains/camera.md`](domains/camera.md)
- [`domains/gunplay.md`](domains/gunplay.md)
- [`domains/harvesting.md`](domains/harvesting.md)
- [`domains/environment.md`](domains/environment.md)
- [`domains/performance.md`](domains/performance.md)
- [`domains/inventory.md`](domains/inventory.md)
- [`domains/networking.md`](domains/networking.md)

## Workflows

- [`workflows/construction-development.md`](workflows/construction-development.md)
- [`workflows/character-development.md`](workflows/character-development.md)
- [`workflows/animation-development.md`](workflows/animation-development.md)
- [`workflows/movement-development.md`](workflows/movement-development.md)
- [`workflows/asset-development.md`](workflows/asset-development.md)

## Ressources de principes P0 (sélection Scott 2026-12-22)

Onze ressources de principes/références sont routées dans `ROUTING_MATRIX.md` §5
et rattachées aux domaines et workflows existants (environnement, assets,
interface, navigation, réseau, maintenance). Ce ne sont pas des outils logiciels
à ajouter aux registres ; Material Maker reste le seul logiciel de cette
sélection déjà suivi en expérimentation ciblée. Voir aussi les acquis REA
récents dans les fiches concernées et `GAPS.md` pour ce qui reste non résolu.

## Conventions de preuve utilisées dans les fiches

| Étiquette | Signification |
| --- | --- |
| `REA-CONFIRMED` | Fait de code statique affirmé `CONFIRMED` dans un dossier REA-Game (jeu non lancé). |
| `REA-VERIFIED_LOCAL` | Déclaration de métadonnées ou de sauvegarde observée localement (`VERIFIED_LOCAL`), pas un comportement runtime. |
| `REA-DECLARED` | Signature/type déclaré dans les métadonnées ou le registre de preuves. |
| `REA-INFERRED` | Interprétation explicite produite par la REA à partir des faits, à confirmer. |
| `REA-PUBLIC` | Documentation publique ou déclaration de développeur, pas une architecture observée. |
| `REA-UNKNOWN` | Non établi, bloqué ou hors couverture. |
| `OST-DOC` | Résultat ou contrat documenté dans le dépôt Ostravon (non re-testé par la présente mission). |
| `OST-CODE` | Code Ostravon lu pendant cette mission ; comportement non exécuté ici. |
| `BRIDGE-PROPOSAL` | Proposition de la présente synthèse, non implémentée. |

**Règle d'or.** Aucune observation runtime de gameplay n'existe dans REA-Game :
tous les jeux sont restés non lancés (U33 = `U` partout). Ne jamais transformer
`REA-DECLARED` ou `REA-PUBLIC` en « architecture observée », ni une valeur de
référence en valeur à copier.

## Procédure permanente pour agents

1. Identifier le domaine ou la factory de la mission.
2. Consulter cet index, puis `ROUTING_MATRIX.md` si la mission touche une
   factory, un outil, un matériau, une licence ou une animation.
3. Charger uniquement les fiches, workflow et registres pertinents.
4. Vérifier les sources originales lorsque la décision en dépend.
5. Examiner l'implémentation actuelle d'Ostravon (code, contrats, tests).
6. Identifier les contraintes et décisions existantes (ne pas les réécrire).
7. Proposer ou réaliser l'intervention demandée, sans élargir le périmètre.
8. Tester les résultats avec les suites/recettes existantes.
9. Documenter les nouvelles connaissances validées et mettre à jour la fiche
   concernée si un fait établi change.
10. Pour toute mission à forte composante visuelle (assets, animations,
    environnements, interfaces, construction, véhicules), appliquer la règle
    « référence cible → baseline → critères observables → preuves du résultat »
    de `workflows/asset-development.md` §7, avec le contrat Quality Loop pour
    les critères écrits avant intervention.

Une REA ne constitue jamais à elle seule une autorisation de modifier
l'architecture d'Ostravon. Ne jamais présenter une hypothèse comme un fait. Ne
jamais copier directement du code ou des assets propriétaires issus des jeux
étudiés.
