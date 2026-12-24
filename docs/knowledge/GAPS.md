# Connaissances manquantes

État : 2026-12-18. Cette liste est une carte des **inconnues** ; elle ne promet
aucune nouvelle REA. Une inconnue n'est pas un vide à combler par invention :
elle reste `REA-UNKNOWN` ou `OST-UNKNOWN` jusqu'à preuve.

## 1. Manques transverses (tous jeux / tous domaines)

| Manque | Pourquoi | Ce qui débloquerait |
| --- | --- | --- |
| Observation runtime de gameplay | Aucun jeu n'a été lancé ; `U33 = U` partout | Session autorisée isolée, protocoles de mesure The Finals / Valve, capture encadrée |
| Profilage CPU/GPU, mémoire, frame time, budget | Idem ; `REA-Game:docs/profiling-plan.md` décrit sans exécuter | Banc reproductible par scène + machine de référence |
| Autorité serveur réelle et protocole de fil | Clients seuls, aucune capture | Serveur public/privé autorisé ou talk technique ; jamais d'ingénierie inverse de protection |
| Valeurs d'équilibrage et tuning fermés | Paks Oodle/UBX1/RPF chiffrés ou obfuscés | Documentation publique, build autorisé ou mesure comportementale |
| Nombreux stacks middleware/protection | Frontières Denuvo/EAC/BattlEye/ACE/Elytra | Hors périmètre ; documenter la frontière seulement |
| Validation Godot des principes transférés | Les références sont Unity/UE/Source ou source-first C++ | Prototypes Godot mesurés dans le dépôt Ostravon |
| Recette humaine du ressenti (feel, lisibilité, cinétose) | Aucune mesure automatique ne la remplace | Grilles de recette remplies par Scott/Erwan |
| Licences de sorties MoCap et poids de modèles | GEM-X/SOMA-X, HumanArt YOLOX, outils GPL | Revue juridique/humaine et décision de distribution (KB-14) |

## 2. Manques par domaine prioritaire

### Construction
- **Toiture modulaire / snapping de toiture** : aucune REA ne couvre pentes,
  faîtage, noue, arêtier, raccord, sockets de toiture. P0.1.6/P0.1.6.1 est une
  proposition locale non adoptée. Débloquer : décision de contrat + tests de
  diagnostic.
- SOTF : formule de résistance (`GetStructuralResistanceFactor`), sémantique de
  `maxDepth`, ordre de cascade quand deux supports tombent au même tick,
  tolérances de snap, validité exacte des modules, `Value` sauvegardé.
- Valheim : prefabs/valeurs (coûts, snap points, flags, matériaux, santé),
  timing réel des passes, comportement hors zone active, protocoles
  `VH-EXP-01..13` non exécutés.
- Subnautica 2 : payloads/valeurs fermés ; le modèle cellules+brosses est
  déclaré, pas observé.
- Aucun modèle de charge/masse/moment n'est soutenu par une REA.

### Rigging / personnages
- Aucune REA ne documente le squelette, la hiérarchie complète, le skinning ou
  le ragdoll d'un jeu en détail (Mirror's Edge : noms/contrôles/hiérarchie
  partielle ; Apex/Delta Force : noms de surface ; Rogue/Bodycam : pipeline ;
  SOTF/Valheim : aucun).
- Retargeting/root motion/IK deux mains/outils : aucun protocole chiffré dans
  REA. Les seules mesures sont locales (Human Rig Factory) et non validées
  visuellement par un humain.
- Reste des tests humains : recette visuelle et fonctionnelle du lab
  Human Rig encore à faire ; compatibilité HF 53 os en FPS/TPV/réseau non
  qualifiée ; licences commerciales des sorties MoCap à trancher.
- Poids des contrôles IK de Mirror's Edge, graphe anim complet, topologie 1P
  vs 3P non établis.

### Animation
- **Action Forge et Mesh to Motion** : aucun document technique, licence,
  mesure ni implémentation dans REA-Game, le dépôt Ostravon ou les sources
  publiques consultées (seule une note d'idée privée du Vault existe, non
  recopiée). Outils **non validés** : un cadrage des porteurs (périmètre,
  entrées/sorties, formats, licences, critères mesurables vs pipeline RGB
  MoCap/retarget actuel) est requis avant toute expérimentation ou adoption.
