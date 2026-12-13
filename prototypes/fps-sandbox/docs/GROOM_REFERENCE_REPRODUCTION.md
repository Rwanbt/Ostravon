# Reconstruction des huit coupes de référence

Erwan a refusé la première bibliothèque pour sa qualité visuelle et approuvé huit nouveaux portraits générés, quatre hommes et quatre femmes. Leur forme est désormais le cahier des charges visuel ; les anciennes recettes ne constituent pas une validation. Les portraits sont des références frontales synthétiques, pas des scans ni des rendus de jeu. Le profil et le dos doivent être reconstruits de façon anatomiquement cohérente, faute de photographies de ces angles.

[Planche des huit références approuvées](groom-review/reference-portraits-v2/reference-board.jpg). Les originaux PNG 1122×1402 sont conservés dans le dossier local build/human/reference-portraits-v2 ; les copies JPEG haute qualité et les SHA-256 des originaux sont archivés avec ce rapport. L'ordre des images sauvegardées a été vérifié visuellement.

| ID | Coupe cible | Structure indispensable | État |
|---|---|---|---|
| 01 | Homme crop texturé | Dégradé bas, volume court irrégulier, mèches obliques vers l'avant, frange non uniforme | Prototype, non validé artistiquement |
| 02 | Homme raie latérale | Raie côté droit de l'image, volume peigné latéral/arrière, côtés courts, mèches brillantes cohérentes | Prototype, non validé artistiquement |
| 03 | Homme rideaux ondulés | Raie centrale, deux grandes mèches frontales en S, volume latéral, retombée à la nuque | Prototype, non validé artistiquement |
| 04 | Homme afro court | Boucles très serrées, sommet dense arrondi, côtés raccourcis, ligne frontale nette naturelle | Prototype, non validé artistiquement |
| 05 | Femme carré lisse | Raie latérale, longueur menton, pointes rentrées et enveloppe asymétrique, une oreille dégagée | Prototype, non validé artistiquement |
| 06 | Femme longs lisses | Raie centrale, masse lisse symétrique descendant bien sous les épaules, drapé devant le torse | Prototype, non validé artistiquement |
| 07 | Femme mi-longs ondulés | Raie quasi centrale, dégradé et grandes ondulations en S jusqu'aux épaules | Prototype, non validé artistiquement |
| 08 | Femme carré bouclé | Boucles larges définies et superposées, silhouette ronde, mèches devant le front et près des joues | Prototype, non validé artistiquement |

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

Aucune des deux coupes n'est acceptée artistiquement. Aucun nouveau preset n'est exposé au joueur. À la fin de ce premier cycle, les 6 autres restaient à réaliser. Le second cycle ci-dessous les implémente. Le prochain travail doit viser des enveloppes de silhouette par zone, une implantation et un dégradé progressifs, des mèches cohérentes sur plusieurs échelles et la réponse optique, puis reproduire les autres silhouettes. Ne pas traiter la densité seule comme un correctif ni gonfler le rayon.

## Reproduction du probe

Depuis prototypes/fps-sandbox, avec un dossier absolu de captures et un XDG_DATA_HOME isolé sur SSD (quota de /tmp atteint durant cette session) :

```sh
OSTRAVON_HUMAN_CAPTURE_DIR=/chemin/captures XDG_DATA_HOME=/chemin/data godot --path . --rendering-method forward_plus --script tests/human_groom_reference_style_probe.gd -- --style=crop --count=49152
```

Styles crop, side_part, baseline ; densités 18432,49152,98304. Le probe ne modifie aucun profil sauvegardé. Captures originales et rapports JSON dans build/human/reference-styles-v2. Pour l'acceptation suivante : comparaison frontale rapprochée à la référence approuvée, profil/dos cohérents, densité correcte, silhouettes clairement différentes, aucune lacune non prévue, contrôle des mèches et des reflets, puis validation sur plusieurs morphologies et éclairages. Les tests numériques constituent des garde-fous, pas une validation artistique.


## Deuxième cycle : huit géométries dédiées et transport distal (2026-12-13)

