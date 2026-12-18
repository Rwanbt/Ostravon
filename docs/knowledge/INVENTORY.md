# Inventaire des connaissances disponibles

État : 2026-12-18. Cet inventaire résume **ce qui existe et où** ; le détail
probant reste dans `REA-Game` (chemins `REA-Game:…`) et dans le dépôt Ostravon.

## 1. Vue d'ensemble

| Corpus | Volume | Nature | Source de vérité |
| --- | ---: | --- | --- |
| Dossiers binaires REA-Game | 22 jeux (1 386 fichiers suivis au total dans REA-Game ; ~31,87 Mo de texte/données soit ~7,97 M tokens estimés) | Études statiques, métadonnées, sauvegardes décodées, inventaires, registres de preuves ; **aucun jeu lancé** | `REA-Game:games/<slug>/` |
| Références distantes REA-Game | 92 dossiers | Source-first épinglée ou documentation publique, périmètre ciblé | `REA-Game:research/reference-games/` |
| Synthèses transverses | 16 familles (`research/systems/`) | Comparaisons multi-références, surtout principes d'architecture | `REA-Game:research/systems/` |
| Méthode et limites | `docs/`, `research/` | Labels de preuve, matrice U01-U36, autorité/repacks, licences, guide de transfert | `REA-Game:docs/` |
| Code et contrats Ostravon | `prototypes/fps-sandbox/` + `docs/` | Implémentation Godot 4.7.2 (GDScript), tests headless, docs de labo, ADR/RFC | dépôt Ostravon (`dev` `a8121a8` + worktrees locaux listés dans `SOURCE_REGISTRY.md`) |
| Travaux expérimentaux locaux | worktrees et dossiers hors dépôt | Construction P0.1.4→P0.1.6.1/B.2, animation mining RGB MoCap, Human Rig Factory, environnement E0.1/E0.2, World Lab | `SOURCE_REGISTRY.md` §2 et §4 |

## 2. Dossiers binaires (22 jeux)

`Claims` = nombre d'entrées dans `inventory/claims.jsonl` (registre gradué, pas
une mesure de profondeur). Sauf mention contraire, statut métadonnées
`in-progress`/`complete` et **aucune observation runtime**.

