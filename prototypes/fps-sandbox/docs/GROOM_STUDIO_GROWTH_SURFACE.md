# Groom Studio — croissance continue et contact de surface expérimental

## Outil Allonger

Le pinceau agit pendant le maintien du clic même immobile, par ticks nominaux de 80 ms (premier tick immédiat). Vitesse 1–30 cm/s, 12 par défaut; influence et falloff s'appliquent localement. Un maintien correspond à une transaction annulable. Relâchement, sortie du viewport, perte de focus ou changement d'outil arrêtent le timer. Le modèle reste au repos lors du coiffage.

Les courbes existantes sont conservées; les textures non lisses prolongent une tangente périodique du profil, alignée sur la tangente et la courbure du bout. Ce prolongement est une approximation géométrique; 64 points maximum, refus de sous-échantillonner une boucle. La croissance peut donc plafonner avant 1 m et la limite est affichée. La vitesse est nominale, pas une garantie de temps réel sous charge.

## Solveur adaptatif, capsules

Min 8, max 32 itérations XPBD, vérification résiduelle post-contact toutes les deux itérations. Cibles internes 1,5 % max, 0,75 % RMS et 0,5 mm de contact libre. Cibles de qualification 3 % max, 1 % RMS et 2 mm pénétration inchangées.

Cas exact de démonstration (quatre guides de 32 cm, IDs 0/192/384/576) :

| Mesure | Fixe 12 | Adaptatif |
|---|---:|---:|
| Pic erreur max, immobile | 11,9324 % | 1,8427 % |
| Pic erreur max, mouvement | 11,9626 % | 1,7464 % |
| Finale, mouvement | 5,7565 % | 1,3307 % |
| P95 CPU, mouvement | 48,621 ms | 66,278 ms |

Le test permanent settle 60 images + mouvement 60 images (deux sous-pas chacune) a donné 157/157, pic max 1,8427 %, RMS .1464 %, p95 62,244 ms, 3/960 résolutions au plafond interne. Ancrages toujours exempts et biais capsules inchangé (11,527 mm). Six guides d'origine : 101/101, pic max 1,49945 %, RMS .20693 %, p95 49,046 ms. Aucun budget temps réel démontré. Les métriques CPU et plafonds sont visibles au-dessus du viewport.

## Maillage de repos, diagnostic manuel

BVH du vrai corps morphé : 18 432/18 432 sondes de scalp à +/-2/5/10 mm ont le signe attendu, 3 072/3 072 traversées entrantes détectées, zéro fausse traversée sortante. Comparaison exhaustive indépendante : 288 distances, erreur max .000152 mm; p95 requête de proximité 154–183 µs. Signe local uniquement dans une bande de 20 mm. Les signes ambigus, points hors bande et absence de voisin (rayon 30 mm) ne sont pas déclarés libres.

Solveur expérimental de contact : projection locale de points et corrections de segments traversants, racines immobiles, friction, budget borné. Aucun mélange capsule/maillage. Le mode refuse une pose articulée. Dans l'atelier, cocher Surface réelle (repos), démarrer la simulation puis Avancer de 1/60 s; un seul guide, deux sous-pas par clic. Pas de mode automatique pour ce diagnostic.

Test statique 60 sous-pas (0,5 s), 1 177 assertions réussies dans la qualification finale du solveur. Cas volontairement pénétrant : profondeur initiale 3,00008 mm et 2 traversées libres, corrigées à zéro observé dès le premier pas; pic max longueur 1,0614 %, RMS .6419 %. P95 CPU pour un sous-pas : 11,989 ms (1 guide 6 cm), 74,622 ms (1 guide 32 cm), 243,130 ms (4 guides 32 cm). Sur 4 guides longs, 51/156 points libres hors bande ou sans voisin en fin de cas : aucune preuve de dégagement global. Pas de CCD, peau animée, collisions vêtements, SDF global ni qualification mobile/GPU. Les résultats courts sous-estiment le coût de la relaxation.

## Vérification et suite

Tests permanents : human_groom_studio_preview_test (175 assertions), human_groom_studio_dynamics_test (157), human_groom_surface_contact_test (154), human_groom_static_dynamics_test (1 177). Les nouvelles suites sont inscrites au registre. L'import Godot 4.7.2 a réussi. Le code reste expérimental sur feat/groom-studio; aucune modification de l'animation/rig/jeu, aucun commit/push du code. Prochaine priorité : accélérer et qualifier le contact de surface en pose, puis outils de coiffage restants (lissage/boucles/volume/groupements) et densification/rendu. Les fenêtres Godot déjà ouvertes ne rechargent pas automatiquement les nouveaux scripts.
