# Groom Studio — H1 fond de racines expérimental

## Implémentation

`scalp_coverage_bake.gd` crée une carte linéaire R8 et un masque à partir des bindings barycentriques neutres et des racines actives réellement développées. Lattice spatial 3D trilinéaire, poids de calibre, densité locale à empreinte artistique fixe et saturation rationnelle plafonnée à .88. Projection sur les UV du vrai corps, traitement conservateur des recouvrements UV avec les faces hors scalp et garde d'un texel pour le filtrage bilinéaire. 512 ou 1024, limites explicites de visites raster/racines, aucun asset externe, pas de mipmaps. Le masque et la couverture sont des images, le matériau n'utilise que la texture R8. Un document sans racines ne génère aucune couverture.

`scalp_strand_preview.gd` expose un bake paresseux lié au dernier mesh de fibres et aux bindings. Cache à un résultat, invalidation avec le mesh/échantillonnage; pas de reconstruction du mesh lors de la modification de l'intensité ou de la couleur. `guide_preview_backend.gd` applique les paramètres à son matériau de peau, via une branche désactivée par défaut dans `groom_overlay.gdshaderinc`. Mélange de pigment cohérent avec l'absorption du shader avancé. Pas de cap géométrique supplémentaire, pas de changement du document auteur, gameplay, animation ou réseau.

UI : Rendu > Volume > Racines individuelles > Fond racines, 0/25/50/75/100 %. Option expérimentale; désactivation en simulation, édition suspendue, fibres masquées et cartes/hybride. Aucun changement de texture de peau originale. Pas de nouvelle persistance de préférences.

## Validation

- Suite de bake 39/39 assertions, y compris option --max avec 98 304 courbes développées sur le corps canonique. Cas synthétiques : ordre déterministe, support local, vide, largeur, entrées invalides, recouvrement UV. Probes bilinéaires indépendantes sur sommets/milieux/centres des faces hors scalp : zéro violation sur 512 et 1024. Ceci ne prouve pas tous les UV ni les mipmaps.
- Studio headless final 14/14, 3072 racines, 1024, 2,63 s de bake; changement de couleur/intensité sans reconstruction, cache, rejet NaN, désactivation avec cartes, restauration et document intact. Workspace 222/222 après intégration.
- GPU RTX3060 Vulkan Forward+, Godot4.7.2, 98 304 fibres (même coiffure de 192 guides et paramètres que H0), cadrage fixe 830×499; 4 vues × 3 représentations (fibres, fibres + fond, fond seul), 24/24 assertions. 4,19 s de bake, 91 416 texels sûrs tous soutenus; moyenne du masque de couverture .79646, pic .85098, texture 1 Mio brute. Ce sont des valeurs de masque artistique, pas le pourcentage de cheveux visibles ni une transmittance physique. Aucun triangle ajouté.
- Comparaison RGB sans changement de caméra : face, différence limitée à bbox pixel (309,96)-(521,230); différence moyenne RGB sur l'image entière .335/.270/.247 sur 255. Les images montrent une bordure sensiblement moins claire. Pas de mesure dédiée de fraction de peau visible, ni de preuve de photoréalisme. Le fond seul reste trop uniforme, avec un reflet de peau sur le sommet.

Preuves `build/human/groom-scalp-coverage/captures/` : fibers-*, layered-*, cap-only-*, scalp-coverage.png et scalp-review.json. Commande de capture `godot --path . --rendering-method forward_plus --script res://tests/human_groom_scalp_coverage_studio_test.gd -- --capture` avec OSTRAVON_HUMAN_CAPTURE_DIR et XDG_DATA_HOME isolés.

## Limites / suite

Prototype H1 partiel : pas de texture de follicules/direction, masque de raie/rasage explicite ou pigment local par racine, pas d'occlusion physique, pas de qualification multi-morphologie, mouvement, mipmaps, mémoire/temps GPU, mobile, ni validation artistique. La couverture suit les racines effectivement générées; un document clairsemé qui développe encore tous ses follicules n'est pas un modèle de rasage local. Ne pas traiter une peau assombrie comme une fibre réelle dans le diagnostic. H1 doit être complété par microtexture orientée, raies/rasage explicites et métriques peau/fibres distinctes, puis H2 core/mid/top. Issue #69 ouverte.
