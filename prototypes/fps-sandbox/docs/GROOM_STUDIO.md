# Ostravon Groom Studio — plan d'ingénierie et de qualification (#65)

## Finalité, périmètre et anti-objectifs

Créer un atelier de coiffage réellement manipulable pour reproduire une coiffure personnelle : implantation crédible, types 1/2A–2C/3A–3C/4A–4C, épaisseur, densité, poids, tenue, boucles, retombée, barbe/moustache et styles attachés. L'éditeur agit sur des courbes persistantes et non sur les triangles. La physique est indépendante des données et de l'éditeur. Référence UX : Hairdresser Simulator (GameFormatic), dont le solveur propriétaire n'est pas connu; référence d'outils de courbes : Blender. Ne pas reproduire de ressources, code ou UI propriétaires. Ne pas prétendre avoir rétro-ingénieré le jeu. La production de personnages FPS, hitboxes et animations appartient à #64 ou à l'intégration ultérieure. Contrats et propriétés de fichiers : ADR-0009.

## Baseline V7 à préserver et reproduire

`godot --headless --path prototypes/fps-sandbox --script res://tools/human/groom/measure_legacy.gd` (depuis racine). Les profils de test lisses denses à 2075 racines ont donné :

| Cas | Guides tournant ≥80° | Inversions de cartes | Ratio segments >4 | Angle max | Ratio max |
|---|---:|---:|---:|---:|---:|
| Défaut | 0 | 0 | 0 | 11,1° | 1,4 |
| Long | 14 | 67 | 0 | 133,5° | 3,0 |
| Pinceau | 84 | 117 | 57 | 167,1° | 10,9 |
| Sculpture | 159 | 207 | 188 | 165,6° | 48,0 |
| Retombée avant | 519 | 274 | 374 | 173,0° | 446,1 |

Ces chiffres sont une mesure des centres de cartes du générateur existant, non une évaluation physique du cheveu. Les angles extrêmes naturels d'une boucle très serrée exigent une métrique distincte. Causes : arc/retombée à raccord abrupt, projections ponctuelles, absence de conservation de longueur, repères de cartes instables, racines définies par coordonnées approximatives. Le front doit être qualifié par un masque anatomique (distinction racine/cheveu qui recouvre), et non par un seuil de hauteur global.

## Architecture cible : ports à ajouter seulement lorsqu'un consommateur existe

`groom/data/` : document versionné, identifiants de follicules et guides, seeds stables, longueur physique en mètres, points de contrôle de repos en espace local du follicule, rayon/type/pigmentation, contraintes d'attache et groupes; hash/version du canon, de la table et du générateur. Ne stocker ni triangles, ni état GPU, ni pose courante. Limites de nombre de guides/points et taille de fichier; validation des valeurs finies, références, domaines, migrations et déterminisme. Stocker un style de base + modifications compactes si suffisant; courbes explicites si l'édition non reproductible le nécessite. Évaluer format binaire quantifié ou JSON compact seulement à partir de mesures. V7 doit rester chargeable et clairement identifié; ne jamais convertir silencieusement un ancien indice en nouvelle racine.

`groom/anatomy/` : zones cuir chevelu/barbe/moustache, repères anatomiques, UV/mask validé, attachement barycentrique canonique, direction de pousse, projection surface/distance signée et transfert par morphs. Masques peau/racines issus d'une seule source. Pas de dépendance directe aux fichiers d'animation. Collision approximative analytique puis SDF/maillage qualifié; pas de projection indépendante de points qui étire la courbe.

`groom/curves/` : guide réel et longueur d'arc de repos, rééchantillonnage uniforme, interpolation continue (Hermite/cubic avec garde sur les sur-oscillations), transport parallèle/repères stables, génération des fibres suiveuses. Courbure naturelle basée sur type/rayon/pas/rétractation; type et style indépendants. Distinguer épaisseur de fibre et largeur de carte; poids/rigidité en unités ou paramètres relatifs documentés. Les guides sont peu nombreux; les fibres visuelles ne sont pas toutes simulées.

`groom/editing/` : commandes transactionnelles (sélection, peigne, saisir, couper, tondeuse, pousse, lissage, boucle, volume, regroupement, ancrage), masque de sélection par groupe et profondeur, falloff, maintien des racines et longueurs sauf outils explicitement coupe/pousse. Une action = un undo/redo; limite mémoire; transactions annulables, preview interactive puis commit; pas d'accès aux ressources GPU depuis les commandes. Évaluer outils par résultat mesuré, pas nombre de sliders.

