# Groom Studio — H2 première couche de mèches intérieures

## Contrat et intégration

Profil manuel 5 "Multicouche · mèches intérieures + fibres (exp.)". Le fond de racines H1 reste disponible; le mode historique 0–4 reste inchangé. Le document auteur et la population source sont conservés. Le générateur scalp_core_layer.gd classe par parent anatomique, protège intégralement les parents groupés/attachés ou portant un pin, et garde au moins la moitié des fibres de chaque parent en tubes. Les fibres fines (largeur relative <0,70) restent individuelles. Score central déterministe basé sur racine/milieu/pointe; max 128 fibres par mèche et groupe >=8. Les rubans suivent les courbes réellement développées, avec repères transportés, et refusent les formes incompatibles (normales, tangentes, largeur, profondeur, longueur, inversion d'ordre). Limites 12 mm de largeur et 4 mm de profondeur, pas de garantie de collision continue.

Atlas RGBA original à tuiles 32×48, gutters transparents; alpha = .86*(1-exp(-masse projetée intégrée))*fondu racine/pointe*fondu latéral. Empreinte de rayon corrigée artistiquement ×2 (borne ×3), uniquement pour la projection de la population consommée, pas pour les fibres physiques conservées. Alpha hash, sans mipmaps. Matériau directionnel avec pigmentation commune, non qualifié comme BSDF physique.

scalp_layered_preview.gd compose les tubes restants et la surface des mèches dans un mesh unique, budget commun, sans duplication d'IDs; refuse toute omission de tubes, garde tous les pins. Si aucune mèche compatible, les tubes sont conservés et l'UI l'indique. Les volumes H1 et d'occultation utilisent la population source complète comme approximation statique (le shader core ne partage pas encore le volume d'extinction des fibres). Le cache ne retient qu'un maillage publié. Aucun changement gameplay, animation, réseau ni persistance du document. Pas de physique des cartes.

## Validation

- Noyau : 34 assertions réussies, dont --max avec 98 304 fibres canoniques développées : 260 cartes, 13 443 sources projetées, 84 861 retenues, 456 groupes rejetés, 46 parents protégés, 6 240 sommets / 5 720 triangles de core, max largeur 11,65 mm, profondeur 3,84 mm, alpha moyen .365, atlas 576×884. Construction CPU 3,69 s. Déterminisme, protection, budget, projection, transparence, entrées invalides.
- Studio headless : 20 assertions, 18 432 fibres, 218 cartes pour 1 786 fibres projetées, 16 646 tubes; pins de la fixture attachée conservés, retour référence, cache et document inchangé. Régressions fibre LOD 45, hybride 25, scalp coverage 21, workspace 222.
- Banc GPU Forward+ RTX3060 : même groom lisse 192 guides, rayon 40 µm, scale ×1, flux, clump, pigment, fond de racines, éclairage, cadrage et filtre spatial 200 %. 49 152 fibres, 798×571 au premier run, 111 mèches pour 2 151 fibres projetées, 47 001 tubes, 655 groupes incompatibles. 4 423 680 → 4 232 532 triangles (-4,32 %), 2 359 296 → 2 258 712 sommets. Core 1,53 s CPU, 2 664 sommets / 2 442 triangles, atlas 576×364, alpha moyen .202. Aucun gain FPS démontré.

| Vue | Référence : géométrie dominante | Multicouche : géométrie dominante |
|---|---:|---:|
| Face | 66,70 % | 66,70 % |
| Profil | 95,15 % | 95,15 % |
| Dessus | 99,40 % | 99,37 % |
| Dos | 99,97 % | 99,97 % |

Le diagnostic vert regroupe fibres et mèches géométriques dans le mode multicouche; le fond de racines est distingué. Pixels majoritaires et alpha hash, pas une mesure physique. Face : 13,86 % peau dominante dans les deux modes, 15,31 % mixte. Les images montrent un résultat très proche, sans résolution de la bordure frontale. Le gain de triangles est faible, car la stratégie conservatrice refuse de nombreuses mèches. Pas de validation artistique, de couverture supplémentaire ou d'optimisation runtime revendiquée.

Preuves finales locales build/human/groom-layered/fixed-captures/ et fixed.log. Reproduction : godot --path . --rendering-method forward_plus --script res://tests/human_groom_layered_studio_test.gd -- --capture (OSTRAVON_HUMAN_CAPTURE_DIR et XDG_DATA_HOME isolés), --small pour 18 432 fibres. Les premiers runs ont révélé un cache désactivé à haute densité (clés StringName refusées par _key_eligible) et un viewport de taille variable. Correction de l'éligibilité des clés, dimensions verrouillées 798×571. Banc final 49 152 : 37/37, mêmes mesures de couverture que le premier run, cache exact et même mesh; réutilisation évaluation/expansion/clump, changement de représentation 17,26 s avant correction → 7,35 s après correction (mesures exploratoires de deux runs, non benchmark contrôlé). Suite cache 78/78 dont oracle StringName, import Godot réussi. Pas de preuve de gain FPS.

## Limites et prochaine étape

H2 partiel, noyau uniquement : pas de couches intermédiaires et supérieures distinctes, partition locale par parent pas équivalente à une optimisation volumique multi-vue. Pour augmenter réellement la couverture, subdiviser les groupes rejetés en sous-clusters cohérents, cibler les zones frontales intentionnellement denses avec un critère de peau résiduelle, optimiser le volume des mèches et harmoniser shading/alpha hash/mipmaps; préserver raies, cheveux rasés et attaches. Comparer plusieurs coiffures et morphologies; tester les collisions et la stabilité en mouvement. H3–H5 non démarrés.