- Aucune REA ne fournit de solution outil tenu + locomotion (masque, couches,
  synchronisation des pas, blending) ni de valeurs de blend/masque pour les
  jeux récents.
- Mirror's Edge : pas de topologie du graphe/poids ; `TdGame.u` illisible.
- Apex/Delta Force : formules, poids, événements prédits et tables d'activités
  non validés runtime ; clips Delta Force non inventoriés.
- Road to Vostok : inventaire de métadonnées d'animation seulement, pas de
  mécanique ; aucune mesure de foot sliding/pas.
- Ostravon : boucle du clip de piochage, événement de frappe, foot sliding en
  déplacement, continuité à vitesse variable non mesurés dans un banc dédié.

### Locomotion
- Titanfall 2 : friction au sol ouverte, gardes de state machine/callbacks non
  tracés, ordre exact de jump/slide dans le pipeline partiellement ouvert ;
  valeurs 2016 non transposables.
- Apex : formule exacte de marche partiellement reconstruite ; prédiction,
  réconciliation et autorité non observées.
- The Finals : code gameplay protégé — **aucune constante** ni courbe mesurée ;
  seul le modèle de mesure existe ; campagne de capture réelle à faire.
- R6 : lean entièrement inféré (spec de design), aucune valeur ni autorité
  runtime.
- Rogue Company : aucun nombre (vitesse, durée, cooldown, immunité), clips
  bloqués, correction serveur non mesurée.
- Aucune mesure de latence perçue, de feel ou de tolérance d'entrée dans les
  références.

### Caméra / gun feel
- Aucune mesure de head bob, sway, recul, FOV, cinétose ni latence de feedback
  dans REA ; Bodycam = architecture/noms, The Finals = modèle sans constantes,
  Apex = champs sans coefficients, ROB RUN = valeurs d'un autre jeu, TF2 =
  valeurs 2016.
- Composition de la pile caméra et ordre exact non documentés par les jeux.
- Aim assist Apex : formule, coefficients et autorité client/serveur inconnus.
- Aucune mesure objective des armes/caméras Ostravon dans les docs lus.

### Récolte
- SOTF : seuils, forces de chute, masses, rendements, durabilité, mappage
  runtime hit→cellule, ordre de chute, regrowth runtime, sémantique de la carte
  creuse.
- Valheim : pas d'étude de récolte d'arbres ; valeurs de recettes/prefabs
  inconnues.
- Aucune REA dédiée au **minage de gisements** (pierre/fer) et des réserves
  finies.
- Ostravon : persistance monde et autorité réseau de la récolte non qualifiées
  dans les docs lus ; pas de mesure du réservoir d'arbres ni du coût par arbre
  actif.

### Environnement / performance
- Aucune mesure de densité, de streaming, de LOD/imposteur ou de budget
  CPU/GPU dans REA ; aucune validation Godot du MultiMesh+Terrain3D à densité
  cible.
- Road to Vostok : étude historique, pas de FPS, pas de test de streaming ; les
  choix d'un autre projet ne sont pas des recommandations.
- GTA V/Death Stranding 2 : noms seulement (et autorité/provisoire) ; aucune
  valeur LOD/streaming.
- Terrain3D/FastNoise2/meshoptimizer/Jolt : source-first ciblé, aucune
  exécution ni mesure Godot.

### Inventaire / réseau
- Aucune REA sur une boucle complète craft+commerce ; aucun schéma de
  persistance de compte/stock ; aucune mesure de concurrence transactionnelle.
- Aucune capture réseau, latence, perte, gigue ou bande passante dans REA ;
  Valheim propriétaire-local, Bolt SOTF non capturé, surfaces Apex non
  exécutées.
- Ostravon : protocole #91 hors périmètre (travaux d'Erwan) ; peu de mesures
  publiées de robustesse de prédiction ; pas de persistance monde qualifiée.

## 3. Recherches sans information exploitable pour un domaine donné

