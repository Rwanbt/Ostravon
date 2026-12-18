# Validation opérationnelle V0.1 — trois missions représentatives

Date : 2026-12-18. **Validation documentaire uniquement** : aucune
fonctionnalité de gameplay, aucun asset, aucune animation, aucun fichier de
production n'a été implémenté ou modifié ; aucun nouvel audit exhaustif du
corpus n'a été lancé. Les sources sélectionnées sont celles routées par
`INDEX.md` et déjà auditées dans les fiches ; les volumes sont mesurés sur les
fichiers réels (tokens estimés = octets ÷ 4, heuristique) et comparés au corpus
texte/données suivi de REA-Game (31 868 227 octets, ~7,97 M tokens estimés).

## Synthèse des trois scénarios

| Scénario | Docs bridge chargés | Fichiers sources sélectionnés | Volume total (octets / tokens est.) | Part du corpus REA | Réduction vs lecture exhaustive | Conclusion |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| A — Construction Factory | 3 (27 329 o / ~6,8 k tokens) | 10 (6 REA + 4 Ostravon) | 186 130 / ~46,5 k | 0,58 % | ~171× | Connaissances Valheim/SOTF pertinentes pour le placement/refus/appuis/identité ; lacunes toiture/valeurs/runtime confirmées ; recommandations de diagnostic sans implémentation. |
| B — Animation Factory | 6 (61 508 o / ~15,4 k tokens) | 16 (8 REA + 8 locaux Ostravon) | 184 362 / ~46,1 k | 0,58 % | ~173× | Pipeline RGB MoCap/retarget et masque haut du corps bien outillés par les mesures locales ; Action Forge et Mesh to Motion restent **non validés** sans spécification/licence/mesure. |
| C — Boucle économique | 6 (63 256 o / ~15,8 k tokens) | 19 (9 REA + 10 Ostravon) | 258 043 / ~64,5 k | 0,81 % | ~123× | Boucle locale atomique bien couverte par le code/docs ; manque l'identité stable/persistance/autorité serveur et toute REA sur la boucle craft+commerce ; ledger de conservation recommandé avant implémentation. |

**Temps et tokens mesurables.** Le contrôle de fichiers/volumes ci-dessus
s'exécute en ~0,003 s (hors raisonnement) ; les tokens LLM réellement consommés
par le harness ne sont pas exposés à l'agent. Les colonnes « tokens est. »
mesurent le volume documentaire chargé (proxy reproductible), pas la
consommation du modèle. Les sources comptées en entier constituent une borne
haute (seules certaines sections sont lues en pratique).

---

## Scénario A — Construction Factory

**Mission simulée.** Mobiliser Valheim et Sons of the Forest pour identifier les
connaissances applicables aux problèmes actuels de construction d'Ostravon.

### Sources sélectionnées

- Bridge : `docs/knowledge/INDEX.md`, `domains/construction.md`,
  `workflows/construction-development.md`.
- REA-Game : `games/valheim/analysis/08-construction-placement.md`,
  `09-structural-integrity.md` ; `games/sons-of-the-forest/analysis/19-placement-and-snapping.md`,
  `20-support-editing-and-transformation.md`, `11-construction-architecture.md`,
  `18-timber-lifecycle.md`.
- Ostravon (branche locale `exp/construction-p016`, worktree non fusionné) :
  `prototypes/fps-sandbox/labs/construction_lab/README_P0161.md`,
  `systems/construction/construction_placement.gd`, `construction_state.gd`,
  `construction_catalog.gd`.
- Statut d'adoption et décisions : à vérifier dans le Vault privé par l'agent
  (non recopié ici).

### Volume chargé

