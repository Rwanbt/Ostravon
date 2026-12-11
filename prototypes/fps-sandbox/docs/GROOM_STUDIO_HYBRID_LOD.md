# Groom Studio — représentation hybride protégée (#69)

## Contrat

Nouveau profil manuel 4 (indépendant des profils 0–3) : `scalp_hybrid_lod.gd` conserve **toutes** les fibres des parents canoniques qui ont au moins une fibre avec pin ou un label protégé >=768 (groupes sculptés, accessoires). Les autres parents alimentent `scalp_hair_cards.gd`. Les IDs, courbes, largeurs, pins et groupes sources ne sont pas modifiés; aucune fibre n'est comptée dans les deux représentations. Le backend fournit les labels même si flow/clump sont désactivés.

Une surface de cartes avec son atlas original et, si nécessaire, une surface de tubes avec le matériau de fibres actif. Calibre et couleur ne sont pas compensés artificiellement. Les paramètres communs pigment/rugosité restent éditables sans reconstruire; les contrôles propres aux tubes restent conservés mais masqués dans ce profil expérimental. Pas de volume optique associé au mesh hybride. Un seul budget global de sommets: réservation exacte des cartes, reste disponible pour la tessellation des tubes et leurs pins obligatoires. Si tout est protégé, si le budget ou les données sont incompatibles, refus explicite et retour à la référence lors de la sélection du mode. Avec zéro parent protégé, le profil produit des cartes seules. Le cache reste mono-maillage et la clé inclut le niveau et les labels; changement de niveau sans flow/clump peut invalider l'expansion du fait de l'ajout de labels.

## Validation géométrique et CPU

Fixture réelle queue-de-cheval du studio (coiffure de démonstration clairsemée, 3072 racines, 40 µm, aucun flow/clump). Les résultats de référence et hybrides ci-dessous proviennent du même document et du manifeste de capture GPU.

| Représentation | Sommets | Triangles | Fibres source |
|---|---:|---:|---:|
| Référence | 151344 | 284256 | 3072 |
| Hybride | 25728 | 31522 | 3072 |

Réduction de triangles 88,91 %. 748 cartes représentant 2991 fibres; 81 fibres volumétriques sur 19 parents protégés, 81 pins conservés, décalage de pin 0 m, aucune omission. Atlas 576 × 3196, alpha moyen utile 0,04865. Largeur maximale 55,62 mm, profondeur de projection maximale 19,79 mm. Construction hybride après la référence ~1,23 s au test headless; ~1,32 s lors de la capture. Ce ne sont pas des temps de rendu.

`human_groom_hybrid_lod_test.gd`: 25 assertions, dont budget global, refus du tout-protégé et des paramètres invalides, déterminisme des cartes et de l'atlas, positions/indices/couleur des tubes protégés identiques à un oracle synthétique, document inchangé, vrais pins et deux matériaux, absence de volume obsolète, cache et retour exact à la référence. Six régressions : hair cards 78, fibre LOD 45, scalp cache 367, volumetric studio 43, optical studio 20, workspace 222. Total 800 assertions, 7 suites, zéro échec. Import Godot 4.7.2 réussi.

## Qualification graphique (non validée artistiquement)

`tools/human/groom/demo_hybrid_lod_review.gd`, RTX 3060 Vulkan Forward+, viewport 798 × 571, filtrage spatial 200 %, studio doux, même cadrage, pigment et document. Quatre vues × deux représentations; 8 captures couleur et 8 masques. Le diagnostic cartes conserve exactement l'alpha scissor 0,12 et le sampler linéaire du shader. Les métriques sont des proxies pixel-majoritaires (vert dominant), pas des surfaces géométriques ni des mesures physiques. L'IoU est l'intersection/union des pixels de cheveux visibles dans le cadrage, pas une comparaison d'enveloppe convexe. Queue-de-cheval partiellement hors cadre, pas de mesure intégrale de silhouette.

| Vue | Couverture scalp référence | Hybride | IoU pixels cheveux |
|---|---:|---:|---:|
| Face | 0,85 % | 19,37 % | 0,758 |
| Dessus | 0,26 % | 12,39 % | 0,575 |
| Profil | 0,55 % | 16,94 % | 0,722 |
| Dos | 0,59 % | 22,01 % | 0,618 |

Les fibres minces produisent peu de pixels verts majoritaires sur le scalp bleu, d'où les valeurs de référence très faibles; elles ne signifient pas que les fibres sont absentes. Le prototype accentue excessivement la couverture et l'épaisseur apparente des mèches; les cartes sont trop claires par rapport aux tubes et présentent un aspect filaire synthétique. Le masque face confirme une couverture différente sur le visage, notamment dessus 1,92 % → 18,77 % sur la petite ROI. Les captures ne satisfont pas une porte de qualité visuelle. Compilation réelle du shader confirmée, pas de qualification FPS, overdraw, RAM/VRAM, mouvement ou multi-personnages. Ne pas activer automatiquement en jeu.

Preuves locales: `build/human/groom-hybrid/captures/`, manifeste `hybrid-review.json`, logs `build/human/groom-hybrid/`. Exécution:
```sh
base="$(cd ../.. && pwd)/build/human/groom-hybrid"
XDG_DATA_HOME="$base/capture-data" OSTRAVON_HUMAN_CAPTURE_DIR="$base/captures" \
  godot --path . --rendering-method forward_plus --script res://tools/human/groom/demo_hybrid_lod_review.gd
```

## Suite

Segmenter adaptativement les parents trop larges/profonds, préserver la projection et la densité optique en fonction des vues et de la distance, rapprocher la pigmentation et le shading entre cartes et tubes, ajouter mipmaps à couverture conservée et tester les variations en mouvement. Qualifier les transitions et le budget multi-personnages, puis reconstruction locale et asynchronisme. Aucun changement de gameplay ou d'animations. Issue #69 ouverte.
