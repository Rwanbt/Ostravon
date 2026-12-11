# Groom Studio — premiers LOD de fibres anatomiques (#69)

## Contrat et intégration

`scalp_fiber_lod.gd` sélectionne des fibres **après** implantation, interpolation de flux et micro-clump. LOD 0 reste le comportement de référence ; LOD 1 conserve la moitié (arrondi supérieur) des fibres avec au plus 14 points, LOD 2 expérimental un quart avec au plus 10 points. Le plafond de points et de sommets éventuellement demandé par l'appelant reste prioritaire. Les profils ne sont pas des décisions artistiques définitives ni des distances runtime.

Sélection déterministe : toutes les fibres attachées (pins non vides), puis un représentant minimum de chaque parent canonique présent, puis remplissage par IDs croissants du sampler progressif. Les deux ensembles sont imbriqués. Aucun changement de courbes sources, rayon, largeur régionale, IDs, parents ou document ; la tessellation des fibres retenues reste celle du générateur volumétrique, avec réduction des points. Les pins restent des points obligatoires dans ce générateur. Si les obligations ne tiennent pas dans le budget ou si une fibre sélectionnée est omise par la tessellation, le profil est refusé. L'interface revient au LOD 0 lors d'une demande de profil refusée. Une modification ultérieure du document peut rendre un profil incompatible et nécessiter de revenir au LOD 0.

Le menu LOD n'est proposé qu'en aperçu de racines anatomiques. Il conserve la densité source. Les clés des caches d'implantation, d'évaluation, d'expansion et de clump restent indépendantes du niveau ; la clé du dernier mesh inclut le LOD. Le cache reste mono-maillage ; aucune collection runtime des niveaux. Le volume optique paresseux reste associé exclusivement au dernier mesh valide et utilise toutes les courbes sources (approximation de densité d'éclairage, non compensation de couverture ni rasterisation exacte). Aucun épaississement artificiel. Les diagnostics de flux et clump portent sur la source, pas le sous-ensemble rendu.

## Qualification CPU

Godot 4.7.2, vrai Groom Studio, 192 guides authored, 24 576 racines individuelles, flow 100 %, front/tempes 50/100/100, micro-clump 50 %, rayon de clump 6 mm et flyaway 35 %. Rayon nominal 40 µm, échelle 1. Deux exécutions headless indépendantes, une reconstruction froide suivie des changements de LOD (caches chauds).

| Profil | Fibres | Points max/fibre | Sommets | Triangles | Part du budget de référence |
|---|---:|---:|---:|---:|---:|
| LOD 0 | 24 576 | 16 | 1 179 648 | 2 211 840 | 100 % |
| LOD 1 | 12 288 | 14 | 516 096 | 958 464 | 43,33 % |
| LOD 2 (fibres expérimentales) | 6 144 | 10 | 184 320 | 331 776 | 15,00 % |

Aucune omission dans les trois profils. 768 parents obligatoires. Bande front/tempes : 6 410 racines de référence, 3 343 LOD 1, 1 688 LOD 2. Ceci est un décompte d'implantations, pas une mesure de couverture projetée. Temps indicatifs de la deuxième exécution : 10,50 s froid ; LOD 1 ~2,36 s, LOD 2 ~0,83 s avec cache expansion/clump. Sélection seule ~30–40 ms. Ce sont des coûts CPU de construction et non des temps de rendu par frame.

Le test `human_groom_fiber_lod_test.gd` couvre les budgets, la stabilité des IDs et l'imbrication, la conservation de la géométrie source et des largeurs, la validité des pins, les demandes impossibles, l'indépendance de l'ordre des entrées, la restauration exacte des tableaux de mesh du LOD 0 (SHA-256), la réutilisation des stages et l'invalidation du volume pour un ancien mesh. Fixture réelle attachée : 3 072 → 1 536 fibres et 71 points de pin conservés, accessoire visible, erreur d'attache ≤ 2 µm, document inchangé. 45 assertions, 0 échec. Import Godot réussi. Les UID sont inclus.

## Limites et prochain lot

Régressions sur l'état final : anatomical studio 43, volumetric studio 43, scalp preview cache 367, stage cache 74, optical studio 20. Avec la nouvelle suite LOD : 6 suites, 592 assertions réussies, 0 échec. La suite historique de cache est donc également requalifiée après les derniers ajustements des stages.

Ces LOD sont des profils manuels de fibres, pas encore des LOD automatiques de production. Le premier calcul reste dense et synchrone. La sélection conserve les trajectoires pré-tessellation et non une identité exacte des triangles simplifiés ; perte possible de détail, de couverture et de silhouette. Le LOD 2 actuel n'est pas le rendu hybride prévu. Les captures comparatives, la couverture et le scintillement en mouvement, les temps GPU, RAM/VRAM, la qualification multi-personnages et mobile restent à mesurer. La préservation de tous les pins peut rendre le budget impossible sur certaines coiffures. Le volume optique ne compense pas la baisse de couverture visible.

Prochaine étape : hair cards procédurales originales et matériau directionnel depuis ces mêmes courbes, puis profils hybrides et transitions stables. Ne pas modifier le gameplay ni les animations dans ce chantier.
