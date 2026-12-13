# Reconstruction des huit coupes de référence

Erwan a refusé la première bibliothèque pour sa qualité visuelle et approuvé huit nouveaux portraits générés, quatre hommes et quatre femmes. Leur forme est désormais le cahier des charges visuel ; les anciennes recettes ne constituent pas une validation. Les portraits sont des références frontales synthétiques, pas des scans ni des rendus de jeu. Le profil et le dos doivent être reconstruits de façon anatomiquement cohérente, faute de photographies de ces angles.

[Planche des huit références approuvées](groom-review/reference-portraits-v2/reference-board.jpg). Les originaux PNG 1122×1402 sont conservés dans le dossier local build/human/reference-portraits-v2 ; les copies JPEG haute qualité et les SHA-256 des originaux sont archivés avec ce rapport. L'ordre des images sauvegardées a été vérifié visuellement.

| ID | Coupe cible | Structure indispensable | État |
|---|---|---|---|
| 01 | Homme crop texturé | Dégradé bas, volume court irrégulier, mèches obliques vers l'avant, frange non uniforme | Prototype, non validé artistiquement |
| 02 | Homme raie latérale | Raie côté droit de l'image, volume peigné latéral/arrière, côtés courts, mèches brillantes cohérentes | Prototype, non validé artistiquement |
| 03 | Homme rideaux ondulés | Raie centrale, deux grandes mèches frontales en S, volume latéral, retombée à la nuque | À construire |
| 04 | Homme afro court | Boucles très serrées, sommet dense arrondi, côtés raccourcis, ligne frontale nette naturelle | À construire |
| 05 | Femme carré lisse | Raie latérale, longueur menton, pointes rentrées et enveloppe asymétrique, une oreille dégagée | À construire |
| 06 | Femme longs lisses | Raie centrale, masse lisse symétrique descendant bien sous les épaules, drapé devant le torse | À construire |
| 07 | Femme mi-longs ondulés | Raie quasi centrale, dégradé et grandes ondulations en S jusqu'aux épaules | À construire |
| 08 | Femme carré bouclé | Boucles larges définies et superposées, silhouette ronde, mèches devant le front et près des joues | À construire |

## Premier cycle de géométrie

Deux nouveaux générateurs indépendants, non raccordés à la bibliothèque du créateur, et un probe natif commun. Les longueurs et directions sont définies par zone anatomique, pas une longueur uniforme. Guides en coordonnées folliculaires, correction sur le vrai maillage ajusté, rayon nominal 40 µm, aucun changement de gameplay. Le crop a été corrigé après lecture des captures : l'enveloppe frontale est élargie et le relevé des pointes réduit. Les deux prototypes ne doivent pas être considérés comme reproductions exactes.

- Crop final : 4428 assertions CPU, neutral/morph, sommet 45.8–64.0 mm, côtés 4.27–14.68 mm ; zéro intersection libre observée et aucun échantillon de signe fiable à plus de 2 mm vers l'intérieur après correction.
- Raie : 39 assertions CPU, quatre lots 384 guides (neutral à .75/1/1.25, morph à 1). Sommet moyen 78.37 mm contre 17.40 mm côtés, divergence des deux côtés de la raie. Pas de garantie collision globale.
- Quatre exécutions Forward+ RTX3060 : 21 assertions chacune, 84/84, 49 152 fibres, 900×900, MSAA4 et échantillonnage spatial 200%. Temps de construction géométrie/rendu ~18–20 s, atelier uniquement.

| Candidat | Front | Profil gauche | Dos | Sommet |
|---|---:|---:|---:|---:|
| Contrôle 45 mm uniforme | 73.08% | 94.84% | 98.50% | 96.95% |
| Crop initial | 86.05% | 41.50% | 27.58% | 90.40% |
| Crop corrigé | 94.45% | 46.23% | 31.92% | 93.64% |
| Raie latérale | 73.78% | 77.85% | 65.15% | 86.37% |

Les mesures sont des fractions de pixels majoritairement couverts par la géométrie dans le masque du cuir chevelu, pas l'opacité réelle ni la ressemblance au portrait. Le contrôle utilise le générateur ancien à 45 mm, 384 guides, mêmes réglages d'atelier ; ce n'est pas la miniature de l'ancienne bibliothèque à 3072 fibres.

### Revue réelle

[Crop : référence, avant, après, profil/dos/sommet](groom-review/reference-portraits-v2/crop-review.jpg). La frange est désormais présente et la couverture frontale progresse de 8.40 points, mais le sommet ressemble encore à des pointes raides, la transition des côtés reste trop marquée et les mèches manquent de volume et de relief. Les côtés sont volontairement courts ; les faibles fractions latérales ne sont pas un score artistique.

[Raie latérale : référence, contrôle, candidat](groom-review/reference-portraits-v2/side_part-review.jpg). La séparation et la direction sont visibles, mais le volume ressemble encore trop à un casque, la raie est large, le matériau manque de reflets structurés et les côtés ne correspondent pas encore au dégradé de la référence.

Aucune des deux coupes n'est acceptée artistiquement. Aucun nouveau preset n'est exposé au joueur. Les 6 autres restent à réaliser. Le prochain travail doit viser des enveloppes de silhouette par zone, une implantation et un dégradé progressifs, des mèches cohérentes sur plusieurs échelles et la réponse optique, puis reproduire les autres silhouettes. Ne pas traiter la densité seule comme un correctif ni gonfler le rayon.

## Reproduction du probe

Depuis prototypes/fps-sandbox, avec un dossier absolu de captures et un XDG_DATA_HOME isolé sur SSD (quota de /tmp atteint durant cette session) :

```sh
OSTRAVON_HUMAN_CAPTURE_DIR=/chemin/captures XDG_DATA_HOME=/chemin/data godot --path . --rendering-method forward_plus --script tests/human_groom_reference_style_probe.gd -- --style=crop --count=49152
```

Styles crop, side_part, baseline ; densités 18432,49152,98304. Le probe ne modifie aucun profil sauvegardé. Captures originales et rapports JSON dans build/human/reference-styles-v2. Pour l'acceptation suivante : comparaison frontale rapprochée à la référence approuvée, profil/dos cohérents, densité correcte, silhouettes clairement différentes, aucune lacune non prévue, contrôle des mèches et des reflets, puis validation sur plusieurs morphologies et éclairages. Les tests numériques constituent des garde-fous, pas une validation artistique.
