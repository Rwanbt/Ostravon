# Groom Studio — optimisation des reconstructions CPU

## Noyau volumétrique
volumetric_fiber_mesh.gd : interpolation avec tableaux locaux typés, émission directe des trois sommets et des 18 indices de chaque anneau, chemin sans dispersion lorsque spread=0 (mêmes appels RNG et raccourcissement terminal, pas de calcul de décalage identiquement nul). Pas de changement de nombre de côtés, de topologie, de budget, de matériaux ou de pins. Le paramètre de sortie optionnel profile:Dictionary de build sépare validation/préparation, échantillonnage/repères, allocation, émission et création ArrayMesh; upload_ms représente le coût de création de ressource côté appelant, pas un timestamp GPU. Aucune modification du résultat de build hors performances.

probe_volume_mesh_performance.gd : coiffure anatomique 192 guides, front/tempes 50/100/100, micro-mèches 50%/6mm/35%, 24576 fibres réelles; sous-ensemble des 3072 premières fibres de cette même fixture pour le petit cas, pas un nouveau sampler. Deux exécutions par densité/variation (0 ou .5), rayon40µm, même moteur headless. Une fixture supplémentaire de 48 fibres en faisceaux, dispersion non nulle, longueurs mixtes, pins et rééchantillonnage. Toutes les neuf paires ont exactement les mêmes métadonnées et SHA256 des tableaux ArrayMesh (sommets, normales, tangentes, UV, couleurs et indices). Ce test ne constitue pas une preuve d'identité sur toutes les entrées possibles.

| Fibres | Variation | CPU avant moyenne ms | Après ms | Réduction |
|---:|---:|---:|---:|---:|
|3072|0|488.974|329.454|32.62%|
|3072|.5|479.443|317.675|33.74%|
|24576|0|3691.445|2657.707|28.00%|
|24576|.5|3772.982|2619.614|30.57%|

Mesures séquentielles sur une même machine, deux répétitions seulement; pas de distribution statistique robuste. Les coûts CPU du pipeline complet incluent d'autres étapes et sont distincts.

## Cache intermédiaire
scalp_strand_preview.gd retient une seule implantation et un seul résultat réussi par étage : racines évaluées (sans bases inutilisées), expansion pré-clump, clump final. Clés exactes sérialisées des dépendances; contrôle du sampler (y compris poids régionaux), du maillage, de la morphologie/pose, courbes, pins, labels, flux/taper et réglages de regroupement. Rayon/échelle/options de maillage ne changent pas les trajectoires. Modifier le regroupement réutilise l'expansion; modifier les guides réutilise les racines si les autres dépendances restent stables. Publication uniquement après construction valide. Aucune conservation multi-coiffures; une seule instance de mesh conservée comme auparavant. Les tableaux packed partagent des données lorsque possible; au maximum deux ensembles de trajectoires pré/post-clump, bornés par 24576 fibres x 64 points (36 Mio de positions brutes cumulées si tous les tableaux sont distincts au maximum, hors dictionnaires/métadonnées et ressources). Le coût mémoire supplémentaire réel n'a pas été mesuré. Les résultats d'optique sont invalidés avec le mesh; liaison au dernier mesh conservée. Mutation RID directe exige toujours invalidate_cache(). Statistiques et retour UI des étages réutilisés. Aucun changement de document.

| Cas | Pipeline CPU (ms) |
|---|---:|
|3072 froid|1477.920|
|3072 changement rayon|352.891|
|3072 changement clump|522.251|
|3072 modification d'un guide|957.296|
|24576 froid|9431.893|
|24576 changement rayon|2711.372|
|24576 même rayon reconstruction fraîche|10069.872|
|24576 changement clump|4772.018|

À 24576, gain rayon vs oracle frais 73.07%, géométrie et métadonnées hors timings/cache strictement identiques. Changement clump : flux et évaluation sautés, nouveau clump et mesh; modification guide : expansion globale encore recalculée. La reconstruction spatiale par zones, asynchronisme et LOD ne sont pas implémentés. Ces temps ne représentent pas des FPS.

## Validation et limites
9 suites ciblées : volumetric mesh 4643, cache historique 367, nouveau stage cache 74, volumetric studio 43, micro-clump studio 18, optical studio 20, fiber filter 22, hairline studio 24, workspace 222, total 5433 assertions finales. Import Godot 4.7.2 réussi. Erreur d'indentation initiale dans le retour UI corrigée avant qualification; contrôle de volume initialement hors zone visible à 1152x648, déplacé avant les sections avancées et test relancé 43/43. L'agent délégué n'a pas pu redémarrer sa session; le cache a été réalisé directement. Aucun benchmark GPU indépendant dans ce lot, ni gain FPS, réduction de triangles, validation mobile ou animation. Les preuves CPU et empreintes sont dans build/human/groom-optimization/volume-before.json, volume-after.json et final/stage-final.log. Le coût du mesh reste plusieurs secondes à haute densité; priorité suivante : profils de densité/LOD et étude d'une reconstruction spatiale sûre, puis worker de génération avec publication sur thread principal. Code local non committé, socle 793b0e2 non poussé, aucune fusion/CI générale. Issue #69 ouverte.