Les huit générateurs existent maintenant, séparément des recettes du créateur. Crop et raie retravaillés ; rideaux en S, afro compact, carré asymétrique, longs lisses, mi-longs ondulés et carré à mèches bouclées ont chacun leurs propres règles de forme. Les portraits restent les cibles, et aucune nouvelle coupe n'est approuvée artistiquement à ce stade.

Deux défauts structurels ont été isolés :

- La rotation rigide d'une fibre entière suivant la normale de la racine déplaçait excessivement les pointes longues. `scalp_drape_transport.gd` préserve la première arête, atténue progressivement la rotation entre 5 et 50 mm, puis conserve la direction distale. Sur 32 guides réels morphés, l'écart moyen mesuré par rapport à la trajectoire translatée passe de 70,10 à 6,54 mm. Ce n'est pas un solveur de collision.
- Les 384 guides manquants de la grille de 768 étaient eux-mêmes obtenus par rotation rigide avant l'expansion dense. Pour les longs lisses, l'erreur maximale aux pointes de la grille préparée atteignait 383 mm. Avec les 768 guides générés directement, l'erreur est inférieure à 0,5 µm. Sur 6 144 fibres, les pointes latérales aberrantes et centrales basses passent respectivement de 42 et 187 à zéro pour le prototype initial lisse ; pour le carré, de 4 et 15 à zéro. La régression conserve ces deux seuils pour les derniers générateurs. Quelques racines proches de la raie restent assignées au côté voisin. Ne pas interpréter ces mesures comme une certification de toutes les collisions.

Le transport est opt-in, réservé aux fibres anatomiques non épinglées ; flux et mode compact incompatibles. Les clés de cache sont distinctes, le cache disque contourné lorsque l'option est active et le comportement historique à zéro reste identique. Aucun changement de preset de production, de profil sauvegardé ou de gameplay.

Qualification CPU ciblée : crop 4 740, raie 43, rideaux/afro 56 805, lisses 816 (dernière révision), ondulés/bouclés 792, racines complètes 61, transport 2 429, Studio 37 assertions réussies. Les lisses ont été affinés après la première capture complète : banques frontales de 75–80 mm pour les longs, asymétrie de profondeur de 82–85 mm pour le carré. La dernière version des longs reste à recapturer ; réussite CPU ne prouve ni l'occlusion de l'oreille ni la fidélité visuelle.

Les captures natives Forward+ RTX3060 de diagnostic se trouvent dans `build/human/reference-styles-v3` (49 152 fibres, rayon 40 µm, 900×900, MSAA4, échantillonnage spatial 200%). Les exécutions `*-look-49152`, `*-refined-49152` et `*-full-49152` correspondent à des révisions intermédiaires différentes ; ne pas utiliser leurs miniatures comme résultat final. La série complète à 768 guides a terminé huit probes natifs (88 assertions réussies), dont les longs lisses avant leur dernière retouche de forme ; les autres régressions ciblées du créateur, de l’atelier unifié, de la bibliothèque avancée et du bandeau de raie sont passées. Les longues mèches parasites sont fortement réduites avec la grille complète. Il reste à obtenir le volume, la séparation des mèches, la définition des boucles, la transition de densité et les reflets des références. Les tests de fidélité multiangles, de morphologies en rendu et de performance en scène jeu restent ouverts. Le rendu d'atelier à 49 152 fibres ne démontre pas la qualité au budget avatar de 3 072 fibres.

Exemple de probe complet (ajouter `--drape` seulement aux coupes longues compatibles ; `--compact` pour afro) :

```sh
OSTRAVON_HUMAN_CAPTURE_DIR=/chemin/captures XDG_DATA_HOME=/chemin/data godot --path . --rendering-method forward_plus --script tests/human_groom_reference_style_probe.gd -- --style=long_straight --guides=768 --count=49152 --look --fast --drape
```

La variante `--fast` ne capture que face et profil gauche sans masques de mesure. Le probe sans `--fast` conserve les quatre vues. Décision : ne publier aucune coupe dans le créateur avant qualification artistique ; ne pas présenter les rendus intermédiaires comme résultats acceptés.