| Jeu (dossier REA-Game) | Moteur / build | Claims | Ce que le dossier fournit réellement | Limites principales |
| --- | --- | ---: | --- | --- |
| `albion-online` | Unity IL2CPP v39, build 26944449 | 62 | Schéma économie/marché/guildes/territoire, protocole Photon, justice/réputation | Client seul, pas de runtime ; payloads `.bin` fermés |
| `apex-legends` | R5 / Titanfall 3, build 26772072 | 5* | 53 533 procédures : commandes, mouvement, animation événementielle, armes/ADS/recul, aim assist, LiveAPI | Pas d'autorité serveur ; formules exactes non reconstruites ; RPak fermés (*beaucoup d'analyses dirigées au-delà du registre gradué) |
| `arc-raiders` | UE5, build 26619995 | 5 | Taxonomie de contenu, frontière Denuvo/IoStore, framing extraction | Frontière de protection : mécaniques non lisibles |
| `assetto-corsa-rally` | UE5 + darkmatter (5.5 inféré) | 19 | Physique véhicule/trois canaux de dégâts/correction par piste (name-level) | Copies repack → **autorité bloquée** ; valeurs fermées |
| `bodycam` | UE5 (repack, SOVEREIGN) | 56 | Stack d'immersion (5 couches), ALS, entrées, réglages, audio spatial, taxonomie | Blueprints non lus ; repack, pas de copie retail vérifiée ; pas de runtime |
| `death-stranding-2` | Decima 1.10.89.0 | 63 | Progression/cargo/likes, rendu/atmosphère/climat, structures, 55 exports HTN | Installation Steam émulée → **droits bloqués** ; noms seulement pour beaucoup |
| `delta-force` | UE5 1.102.37112.74 | 108 | 265 240 symboles : 4 frameworks paramétrés, IA, véhicules, UI, contrat protobuf, animation (PoseSearch/IK) | Paks Oodle fermés, Lua retiré, valeurs obfusquées |
| `delta-force-mobile` | UE4 vendor fork Android 1.202.37119 | 17 | Découpage mobile, services/UI/audio | Monolithe strippé, index pak fermés |
| `farlight-84` | UE4 vendor fork Android 2.11.0 | 13 | Packaging mobile, stack RTC, météo par champ de vent | Index chiffrés, pas de gameplay |
| `gta-v` | RAGE Gen9 1.0.1158.16 (repack, override) | 12 | Grammaire météo/LOD 6 niveaux/streaming par noms | **Provisoire** (repack, index RPF chiffrés) |
| `inzoi` | UE5.6.1 + BlueClient | 38 | Interpréteur conditions/actions (Lua), LOD de simulation, boucle PNJ locale | Index chiffrés ; natif bloqué ; valeurs non observées |
| `mirrors-edge` | UE3 DICE (GOG 1.0.1.0) | 69 | **Référence la plus profonde** mouvement/collision/animation : 51+24 moves, trace unique, rig/bones/clips/IK/notifies, corps 1P, caméra swan-neck, tuning verbatim | Corps de fonctions virtuelles et couche script `TdGame.u` non lus ; comportement runtime non mesuré |
| `motogp-25` | UE5 + Ignition | 42 | Simulation moto paramétrée, règles, rendu/audio, graphe FSM | Noms/paramètres de données fermés, pas de runtime |
| `rainbow-six-siege` | AnvilNext 2.0, build 26619377 | 6 | Frontière `.UBX1` ; **spec de lean comportementale/inférée** | Aucun plaintext gameplay : la spec lean est une reconstruction, pas les valeurs du jeu |
| `road-to-vostok` | Godot 4.6.1, build 22286617 | 0** | Étude historique PCK/scripts d'un projet Godot : architecture, persistance, audio, inventaire, **MultiMesh 600–813 lots / 46k–60k instances**, mécanismes de perf | **Étude historique agrégée** (pas de re-vérification runtime) ; aucun FPS mesuré ; réutilisation non établie (**preuves dans `evidence/derived-evidence.json`, pas `claims.jsonl`**) |
| `rob-run` | Unity IL2CPP v39, build 26866884 | 11 | Rôles/crime/économie, liens IL2CPP, schémas mouvement/prédiction, **valeurs scalaires de vue d'arme** (46 armes) | Client seul ; pas de runtime ; EAC non touché |
| `rogue-company` | UE4 shipping, EAC | 31 | Dodge roll = mode de mouvement custom, 5 timers, courbe, sélecteur direction→montage, timeline caméra | **Natif bloqué** (OOM Ghidra) ; clips et valeurs dans les paks |
| `sons-of-the-forest` | Unity 2022.2.16f1 IL2CPP v29, build 20228174 | 38 | **Construction libre + plans, graphe d'appuis typé, grille de coupe, cycle de vie du bois, sauvegarde** | Aucune observation runtime ; valeurs/ordre des cascades inconnus ; armes/rig non analysés |
| `subnautica-2` | UE5 + UWE, build 131439 | 40 | **Contenu comme bundles de data assets**, construction par cellules/brosses + légalité énumérée, énergie/inondation, écologie/stimulus | Noms de données et structure ; payloads/valeurs fermés |
| `the-finals` | UE5, build 27189843 | 13 | Frontière de protection ; **modèle de mesure du feel** + kit outillé ; prémisses publiques (serveur autoritaire) | Code gameplay illisible ; **aucune constante** de mouvement/tir/caméra |
| `titanfall-2` | R5 v2.0.11.0 (repack, `server.dll` signé) | 47 | **Algèbre/ordre du mouvement, valeurs ConVar, wallrun/grapple/slide/mantle, schéma class-settings, armes** | Repack (retail recommandé pour offsets) ; friction au sol ouverte ; gardes de state machine non tracés ; valeurs 2016 à ne pas copier |
| `valheim` | Unity 6000.0.85f2 Mono, build 27032906, v1.0.32 | 20 | **Placement `snappoint`, pipeline de validation, propagation scalaire de support, ressources/stations, ZDO/réseau propriétaire-local** | Reconnaissance statique ciblée ; prefabs/valeurs/runtime non observés ; U04/U05/U08 non investigués |