`groom/simulation/` : solveur reçoit guides de repos, paramètres, colliders dérivés de `HumanPoseFrame`, dt fixe et pose du corps. Sortie : positions simulées en espace local, sans réécrire DNA. Le port backend existant sera la composition; un port interne solveur n'est ajouté que lorsque deux solveurs sont effectivement comparés. CPU de référence déterministe (XPBD/PBD à contraintes de distance et de courbure, racines cinématiques, sous-pas, friction et collisions); GPU candidat TressFX, sans supposer la compatibilité des données. Repos coiffé + relaxation/gravité, transitions sans téléportation; détection des dt invalides et grosses téléportations; limite de sous-pas. Départ arrêté, mouvement de tête, course, saut, chute, vent, eau/casque plus tard. Collision tête/visage/oreilles/cou/épaules; auto-collisions/clumping seulement après mesure. Ne pas coupler à la physique autoritaire du jeu.

`groom/rendering/` : interpolation des guides en fibres/cartes; shading anisotrope, couverture fine, variation de teinte, gestion des ombres et transparence; repères transportés, normals tangentes et UV cohérents. Comparer fibres GPU proches et cartes LOD distantes à partir des mêmes courbes; rendu scalp/follicules compatible masque. Pas de nouvelle géométrie CPU intégrale à chaque frame; mettre en cache topologie et buffers. LOD par distance/taille écran, hystérésis, freeze/simulation de proximité, pas de guide individuel sur mobile bas de gamme. Ne pas faire dépendre la sérialisation des formats TressFX/Blender/Unity. Aucun code natif installé dans la branche commune sans preuve.

`labs/groom_studio/` : viewport partagé, sélection région/layer/guide, rayon écran ou en mètres clairement indiqué, surbrillance et curseur de pinceau, actions directes. Clic gauche outil; clic droit orbite libre; milieu pan; molette zoom; top/bottom/face/profil/arrière; F cadrage; Ctrl+Z/Ctrl+Shift+Z. Afficher les mesures/axes avancés seulement en mode expert, presets optionnels et naturels indépendants. Touch : orbit/pan/zoom et outil par gestes distincts (à concevoir et qualifier), clavier/manette et accessibilité des boutons. L'éditeur ne connaît pas les détails internes du solveur.

## Lots ordonnés et portes de sortie

### G0 — qualification des solutions (spikes jetables)

- Épingler commit, licence, provenance, dépendances, API, versions Godot et compilation du port https://github.com/ismailivanov/TressFX-Godot et de la référence https://github.com/GPUOpen-Effects/TressFX. Auditer source et fichiers licence réels, pas seulement README. Construire dans un worktree `experiment/groom-tressfx` ou dossier build isolé; ne jamais modifier `project.godot` partagé ni installer de binaires inconnus dans la branche commune. Tester sans backend et sans GPU. Mesurer import de guides personnalisés, remplacement de coiffure à chaud, édition de longueur/topologie, attachement au rig, collisions et rendu. Mesurer CPU/GPU/mémoire/draw calls sur RTX 3060 12 Go et 4070 Laptop 8 Go, Linux et Windows; Android/iOS/macOS restent des portes distinctes. Si API ne permet pas l'édition dynamique, évaluer adaptateur ou garder seulement rendu/simulation runtime; si licence, portabilité ou stabilité insuffisantes, rejeter. Pas d'engagement sur TressFX avant ADR de sélection. CPU référence toujours disponible.

### G1 — implantation anatomique (bloquant avant tout rendu)

- Peindre/délimiter cuir chevelu canonique sur maillage réel et vérifier par vues face/profil/dessus/arrière; définir tempe, ligne frontale, favoris, nuque et cheveux facialement indépendants. Protéger front/sourcils/yeux/oreilles et autres zones non scalp. Distinguer masque de racines et couverture de fibres. Échantillonner barycentriquement seulement dans triangles autorisés; vérifier masque et empreinte. Qualifier morphs neutre, tailles extrêmes, tête large/étroite, mâchoire, genre/poids. Zéro racine hors masque approuvé; pas de marque de peau provenant d'une zone interdite. Ne pas réutiliser les anciens IDs pour une nouvelle table; migrer géographiquement si possible, sinon conserver le V7 et expliciter incompatibilité.

### G2 — courbes et contraintes statiques (bloquant avant outils)

- Générer 10 textures de référence + cheveux longs, courts, frange, raie, barbe et moustache. Interpoler trajectoire continue; solver conserve longueur segmentaire avec bending et racine fixe. Tester que peigne et saisie ne changent pas la longueur et que coupe/pousse le font exactement. Tests : données non finies rejetées, positions finies, tangentes continues, UV/frames sans inversion, longueur, pénétration, aller-retour et déterminisme. Cibles initiales de laboratoire à ratifier sur fixtures : déplacement racine ≤0,1 mm, erreur longueur RMS ≤1 % et max ≤3 % (hors coupe), aucune inversion de carte pour une trajectoire lisse, aucun virage ≥80° des guides lisses sous les 5 scénarios V7, pas de segment nul. Pour boucles/coils, comparer à courbure cible et contrôler échantillonnage plutôt qu'interdire la courbure. Fixer un seuil de pénétration (p.ex. ≤2 mm hors ancrage) et mesurer violations segmentaires, pas seulement sommets. Documenter les contre-exemples, ne pas déplacer les seuils pour faire passer.

