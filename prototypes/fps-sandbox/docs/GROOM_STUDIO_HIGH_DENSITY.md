# Groom Studio — haute densité de création (#69)

Retour utilisateur après capture Forward+ du LOD 0 : cuir chevelu trop visible, chevelure dégarnie. La priorité devient la couverture réelle avant l'optimisation des cartes.

## Profil optionnel

Dans Rendu > Volume > Racines individuelles, choisir 49 152 racines individuelles · haute densité. Ce profil double le nombre de racines anatomiques distinctes, sans épaississement artificiel (rayon nominal 40 µm, échelle ×1). Les limites de la chaîne sont centralisées dans `scalp_preview_limits.gd`; le plafond des fibres groupées et les budgets ordinaires ne changent pas. Budget de création explicite de 2,4 millions de sommets, 16 points maximum par fibre. Les anciennes étapes d'échantillonnage, notamment 24 576, restent exactes; à paramètres égaux, le préfixe de bindings (indices, barycentriques et parents) et les calibres régionaux sont conservés. Le micro-clump global peut évoluer lorsque de nouvelles racines sont ajoutées. Les modes antérieurs restent accessibles, aucun changement de document, gameplay ou animation.

## Comparaison contrôlée

Même coiffure anatomique lisse, 192 guides, pousse 50 %, flux 100 %, densité et transition front/tempes 100 %, micro-clump 50 %, flyaways 35 %, éclairage doux, pigment brun, shader avancé et occultation 50 %, filtrage spatial 200 %. Godot 4.7.2, RTX 3060 Vulkan Forward+, viewport 798 × 571. La géométrie est la seule famille de paramètres modifiée entre les deux profils. Le volume optique a été recalculé avec les 49 152 fibres et validé par le test capture.

| Mesure | 24 576 | 49 152 |
|---|---:|---:|
| Racines individuelles | 24576 | 49152 |
| Racines bande antérieure | 6410 | 12966 |
| Sommets | 1179648 | 2359296 |
| Triangles | 2211840 | 4423680 |
| Omission | 0 | 0 |
| Couverture scalp face | 44,44 % | 66,64 % |
| Couverture scalp profil | 86,13 % | 95,14 % |
| Couverture scalp dessus | 89,36 % | 99,40 % |
| Couverture scalp dos | 97,92 % | 99,97 % |

Le proxy de couverture est la proportion de pixels majoritairement verts sur le masque bleu du scalp, et non une mesure physique. Aucun pixel majoritairement cheveu sur la ROI visage de face; la petite ROI visage visible dessus passe de 74,22 à 93,03 %. Les cheveux recouvrent mieux les côtés et le sommet, mais les vues couleur montrent encore une bande clairsemée frontale, du grain et des mèches irrégulières. Ne pas considérer le problème résolu. Construction CPU froide ~10 s → ~20 s, sans prétention FPS ou mémoire GPU; profil atelier et non runtime.

## Reproduction

Validation finale : six suites headless, 153 770 assertions élémentaires réussies, zéro échec (haute densité 20, surface samples 148 817, volumetric mesh 4 643, anatomical studio 43, hybride 25, workspace 222). Le profil haute densité passe aussi les conversions LOD 1, cartes et hybride sans protection. Le mode capture a validé 37 assertions supplémentaires sur le banc GPU. Import Godot réussi.

`tests/human_groom_high_density_test.gd` teste le vrai studio en headless; option `-- --capture` sur Forward+ produit les 8 captures couleur et 8 masques avec manifeste `density-review.json` dans le dossier spécifié par OSTRAVON_HUMAN_CAPTURE_DIR. Captures locales `build/human/groom-high-density/captures/`. La comparaison initiale de 18 images est dans `build/human/groom-realism-review/captures/`. Les premiers changements exploratoires de cartes adaptatives ont été conservés dans le patch local ignoré `build/human/groom-realism-review/adaptive-cards-wip.patch` (non intégrés, à réviser avant réapplication).

Suite : renforcer spécifiquement la densité et le drapé frontal, sans repousser le masque anatomique arbitrairement; vérifier la couverture de face sur plusieurs coiffures et morphologies; améliorer l'ombrage et le grain, puis reprendre la segmentation adaptative des cartes, mipmaps, transitions et budgets runtime.