| Recherche / source | Domaine | Résultat négatif |
| --- | --- | --- |
| ARC Raiders (gameplay) | Construction, animation, locomotion, gun feel | Denuvo + IoStore chiffrés : taxonomie/frontière seulement |
| The Finals (code gameplay) | Construction, animation, locomotion, gun feel | Exécutables haute entropie, index chiffrés : 3 procédures/110 chaînes ; **aucune constante** ; seul le modèle de mesure |
| Rainbow Six Siege (implémentation lean) | Locomotion, animation, caméra | `.UBX1` chiffré, 705 exports non-gameplay : lean = reconstruction inférée |
| Valheim U04/U05/U08 | Locomotion, caméra, animation | Non investigués (reconnaissance construction ciblée) |
| SOTF animation/rig détaillés | Animation, rigging | Seules des animations d'interaction publiques ; aucun squelette/masque/blend |
| Squelettes des jeux hors Mirror's Edge (et surfaces partielles Rogue/Delta/Apex/Bodycam/RTV) | Rigging | Aucun squelette documenté ; ne pas inférer depuis les vidéos |
| Sujet toiture modulaire dans REA | Construction | Aucune étude dédiée ; seuls les mécanismes génériques Valheim/SOTF |
| U33 Performance (tous jeux) | Performance | `U` partout, aucun jeu lancé, aucune mesure |
| Rogue Company clips/valeurs roll | Animation, locomotion | Archive protégée : modèle de données/noms seulement |
| GTA V / DS2 valeurs et géométrie | Environnement, rendu | Noms seulement ; GTA V provisoire (repack), DS2 autorité bloquée |
| Références distantes hors plages inspectées | Tous | Source-first/docs ciblés ; pas de benchmark ni d'architecture complète |
| Dossiers locaux de recherche historique (hors dépôt) | Tous | Déjà consolidés dans REA-Game d'après le bilan de migration ; aucune recherche originale manquante |
| Prototypes/vieux scripts locaux (ex. ancien `retarget_rgbmocap.py` P0.2/P03) | Animation/rigging | Version buggée connue (`world_local`), à ne pas réutiliser ; remplacée par le retarget bind-space local |

## 4. Manques propres à Ostravon (constatés dans les docs/code lus)

| Manque | Impact | Débloquer |
| --- | --- | --- |
| Baseline performance multi-scènes et budget CPU/GPU | Toute décision de densité/LOD/qualité est spéculative | EXP-PERF-01 / EXP-ENV-01 |
| Identité stable unifiée et persistance monde | Bloque la consolidation durable de la boucle et toute autorité serveur | KB-02, EXP-INV-02, EXP-HAR-03 |
| Contrat unique de composition caméra | Risque de cumul d'offsets, tests difficiles | KB-08, EXP-CAM-01 |
| Mesure objective des courbes de mouvement et d'arme | Réglages à l'œil, comparaisons impossibles | EXP-LOC-01/03, EXP-GUN-01 |
| Recette visuelle humaine des labs animation/rig | Qualité et confort non établis | Grilles HRF/P0.3.1/P0.1.6.1 à remplir |
| Validation de la migration Human Foundation 53 os | Décision de squelette en suspens | EXP-RIG-03 |
| Coût du réservoir d'arbres et de la forêt dense | Impossible de choisir MultiMesh/réservoir/LOD sans chiffres | EXP-HAR-02, EXP-ENV-02/03 |
| Qualification licences MoCap/outils pour distribution | Risque de publication | KB-14 |
| Exécution de tests Godot pour valider ce Knowledge Bridge | La validation actuelle est documentaire ; Godot absent du `PATH` | Lancer les suites dans un environnement Godot 4.7.2 |

## 5. Ce qui lèverait le plus d'incertitudes à faible coût

1. **Protocole de mesure reproductible** (scènes fixes, JSON versionné) pour le
   mouvement, la forêt, la construction et les armes : remplace des inconnues
   `U` par des faits `OST` mesurés, sans nouvelle REA.
2. **Décisions humaines ciblées** : contrat de toiture, identité/transactions,
   schéma de rig cible, licences MoCap ; sans elles, plusieurs propositions
   restent bloquées.
