# Groom Studio — lissage, volume et peau animée de référence

## Outils de forme
Trois pinceaux locaux ajoutés : Lisser (moyenne pondérée des tangentes dans une fenêtre de longueur d'arc), Volume + (rotation progressive vers la normale folliculaire), Volume - (rotation vers le plan tangent, pas vers l'intérieur de la peau). Un passage modifie une seule fois chaque guide touché, mais peut révéler d'autres guides. Pinceaux avec influence, occlusion, undo/redo. La topologie, les deux points d'ancrage et chaque longueur de segment sont conservés. Le volume transporte la partie distale par rotation, donc conserve ses angles de boucle au-delà de la zone de raccord.

821 assertions géométriques sur dix textures; 562 assertions du laboratoire intégrant les outils et le diagnostic de peau animée. Pas de garantie générale de non-pénétration des formes sculptées; le lissage modifie intentionnellement les courbures. Le pinceau Boucler et les métadonnées de texture locale restent à définir afin que la pousse respecte une coiffure mixte sans écraser ses courbes.

## Cache exact de contacts
Cache borné à un sous-pas : réutilisation des requêtes identiques, borne inférieure de distance non signée par inégalité triangulaire, borne supérieure issue du point de contact précédent, certificat de non-traversée lorsque la somme des bornes de distance aux deux extrémités excède la longueur du segment (marge numérique). Aucune approximation de signe ni suppression de la mesure indépendante après solve. Pas de cache entre deux géométries.

A/B identique sur cinq fixtures, 60 sous-pas chacune :

| Cas | P95 sans cache | P95 avec cache |
|---|---:|---:|
| 1 x 6 cm | 12,475 ms | 11,766 ms |
| 1 x 32 cm | 81,422 ms | 53,130 ms |
| 4 x 32 cm | 268,093 ms | 151,870 ms |
| Pénétration volontaire | 6,452 ms | 6,629 ms |
| Morphologie, 1 x 6 cm | 13,379 ms | 11,606 ms |

Toutes les empreintes SHA-256 des trajectoires sont identiques. Quatre guides longs : 174724 -> 53120 requêtes exactes (-69,6 %). Répétition finale p95 142,139 ms sur quatre guides, mais pas de budget temps réel. 1186 assertions du solveur statique après neuf cas supplémentaires de sécurité du cache. Les gates d'origine restent inchangées. Logs build/human/groom-g2g3/static-opt-{cached,uncached,final}.log.

## Peau animée CPU de référence
Reconstruction des positions par skinning linéaire à partir des poids, indices et inverses de bind du vrai Skin et des morphs; BVH refitté de bas en haut sans changer les triangles ou les 8191 nœuds. Les racines barycentriques sont évaluées sur ces mêmes triangles. La révision de géométrie invalide les états obsolètes; rejet des rest/morphs incompatibles et des requêtes sur surface invalidée. Signe local, pas de SDF global ni de CCD.

Test human_groom_posed_surface_test : 229 assertions; 4 morphologies x 3 poses (0, +35, -60 degrés de tête, cou 12 et bras 25 degrés pour poses non neutres). 174204 sommets et 9216 racines/normales concordants avec calcul indépendant sur skeleton global et bind. Écart max du raccourci rigide tête seule 29,481 mm. Même au repos, skinning réel peut différer de l'implantation non skinnée jusqu'à 0,033 mm. 6912 sondes signées scalp conformes; 1152 traversées entrantes, zéro fausse traversée sortante; 60 requêtes corps/bras/jambes concordantes. Oracle exhaustif : erreur distance max 0,000175 mm, traversée max 0,00000237 mm. Refit 26–32 ms, recalcul des contacts 80–140 ms, ensemble 106–168 ms par pose, avant solve. Validation CPU mathématique, non vérification GPU du rendu. Jusqu'à 10 faces à orientation incertaine dans les poses extrêmes hors scalp échantillonné.

Le laboratoire dispose du choix Surface réelle (manuel), puis Peau animée (diagnostic). Un guide, bouton Avancer de 1/60 s, rotation de tête facultative. BVH dédié distinct de celui du pinceau. Les modes repos, animé, capsules sont séparés. Affichage des temps de refit, de préparation des contacts, de racines, de solve et total. Deux sous-pas évalués contre la dernière pose figée, pas de collision continue entre poses. Aucun engagement production. Une fenêtre Godot déjà ouverte doit être relancée.

## Qualification du solveur animé
69 assertions sur 12 poses successives, un guide 6 cm, root 572 choisi pour maximiser l'écart réel/rigide à 0,45 rad (11,7884 mm). Déplacement racine 19,1956 mm, erreur d'ancrage ~0,000000116 mm. Pic erreur max/RMS longueur 0,002207 % / 0,000854 %, profondeur locale et traversées libres observées nulles, jusqu'à 8 points hors bande (0 au final), aucun plafond atteint. P95 : refit 38,894 ms, contacts 101,840 ms, racines 0,055 ms, solve 25,000 ms, total 155,081 ms. Test des révisions obsolètes et séparation des modes, document inchangé. Ce petit cas ne valide pas les cheveux longs animés. Test permanent human_groom_posed_dynamics_test.

## Suite
Optimiser le contact animé à partir d'une représentation de surface locale, mesurée contre cette référence CPU, avant choix GPU. Les modes analytiques restent utilisables. Qualification de l'éditeur et des poses à poursuivre, boucles locales et groupements, densification, shading, LOD et mobile. Pas de validation artistique générale, de CI complète ni de fusion de code; chantier animation non modifié. Les tests de diagnostic et les mesures de temps de calcul ne constituent pas une mesure de frame-time du jeu.