## 3. Références distantes (92 dossiers)

Liste exhaustive et statut de chaque référence :
`REA-Game:research/reference-games/index.md` ; couverture 36 domaines :
`REA-Game:research/domain-coverage-matrix.md` (snapshot 88 références du
2026-12-04, à ne pas confondre avec les 92 dossiers présents). Tous les dossiers
sont **source-first ciblé** ou **documentation publique** : aucun n'est une
architecture complète du jeu ni une validation runtime.

| Grappe | Références utiles à Ostravon (échantillon) | Usage typique |
| --- | --- | --- |
| Moteur, rendu, pipeline, outils | Godot Engine, Terrain3D, Godot Voxel Tools, Jolt Physics, Bullet Physics, meshoptimizer, FastNoise2, Filament, bgfx, glTF Transform, OpenUSD, SDL3, RmlUi, RenderDoc, Tracy, Perfetto | Comportements natifs Godot, terrain/LOD, physique, formats d'assets, observabilité |
| Animation, personnage, mouvement, caméra | ozz-animation, Motion Matching, O3DE, SimpleFPSController, OpenJK, Apex Legends (public), Warframe (public), Xonotic (public), Unreal GAS, OpenSpades, RVO2 | Échantillonnage/transitions, blending, contrôleur FPS, caméra Tierce personne, prévisibilité |
| Monde, terrain, écologie, simulation, construction | Luanti, OpenMW, Cuberite, Minetest Game, No Man's Sky, Pioneer, Eco, Thrive, Factorio, Satisfactory, OpenTTD, Widelands, Space Station 14, Barotrauma, FlightGear, OpenFOAM, Project Chrono, BeamNG.drive, Dwarf Fortress, OpenRCT2, 0 A.D., OpenClonk, Rust | Streaming de cellules, génération, écologie, réseaux logistiques/énergie, sites de construction, politique d'autorisation |
| Inventaire, économie, société, persistance | BitCraft, TrinityCore, Albion Online (public), EVE Online, PlanetSide 2, Star Citizen, SpacetimeDB, Nakama, OpenSimulator, Guild Wars 2, AzerothCore, OpenRSC, /tg/station, Unciv, Cataclysm DDA, Flare Engine, Ink, Yarn Spinner | Identité persistante, transactions, juridictions, progression, narration/dialogue |
| Réseau, autorité, serveur, audio voix | Quake III, Unvanquished, Veloren, Netfox, Ryzom Core, OpenRA, GameNetworkingSockets, Mumble, Microsoft Orleans, Open Match | Commandes/prédiction/réconciliation, interest management, files bornées, voix spatiale, ordonnancement serveur |

## 4. Domaines transverses déjà synthétisés dans REA-Game

`AI`, `Audio`, `Climate`, `Content`, `Economy`, `FPS`, `Gameplay`, `Input`,
`Netcode`, `Performance`, `Rendering`, `Runtime`, `Session`, `Vehicles`,
`World simulation` (`REA-Game:research/systems/README.md`). Pour une mission
Ostravon, lire d'abord la **fiche domaine** du Knowledge Bridge, puis seulement
la synthèse transverse ou le dossier de jeu qu'elle cite.

## 5. Recherches sans information exploitable pour un domaine

Voir `GAPS.md` §3 pour la liste détaillée (performances U33 partout, rig/Apex
non détaillé, The Finals/ARC/R6 gameplay protégé, etc.).
