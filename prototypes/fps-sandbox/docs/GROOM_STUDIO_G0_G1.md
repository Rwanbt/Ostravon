# Groom Studio — première qualification G0/G1 et primitives G2

Issue #65, base commune 7de28ab, branche feat/groom-studio. Ce rapport ne valide pas un moteur de production. Aucun changement dans les modules animation, contrats communs, GLB, registre partagé des tests ni presets d'export. Le laboratoire de revue est temporairement sous labs/character_lab/scalp_review/ pour hériter des exclusions d'export existantes ; ce n'est pas le futur atelier définitif.

## G0 — candidat TressFX-Godot

Source isolée : https://github.com/ismailivanov/TressFX-Godot/tree/a5cc2b133370154723ce97f6dbfd3b4b9815a3fd ; référence AMD HEAD observée ba0bdacdfb964e38522fda812bf23169bc5fa603. Licences MIT du port et des algorithmes AMD, notice godot-cpp MIT. Assets de démonstration sous licences distinctes, aucun repris. Le test utilise le binaire debug Linux fourni dans le dépôt épinglé (SHA-256 2c6d5850a2c162aff3923fe5372d6aca0387c37dfab9dc65be062c950fb5fdc4) dans un projet isolé. Pas de reproduction de la compilation ni de preuve de correspondance source/binaire. Import du projet amont avec erreurs de textures de démo sans incidence constatée sur le fixture synthétique ; le fixture lui-même démarre en Forward+ sans erreur. Aucune extension installée dans Ostravon.

Le code src/tressfx_hair.cpp expose capture_positions/get_captured_positions et set_tfx_path qui appelle _reload (libération GPU, suppression mesh puis reconstruction). Les paramètres physiques sont modifiables sans rechargement. Pas d'API publique de modification des positions de repos en mémoire identifiée ; export .tfx nécessaire. La topologie exige 4/8/16/32/64 points par guide, avec padding par groupes (64 guides réels deviennent 128 dans ce test). Le solveur est exécuté à chaque frame, dt plafonné à 50 ms, sans pas fixe propre. Colliders fermés SDF, paramètres uniformes par nœud, transparence sans OIT, pas de deep shadow map. Forward+ testé ; Mobile non qualifié, Compatibility/iOS/web non pris en charge par ce port. Aucune validation Windows, macOS, Android, autre GPU ni foule.

### Fixture commun

Godot 4.7.2, RTX 3060, Linux. 64 courbes horizontales, 16 points, longueur 0,24 m, deux premiers points fixes, gravité 9,81 m/s², 240 frames à 60 Hz. CPU : deux sous-pas, 16 itérations, contraintes XPBD de distance et distance entre seconds voisins (approximation de bending), damping 8/s. GPU : un pas/frame, réglages initiaux 16 itérations de longueur, 4 locales, stiffness locale 0,2, globale 0 ; ajustés 32/8/0,7/0. Damping GPU 1-exp(-8/60). Aucun collider dans ce test. Les modèles de rigidité ne sont pas équivalents ; les métriques comparent les résultats de la même géométrie et non une calibration exhaustive.

| Mesure | CPU | GPU initial | GPU ajusté |
|---|---:|---:|---:|
| Erreur segment RMS (%) | 0,9645 | 10,0249 | 2,6748 |
| Erreur max (%) | 2,2844 | 21,1501 | 5,2990 |
| Déplacement racine (mm) | 0 | 0 | 0 |
| Angle max (degrés) | 52,72 | 83,86 | 41,80 |
| Retombée moyenne (m) | 0,2224 | 0,2385 | 0,2007 |

CPU p50/p95 du solve seul : 46,85/51,76 ms (180 frames après chauffe). GPU p50/p95 de soumission CPU : 0,066/0,087 ms et 0,048/0,085 ms, pas le temps GPU. Rechargement de courbes de 12 cm : 4,94/4,90 ms de soumission, métriques mesurées après 10 frames + attente readback, donc transitoires (max 46,65/22,04 %). Ne pas comparer ces timings comme une accélération GPU complète. Le CPU passe les cibles de longueur sur ce seul cas, TressFX échoue même ajusté. Les tests CPU couvrent déterminisme, déplacement des racines et collision ponctuelle sphère ; les intersections de segments et les collisions dynamiques restent à traiter.

Décision provisoire : conserver le CPU comme oracle expérimental, ne pas intégrer TressFX avant calibration, tests de collision et édition dynamique, mesures GPU réelles et qualification des plateformes. Ne pas adopter le CPU GDScript comme solveur de production (coût trop important).

### Reproduction

Depuis prototypes/fps-sandbox :

