# Ostravon — Atelier et scierie 01
Création originale procédurale pour Ostravon. Aucun asset tiers incorporé. Les textures 512 px sont embarquées dans les GLB. Les copies dans src documentent la fabrication. Dimensions.json en ordre Blender X largeur, Y profondeur, Z hauteur. Les saillies de bardage et de ferrures sont incluses. Utiliser les entraxes ci-dessous pour l'accrochage.


## Montage Godot en mètres
- Axe Y vertical, façade vers +Z. Origine du mur au milieu du pied. Pas horizontal 4 m et vertical 3 m. Les styles usine et scierie partagent les mêmes axes. Ne pas utiliser les dimensions hors tout pour le snapping.
- baie et fenetre_vitree ou chassis en (0,0.9,0) relatif au pied de la baie. Ouverture 2.4 × 1.5 m.
- entree et porte en (-0.59,0.01,0). Ouverture 1.2 × 2.25 m. Auvent facultatif à (0,2.53,0).
- portail 3.2 × 2.65 m. Battant gauche à (-1.59,0.01,0), droit à (1.59,0.01,0) tourné de PI sur Y. Pivot sur le gond. AnimatableBody3D sans logique de serrure ou mouvement.
- plancher 4 × 4 m, origine au niveau de marche. Poteau centré au pied. Toiture double pente pour une travée 4 × 4, faîtage parallèle à Z. Poser à Y=3 et mettre les pignons sur les deux façades à Y=3, côté opposé tourné de PI. Ajuster les angles, débords et intersections avant production. Les boîtes de collision sont simplifiées.
- Aucun LOD ni déduplication inter-GLB. Prévoir des matériaux partagés avant déploiement à grande échelle.

## Reproduction facultative
Hors projet, depuis une copie de la racine du kit, blender -b -t 8 -P src/build.py puis python src/scenes.py. Blender 4.3.2 avec NumPy. Écrase les exports et le rendu de présentation. Le rendu montre les vrais meshes placés dans un studio, porte entrouverte et sans auvent. Pour rejouer les contrôles dans un projet Godot vide, copier models, scenes et les deux scripts gd à la racine res://. Après import complet, godot --headless -s verify.gd puis godot --headless -s openings.gd. Vérifié sous 4.8, 28 instanciations et 72 rayons. La traversée réelle et le visuel en 4.7.2 restent à tester.
