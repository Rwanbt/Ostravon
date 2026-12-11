# Groom Studio — G2/G3, qualification partielle

## Architecture et périmètre

- Branche `feat/groom-studio`, socle commun `7de28ab`. Aucun changement dans les modules d'animation, de rig ou de gameplay.
- Le document versionné `rooted_curves_v1` (schéma interne 2) conserve les guides en repères folliculaires, les identifiants racine, les empreintes du maillage et de la table, ainsi que les paramètres physiques. L'enveloppe DNA 8 reste inchangée. Le format historique demeure lisible; le backend historique refuse explicitement le nouveau format.
- Dix profils procéduraux de courbes, exactitude de longueur à la génération, contrôle de résolution (maximum 64 points, refus des boucles trop sous-échantillonnées).
- Édition séparée de la simulation : peigne, orientation, saisie, coupe et pousse; annulation/rétablissement atomiques par geste (16 entrées). La pousse prolonge actuellement la tangente terminale.
- BVH du corps morphé pour sélectionner les segments visibles dans la pose de repos; rayons à projection perspective corrigée et fenêtre de profondeur. Ne constitue pas un solveur de collision.
- Simulation XPBD indépendante des données sauvegardées, pas fixe 1/120 s, maximum deux sous-pas par image, détection des téléportations, repères du corps et de la tête, friction approximative, collision segment/capsule. Deux points racine fixés, exceptions d'ancrage comptabilisées séparément.
- Nouveau backend de prévisualisation par le contrat GroomBackend existant. Atelier isolé dans `labs/character_lab/groom_studio_preview/` (exclusion d'export déjà existante); 96 guides éditables, simulation CPU limitée à 1/4/8/12 (4 par défaut). Le rendu est filaire et non un rendu capillaire de production. Le rayon de fibre est sérialisé mais sans effet visuel.

## Mesures comparatives

Godot 4.7.2, RTX 3060 pour les captures; mesures solveur sur CPU local. Cas anatomique à six guides fixes (deux arrière 26 cm, deux frange 13 cm, deux épaules 32 cm), 60 images, deux sous-pas; 50 mesures de temps. Comparaison identique :

| Mesure | Distance séquentielle, 16 itérations | Distance simultanée, 12 itérations |
|---|---:|---:|
| Erreur segment RMS maximale | 8,548 % | 0,26465 % |
| Erreur segment maximale | 17,582 % | 2,33742 % |
| Temps CPU p95 | 69,815–72,453 ms | 56,659–57,033 ms |

La variante simultanée à 12 itérations est retenue pour le laboratoire (pas pour la production). Cibles conservées : RMS <= 1 %, erreur maximale <= 3 %, pénétration libre <= 1 mm. Sur ce cas : déplacement racine 0 mm, pénétration libre maximale indépendante 0,001250 mm, exception d'ancrage maximale 9,333 mm. À 10 itérations, erreur maximale 3,2706 % (échec); à 16, 1,212 % mais p95 82,796 ms. Aucun budget temps réel démontré.

**Contre-exemple conservé :** capture Forward+ de quatre autres guides de 32 cm, après simulation : RMS 0,4513 %, maximum 5,6605 % (échec du seuil), pénétration libre mesurée 0,000184 mm, ancrage 11,5267 mm, dernier solve 49,136 ms. Ce résultat exclut une qualification générale de G3.

Collision segment/capsule synthétique : détection même quand les deux extrémités sont dehors, erreur segment maximale 0,1563 %. Broadphase AABB : microcas 13 capsules dont 12 éloignées, 40 pas, 538,488 ms avant, 36,475–39,294 ms après. Ce n'est pas un benchmark de production.

## Géométrie anatomique

Treize capsules/sphères de collision ajustées aux morphologies. 4 892 sommets sélectionnés inclus pour chacun des quatre cas; écarts aux centres de triangles jusqu'à 1,861 mm. Enveloppe excessive du cuir chevelu : médiane 7,93 mm, p95 16,51 mm, max 22,25 mm au neutre; max 27,50 mm aux extrêmes. Sur 15 360 segments sortants testés, aucune traversée du vrai maillage; le proxy classe néanmoins de très nombreux guides de 2–10 mm à l'intérieur. Les contacts d'ancrage ne sont donc pas une preuve de contact réel avec la peau.

Le BVH de sélection est testé sur 960 rayons et quatre morphologies contre une référence exhaustive indépendante : 960 concordances. Construction 884–1 013 ms, interrogation p95 104–116 µs. Il reste limité au maillage de repos, pas à une surface skinnée animée. Une collision de surface précise ou SDF, avec mesure du biais de contact, est le prochain verrou.

## Reproduction et statut

Depuis la racine du dépôt :

```sh
export XDG_DATA_HOME="$PWD/build/human/groom-g2g3/review-user"
godot --path prototypes/fps-sandbox res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn
```

Tests ciblés : `human_groom_{scalp,curves,solver,document,colliders,collision,dynamics,pick_surface,studio_preview}_test.gd`; régressions `human_groom_test.gd`, `human_groom_texture_test.gd`, `human_module_contract_test.gd`. Enregistrés dans scenarios.txt en fin de bloc suite pour réduire les conflits avec le lot animation. Logs locaux `build/human/groom-g2g3/final-validation/`. Captures Forward+ réelles : `build/human/groom-g2g3/captures/` (7 fichiers), résolutions 1152, 1280 et 1920 de large, profil, dessus, boucles, sculpture, retombée.

G2 : document et édition fonctionnels, qualification artistique et collisions statiques encore incomplètes. G3 : laboratoire fonctionnel, qualification physique et temps réel non acquises. G1 : validation visuelle humaine du masque reste nécessaire. Pas de barbe/moustache nouvelle génération, de fibres denses, de collision exacte avec corps animé, de GPU de production, de qualification mobile/LOD, ni de CI complète. Les tests de laboratoire pilotent les gestes programmatiquement; manipulation et qualité de coiffure à valider visuellement. La prochaine priorité est la précision du contact avec la peau avant la densification et le rendu. Aucun commit ni push du code.

Dernière vérification intégrée : import Godot réussi, 14 599 assertions sur 12 suites ciblées, zéro échec; dernier p95 du cas six guides 55,44 ms. Le contre-exemple de quatre guides n'est pas effacé par ce bilan.