```sh
godot --headless --script res://tools/human/groom/probe_cpu.gd
```

Dans un clone isolé de TressFX-Godot au commit épinglé, copier solver_fixture.gd et probe_tressfx.gd sous tools/human/groom/ (conserver chemins res://), importer en Forward+, puis exécuter :

```sh
godot --rendering-method forward_plus --fixed-fps 60 --resolution 640x480 --script res://tools/human/groom/probe_tressfx.gd
godot --rendering-method forward_plus --fixed-fps 60 --resolution 640x480 --script res://tools/human/groom/probe_tressfx.gd -- --tuned
```

Isoler XDG_DATA_HOME, aucun bench GPU simultané. Pour une qualification de distribution, reconstruire le natif depuis les sources épinglées.

## G1 — implantation candidate, non approuvée artistiquement

Délimitation conservative par profil de ligne capillaire en fonction de l'azimut dans l'espace anatomique neutre, avec exclusion latérale des oreilles. Sélection exclusivement sur triangles canoniques entièrement autorisés, contrôle supplémentaire de chaque position échantillonnée, espacement minimal 3,5 mm. Ce n'est pas encore un masque peint/validé par un artiste, et les tempes/favoris sont volontairement conservateurs. La table scalp_roots_v1.json contient 768 identifiants stables, indices de triangles et poids barycentriques ; aucune réinterprétation des indices V7. Empreinte SHA-256 du tableau de sommets neutres et indices : 63bda3a074218063f9e5649c798d3547c08046778352427a736bedb21455a8ce. SHA-256 du JSON : 61df8310e33917aa711a14afa3ad20cb675d0c30d75abe2651d0f4757229ae9a. Un import dont l'ordre ou les coordonnées changent est rejeté ; portabilité des indices entre OS/imports à qualifier. Les positions et normales sont recalculées depuis les véritables triangles morphés du corps, sans duplication des 294 tableaux de cibles.

735/2200 racines candidates V7 sont hors de la nouvelle délimitation, contre 0/768 pour la nouvelle table. Ce nombre ne représente pas uniquement des racines sur le front. Le minimum Y des racines frontales centrales est 1,61017 m en neutral. Les morphologies courte/large, grande/tête raccourcie et genre -0,7/tête étroite gardent les mêmes indices et des normales finies. Les captures montrent la ligne frontale dégagée ; validation humaine de la forme et des zones temporales encore requise.

Le laboratoire affiche les racines et 192 guides (sous-échantillonnage diagnostic), vues face/profil/arrière/dessus, orbite/pan/zoom, trois morphologies, longueurs 12/24/40 cm et directions de coiffage. Lors de la revue visuelle, le corps disparaissait pour height=0,8 et les yeux/sourcils pour height=-0,8 ; les limites de visibilité conservatrices custom_aabb sur les cinq meshes de la scène de revue rétablissent le rendu. Contournement de laboratoire uniquement, pas de fix du rig ni preuve de cause interne exacte ; informer #64. Les neuf captures finales sont sous build/human/groom-g1/qualified-previews.

## Début G2 — courbes et repères

GuideCurve conserve les longueurs de chaque segment, ancre les deux premiers points et modifie les directions successives avec limite de virage (55° dans le test de guides lisses). Initialisation continue de la normale vers la gravité, sans saut arc/queue. CurveFrames transporte le repère par rotation minimale entre tangentes, plutôt que recalculer la normale de carte depuis la normale initiale. Les tests de 20 courbes de 2,5 à 40 cm, chacune peignée successivement dans 5 directions, passent les contraintes de longueur, racines et absence d'inversion. L'aperçu montre des lignes, pas un rendu de cheveux : la collision de courbes, les textures 1–4C, la sérialisation des courbes et l'édition locale transactionnelle restent à réaliser. Le solveur dynamique CPU n'est pas encore connecté à ce laboratoire. Le backend V7 n'a pas été remplacé.

## Commandes de revue

Depuis prototypes/fps-sandbox :

```sh
godot res://labs/character_lab/scalp_review/scalp_review.tscn
godot --headless --script res://tests/human_groom_scalp_test.gd
godot --headless --script res://tests/human_groom_curves_test.gd
godot --headless --script res://tests/human_groom_solver_test.gd
```

Pour régénérer la table, définir OSTRAVON_SCALP_OUTPUT vers un nouveau fichier absolu et lancer export_scalp_roots.gd ; comparer l'empreinte avant toute substitution du canon. Le registre partagé des tests n'est pas modifié ; intégrer les nouvelles suites à la prochaine PR dédiée. Ne pas publier ni fusionner avant revue.
