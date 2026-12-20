# Enrobé expérimental du sas

Depuis `prototypes/fps-sandbox` (Godot 4.7.2, Forward+) :

```sh
godot --path . res://labs/shader_light_weather_lab/shader_light_weather_lab.tscn -- --asphalt-fresh
```

Choisir la vue du sas dans le panneau, puis **F2** pour marcher.
Remplacer `--asphalt-fresh` par `--asphalt-aged` pour voir les fissures et
les traces d’usage. Ajouter `--asphalt-wet` pour essayer le film d’eau.
Sans option, le labo conserve son sol habituel.

Cartes 2K : [Asphalt Track, Poly Haven](https://polyhaven.com/a/asphalt_track),
[CC0](https://polyhaven.com/license). La carte couleur est désaturée.
Le relief est simulé par parallaxe et normales ; la collision reste plane.
