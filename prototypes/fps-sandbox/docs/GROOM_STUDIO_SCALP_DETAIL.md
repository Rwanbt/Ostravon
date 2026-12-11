# Groom Studio — H1 texture directionnelle et coutures UV

## Contrat

Le fond de racines conserve la couverture R8, complétée par une seconde carte R8 linéaire de micro-grooves orientés. L'option directional du bake préserve exactement les octets de couverture et le contrat historique hors option pad_uv. Chord à 10 mm d'arc des courbes développées, inverse de rotation tête, transport minimal depuis la normale posée vers la normale neutre de la face. Direction tangente pondérée et splat sur lattice 3D neutre; directions contradictoires ou normales pures s'annulent. Bruit simplex déterministe 330/m filtré sur 13 taps triangulaires ±6 mm, fade selon l'empreinte physique du texel UV (.8–2.5 mm), pas selon la distance écran. Le résultat est une texture artistique de micro-mèches, pas une reconstruction des follicules individuels.

UI "Microdétail directionnel" (défaut actif si fond activé), ancien matériau uniforme accessible en décochant. Pas de nouveau maillage : modulation de pigment, rugosité, spécularité et SSS du matériau peau, limitée au support de couverture. Les autres paramètres et le document auteur restent inchangés. Cache commun aux deux textures, recoloration/intensité sans rebuild. Fond désactivé avec simulation, cartes/hybride, fibres masquées. Pas de changement gameplay, animation, réseau.

### Coutures

La capture avant correction montrait une ligne de peau claire au sommet quand le fond est isolé. Option pad_uv : deux anneaux bornés de prolongement dans les texels vides de l'atlas; positions voisines déterministes, refus des sources incompatibles (>6 mm), drapeaux dangereux immuables, garde bilinéaire stricte maintenue. Pas de mipmaps. L'option est active dans le studio, désactivée par défaut pour l'API historique. Sur la nouvelle capture du dessus, la couture n'est plus apparente. Les captures avant/après sont de tailles différentes (798×571 puis 849×499), donc comparaison de couture qualitative, pas pixel-à-pixel. Les vues A/B matériau dans un même run partagent le même cadrage.

## Qualification

Godot 4.7.2, RTX3060 Vulkan Forward+, 49 152 fibres, 192 guides lisses, rayon nominal 40 µm, scale ×1, flux, clump, pigment brun et lumière douce, 4 vues à 849×499. 46 assertions capture réussies. 2 cartes R8 1024², 2 Mio bruts sans mipmaps; 49 152 directions actives, 93 953 texels supportés (contre 91 416 sans padding), 82 403 texels de microdétail, 2549 texels ajoutés au raster avant garde, moyenne couverture .73834, moyenne détail .36333. Bake 5,46 s total; banc complet 47,25 s. RSS maximal processus 3186528 KiB pour tout le banc, pas VRAM ni empreinte isolée des textures.

Diagnostic distinct : masque nu ROI scalp, masque fibres vertes indépendant, masque combiné où rouge = contribution de fond et bleu = peau résiduelle. Classification de pixels majoritaires sur ROI, priorité à la géométrie du masque fibres seul; pixels mixtes explicites. Ce n'est pas une transmittance physique et les pixels mixtes peuvent contenir peau/fond/fibres.

| Vue | Fibres | Fond dominant | Peau dominante | Mixte |
|---|---:|---:|---:|---:|
| Face | 66,62 % | 3,71 % | 13,60 % | 16,07 % |
| Profil | 95,29 % | 0,38 % | 1,75 % | 2,58 % |
| Dessus | 99,51 % | 0,002 % | 0 % | 0,49 % |
| Dos | 99,99 % | 0 % | 0 % | 0,01 % |

Le front reste insuffisamment couvert par la géométrie. Le fond seul reste une approximation colorée avec grain visible; la texture et la réponse du matériau améliorent modestement le rendu, pas une validation photoréaliste. Les seuils de diagnostic ne doivent pas être comparés à un pourcentage de cheveux visibles issu d'un autre cadrage.

Tests directionnels synthétiques : ratios énergie gradient transverse/longitudinale 31,99 et 35,82 après rotation de la tangente, erreur moyenne 0 octet après transport tête/morph synthétique et sur 4661 probes d'îlots UV miroir, déterminisme, directions opposées/verticales nulles, défaut historique exact. Suite finale bake 80/80 avec --max (98 304 courbes développées); padding : les octets déjà sûrs sont identiques; probes bilinéaires hors scalp sur sommets/milieux/centres des faces réelles, à 512 et 1024, zéro violation. Ne prouvent pas tous les UV ni les morphologies. Studio 21 assertions headless avant padding, diagnostics 13, workspace 222, optical studio 20, shader studio 35; import final réussi. CI du checkpoint précédent 1578ebe réussie.

Preuves locales build/human/groom-scalp-detail/{captures,padded-captures}/. Commande de capture : godot --path . --rendering-method forward_plus --script res://tests/human_groom_scalp_coverage_studio_test.gd -- --capture --half (dossier OSTRAVON_HUMAN_CAPTURE_DIR et XDG_DATA_HOME isolés); sans --half master 98k.

## Limites / suite

H1 reste partiel : pas de véritable masque de raie/rasage local auteur, microtexture artistique et non follicules individuels, pas de validation multi-morphologie, mipmaps, mouvement ou coût runtime; aucune preuve de simulation. H2 doit donner volume et couverture géométrique par couches, avant optimisation des LOD. Ne pas augmenter arbitrairement la couleur du fond ni confondre fond et fibres. Issue #69 ouverte.
