# Groom Studio — prototype de cartes capillaires procédurales (#69)

## Périmètre et choix réversible

Le quatrième choix du menu LOD, « Cartes capillaires · prototype (sans attaches) », est volontairement distinct du LOD 2 de fibres. Il ne remplace ni le rendu de référence, ni le document de coiffure. Il s'agit d'une première représentation expérimentale de cartes pour les futures distances intermédiaires/lointaines. Aucun seuil de distance runtime n'est fixé.

- `scalp_hair_cards.gd` reçoit les mêmes courbes indépendantes, parents canoniques et calibres que le générateur volumétrique, après interpolation et micro-clump. Tri stable des IDs, regroupement strict par parent, un ruban double face par parent représenté. Échantillonnage par arc normalisé (12 points max) des fibres, ligne centrale moyenne, orientation initiale à partir de la dispersion des racines et repères transportés. Enveloppe latérale variable issue des projections des fibres, pas de largeur de mèche arbitraire.
- Chaque ruban possède son propre tile RGBA8 : 32 × 64 texels utiles et deux texels transparents de marge de chaque côté (cellule 36 × 68). R contient la variation pigmentaire déterministe pondérée, A la couverture optique approchée `1 - exp(-masse)`, issue de la projection des diamètres physiques des fibres sur les pixels. G/B sont réservés. Aucun fichier de texture externe, motif de cheveu stock ou atlas générique. Texture linéaire sans répétition ni mipmaps pour ce prototype, UV internes aux cellules. L'atlas dépend réellement du groom, de son calibre et de sa géométrie. Le volume optique des tubes n'est pas réutilisé.
- `hair_card.gdshader` : culling désactivé, alpha scissor à 0,12, diffusion et reflet longitudinal bornés suivant la tangente de la carte. Couleur, mélanine, pigment chaud et rugosité primaire synchronisés avec les paramètres communs de l'atelier. Les réglages propres au shader des fibres sont masqués dans ce mode, non écrasés. Le shading est approximatif, pas une BSDF de production.
- Un seul maillage/atlas est retenu par le cache de résultat comme précédemment ; les stages d'implantation et d'expansion restent réutilisables. Les modifications de couleur/pigment/rugosité ne reconstruisent pas la géométrie. Document de coiffure inchangé.
- Budgets bornés : 24 576 fibres sources, 768 parents/cartes, 12 points par ruban, 64 points maximum par courbe d'entrée, atlas maximum 576 × 3264. Limites de rayon et d'échelle du générateur de fibres, validation des données finies et des budgets. Refus explicite des fibres avec pins (aucun compromis silencieux sur les attaches) ; l'atelier retourne au LOD de référence si le mode cartes est refusé. Un profil de cartes peut aussi être incompatible avec une édition ultérieure du document ; dans ce cas revenir au mode fibres. Les groupes ne sont pas mélangés entre parents.

## Mesures CPU et géométrie

Godot 4.7.2, même fixture anatomique dense que le lot LOD (24 576 fibres sources, flow 100 %, front/tempes 50/100/100, clump 50 %, rayon de clump 6 mm, flyaway 35 %, calibre 40 µm, échelle 1).

| Représentation | Sommets | Triangles | Part du budget de référence |
|---|---:|---:|---:|
| Fibres référence (LOD 0) | 1 179 648 | 2 211 840 | 100 % |
| Fibres LOD 1 | 516 096 | 958 464 | 43,33 % |
| Fibres LOD 2 | 184 320 | 331 776 | 15,00 % |
| Cartes (768 rubans × 12 points) | 18 432 | 16 896 | 0,764 % |

Réduction de triangles de 99,236 % par rapport aux tubes de référence, sans prétendre une équivalence visuelle. 24 576 fibres utilisées comme source de la projection. Atlas 576 × 3264, RGBA8 sans mipmaps : 7 520 256 octets bruts (~7,17 Mio), non compressé. 752 696 texels utiles atteignent le seuil d'alpha 0,12 avant filtrage ; alpha moyen utile 0,14858. Il ne s'agit pas de couverture écran. Largeur maximale de carte 66,17 mm ; écart maximal en profondeur hors plan local projeté 27,89 mm aux échantillons. Ces valeurs montrent le coût artistique du regroupement par parent, et ne satisfont pas une porte de qualité visuelle. Reconstruction cartes/atlas après stages denses en cache : 3,60 à 5,16 s sur deux essais headless (charge machine variable). Pas un gain de temps d'édition ni une mesure FPS.

## Validation

`human_groom_hair_cards_test.gd` : 78 assertions, 0 échec. Atlas synthétique avec alpha non vide et marges transparentes, identité des octets et des tableaux du mesh entre deux constructions, repères orthogonaux/finis et UV internes, budgets, valeurs non finies et refus des pins. Fixture réelle : géométrie bornée, cache des stages et du mesh, matériau original, paramètres de pigment/rugosité sans reconstruction, interface contextuelle et retour au maillage fibres exact, document inchangé. Fixture avec attache : retour à la référence et accessoire conservé. Import Godot réussi.

## Limites / suite

Régressions sur l'état final : fibre LOD 45, hair shader studio 35, advanced shader studio 36, anatomical studio 43, scalp preview cache 367, optical studio 20. Avec la nouvelle suite cartes : sept suites headless, 624 assertions réussies, zéro échec.

Le rendu aplati peut perdre des volumes, des cheveux fins, la silhouette ou devenir invisible de profil. Les projections ne garantissent pas la conservation de la trajectoire 3D ou l'absence de pénétration du scalp. Une carte unique par parent peut être trop large ou profonde. Pas de mipmaps à couverture conservée, d'alpha hash/coverage qualifié, de texture compressée, de partage d'atlas entre personnages, de géométrie multi-orientée, de collision, de simulation ou de bake runtime asynchrone. La mémoire du GPU et l'overdraw restent à mesurer : moins de triangles ne signifie pas automatiquement plus de FPS. Le shader n'a pas été qualifié sur le renderer réel pendant ce lot, car une autre expérimentation utilisait le GPU. Pas de validation artistique, mobile ou MMO.

Prochain travail : comparaison visuelle contrôlée face/profil/dessus avec alpha réel, mesure de couverture et scintillement, segmentation adaptative des groupes trop profonds et textures mipmap/LOD. Conserver les fibres des attaches dans une représentation hybride au lieu de les convertir. Puis transitions de LOD et budgets multi-personnages. Ne pas modifier le gameplay ni l'animation dans ce chantier.
