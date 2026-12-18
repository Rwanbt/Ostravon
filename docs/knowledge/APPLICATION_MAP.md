# Cartographie des connaissances applicables à Ostravon

État : 2026-12-18. **Aucune proposition ci-dessous n'est implémentée ni
autorisée par ce document.** Les identifiants `KB-xx` sont repris dans
`BACKLOG.md`. Les chemins de code désignent `dev` `a8121a8` sauf mention d'un
worktree expérimental local (`exp/construction-p016` `438a994`, etc.).

## 1. Classement synthétique par domaine

| Domaine | Déjà implémenté (`OST-CODE`/`OST-DOC`) | Partiel | Amélioration applicable | Expérimentation nécessaire | Incompatible | Long terme | Insuffisamment documenté |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Construction | Solveur pur, codes de refus, profils JSON, modes SMART/GRID/FREE, radial, toiture V3 (worktree p016) | Sockets paramétrés, collisions convexes, preview/commit à vérifier | Inventaire de refus unifié, tests d'équivalence aperçu/commit, diagnostic écarts joints | Diagnostic toiture 26°/45°, matrice de refus, support borné (plus tard) | Autorité propriétaire-local Valheim, identité anonyme SOTF, copie de valeurs | Grille superstructure, plans/sauvegardes ordonnés, prédiction par action id | Toiture dans REA, cascade simultanée, modèle de charge, coût réel |
| Rigging / personnages | Quaternius 65 os + HF 53 os, rig adaptatif, retarget, IK, 12 sockets, preview | Retarget bind-space non intégré en prod, sockets sans offsets de prise, FPV partiel | Offsets de prise sur sockets, pas de réécriture des mains, `BoneMap` versionné | Mesure erreur angulaire, contacts 2 mains, comparaison Quaternius/HF | SOMA Native77 comme rig de jeu, réécriture rotations capturées | Ostravon Humanoid v0.1 (HF 53), morphologies/vêtements, ragdoll | Squelettes des jeux hors Mirror's Edge ; retarget/root motion/IK 2 mains dans REA |
| Animation | `AnimationTree` de base, poses procédurales, lab contacts, retarget 30 clips | Masque piochage seulement en lab local ; clip mining non bouclé | AnimationTree + masque os ; état d'action séparé ; événement de frappe | Banc piochage+locomotion, bouclage, événements, foot sliding | Réécrire mains/doigts, motion matching prérequis, copier blends 2009 | Motion matching, animation dérivée du move, événements prédits réseau | Outil+locomotion, masques, valeurs de blend, synchro pas |
| Locomotion | Machine d'états complète, glissade/buffers, roulade, vault/mantle, endurance, lean, prédiction | Tolérances d'entrée à auditer, composition transitions, mesures absentes | Trace reproductible sprint→slide, tableau de buffers, tests cas limites | Baseline courbes, rejeu réseau cas limites, mesure feel avec kit | Copier valeurs TF2/R6, contrôleur physique rigide, destruction = mouvement | Move-as-data (Mirror's Edge), lean clampé serveur, événements prédits | Friction TF2, formule Apex complète, valeurs R6, latence perçue |
| Caméra | FOV sprint/ADS/glissade, head bob, tilt, landing dip, roulade, épaule 1P/3P, lean, offset réseau | Contrat de composition/priorité absent ; confort à vérifier | Contrat caméra (source/ordre/bornes) + test de non-cumul | Trace caméra/capsule/FOV/roll, réglages présentation | Swan-neck dans contrôleur physique ; pile bodycam lourde sans budget | Pile bodycam débrayable, FOV arme séparé standard, shakes par événements | Valeurs head bob/sway, cinétose, mesures réelles |
| Gun feel | Configs data-driven, spread par posture, recul/retour, sway, ADS, feedback pools, audio, projectile | Pattern/spring/index à vérifier ; mesure objective absente | Caractérisation sans modification avec kit The Finals | Pattern déterministe opt-in, test latence feedback | Copier coefficients, aim assist par défaut, toucher aux travaux d'Erwan | Pattern+ressort+index, schéma d'arme unique, optique dédiée | Formules Apex, valeurs ROB RUN, mesures gun feel |
| Récolte | Contrat `tree-v1`, grille d'entaille, abattage/chute, débit, transaction, dépôts, boucle primitive, craft/marchand solo | Identité/persistance monde, autorité réseau, budget forêt (6 timber) | Registre identité stable + test de conservation | Réservoir 12 arbres (lab), identité stable, chute multi-sections si réseau | Sauvegarde depuis l'UI, id anonyme, copier seuils, 380 corps physiques | TimberStreamer serveur-autoritaire, sections avec drapeaux serveur, locator id | Toutes valeurs, aucune REA minage gisements, coût réservoir |
| Environnement | Terrain3D, MultiMesh pins 380 (3 variantes), colliders rochers, matériaux/ciel E0.1 | Pas de LOD/billboard arbres décrit, pas de streaming, occultation non validée | Baseline reproductible World Lab V0.2 | Balayage densité, coût MultiMesh vs arbre physique, imposteur/LOD, Terrain3D pentes | Copier assets/valeurs RTV, forêt d'arbres individuels complets, GTA sans équivalent | Cellules+lots+billboards+ombres simplifiées, streaming, occlusion | Aucune mesure FPS/budget/densité validée |
| Performance | Tests headless, diagnostics F4, `TICK_STATS`, labo métriques rendu, presets qualité | Pas de baseline multi-scènes ni budget par sous-système | Protocole de scénario + JSON versionné | Baselines mouvement/forêt/construction/animation/serveur | Adopter un mécanisme « documenté » sans mesure | Observabilité structurée, LOD/occlusion, cache shaders, CI perf | Tout chiffre de performance |
| Inventaire / craft / commerce | Conteneurs/transferts atomiques, quickbar/radial, craft atomique, marchand solo JSON, recettes | Identité unifiée sol→pièce, persistance, autorité serveur, anti-duplication distribuée | Ledger de conservation bout en bout, schéma d'identité | Persistance locale inventaire/crédits, concurrence 2 joueurs | Sauvegarde via UI, second inventaire, copier prix/recettes | Data assets par système, marchés serveur-autoritaires, modules d'instance | Aucune REA sur boucle craft+commerce ; aucun schéma de persistance |
| Réseau | Prédiction mouvement, snapshots, ghosts projectiles, version gate, serveur dédié/tick stats | Vocabulaire commun construction/récolte/inventaire, persistance monde, événements anim prédits | Réutiliser le vocabulaire commande/révision existant, tests doublons | Sonde dégradée (RTT/jitter/loss), cas limites, frontière transactionnelle isolée | Autorité propriétaire-local Valheim, confiance client, copier Bolt/Netchan, toucher #91 | Transactions explicites, delta/rollback, abonnements région, canaux séparés | Toute mesure runtime, tout protocole capturé |

## 2. Fiches de propositions (candidats, non obligations)

### KB-01 — Diagnostic snapping/raccords de toiture et matrice de refus

| Champ | Contenu |
| --- | --- |
| Problème Ostravon | Écarts de joints/raccords de toiture et refus de pose (pente, portée, socket) signalés sur l'expérience P0.1.6 ; aucun inventaire de cas négatifs unifié. |
| Connaissance associée | Pipeline de statuts de placement Valheim (`08-construction-placement.md`) ; snapping par extrêmes/45°/quarts et `TargetInfo` SOTF (`19-placement-and-snapping.md`) ; sockets paramétrés V3 Ostravon. |
| Niveau de preuve | `REA-CONFIRMED` (Valheim statique), `REA-DECLARED`/`REA-INFERRED` (SOTF), `OST-DOC` (P0.1.6.1) ; **aucune REA toiture**. |
| Système Godot | Solveur `ConstructionPlacement`, catalogue/profils JSON, factory visuelle/collisions, lab de revue, radial. |
| Fichiers potentiels | `systems/construction/construction_placement.gd`, `construction_catalog.gd`, `construction_piece_factory.gd`, `construction_profiles_axis_v3_roof.json`, `labs/construction_lab/construction_lab_p0161.gd`, `tests/construction_p0161_test.gd` (branche `exp/construction-p016`, worktree local). |
| Dépendances | Tests P0.1.6.1 existants ; décision humaine sur le contrat toiture non adopté ; Godot 4.7.2 pour rendu réel (headless suffit au diagnostic). |
| Risques | Sur-interpréter des valeurs REA inexistantes ; régression visuelle/collision ; élargir vers support ou assets ; modifier les contrats v1/v2 conservés. |
| Coût estimatif | Faible (diagnostic/tests : ~0,5–1 j de travail, sans changement de gameplay). |
| Protocole de validation | EXP-CON-01 : test headless mesurant écarts et refus 26°/45° + scène de revue + recette humaine ciblée (grille OK/AM/KO/NT) + régressions P0.1.1→P0.1.6.1. |
| Classement | Expérimentation nécessaire / amélioration directement applicable (testabilité). |

### KB-02 — Identité stable et conservation des ressources (boucle récolte → construction → craft → commerce)

| Champ | Contenu |
| --- | --- |
| Problème Ostravon | `ConstructionState` est en mémoire (UID local) ; pas d'identité stable unifiée entre objet de monde, sac, pièce placée, sauvegarde ; transactions locales à sécuriser si persistance/réseau. |
| Connaissance associée | SOTF : identité perdue à la pose (sauvegarde 1 782 éléments), `ItemInstance` + modules, sauvegarde 32 documents ordonnés (`18-timber-lifecycle.md`, `21-plans-persistence-and-scale.md`) ; Road to Vostok : `ItemData`/`SlotData` séparés mais sauvegarde via UI (contre-exemple) ; TrinityCore : identité persistante, transactions ; custodie (`resource-custody-and-construction.md`). |
| Niveau de preuve | `REA-VERIFIED_LOCAL` (sauvegardes/métadonnées), `REA-INFERRED` (custodie), `OST-CODE` (modèle actuel). |
| Système Godot | `InventoryContainer`, `CraftTransaction`, `MerchantEconomy`, `HarvestTransaction`, `ConstructionState`, `WorldItemField`, `PhysicalTimber`. |
| Fichiers potentiels | `systems/inventory/inventory_container.gd`, `systems/crafting/craft_transaction.gd`, `systems/merchant/merchant_economy.gd`, `systems/harvesting/harvest_transaction.gd`, `systems/construction/construction_state.gd` (worktree), doc de contrat. |
| Dépendances | Décisions d'identité/transactions à confirmer (Vault privé) ; coordination Erwan pour toute partie réseau (#91). |
| Risques | Refonte transverse large, duplication de systèmes, régressions UI/save, conflit avec travaux en cours ; ne pas confondre test de conservation avec implémentation de persistance. |
| Coût estimatif | Moyen à élevé pour l'implémentation (~jours) ; faible pour le test de conservation/schéma (~1 j). |
| Protocole de validation | EXP-INV-01 ledger bout en bout avec refus sans effet ; EXP-HAR-03 sauvegarde/chargement d'identité ; tests headless existants + revue de contrat. |
| Classement | Expérimentation nécessaire ; multi-système (inventaire, récolte, craft, construction, réseau, UI). |

### KB-03 — Réservoir borné d'arbres récoltables, identité et persistance

| Champ | Contenu |
| --- | --- |
| Problème Ostravon | 380 pins décoratifs MultiMesh mais seulement 6 arbres physiques ; promouvoir des arbres à la demande sans coût non borné ni perte d'état. |
| Connaissance associée | SOTF : LOD/billboards/HLOD, fusion de colliders, carte creuse d'objets de monde par id dérivé de position, cycle de vie (`12-tree-harvest-architecture.md`, `18-timber-lifecycle.md`, `16-reusable-mechanisms.md`) ; RTV : lots MultiMesh, arbres billboards, cellules ; `docs/HARVESTABLE_TREES.md` (Option A, étude locale non implémentée). |
| Niveau de preuve | `REA-CONFIRMED`/`REA-DECLARED` (SOTF), `REA-VERIFIED_LOCAL` (RTV historique), `OST-DOC` (étude locale). |
| Système Godot | `PhysicalTimber`, `WorldItemField`, manifeste `world_lab_v02`, MultiMesh, transaction de récolte, sauvegarde (future). |
| Fichiers potentiels | `labs/world_lab_v02/*`, `systems/harvesting/physical_timber.gd`, `systems/harvesting/harvest_transaction.gd`, `docs/HARVESTABLE_TREES.md`, `tools/world_lab_v02/*`. |
| Dépendances | Décision sur la persistance monde ; KB-02 (identité) ; mesures de performance (KB-11). |
| Risques | Coût physique non mesuré, artefacts MultiMesh (pas de visibilité par instance), duplication de stock, synchronisation client/serveur si réseau. |
| Coût estimatif | Moyen (~2–4 j prototype lab + mesures) ; élevé si persistance/réseau complet. |
| Protocole de validation | EXP-HAR-02 (lab isolé, N=12, manifeste 380 pins, coût/identifiants) + EXP-ENV-01/03 (baseline, coût par arbre actif) + conservation EXP-HAR-01. |
| Classement | Expérimentation nécessaire ; directement lié à la boucle de récolte actuelle. |

### KB-04 — Piochage pendant la locomotion : masque haut du corps et clip bouclé

| Champ | Contenu |
| --- | --- |
| Problème Ostravon | Le clip `mining_pickaxe_v01` (13,77 s non bouclé) et l'essai P0.3.1 (43 images en fondu, sans AnimationTree) figent les jambes et réécrivent les mains ; les jambes doivent rester pilotées par la locomotion. |
| Connaissance associée | REA : état anim dérivé du move (Mirror's Edge `05`), couches/overlays et événements (Apex `09`), PoseSearch/IK séparée 1P-3P (Delta Force `20`), priorités de transitions (O3DE), features motion matching ; Ostravon : lab Human Rig acteur E (AnimationTree + blendspace + `filter_path` par os, main à 0,04°, cuisse = marche), recommandations locales HRF. |
| Niveau de preuve | `REA-CONFIRMED`/`REA-DECLARED` (principes), `OST-DOC` (mesure locale acteur E) ; recette visuelle humaine non faite. |
| Système Godot | `AnimationTree`, `AnimationNodeBlendSpace1D`/`Blend2` + filtre d'os, `character_visual.gd`, état d'action du contrôleur, signaux de frappe. |
| Fichiers potentiels | `player/character_visual.gd`, `systems/gunplay/upper_body_pose.gd` (modèle), `labs/animation_lab/*` ; worktree local `feat/animation-mining-v01` : GLB/script de retarget et labs `mining_*` (sous `prototypes/fps-sandbox/`) ; worktree local `exp/human-rig-factory-v02` : `labs/human_rig_lab/lab_actor.gd` (sous `prototypes/fps-sandbox/`). |
| Dépendances | KB-05 (prise d'outil), clip bouclé, décision sur le rythme de frappe/événement, validation visuelle. |
| Risques | Mains qui décrochent, jambes encore figées, foot sliding, double impact, licence des sorties MoCap (KB-14). |
| Coût estimatif | Faible à moyen (~1–2 j banc + bouclage, sans gameplay). |
| Protocole de validation | EXP-ANIM-01/02/03 : mesures main vs capture, continuité boucle, suivi jambe, un impact par cycle, recette humaine (OK/AM/KO/NT), régressions animation/équipement. |
| Classement | Expérimentation nécessaire ; réponse directe au scénario « piochage pendant locomotion ». |

### KB-05 — Prise à deux mains : sockets, IK pondérée et fin des réécritures de mains

| Champ | Contenu |
| --- | --- |
| Problème Ostravon | Les corrections procédurales P0.3.1 écrasent la rotation de la main droite (écart moyen 93,6°), des doigts (47,2°) et déplacent le poignet gauche (215,8 mm moyen) ; pas de grips d'armes authorés sur sockets. |
| Connaissance associée | Mirror's Edge : IK main locale/monde + joint target, `Left/RightWeapon`, contrôleurs de contact (`13`, `05`) ; Delta Force : `FPPCheckAndFixLeftIK`/`TPPCheckAndFixLeftIK` (noms) ; Ostravon : 12 sockets `HumanEquipmentSockets` à offset identité, essai P03 (Marker3D + TwoBoneIK3D via `GunplaySupportHandPose`, écart paumes théorique < 1 mm mais contacts doigts/intersections non garantis, pas de locomotion). |
| Niveau de preuve | `REA-CONFIRMED`/`REA-DECLARED`, `OST-DOC`/`OST-CODE` ; aucun chiffre REA. |
| Système Godot | `SkeletonModifier3D`/`TwoBoneIK3D` natifs, `HumanEquipmentSockets`, `GunplaySupportHandPose`, poses d'arme. |
| Fichiers potentiels | `systems/character/animation/human_equipment_sockets.gd`, `human_limb_ik.gd`, `systems/gunplay/{support_hand_pose,primary_hand_pose,weapon_visual}.gd`, `labs/human_rig_lab/*` (local), doc de calibration. |
| Dépendances | KB-04 (masque/couches), décision sur offsets de prise, validation visuelle. |
| Risques | Contact doigt/manche imparfait, intersections outil/caméra, IK qui casse en extrême, surcoût de modificateurs. |
| Coût estimatif | Faible à moyen (~1–2 j banc ; intégration ultérieure selon périmètre). |
| Protocole de validation | EXP-RIG-02 : offsets de prise + mesure paume/contacts sur 414 images (corps entier + masque + marche/sprint/accroupi), absence de réécriture, recette humaine. |
| Classement | Expérimentation nécessaire / amélioration applicable. |

### KB-06 — Cible de squelette Ostravon Humanoid v0.1 (Human Foundation 53 os)

| Champ | Contenu |
| --- | --- |
| Problème Ostravon | Le mannequin Quaternius 65 os (maillage figé, sans morphs) ne peut pas porter morphologies/vêtements/PNJ ; la fondation 53 os existe déjà et transfère les 30 clips mais la migration n'est pas décidée. |
| Connaissance associée | Mirror's Edge : rig/os helpers/clips par famille, 1P/3P séparés ; Ostravon Human Rig Factory : comparaison SOMA 77 / Quaternius 65 / HF 53, retarget aligné A-pose validé (erreur quasi nulle), recommandation sous validation, estimations de coût indicatives. |
| Niveau de preuve | `REA-CONFIRMED` (principes), `OST-DOC` (mesures locales), estimations de coût non mesurées. |
| Système Godot | Squelette 53 os, `human_adaptive_rig.gd`, `human_retarget.gd`, sockets, IK, morphes. |
| Fichiers potentiels | `assets/characters/human/human_foundation.glb`, `systems/character/**`, `systems/gunplay/*` sockets, tests fondation/rig adaptatif. |
| Dépendances | KB-04/KB-05, contrat `BoneMap` JSON, validation visuelle complète, décision humaine. |
| Risques | Migration large (animations, équipement, FPS, réseau, hitboxes), régressions visuelles, coût réel supérieur aux estimations indicatives, licences outils GPL hors runtime. |
| Coût estimatif | Élevé (> plusieurs jours à semaines ; les estimations par lot de HRF sont indicatives). |
| Protocole de validation | EXP-RIG-03 comparaison chiffrée 10–30 clips Quaternius vs HF (erreur angulaire, extrémités, 1P/3P, CPU/GPU), tests fondation/rig/adaptatif, recette humaine complète. |
| Classement | Intéressant à long terme / expérimentation avant décision. |

### KB-07 — Transition sprint → glissade, tolérances d'entrée et mesure du déplacement

| Champ | Contenu |
| --- | --- |
| Problème Ostravon | Transition sprint-glissade à corriger/valider ; buffers existants mais pas de trace publiée des courbes et cas limites ; réconciliation réseau des états de glissade. |
| Connaissance associée | Titanfall 2 : algèbre, ordre, slide decel/decay/boost, jump grace 0,2 s + fenêtre adaptative 0,2–0,5 s (`16`, `17`, `20`) ; Rogue Company : 5 timers (durée, forgiveness, recovery, lockout, cooldown), courbe, immunité timeline (`07`) ; The Finals : modèle de mesure (`13`, `14`) ; Mirror's Edge : moves/données, permissions de chaînage ; R6 : lean inféré. |
| Niveau de preuve | `REA-CONFIRMED` (TF2), `REA-DECLARED` (Rogue), `REA-PUBLIC` (The Finals), `REA-INFERRED` (R6) ; `OST-CODE` (contrôleur). |
| Système Godot | `FpsController`, `ArenaMovementPrediction`, `FpsCameraEffects`, tests headless mouvement. |
| Fichiers potentiels | `player/fps_controller.gd`, `player/movement_profiles.gd`, `network/arena_movement_prediction.gd`, `tests/*` mouvement/réseau, `docs/MOBILITY_REFINEMENT.md`. |
| Dépendances | Reproduire le défaut avec une trace avant toute modification ; coordination Erwan si réseau/caméra touchés. |
| Risques | Changer une constante et dégrader une autre posture ; divergence client/serveur ; régressions de compatibilité ; copier des valeurs 2016 inadaptées. |
| Coût estimatif | Faible pour trace/tests (~0,5–1 j) ; moyen pour correction ciblée + validation réseau. |
| Protocole de validation | EXP-LOC-01 trace fixed-fps 60/120 avant/après ; EXP-LOC-02 rejeu réseau cas limites ; EXP-LOC-03 kit de mesure ; recette humaine du ressenti. |
| Classement | Amélioration directement applicable (tests/diagnostic) ; expérimentation pour tout réglage. |

### KB-08 — Contrat de composition caméra et trace de confort (préparation Erwan)

| Champ | Contenu |
| --- | --- |
| Problème Ostravon | Multiples contributeurs d'offsets caméra (contrôleur, présentation, lean, roulade, effets, armes) sans contrat unique de priorité/ordre/bornes ; risque de cumul et de doublons. |
| Connaissance associée | The Finals : séparer simulation/présentation/feedback/interface ; contrat de composition caméra recommandé (`13`, `15`) ; Mirror's Edge : swan-neck, FOV 1P séparé, limites de confort (`05`) ; Bodycam : pile 5 couches, shake bus, réglages accessibles (`04`, `06`) ; synthèse transitions caméra. |
| Niveau de preuve | `REA-CONFIRMED` (Mirror's Edge), `REA-CONFIRMED` noms (Bodycam), `REA-PUBLIC`/`REA-INFERRED` (The Finals, synthèse) ; `OST-CODE`. |
| Système Godot | `Camera3D` (`FpsCameraEffects`), `FpsPresentation`, lean/roll offsets, weapon visual. |
| Fichiers potentiels | `player/fps_camera_effects.gd`, `player/fps_presentation.gd`, `player/lean_controller.gd`, `systems/gunplay/weapon_visual.gd`, `tests/*` (nouveaux tests de contrat). |
| Dépendances | Coordination Erwan (ne pas modifier ses fichiers sans mandat) ; trace caméra/capsule. |
| Risques | Changer le ressenti par effet de bord, cinétose, conflits de merge avec les travaux d'Erwan. |
| Coût estimatif | Faible pour le contrat/trace (~1 j) ; variable si refactor caméra. |
| Protocole de validation | EXP-CAM-01 inventaire statique + test de non-cumul ; EXP-CAM-02 trace caméra/capsule/FOV/roll ; EXP-CAM-03 réglages de présentation ; recette humaine. |
| Classement | Amélioration applicable (documentaire/test) ; expérimentation avant tout changement. |

### KB-09 — Caractérisation du gun feel et expérience de recul pattern + ressort + index

| Champ | Contenu |
| --- | --- |
| Problème Ostravon | Configs de spread/recul/sway riches mais non caractérisées objectivement ; modèle de recul actuel à comparer à une alternative déterministe lisible. |
| Connaissance associée | Apex : taxonomie spread, pattern+spring+shot index, ADS à FOV séparés, aim assist (`15`, `13`) ; Titanfall 2 : schéma d'arme data-driven (`18`) ; ROB RUN : valeurs de vue d'arme scalaires (`weapon-view-values.json`) ; The Finals : modèle/kit de mesure (`13`, `14`) ; Bodycam : FOV d'arme séparé/optique. |
| Niveau de preuve | `REA-CONFIRMED` (champs Apex/TF2), `REA-VERIFIED_LOCAL` (ROB RUN), `REA-PUBLIC` (The Finals) ; aucun coefficient récupéré. |
| Système Godot | `GunplayConfig`, `GunplayHandling`, `GunplayWeapon`, `GunplayWeaponVisual`, `GunplayFeedback`, ballistique. |
| Fichiers potentiels | `systems/gunplay/weapon_config.gd`, `gunplay_handling.gd`, `weapon_visual.gd`, `gunplay_feedback.gd`, `systems/gunplay/*.tres`, `labs/gunplay_lab/*`, tests. |
| Dépendances | Coordination Erwan ; état actuel du modèle à lire avant proposition ; banc isolé opt-in. |
| Risques | Modifier le ressenti sans recette humaine ; copier des valeurs/coefficients ; conflits avec travaux d'Erwan ; latence de feedback non mesurée. |
| Coût estimatif | Faible pour caractérisation/tests (~1 j) ; moyen pour expérience opt-in et recette (~2–4 j). |
| Protocole de validation | EXP-GUN-01 relevé de grandeurs sans changement ; EXP-GUN-02 matrices de transitions ; EXP-GUN-03 pattern opt-in comparé en aveugle ; EXP-GUN-04 latence de feedback. |
| Classement | Préparation de connaissances pour Erwan ; expérimentation nécessaire avant tout réglage. |

### KB-10 — Support structurel borné (expérience longue)

| Champ | Contenu |
| --- | --- |
| Problème Ostravon | Aucun graphe d'appuis dans l'état construction actuel ; les propositions de support ne sont pas validées et aucun modèle de charge réaliste n'est soutenu par les REA. |
| Connaissance associée | Valheim : score scalaire local, table matériau, pairs ≥100°, updater adaptatif, cascade par passes (`09`) ; SOTF : graphe typé par famille, résistance `maxDepth`, superstructure (`20`, `11`) ; P0.1.6 mentionne supports/sockets mais pas d'intégrité avancée. |
| Niveau de preuve | `REA-CONFIRMED` (Valheim), `REA-DECLARED`/`REA-INFERRED` (SOTF) ; aucune formule de charge. |
| Système Godot | `ConstructionState`, adaptateur monde, solveur, futur service de support. |
| Fichiers potentiels | `systems/construction/*`, `labs/construction_lab/*`, tests construction (worktree expérimental). |
| Dépendances | KB-01, KB-02, décision humaine sur le contrat de support ; ne pas mélanger avec assets B.2/B.3. |
| Risques | Complexité prématurée, fausses hypothèses de charge, coût par passe inconnu, cascades instables. |
| Coût estimatif | Moyen à élevé (~plusieurs jours) ; à ne pas ouvrir sans décision. |
| Protocole de validation | EXP-CON-04 : graphe borné à données versionnées, mesure de coût N pièces, tests de retrait/cascade, comparaison aux attentes (pas de validation « physique » prétendue). |
| Classement | Intéressant à long terme / expérimentation après décision. |

### KB-11 — Densité forestière : baseline performance, LOD/imposteurs, budget

| Champ | Contenu |
| --- | --- |
| Problème Ostravon | Le World Lab V0.2 a 380 pins MultiMesh, 6 arbres physiques ; aucun baseline FPS/draw calls ni stratégie LOD/billboard/occlusion décrite ; densifier sans mesure est risqué. |
| Connaissance associée | Road to Vostok : MultiMesh 600–813 lots/46k–60k instances, billboards 4 triangles 70–80 m, ombres 8 triangles, collision fusionnée, LOD, aucune mesure FPS (`03`, `05`) ; Terrain3D clipmap/LOD/collisions ; GTA V six paliers LOD (noms) ; SOTF LOD/HLOD/billboards ; meshoptimizer/FastNoise2 ; `docs/HARVESTABLE_TREES.md`. |
| Niveau de preuve | `REA-VERIFIED_LOCAL` (RTV historique), `REA-CONFIRMED`/`REA-DECLARED` (structures), `REA-UNKNOWN` (toutes perfs). |
| Système Godot | Terrain3D, MultiMesh, LOD/imposteurs, collisions, rendu Forward+. |
| Fichiers potentiels | `labs/world_lab_v02/{vegetation_builder,world_lab_v02_generator,terrain3d_builder}.gd`, `assets/environment/forestry/*`, `docs/HARVESTABLE_TREES.md`, outils benchmark à créer dans un lab. |
| Dépendances | EXP-ENV-01 baseline ; KB-03 (réservoir) pour le coût des arbres récoltables ; matériel cible. |
| Risques | Optimiser à l'aveugle, dégrader la lisibilité, surcoût mémoire textures, régressions de collisions/portée de récolte. |
| Coût estimatif | Faible pour baseline (~0,5–1 j) ; moyen pour expériences LOD/densité (~2–4 j). |
| Protocole de validation | EXP-ENV-01 baseline 5–6 caméras, EXP-ENV-02 balayage densité ×1/×2/×4, EXP-ENV-03 coût MultiMesh vs arbre physique, EXP-ENV-04 prototype imposteur/LOD, recette visuelle. |
| Classement | Expérimentation nécessaire ; directement lié au scénario « densité forestière ». |

### KB-12 — Contrat data-driven des contenus (nouvel objet constructible / objet / recette)

| Champ | Contenu |
| --- | --- |
| Problème Ostravon | Ajouter un objet constructible ou un objet/recette sans dupliquer les définitions ni créer de champs de gameplay dans les manifestes d'assets ; clarifier définition/instance/état. |
| Connaissance associée | Subnautica 2 : bundles de data assets par système ; SOTF : `ItemInstance` + modules, `StructureRecipe` hybride ; Road to Vostok : `ItemData`/`SlotData` (et contre-exemple UI) ; TrinityCore/OpenSim : identité/transactions ; Ostravon : contrats `tree-v1`, profils construction JSON, `recipes_primitive.json`, `lab_items.json`, `merchant_catalog.json`. |
| Niveau de preuve | `REA-DECLARED`/`REA-VERIFIED_LOCAL`, `OST-CODE`/`OST-DOC`. |
| Système Godot | `ItemCatalog`, `RecipeCatalog`, `ConstructionCatalog`, `MerchantCatalog`, `ConstructionState`. |
| Fichiers potentiels | `systems/inventory/{item_catalog.gd,lab_items.json}`, `systems/crafting/{recipe_catalog.gd,recipes_primitive.json}`, `systems/construction/construction_catalog.gd` + profils JSON (worktree), `systems/merchant/merchant_catalog.json`, docs de contrat. |
| Dépendances | KB-01/KB-02 ; décision sur le schéma d'identité ; contrats Asset Factory. |
| Risques | Multiplier les catalogues incohérents ; champs de gameplay dans les assets ; régressions de validation JSON ; sur-ingénierie. |
| Coût estimatif | Faible (~1 j pour audit/checklist ; plus si unification). |
| Protocole de validation | Test d'ajout d'un objet factice (profil + item + recette) sur une branche d'essai, validation JSON, conservation ledger EXP-INV-01, aucun code métier modifié si les catalogues suffisent ; recette en lab. |
| Classement | Amélioration applicable (checklist/contrat) ; expérimentation avant unification. |

### KB-13 — Banc de rejeu et frontière transactionnelle serveur (sans toucher #91)

| Champ | Contenu |
| --- | --- |
| Problème Ostravon | Les protocoles de construction/récolte/inventaire n'ont pas de vocabulaire commun testé de commandes/révisions/idempotence ; la prédiction mouvement existe mais peu de mesures de robustesse publiées. |
| Connaissance associée | SOTF : anticipation par action id + rejet, sauvegarde ordonnée ; Valheim : ZDO propriétaire-local (contre-modèle d'autorité) ; Apex : commandes bornées/netchan ; Quake III/Unvanquished/Veloren/Netfox : prédiction, snapshots, historique ; `synchronization-and-transaction-boundaries.md`, `prediction-and-snapshots.md`. |
| Niveau de preuve | `REA-CONFIRMED`/`REA-DECLARED` (surfaces), `REA-INFERRED` (modèles), aucune capture/mesure runtime. |
| Système Godot | `ArenaMovementPrediction`, `ArenaNetworkSession`, `ArenaProjectileGhosts`, transport existant, tests réseau. |
| Fichiers potentiels | `network/arena_movement_prediction.gd`, `network/arena_network_session.gd`, `tests/run_arena_network_probe.*`, banc de test isolé. |
| Dépendances | Coordination Erwan (#91, serveur DEV) ; ne pas toucher aux branches réseau ; décision d'architecture pour construction/récolte. |
| Risques | Dupliquer le transport/autorité, conflits avec les travaux en cours, surcoût de réplication, tests instables. |
| Coût estimatif | Faible pour mesures locales (~0,5–1 j) ; moyen pour banc transactionnel isolé (~2–3 j). |
| Protocole de validation | EXP-NET-01 sonde locale RTT/jitter/loss ; EXP-NET-02 doublons/retards/reconnexion ; EXP-NET-03 simulation transactionnelle isolée ; EXP-NET-04 sauvegarde versionnée. |
| Classement | Expérimentation nécessaire ; long terme pour l'intégration réseau. |

### KB-15 — Cadrage et évaluation isolée d'Action Forge et Mesh to Motion (candidats non validés)

| Champ | Contenu |
| --- | --- |
| Problème Ostravon | Deux outils candidats sont évoqués pour de futures expérimentations sans document technique, licence, mesure ni implémentation dans REA-Game/Ostravon ; risque de les présenter ou adopter prématurément. |
| Connaissance associée | Aucune preuve technique disponible ; seule une note d'idée privée du Vault existe (non recopiée). Contexte de préparation : `domains/animation.md` § « Contexte — futures expérimentations Action Forge et Mesh to Motion (non validés) » ; pipeline actuel RGB MoCap 1.0.1/GEM-X → BVH SOMA → retarget bind-space → GLB Godot → `AnimationTree` + masque. |
| Niveau de preuve | `OST-DOC` (absence de documentation dans les sources auditées) ; **outils non validés**. |
| Système Godot | Aucun système impacté tant que non validé ; banc isolé éventuel dans un lab d'animation. |
| Fichiers potentiels | Note de cadrage hors code ; éventuel lab isolé `labs/animation_lab/*` ou nouveau lab séparé ; aucun fichier de production. |
| Dépendances | Note de cadrage des porteurs (périmètre, entrées/sorties, formats, licences), KB-14, clip de référence, décision humaine. |
| Risques | Supposer des capacités non documentées, licences inconnues, dégrader contacts/qualité vs retarget actuel, dépendance à un outil non supporté, confusion outil/preuve. |
| Coût estimatif | Faible pour le cadrage ; moyen pour un essai isolé comparatif. |
| Protocole de validation | EXP-ANIM-05 : cadrage écrit, puis même clip de référence traité en isolé, comparaison chiffrée (erreur angulaire, contacts, continuité, artefacts, temps de production, CPU/GPU) et recette visuelle humaine ; décision humaine go/no-go ; aucune intégration avant validation. |
| Classement | Intéressant à long terme / expérimentation future non validée ; ne pas figer l'adoption. |

### KB-14 — Qualification licences et provenance des sorties Animation Factory / MoCap

| Champ | Contenu |
| --- | --- |
| Problème Ostravon | Les sorties MoCap (GEM-X/SOMA-X), le détecteur HumanArt YOLOX et les outils GPL ont des conditions à clarifier avant distribution ; les crédits d'assets doivent rester traçables. |
| Connaissance associée | Human Rig Factory `02_squelettes.md` §4 (licences détaillées), `03_rgbmocap_capacites.md` (formats), `README` ; REA `REA-Game:docs/reuse-and-originality.md`, `REA-Game:research/license-registry.json` ; Ostravon `assets/**/CREDITS.md`. |
| Niveau de preuve | `OST-DOC` (audit de licences local), `REA-CONFIRMED` (règles de réutilisation). |
| Système Godot / dépôt | Manifestes d'assets, `CREDITS.md`, docs de provenance, éventuel fichier de licences. |
| Fichiers potentiels | `assets/**/CREDITS.md`, `docs/knowledge/domains/character-rigging.md`, `animation.md`, docs de lab locaux ; sauvegardes locales hors dépôt non modifiées. |
| Dépendances | Revue humaine/juridique de Scott ; décisions de redistribution. |
| Risques | Diffuser un asset sans droits clairs ; confondre code MIT/Apache et poids de modèle sous licence séparée. |
| Coût estimatif | Faible (~0,5 j de synthèse ; décision humaine requise). |
| Protocole de validation | Tableau de licences par composant (code, poids, sorties, outils GPL hors runtime) + vérification des crédits dans le dépôt + validation humaine avant toute publication d'asset. |
| Classement | Amélioration directement applicable ; prérequis à toute intégration/distribution d'animations MoCap. |

## 3. Opportunités multi-systèmes

| Opportunité | Systèmes améliorés simultanément | Preuve / source | Condition |
| --- | --- | --- | --- |
| **Identité stable + transactions atomiques** (KB-02) | Récolte, inventaire, craft, construction, marchand, sauvegarde, réseau | `REA-VERIFIED_LOCAL` SOTF/Road to Vostok/TrinityCore ; `OST-CODE` transactions locales | Décision de contrat + tests de conservation |
| **Masque + état d'action outil** (KB-04/KB-05) | Animation, rigging, équipement FPS/TPV, récolte, armes | Lab Human Rig `OST-DOC` ; Mirror's Edge/Apex/Delta Force principes | Recette visuelle + clip bouclé |
| **Réservoir borné d'arbres + LOD/billboards** (KB-03/KB-11) | Récolte, environnement, performance, persistance, réseau | SOTF/RTV structures ; `OST-DOC` étude Option A | Mesures EXP-ENV/EXP-HAR |
| **Contrat de composition caméra + mesure du feel** (KB-08/KB-09) | Caméra, gunplay, animation, accessibilité, confort | The Finals modèle ; Mirror's Edge/Bodycam principes ; `OST-CODE` | Coordination Erwan, aucune modification sans mandat |
| **Socle de contrats data-driven** (KB-01/KB-12) | Construction, inventaire, craft, assets, tests | Valheim/SOTF/Subnautica 2 principes ; contrats JSON Ostravon | Versionnement des contrats, pas de champs gameplay dans les assets |