### G3 — moteur physique indépendant

- CPU de référence, cas unitaires corde pendante/chaîne fixée/obstacle/rotation brusque, dt et sous-pas reproductibles, conservation, amortissement et pas de dérive. Brancher collisions et pose frame; comparer GPU candidat sur mêmes courbes, mêmes paramètres/scénarios et limites. Vérifier la mèche retombe naturellement dans le vide, glisse sur l'épaule, ne s'étire pas et ne colle pas au front. Départ/arrêt, reset, morph refit, changement de LOD; mesure de pénétration, erreur de longueur, jitter au repos, temps de stabilisation, latence frame. GPU peut avoir non-déterminisme visuel; identité et données restent déterministes. Définir règle de comportement dans l'eau, vent et tête très rapide dans un lot ultérieur, ne pas simuler sur serveur.

### G4 — éditeur de coiffage

- Ajouter les outils par ordre : sélection/peigne/saisie, coupe, pousse, lissage/boucles/volume, groupements; chaque outil a un contrat d'effet et un test d'annulation. Navigation libre dès le premier lot. Tester zoom/pan/rotation sans modifier la coiffure et sélection respectant l'occlusion; vérifier accès au dessus/arrière. Qualification UX à 1152×648, 1280×720, 1920×1080; pas de débordements, gestes concurrents, focus perdu. Créer 5 coiffures de référence par manipulation réelle sans changer d'asset et sans axes XYZ imposés; enregistrer/recharger et comparer courbes/rendu. Revue humaine avant enrichissement.

### G5 — qualité artistique

- Maîtriser silhouette, densité, implantation/duvet, variation des mèches, curls réalistes, éclairement sous plusieurs environnements, ombres de peau, transparence, brillance anisotrope et stabilité temporelle. Capture à cadrages/éclairages fixes (front/profil/dessus et mouvement). Tresses, queues, chignons, locks comme contraintes/guides/groupements persistants, non presets verrouillés; mesurer et qualifier l'un après l'autre. Barbe et moustache disposent des mêmes primitives appropriées; contours précis, sous-masque, forme et orientation. Les presets sont des recettes de départ éditables; aucun gain de qualité déclaré sur les seules assertions géométriques.

### G6 — MMO, mobile et intégration

- Matrice de référence : 1, 10, 25, 50 personnages visibles (proches/mi-distance/lointains), caméra fixe puis mouvement, mêmes résolutions et qualité, 30 s après chauffe, au moins 3 répétitions; p50/p95/p99 frame time CPU/GPU, VRAM/RAM, temps d'édition et reconstruction, triangles/draw calls et taille DNA; isoler coût du corps et du groom. Cibles expérimentales à ratifier : édition à 60 FPS à 1080p sur les 2 PC en solo, p95 coiffage ≤16,7 ms ou feedback de preview léger, profil MMO à 60 FPS avec coût groom plafonné et LOD/hystérésis; mesurer d'abord le budget de scène disponible, pas supposer qu'un triangle = coût constant. Baseline V7 max théorique 683520 triangles avant filtre, inadapté à un MMO. Cap guides simulés, fibres interpolées, mesh LOD et extinction progressive; mobile sans backend GPU via cartes statiques/animées simples. Réseau : identité/version et hash de ressources partagées, pas streaming de fibres ni état physique; serveur valide taille/bornes/types et ne simule pas de cheveux. Réactiver exports humains uniquement avec intégration approuvée. Aucun remplacement FPS avant #64 et #65 qualifiés, animation et collisions/hitboxes indépendantes des effets cosmétiques.

## Coordination et expérimentation

Depuis le dépôt principal et une fois #63 effectivement fusionné :

```sh
git fetch origin dev
git worktree add ../Ostravon-animation -b feat/human-animation origin/dev
git worktree add ../Ostravon-groom -b feat/groom-studio origin/dev
```

Sous Linux, isoler les sauvegardes par `XDG_DATA_HOME` dédié lors des expériences et utiliser `build/human/<lot>/` pour rapports. Sous Windows, suivre le runner PowerShell et isoler `user://` conformément au runner. Ne pas lancer deux benchs GPU simultanément. Conserver source, commande, commit, version Godot, matériel, paramètres, preuves et résultat négatif. Les prototypes natifs temporaires restent hors de `dev`; une ADR spécifique choisit le solveur après preuve. Toute évolution du contrat se fait avant les changements consommateurs, dans une PR commune. Registre tests/scenarios et export presets modifiés par l'intégrateur en fin de lot, sans supprimer les tests existants. #64 et #65 peuvent avancer sans s'attendre, sauf changement canonique explicite.
