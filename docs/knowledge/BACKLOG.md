# Backlog d'exploitation hiérarchisé

État : 2026-12-18. Backlog **de connaissances** : chaque ligne est un candidat
d'exploitation des acquis REA/Ostravon, pas une obligation de développement ni
une file de WorkItems. Il ne remplace pas l'autorité de travail du projet :
tout travail actionnable devra être enregistré comme WorkItem/Issue après revue.
Les fiches détaillées (problème, fichiers, dépendances, risques, protocole) sont
dans `APPLICATION_MAP.md`.

## Légende

- **Priorité P0** — À traiter d'abord pour consolider la boucle jouable actuelle
  (récolte → construction → craft → achat/vente). Tâches de connaissance, de
  test, de mesure ou de contrat à faible risque ; aucune modification de
  gameplay n'est demandée par ce backlog.
- **Priorité P1** — Forte valeur pour les domaines prioritaires de la mission
  (construction, rigging, animation, locomotion, caméra/gun feel, récolte,
  environnement) ou préparation directe d'un chantier.
- **Priorité P2** — Long terme ; dépend de décisions d'architecture, de
  validation humaine ou de chantiers voisins (réseau d'Erwan, migration de rig).
- **Preuve** : `C` = `REA-CONFIRMED`, `D` = `REA-DECLARED`/`REA-VERIFIED_LOCAL`,
  `I` = `REA-INFERRED`, `P` = `REA-PUBLIC`, `O` = `OST-DOC`/`OST-CODE`,
  `U` = `REA-UNKNOWN`. Aucune observation runtime jeu n'existe.
- **Difficulté** : S (< 1 j), M (1–4 j), L (> 4 j) — ordres de grandeur de
  planification, non mesurés.

## Tableau priorisé

| ID | Proposition | Priorité | Impact gameplay | Impact qualité technique | Preuve | Difficulté | Dépendances | Risques | Validation nécessaire |
| --- | --- | :--: | --- | --- | --- | :--: | --- | --- | --- |
| KB-01 | Diagnostic snapping/raccords toiture P0.1.6.1 + matrice de refus | **P0** | Fiabilise la pose de toiture et les refus compréhensibles (boucle construction) | Refus structurés testables, équivalence aperçu/commit démontrée | C/D/O/U (aucune REA toiture) | S | Tests P0.1.6.1, contrat toiture non adopté ; worktree p016 | Interpréter des valeurs inexistantes ; régression visuelle/collision | Test headless des écarts/refus 26°/45°, régressions P0.1.1→P0.1.6.1, recette humaine ciblée |
| KB-02 | Identité stable + ledger de conservation (récolte→construction→craft→commerce) | **P0** | Sécurise la conservation des ressources dans toute la boucle actuelle | Base unique pour persistance, transactions et futur réseau | D/I/O | M (test/schéma) ; L (impl.) | Décisions identité/transactions (Vault) ; coordination Erwan pour #91 | Refonte transverse, duplication, régressions UI/save | Test ledger bout en bout avec refus sans effet ; EXP-HAR-03 identité sauvegarde/chargement ; revue de contrat |
| KB-12 | Contrat data-driven pour nouvel objet constructible/objet/recette | **P0** | Ajout sûr de contenus sans code métier (construction/craft) | Définitions/instances/états séparés, manifestes sans gameplay | D/O | S | KB-01, KB-02, contrats Asset Factory | Multiplier catalogues incohérents, sur-ingénierie | Test d'ajout factice (profil + item + recette) sur branche d'essai + validation JSON + ledger |
| KB-03 | Réservoir borné d'arbres récoltables + identité/persistance | **P1** | Étend la récolte au-delà de 6 arbres sans coût non borné | Budget physique maîtrisé, état par id stable, prépare le réseau | C/D/O/U (coût) | M | KB-02, KB-11, décision persistance | Coût non mesuré, artefacts MultiMesh, duplication de stock | EXP-HAR-02 lab N=12 sur 380 pins, EXP-ENV-01/03, conservation EXP-HAR-01 |
| KB-04 | Piochage pendant locomotion : masque haut du corps + clip bouclé | **P1** | Jambes libres en piochant, frappe lisible, un impact par cycle | Intégration `AnimationTree`/masque propre, fin des expédients procéduraux | O (lab acteur E), C/D (principes) | S–M | KB-05, décision événement de frappe, recette visuelle | Mains décrochées, foot sliding, double impact, licence MoCap | EXP-ANIM-01/02/03, recette humaine, régressions animation/équipement |
| KB-05 | Prise à deux mains : offsets de sockets + IK pondérée, sans réécriture des mains | **P1** | Outil tenu de façon crédible, contacts améliorés | Supprime la surcharge qui écrase la capture (écart main 93,6°) | C/D/O | S–M | KB-04, décision offsets de prise | Contacts doigts imparfaits, intersections, IK instable | EXP-RIG-02 mesures paumes/contacts sur 414 images + locomotion, recette humaine |
| KB-07 | Trace sprint→glissade, audit des tolérances d'entrée, baseline de mesure | **P1** | Transition plus fiable et compréhensible ; aucune valeur copiée | Cas limites couverts, réconciliation réseau testée | C/D/P/I/O | S (diagnostic) | Reproduire le défaut ; coordination Erwan si réseau/caméra | Régression d'une autre posture, divergence client/serveur | EXP-LOC-01 trace fixed-fps avant/après, EXP-LOC-02 rejeu réseau, EXP-LOC-03 kit de mesure, recette humaine |
| KB-08 | Contrat de composition caméra + trace de confort (préparation Erwan) | **P1** | Empêche les cumuls d'offsets incohérents (visée, glissade, lean, roulade) | Sources/priorités/bornes explicites, test de non-cumul | C/P/I/O | S | Coordination Erwan (ne pas modifier ses fichiers sans mandat) | Modifier le ressenti par effet de bord, conflits de merge | EXP-CAM-01 inventaire + test, EXP-CAM-02 trace caméra/capsule/FOV/roll, EXP-CAM-03 réglages, recette humaine |
| KB-09 | Caractérisation du gun feel + expérience opt-in pattern/ressort/index | **P1** | Lisibilité et prévisibilité potentielles du recul/spread (à valider) | Courbes mesurées, modèle de données extensible | C/D/P/O | S (mesure) / M (expérience) | Coordination Erwan ; lecture du modèle actuel | Copier des valeurs, dégrader le ressenti, conflit avec travaux d'Erwan | EXP-GUN-01 relevé sans changement, EXP-GUN-02 transitions, EXP-GUN-03 essai aveugle, EXP-GUN-04 latence |
| KB-11 | Baseline performance et densité forestière (LOD/imposteurs/budget) | **P1** | Forêt plus dense sans dégrader le jeu (à mesurer) | Baseline chiffrée, décisions LOD/instanciation fondées | D/C/U (toutes perfs) | S (baseline) / M (expériences) | EXP-ENV-01, KB-03 pour coût arbres physiques | Optimiser à l'aveugle, régression visuelle/collision | EXP-ENV-01 5–6 caméras, EXP-ENV-02 balayage ×1/×2/×4, EXP-ENV-03/04, recette visuelle |
| KB-14 | Qualification licences/provenance des sorties Animation Factory/MoCap | **P1** | Débloque l'usage serein des animations capturées | Traçabilité légale et crédits avant intégration/distribution | O/C | S | Revue humaine (Scott) ; décisions de redistribution | Publier un asset sans droits clairs, confondre licences code/poids | Tableau de licences par composant, vérification `CREDITS.md`, validation humaine |
| KB-06 | Cible de squelette Ostravon Humanoid v0.1 (Human Foundation 53 os) | **P2** | Morphologies/vêtements/PNJ à terme ; pas de gain immédiat de boucle | Un seul contrat de rig joueurs/PNJ/bots, moins d'os | C/O (coûts indicatifs) | L | KB-04, KB-05, contrat BoneMap, décision humaine | Migration large (animations, équipement, FPS, réseau), régressions | EXP-RIG-03 comparaison chiffrée Quaternius vs HF, suites fondation/rig adaptatif, recette complète |
| KB-10 | Support structurel borné à scores (expérience longue) | **P2** | Stabilité compréhensible des constructions (plus tard) | Graphe borné testable sans prétendre simuler la charge | C/D/I, aucune formule | L | KB-01, KB-02, décision de contrat support | Complexité prématurée, cascade instable, coût par passe inconnu | EXP-CON-04 coût N pièces, tests retrait/cascade sur données versionnées, revue humaine |
| KB-13 | Banc de rejeu/robustesse réseau et frontière transactionnelle isolée | **P2** | Moins de triche/désync sur récolte/construction (long terme) | Mesures de robustesse, vocabulaire unique de commandes/révisions | C/D/I/U (runtime) | M | Coordination Erwan (#91), décision d'architecture | Dupliquer transport/autorité, conflits avec travaux en cours | EXP-NET-01 sonde dégradée, EXP-NET-02 cas limites, EXP-NET-03 banc transactionnel isolé |
| KB-15 | Cadrage et évaluation isolée d'Action Forge / Mesh to Motion (non validés) | **P2** | Aucun gain revendiqué avant preuve ; prépare une future expérimentation Animation Factory | Comparaison chiffrée au pipeline RGB MoCap/retarget actuel, sans intégration | O (absence de preuve) | S (cadrage) / M (essai isolé) | Note de cadrage des porteurs, KB-14 licences, clip de référence | Outils non documentés, licences inconnues, confusion outil/preuve, régression contacts/perf | Note de cadrage signée + essai isolé EXP-ANIM-05 (même clip, métriques + recette humaine) + décision humaine go/no-go |
| KB-16 | Matériau forestier Material Maker (EXP-TECH-MAT-01, candidat) | **P2** | Améliore un besoin visuel nommé (ex. sol forestier humide/sec, boue) sans promesse de gain | Source `.ptex` reproductible, PBR/texel/répétition/VRAM mesurés | `REA-PUBLIC`/`OST-CODE` | S | Accord humain ; chantier forestier en cours terminé ; besoin non couvert par le pipeline actuel ; outil non installé | Outil supplémentaire, licence des images externes, export headless à revérifier | Protocole P4 du dossier outillage + comparaison en scène réelle + revue visuelle |
| KB-17 | Optimisation d'un seul arbre existant : LOD d'import Godot/meshoptimizer (EXP-TECH-LOD-01, candidat) | **P1** | Budget forêt sans casser la récolte (à mesurer) | LOD attribute-aware, surfaces séparées, mesures JSON avant/après | `REA-CONFIRMED`/`OST-CODE` | M | Chantier forestier en cours terminé ; ne pas modifier le laboratoire actif ; arbre de référence | Interpréter une simplification comme solution aux imposteurs/transparence/ombres ; perte de données de récolte | Protocole P6 du dossier outillage + JSON de mesures + revue visuelle + test des données de récolte |
| KB-18 | Qualification légère Blender MCP et Blender Skills (candidat, plus tard) | **P2** | Aucun gain First Playable revendiqué ; confort d'inspection/prototypage | Scripts Python headless toujours sources de vérité ; aucune dépendance runtime | `REA-DOC` | S | Scripts Blender headless existants ; besoin répété ; accord humain ; aucune installation automatique | Socket local sans auth, exécution Python, télémétrie, collections tierces volumineuses | Essai local sur copie, télémétrie coupée, mode sûr, comparaison au script headless, décision documentée |
| KB-19 | Diagnostic boucle, contact au sol et jambes figées RGB MoCap (EXP-TECH-RIG-01, candidat) | **P1** | Fiabilise la marche et le clip de minage (sans nouvelle capture) | Cause identifiée, clip corrigé/bouclé ou rejet argumenté, recette humaine | `OST-DOC`/rapport local | S–M | Accord humain ; outils déjà installés ; squelette canonique conservé | Confondre capture et validation gameplay ; poids tiers non redistribuables ; clip non bouclé/outil non tenu | Protocole P3 du dossier outillage + recette visuelle + mise à jour KB-14/provenance |
| KB-20 | Comparaison Effekseer et particules natives Godot (candidat) | **P2** | Aucun gain revendiqué avant manque VFX nommé | Particules natives mesurées, éventuel manque d'auteur documenté | `REA-DOC` | S–M | Besoin VFX concret ; aucune installation Effekseer actuelle ; accord humain | Plugin natif par plateforme, second workflow, performance inconnue | Un effet de référence identique, mesures CPU/GPU, captures, comparaison et décision |
| KB-21 | Qualification éventuelle de Waterways sur Godot 4.7.2 (candidat, basse priorité) | **P2** | Eau de rivière visuelle si le besoin est confirmé | Compatibilité 4.7.2, flow/foam, mesh, sauvegarde, coût GPU | `REA-PUBLIC` | S | Recherche eau/forêt en cours terminée ; baseline native testée ; branche Godot 4.5 | Release 2021, pas de test 4.7.2, chevauchement avec le prototype natif | Projet isolé sur copie, Forward+ D3D12, 60 i/s de référence, comparaison à l'eau native |

> **Mise à jour consolidation 2026-12-20 (V0.2).** Priorité immédiate hors
> backlog : finaliser le chantier forestier en cours, recette humaine,
> préservation des performances et sécurisation des travaux forestiers. Les
> lignes KB-16 à KB-21 sont des **candidats documentaires** rattachés à des
> factories existantes ; aucune n'est une mission autorisée. Voir
> `ROUTING_MATRIX.md`, `TECHNOLOGY_REGISTRY.md`, `PROVENANCE_REGISTRY.md` et
> `VALIDATION_V02.md`.

## Opportunités multi-systèmes (à considérer en priorité dans la revue)

| Rang | Opportunité | Systèmes améliorés simultanément | Propositions liées | Pourquoi maintenant |
| ---: | --- | --- | --- | --- |
| 1 | Identité stable + conservation transactionnelle | Récolte, inventaire, craft, construction, marchand, persistance, réseau | KB-02 (+ KB-12, KB-03) | La boucle actuelle est complète en solo mais non persistée ; c'est le socle manquant pour toute consolidation durable. |
| 2 | Couche d'action outil au-dessus de la locomotion | Animation, rigging, équipement 1P/3P, récolte, futur gunplay | KB-04, KB-05 | Une mesure locale existe déjà (main 0,04°, jambes libres) ; faible coût pour un gain transverse sur tous les outils/armes. |
| 3 | Budget forêt mesuré et réservoir borné | Récolte, environnement, performance, persistance | KB-03, KB-11 | La densité est demandée et le nombre d'arbres récoltables reste limité à 6 ; mesure d'abord, extension ensuite. |
| 4 | Mesure du feel et contrat caméra | Caméra, gunplay, animation, confort/accessibilité | KB-08, KB-09, KB-07 | Prépare les travaux d'Erwan sans les toucher ; remplace les réglages à l'œil par des traces comparables. |

## Ordre de revue conseillé (non contraignant)

1. Revue humaine des propositions `P0` (KB-01, KB-02, KB-12) : périmètre,
   décisions de contrat et coordinateur (Scott/Erwan).
2. Pour chaque proposition retenue : exécuter d'abord le protocole de validation
   (diagnostic/mesure) **sans modifier le gameplay**, présenter les résultats,
   puis décider d'un éventuel lot d'implémentation séparé.
3. Ne pas ouvrir KB-06, KB-10, KB-13, KB-15 sans décision explicite ; ne pas ouvrir
   simultanément plusieurs lots touchant le même sous-système ou les fichiers
   d'Erwan.
4. Toute nouvelle connaissance validée est reportée dans la fiche domaine
   correspondante et, si elle est générique, remonte vers REA-Game selon ses
   règles (sans références produit privées).