3. **Tests de cas limites** (refus de pose, conservation, rejeu réseau,
   transitions de posture) : peu coûteux et directement utiles à la boucle
   actuelle.
4. **Bancs isolés** (masque piochage, prise deux mains, réservoir d'arbres,
   composition caméra) : permettent de valider les principes importés des REA
   avant toute intégration.

## 6. Mise à jour consolidation 2026-12-20 (Knowledge Bridge V0.2)

- **Fiches factory dédiées absentes** : World Factory, Forestry Factory, Asset
  Factory, Construction Factory, Animation Factory et Production industrielle ne
  disposent pas encore de fiche autonome ; V0.2 les route via
  `ROUTING_MATRIX.md` et les fiches domaine existantes, sans dupliquer le
  corpus. Ne créer une fiche que si un besoin répété le justifie.
- **Effets visuels** : aucune REA VFX dédiée ni comparaison mesurée
  Effekseer/particules natives ; `domains/gunplay.md` et `domains/performance.md`
  ne couvrent pas la production d'effets.
- **Eau** : aucune mesure comparative eau native / Waterways sur Godot 4.7.2 ;
  GodotOceanWaves non validé sur 4.7.2/4.8 ; hydrographie de la Petite Meurthe
  non documentée dans le dépôt.
- **Production industrielle** : pas de contrat machine/chaîne de production ni
  de mesure Jolt/Satisfactory transposable ; les nombres Satisfactory sont des
  données déclarées, pas des cibles.
- **Navigation** : aucun `NavigationAgent3D` dans le code lu, aucune mesure de
  rebake local ni de coût serveur ; pas de système d'IA dans le périmètre V0.2.
- **Matériaux** : aucun pilote local Material Maker ni comparaison de matériau
  forestier dans la scène réelle ; propriété des images externes à tracer.
- **Licences** : conflit Pixal3D non tranché ; revue DINOv3 en attente ; statut
  des sorties MoGe-2/RGB MoCap et redistribution des poids RGB MoCap à clarifier.
- **Performances** : aucun budget FPS/VRAM validé pour la forêt, l'industrie, la
  navigation ou les effets ; les mesures existantes sont ponctuelles.
- **Validation runtime** : les cinq exercices V0.2 sont documentaires ; aucun
  test Godot n'a été relancé pour cette consolidation.

## 7. Mise à jour qualification du 21/12/2026

- **Production audio** : aucun diagnostic de l'absence de son au Jalon A ; aucune voix/TTS en jeu ; licences TTS par voix à revérifier sur les cartes officielles avant tout usage.
- **Provenance V3** : adoption progressive actée (21/12/2026) ; les 31 `provenance.json` existants (22 v2, 9 v1) restent inchangés tant qu'un asset n'est pas créé ou modifié ; origine, licence par asset, validations artistique/en jeu, autorisation de publication et maturité restent `unknown`/`unclassified` tant qu'aucune revue humaine ne les renseigne. Porte non branchée en CI.
- **godot-cli** : adopté pour les vérifications ciblées ; pilote limité à un `.tscn` autonome (179 lignes) et un projet Godot 4.7.2 ; `--no-prepare-save` requis ; Windows hors CI round-trip amont ; MCP non testé.
- **Contrôles Blender** : `qa_check --profile game` ne signale pas les coques ouvertes comme erreur ; faux positifs sur maillages FPS superposés et UV multiples ; `check_export --frames` (animation) non qualifié ; Blender Game Skills non testé.
- **Critique visuelle** : un paquet borné de 3 images ne démontre pas un défaut de maillage caché ni la fluidité ; les captures fixes ne permettent pas de juger les transitions temporelles ; validation humaine et mesures structurelles restent nécessaires ; critique IA facultative.
- **Quality Loop** : V0.1 non adoptée ; garde-fous déterministes 0.2 implémentés et testés sur fixtures/captures OST-ENV-01 uniquement ; aucune intégration dans un labo actif.

## 8. Mise à jour consolidation opérationnelle 2026-12-22

