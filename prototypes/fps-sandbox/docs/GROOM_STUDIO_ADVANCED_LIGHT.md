# Groom Studio — diffusion capillaire avancée et éclairage

## Utilisation
Dans Rendu > Shader capillaire > Réglages, sélectionner Modèle · Diffusion avancée. Le shader historique reste accessible, ainsi que le matériau standard (case Shader capillaire désactivée). Les paramètres communs ont le même contrat et sont synchronisés entre les deux shaders : couleur, mélanine, pigment chaud, rugosités, décalages et intensités des deux reflets, transmission et variation. Nouveaux paramètres du modèle avancé : assombrissement racines [0,0.5], défaut 0.18; éclaircissement pointes [0,0.5], défaut 0.12; lumière indirecte artistique [0,0.08], défaut 0.015 (zéro la désactive). Réinitialisation des valeurs numériques des deux modèles. Les modifications sont des réglages transitoires de look development, pas des propriétés du document de coiffure. Standard et modèle de référence restent les défauts.

Éclairage de studio, section repliable : référence historique, studio doux, contre-jour, lumière latérale; intensité globale 25–200 %, ombres optionnelles de la seule source principale (source arrière en contre-jour). Les changements sont calculés depuis l'état de référence, non accumulés. Retour exact au préréglage historique avec intensité 100 % et ombres désactivées. Le contrôleur ne touche qu'au viewport local; les autres ateliers et le stage partagé sont inchangés.

## Matériau original
hair_fiber_advanced.gdshader + hair_fiber_advanced_material.gd : modèle opaque de lobes de réflexion R, transmission TT et réflexion interne TRT, inspiré des chemins optiques de la fibre, non normalisé et non calibré. Les inclinations longitudinales signées et la projection azimutale fournissent des lobes distincts bornés. Fresnel type Schlick plafonné, chemin optique plus long pour TRT, extinction RGB logarithmique à partir de la couleur choisie et des paramètres pigmentaires. UV.x représente la position racine-pointe; COLOR.rgb le ton stable par fibre. Les dérivées de tangente élargissent les lobes et diminuent leur pic. Fallback tangent fini, accumulation directe plafonnée, pas de transparence ni override du depth buffer. Le remplissage indirect est une émission artistique faible, non une intégration de transport. Les ombres sont les cartes d'ombres opaques usuelles du moteur, pas des deep opacity maps. Aucune revendication de diffusion multiple physique, conservation énergétique intégrale ou transport spectral mesuré.

Les anciens fichiers shader/matériau restent inchangés. Les contrôles et les deux matériaux partagent la couleur, les validations rejettent les valeurs hors plages avant écriture. Les réglages propres au nouveau modèle sont séparés. Le maillage et ses statistiques, les guides, l'historique, les ancrages et le document ne sont pas modifiés par l'éclairage ou le matériau.

## Qualification
9 suites ciblées, 101747 assertions, zéro échec. Nouvelles : human_groom_hair_fiber_advanced_test 98977, human_groom_advanced_shader_studio_test 36. Régressions matériau historique 2370, shader studio 35, micro clump studio 18, fiber filter 22, hairline studio 24, anatomical studio 43, workspace 222. Les grandes suites incluent les vérifications individuelles des échantillons, pas autant de scénarios distincts. Deux nouvelles suites enregistrées dans scenarios.txt. Import Godot 4.7.2 réussi.

Référence CPU : 96800 échantillons angulaires/pigmentaires/extrêmes; réponse directe max diffuse 0.58, spéculaire 0.174766, combinée 0.631152 par unité incidente avant multiplicateur irradiance/spéculaire. Transmission chaude RGB (0.5,0.2,0.04) : (0.094668,0.039636,0.009049). Albedo warm racine→pointe (0.458579,0.178641,0.03609)→(0.559108,0.276793,0.083975). Contrats UV/tangentes/couleur, validation atomique et fallback. La référence CPU ne valide pas les pixels du GPU ni la physique réelle.

## Comparaisons graphiques
tools/human/groom/demo_hair_lighting_review.gd : 26 captures (13 paires) Forward+ RTX 3060, 3 pigments et 4 éclairages, 3 vues, avec 6 images de masque/diagnostic associées. Shader GPU effectivement rendu sans erreur relevée. SHA256 des deux sources avancées inchangée pendant le banc. Même document/instance de mesh et stats durant toutes les captures : 192 guides, 24576 fibres, 1179648 sommets, 2211840 triangles, aucune omission. Spatial 200 %, réglages front/tempes 50/100/100, micro-mèches 50%/6mm/35%, calibre nominal inchangé. Caméras et dimensions identiques dans chaque paire. Le script analyze_hair_lighting.py (Pillow) mesure la luma moyenne en espace image sur les pixels majoritairement verts d'un masque de fibres diagnostique (g>140 et g>r+35, g>b+35). Échelle 0–255, non luminance physique et non indice de photoréalisme; masque de fibres visibles, pas segmentation parfaite. Preuves locales build/human/groom-advanced-light/captures/, manifeste hair-light-review.json et hair-light-metrics.json.

| Configuration | Vue | Luma historique | Luma avancée | Différence absolue moyenne |
|---|---|---:|---:|---:|
| Brun référence | Face | 58.55 | 64.18 | 6.16 |
| Brun référence | Dessus | 63.38 | 69.55 | 6.18 |
| Brun doux | Dessus | 75.77 | 83.27 | 7.51 |
| Brun contre-jour | Profil | 68.90 | 70.18 | 5.97 |
| Brun latéral + ombre | Dessus | 64.88 | 68.72 | 5.12 |
| Blond contre-jour | Dessus | 113.50 | 119.25 | 5.77 |
| Noir doux | Face | 47.43 | 47.20 | 3.83 |

La couleur et la réponse directionnelle changent, les teintes brunes/blondes sont globalement plus lumineuses. La différence visuelle demeure modeste : implantation frontale trop claire, zones clairsemées, contraste interne et aspect fibreux insuffisants. Les ombres classiques ne suffisent pas à modéliser les occultations fines au sein des cheveux. Pas de validation artistique photoréaliste, mesure FPS/VRAM, diffusion multiple, mobile ou animation dans ce lot. Prochain chantier proposé : occultation capillaire approximative fondée sur densité/profondeur et optimisation des reconstructions réellement modifiées, puis LOD. Code local non committé, socle 793b0e2 non poussé; aucune fusion ni CI générale. Issue #69 ouverte.