- Bridge : 27 329 octets (~6,8 k tokens estimés).
- Sources : 6 fichiers REA 88 590 octets + 4 fichiers Ostravon 70 211 octets.
- Total : **186 130 octets (~46,5 k tokens)**, **0,58 %** du corpus REA
  (~171× moins qu'une lecture exhaustive).

### Pertinence des informations

- **Directement pertinente** : pipeline de validation Valheim par statuts
  ordonnés et partage aperçu/commit ; snapping par points/transformations et
  rotation pas à pas ; snap d'extrémités/45°/quarts et `TargetInfo`
  (visée + édition + quatre appuis) chez SOTF ; séparation résolveur/adaptateur
  et refus structurés dans le worktree P0.1.6.1 ; absence de ressources,
  persistance, réseau et support dans `ConstructionState` en mémoire ; 48
  profils V3 dont 35 toiture, sockets paramétrés pente/portée.
- **Pertinente avec prudence** : propagation scalaire de support Valheim
  (inspiration de conception, pas modèle de charge, autorité propriétaire-local
  inadaptée) ; graphe typé et résistance bornée SOTF (déclarés/inférés, aucune
  formule) ; identité perdue à la pose SOTF (leçon pour la future persistance).
- **Non pertinente pour le besoin immédiat** : registre de 81 bases de modules
  SOTF, grille de superstructure/navmesh, plans hybrides — utiles à long terme
  seulement.

### Informations manquantes

- Aucune REA sur la toiture modulaire (pentes 26°/45°, faîtage, noue, raccord,
  sockets de toiture) ni sur un snapping de toiture de référence.
- Valeurs/tolérances/prefabs Valheim et SOTF, formules de résistance/cascade,
  ordre exact des événements runtime.
- Mesures réelles de coût des collisions convexes, de la cascade et du rendu de
  toiture ; validation humaine de la recette P0.1.6.1.
- Décisions humaines sur le contrat de toiture, le support et l'identité.

### Risques d'interprétation

- Présenter la propagation scalaire Valheim comme un modèle physique de charge
  ou transposer son autorité propriétaire-local.
- Croire que P0.1.6.1 est adopté/fusionné : c'est une proposition locale non
  poussée (`proposed_experimental_not_adopted` dans le README).
- Copier des valeurs de matériaux, coûts, tolérances ou rayons de Valheim/SOTF.
- Confondre signatures/déclarations SOTF (`REA-DECLARED`) avec comportement
  observé (`REA-UNKNOWN` runtime).

### Recommandations concrètes

1. Exécuter d'abord **EXP-CON-01/02** : diagnostic headless des joints 26°/45°
   et matrice de refus (aucune modification de gameplay), puis recette humaine
   ciblée ; ne pas figer le contrat de toiture.
2. Formaliser l'inventaire des refus et vérifier l'équivalence aperçu/commit
   via tests (KB-01, P0).
3. Pour tout ajout de pièce, suivre KB-12 : profil JSON + manifeste asset séparé
   du gameplay + recette + tests, sans toucher aux contrats v1/v2 conservés.
4. Ne pas ouvrir le support structurel (KB-10) avant décision ; si ouvert,
   démarrer par un graphe borné à scores versionnés avec mesure de coût, sans
   prétendre simuler la charge.
5. Préparer KB-02 (identité stable/transactions) car l'état construction actuel
   ne conserve ni identité durable ni persistance.

---

## Scénario B — Animation Factory

**Mission simulée.** Mobiliser rigging, retargeting, RGB MoCap, locomotion et
composition d'animations ; préparer le contexte des futures expérimentations
**Action Forge** et **Mesh to Motion** sans les considérer comme validés.

### Sources sélectionnées

- Bridge : `INDEX.md`, `domains/animation.md`,
  `domains/character-rigging.md`, `domains/locomotion.md`,
  `workflows/animation-development.md`, `workflows/character-development.md`.
- REA-Game : `games/mirrors-edge/analysis/05-animation-and-first-person-body.md`,
  `13-character-rig-and-animation-inventory.md`,
  `16-hierarchy-and-notify-timing.md` ;
  `games/apex-legends/analysis/09-animation-and-predicted-events.md` ;
  `games/delta-force/analysis/20-animation-system.md` ;
  `research/reference-games/o3de/analysis/01-systems.md`,
  `motion-matching/analysis/01-systems.md`,
  `ozz-animation/analysis/01-systems.md`.
- Travaux locaux (worktrees non suivis/non fusionnés) : Human Rig Factory
  `docs/human-rig-factory-v01/{README,02_squelettes,03_rgbmocap_capacites,04_experiences,05_architecture_et_contrat,06_procedure_mocap,07_validation_et_recette}.md` ;
  `prototypes/fps-sandbox/labs/mining_motion_lab/README.md` (worktree
  `feat/animation-mining-v01`).
- Contexte Action Forge / Mesh to Motion : sections dédiées ajoutées dans
  `domains/animation.md`, `workflows/animation-development.md`, `GAPS.md`,
  `APPLICATION_MAP.md` (KB-15) et `BACKLOG.md` (KB-15, P2, non validé).

### Volume chargé

- Bridge : 61 508 octets (~15,4 k tokens estimés).
- Sources : 8 fichiers REA 62 506 octets + 8 fichiers locaux Ostravon
  60 348 octets.
- Total : **184 362 octets (~46,1 k tokens)**, **0,58 %** du corpus REA
  (~173× moins qu'une lecture exhaustive).

### Pertinence des informations

- **Rigging/retargeting/RGB MoCap** : seule source structurée REA = Mirror's
  Edge (os helpers, IK pied/main, notifies, 1P/3P) ; Delta Force/Apex donnent
  des surfaces de classes/événements. Les mesures locales sont directement
  exploitables : import Godot fidèle (0,65°/9,5 mm), bug P0.2 monde→local
  corrigé par retarget bind-space (< 0,01° sur os mappés), P0.3.1 qui écrase la
  capture (main droite 93,6° moyen, doigts 47,2°, poignet gauche 215,8 mm), RGB
  MoCap 1.0.1 qui rejette les GLB Ostravon et accepte Mixamo FBX/VRM/PMX,
  export BVH SOMA Native77 77 joints.
- **Locomotion/composition** : état d'animation dérivé du move, springs/recul,
  notifies de contact (Mirror's Edge) ; couches/événements prédits (Apex) ;
  PoseSearch/IK mains 1P-3P (Delta Force, noms) ; priorités de transition
  (O3DE), features motion matching, échantillonnage ozz (source-first). Mesure
  locale clé : `AnimationTree` + blendspace + filtre par os (acteur E) donne
  main à 0,04° de la capture et cuisse suivant la marche ; sans masque les
  jambes restent figées.
- **Action Forge / Mesh to Motion** : aucune spécification technique, licence,
  mesure ni implémentation dans REA-Game, le dépôt Ostravon ou les sources
  publiques consultées ; seule une note d'idée privée du Vault (non recopiée)
  mentionne un candidat `ActionForge`, sans détail validé. Le contexte de
  préparation (questions de cadrage, entrées/sorties, formats Godot/Blender,
  squelettes 65/53 os, licences, protocole comparatif au pipeline actuel,
  critères mesurables, recette humaine go/no-go) est documenté dans la fiche
  animation et le workflow ; les outils restent **non validés**.

### Informations manquantes

- Aucune REA sur outil tenu + locomotion/masques/synchronisation des pas ;
  aucun squelette détaillé hors Mirror's Edge ; pas de root motion/retarget
  chiffré dans les REA.
- Action Forge / Mesh to Motion : périmètre exact, formats, performances,
  licences, benchmarks et compatibilité Godot/Blender inconnus.
- Recette visuelle humaine du lab Human Rig / P0.3.1 non faite ; clip mining
  non bouclé ; contacts doigts/intersections non qualifiés en locomotion ;
  migration Human Foundation 53 os non décidée ; licences MoCap/outils
  (GEM-X, SOMA-X, HumanArt YOLOX, GPL hors runtime) à qualifier (KB-14).
- Aucune mesure runtime de blending, foot sliding ou latence d'événement.

### Risques d'interprétation

- Traiter Action Forge ou Mesh to Motion comme des solutions validées, leur
  supposer des capacités non documentées ou engager une dépendance avant
  cadrage/essai.
- Réécrire les rotations de mains/doigts capturées en production (source
  mesurée d'artefacts) ou adopter SOMA Native77 comme squelette de jeu.
- Confondre les mesures locales `OST-DOC` avec des faits REA, ou considérer la
  migration HF 53 os comme acquise.
- Supposer qu'un masque haut du corps règle à lui seul le foot sliding/contacts ;
  ignorer les licences des sorties MoCap avant diffusion.

### Recommandations concrètes

1. Exécuter **EXP-ANIM-01/02/03** (banc piochage + locomotion masqué, bouclage
   du clip, événement de frappe unique), **EXP-RIG-02** (offsets de prise +
   IK pondérée) et **EXP-RIG-01** (mesures d'erreur par os) sans modifier le
   gameplay ; recette humaine obligatoire.
2. Pour Action Forge / Mesh to Motion : rédiger d'abord la **note de cadrage**
   (KB-15, P2) listée dans `domains/animation.md` ; ne lancer un essai isolé
   (EXP-ANIM-05) qu'après décision humaine, sur un même clip de référence et
   avec comparaison chiffrée au pipeline RGB MoCap → BVH SOMA → retarget
   bind-space → GLB → `AnimationTree` + masque ; aucun outil validé avant
   résultats + recette humaine.
3. Traiter KB-14 (licences/provenance MoCap) avant toute intégration ou
   distribution d'animations ; ne pas figer la cible Human Foundation (KB-06).
4. Consigner toute nouvelle mesure dans la fiche animation/character-rigging,
   sans recopier de contenu privé du Vault.

---

## Scénario C — Boucle économique

**Mission simulée.** Mobiliser les connaissances inventaire, récolte, crafting,
transactions et persistance pour la boucle économique d'Ostravon.

### Sources sélectionnées

- Bridge : `INDEX.md`, `domains/inventory.md`, `domains/harvesting.md`,
  `domains/networking.md`, `domains/construction.md`,
  `workflows/construction-development.md`.
- REA-Game : `games/sons-of-the-forest/analysis/18-timber-lifecycle.md`,
  `21-plans-persistence-and-scale.md`, `16-reusable-mechanisms.md`,
  `11-construction-architecture.md` ; `games/subnautica-2/README.md` ;
  `games/road-to-vostok/analysis/04-gameplay-interaction-audio.md` ;
  `games/valheim/analysis/03-gameplay-systems.md` ;
  `research/systems/economy/resource-custody-and-construction.md` ;
  `research/reference-games/trinitycore/analysis/01-systems.md`.
- Ostravon : `prototypes/fps-sandbox/docs/{PRIMITIVE_SURVIVAL,INVENTORY_V2,MERCHANT_V01,HARVESTABLE_TREES}.md`,
  `systems/inventory/inventory_container.gd`,
  `systems/crafting/craft_transaction.gd`,
  `systems/merchant/merchant_economy.gd`,
  `systems/harvesting/harvest_transaction.gd`,
  `systems/harvesting/physical_timber.gd`, et
  `systems/construction/construction_state.gd` (worktree local
  `exp/construction-p016`).

### Volume chargé

- Bridge : 63 256 octets (~15,8 k tokens estimés).
- Sources : 9 fichiers REA 87 089 octets + 10 fichiers Ostravon 107 698 octets.
- Total : **258 043 octets (~64,5 k tokens)**, **0,81 %** du corpus REA
  (~123× moins qu'une lecture exhaustive) — scénario le plus large car il
  croise inventaire, récolte, construction, réseau et persistance.

### Pertinence des informations

- **Directement pertinente** : modèle actuel `ItemCatalog`/`InventoryContainer`
  (transferts atomiques, poids, capacité), `CraftTransaction` (plan,
  consommation/placement atomiques refusés sans effet), `MerchantEconomy`
  (devis/transaction atomiques, stock, limites, catalogue JSON), boucle
  primitive `first_playable` (sac vide, 0 crédit, recettes JSON, établi/coffre
  hors étape), commerce **solo uniquement**, `HarvestTransaction` et
  `PhysicalTimber` (grille d'entaille, contrat `tree-v1`, transaction de
  récolte), `ConstructionState` en mémoire sans persistance.
- **Pertinente avec prudence** : SOTF (cycle de vie du bois, carte creuse
  d'objets de monde, identité perdue à la pose, sauvegarde ordonnée en 32
  documents, anticipation par id d'action) ; Subnautica 2 (contenu en bundles
  de data assets par système) ; Road to Vostok (`ItemData`/`SlotData` séparés
  mais sauvegarde reconstruite depuis l'UI = contre-exemple) ; Valheim
  (exigences/démontage/`m_recover`, stations) ; principe de custodie
  (propriété/localisation/réservation/consommation/stockage durable) ;
  TrinityCore (identité persistante, transactions).
- **Peu applicable à la boucle immédiate** : marchés/ordres/guildes
  BitCraft/Albion, économies à grande échelle, autorité serveur temps réel
  (utiles plus tard).

### Informations manquantes

- Aucune REA sur une boucle complète craft + achat/vente, ni schéma de
  persistance de compte/stock, ni mesure de concurrence transactionnelle.
- Aucun schéma d'identité stable unifié entre objet de monde, sac, pièce
  placée et sauvegarde ; pas de persistance monde qualifiée dans les docs lus ;
  autorité réseau de la récolte/construction hors périmètre (#91).
- Aucune observation runtime des jeux ; aucune mesure de la boucle actuelle
  (coûts, conservation, temps) dans les docs lus.
- Aucune connaissance REA spécifique au **minage de gisements** (pierre/fer) ni
  aux réserves finies.

### Risques d'interprétation

- Reconstruire l'état sauvegardé depuis l'UI (anti-pattern Road to Vostok) ou
  créer un second inventaire/transport parallèle.
- Recopier des prix, poids, recettes ou tables de butin des jeux.
- Confondre transactions atomiques locales avec persistance distribuée ou
  autorité serveur ; croire que la boucle est déjà sécurisée contre la
  duplication/reconnexion.
- Adopter prématurément un schéma définitif d'identité/transactions ou un
  marché MMO ; oublier que le marchand et la survie primitive sont solo.

### Recommandations concrètes

1. Exécuter **EXP-INV-01** (ledger de conservation bout en bout récolte → sac →
   craft → vente/achat → refus sans effet) et **EXP-HAR-01** avant toute
   évolution ; produire un rapport chiffré reproductible.
2. Rédiger un **schéma d'identité minimal** (définition, instance, pile, objet
   de monde, pièce placée) et tester sauvegarde/chargement (EXP-INV-02/03,
   EXP-HAR-03) **sans figer** le schéma définitif (décision reportée) ; ne pas
   dépendre de l'ordre de liste ou de l'UI.
3. Utiliser KB-12 (contrat data-driven) pour tout nouvel objet/recette en
   réutilisant les catalogues existants, avec manifeste asset séparé du
   gameplay.
4. Mesurer d'abord la boucle locale et son coût ; toute persistance/réseau
   ultérieur devra réutiliser le vocabulaire existant et la coordination Erwan
   (#91), sans second transport ni seconde autorité (KB-13, P2).
5. Ne pas ouvrir de marché/économie MMO ni de refonte d'identité avant les
   décisions humaines et les résultats des tests de conservation.

---

## Limites de cette validation opérationnelle

- Validation **documentaire et simulée** : les scénarios n'ont exécuté aucun
  test Godot (Godot absent du `PATH` de la session) et n'ont modifié aucun
  fichier de gameplay, asset ou animation.
- Les volumes mesurent les documents sélectionnés, pas des tokens LLM réels
  (non exposés par le harness) ; les temps de raisonnement ne sont pas
  instrumentés, seul le temps de contrôle script (~0,003 s) l'est.
- Les statuts d'adoption/décisions privées restent dans le Vault ; aucune
  décision reportée (contrat toiture, identité/transactions, Human Foundation,
  Action Forge, licences MoCap) n'est figée par cette validation.
- Le backlog demeure un ensemble de propositions de connaissances ; il ne
  remplace pas la roadmap officielle.