Cette section actualise les lacunes confirmées après examen des ressources P0
et des commits REA #38–#42. Une ressource ou un lien ne résout pas une lacune
par sa seule présence ; les statuts ci-dessous distinguent ce qui est
partiellement outillé de ce qui reste non validé.

| Lacune confirmée | État au 2026-12-22 | Ressource / preuve | Reste à faire |
| --- | --- | --- | --- |
| Anatomie et proportions des personnages | **Ouverte** | Aucune des 11 ressources P0 ne traite l'anatomie ; `domains/character-rigging.md` cite seulement `human_foundation.glb` (294 morphs/155 paramètres anatomiques) et des docs privés du Vault non recopiés | Définir un référentiel anatomique/proportions validé et des critères observables ; ne pas inventer de proportions |
| Character model sheets | **Ouverte** | Aucune model sheet indexée dans REA-Game/KB ; Noclip sert l'observation d'environnements, pas de feuilles de personnage | Produire/valider des planches de référence originales ou légalement utilisables |
| Qualification des outils d'animation | **Partiellement documentée** | `REA-Game:research/tooling/ai-production-tools-2026/analysis/03-animation-and-rigging.md` et `research/tooling/agent-quality-loops-2026/` existent (revue source, sans test runtime) ; Action Forge/Mesh2Motion restent non validés | Cadrage et tests bornés ; licences ; décision humaine |
| Données altimétriques IGN | **Partiellement réduite** | `REA-Game:research/tooling/world-production-pipeline/analysis/03-geographic-data.md` documente IGN LiDAR HD MNT 50 cm, RGE ALTI 1 m, BD TOPO/ORTHO/Forêt, OCS GE, OSM, Copernicus GLO-30, licences/attribution et flux relief→Godot ; documenté dans `domains/environment.md` | Acquérir un jeu de données réel pour le territoire du jeu, vérifier attribution et licence, mesurer le pipeline ; aucune validation projet |
| Level design | **Partiellement réduite** | The Level Design Book (process/blockout/studies ; CC BY-NC-SA 4.0) et Noclip fournissent des principes/références ; aucun level design Ostravon validé | Définir une zone jouable et un protocole de blockout/recette humaine |
| Composition du monde | **Partiellement réduite** | The Level Design Book, Noclip, Red Blob Games et `REA-Game:research/tooling/world-production-pipeline/` (génération procédurale, intégration Godot, limites sans benchmark) | Formaliser une composition de monde testable ; mesurer densité/streaming/perf |
| Architecture Godot | **Ouverte** | Game Programming Patterns fournit des principes généraux ; recommandations à rattacher à **OST-TECH-08** (backlog Ostravon, non instruit ici) ; aucun état d'architecture central dans le KB | Décision humaine et cadrage OST-TECH-08 ; aucune refonte dans cette mission |
| Quality Loops | **Partiellement réduite** | `REA-Game:research/tooling/agent-quality-loops-2026/` (dont expérience aveugle), `ai-production-tools-2026/analysis/01-quality-loops-and-testing.md`, `10-target-architecture.md`, `12-backlog.md`, `industry-ai-production/` ; travail local `_worktrees/ost-qualif-kb` non fusionné | Choisir un mécanisme minimal, le tester sur une tâche réelle et une recette humaine ; aucune adoption automatique |
| Dette technique | **Ouverte** | Aucun registre de dette ni référence REA/KB dédiée ; principes Game Programming Patterns seulement | Définir un inventaire/mesure et un arbitrage ; hors périmètre de cette campagne |
| Organisation des agents | **Partiellement réduite** | `OPENCODE_INTEGRATION.md` documente Qwen local/explore/absence de nouvel agent ; `OPENCODE_SKILLS.md` et `MAINTENANCE.md` encadrent skills/outillage ; REA quality loops qualifie des boucles d'agents sans adoption | Rôles/relecture/autonomie à valider avec Scott/Erwan ; aucun nouvel agent créé |

**Principe** : les nouvelles ressources et références ci-dessus ne créent pas
de mission automatique. Les décisions d'adoption, licences et intégrations
restent humaines (Scott/Erwan selon leurs responsabilités).
