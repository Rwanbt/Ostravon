# Groom Studio — occultation optique locale

## Utilisation
Rendu > fibres à racines individuelles > Shader capillaire > Réglages > Diffusion avancée > Auto-ombrage. Intensité 0–100 %, défaut zéro. Première activation calcule le volume; les changements suivants modifient seulement les uniforms et réutilisent la texture. Aucun triangle ajouté, aucune mutation du document. La fonction est inactive dans les modes standard, shader historique, faisceaux et simulation. Le volume est recalculé après modification de la géométrie, et la liaison de texture est retirée quand les fibres sont masquées. Le cache conserve le dernier résultat valide et les trajectoires pré-maillage nécessaires au calcul paresseux. La mémoire CPU des trajectoires est donc conservée même à intensité zéro. Un changement de maillage invalide le volume. Les modes historiques restent les défauts.

## Approximation originale
scalp_optical_density.gd : grille isotrope cubique 48³ par défaut, API 8–64³; bornes BODY-local, marge 8 mm + 1,5 cellule, couche externe vide. Dépôt trilinéaire d'échantillons équidistants en arc à pas <=h/2, aire projetée longueur*diamètre pondérée par calibre, facteur de taper intégré .86. Tau local = aire/h²; texture RH linéaire (16 bits par voxel, 216 Kio de données à 48³), décodage R*4; saturation tau4 suivie explicitement. Les lignes sont celles après interpolation et regroupement, avant dernier rééchantillonnage/variation aléatoire du diamètre et raccourcissement terminal du générateur de tubes. Ce n'est pas une rasterisation exacte de leurs surfaces. Maximum 24576 fibres, 64 points par fibre, 4 millions d'échantillons et 2,5 m de boîte. Entrées invalides refusées. La correction d'encodage IEEE16 préserve les petites densités subnormales que l'encodeur Godot arrondissait à zéro.

Shader avancé : coordonnées locales interpolées, direction de lumière transformée en repère local orthonormal; intégration bornée de 12 échantillons de longueur h, à partir de h pour limiter l'auto-extinction au point de surface. Visibilité exp(-min(tau cumulé,8)*intensité), avec plancher artistique de 15 % sur la lumière directe; AO locale et faible remplissage indirect atténués. Pas de calcul de diffusion multiple, extinction anisotrope exacte, traversée intégrale du volume ni deep opacity map. Le cas d'une transformation non orthonormale n'est pas qualifié. Aucun changement de physique/animation.

## Tests
10 suites ciblées, 386683 assertions élémentaires, 0 échec. Nouvelles : densité 286962, studio 20; régressions : matériau avancé 98977, studio avancé 36, cache 367, shader studio 35, micro clump 18, filtre 22, hairline 24, workspace 222. Ces compteurs ne sont pas autant de scénarios indépendants. Import Godot 4.7.2 réussi. Cache vérifié sur activation, intensité, changement de modèle, off/on, changement géométrique et libération en mode faisceaux.

Densité sur 768 guides anatomiques corrigés, flow .5, microclump .75, rayon40µm : 3072 fibres, erreur masse déposée 2.635e-9, erreur encodée .03597 %, 281.541ms; 12288 fibres, erreur 1.758e-8, encodée .03570 %, 960.423ms; aucune saturation. Subdivision collinéaire 32x : tranches identiques; test 32 fibres superposées, densité de pointe ~32x. Tests CPU des tranches, pas lecture GPU du texture RH.

## Comparaisons graphiques
tools/human/groom/demo_optical_review.gd : 18 captures finales (trois intensités, trois éclairages, deux vues par éclairage), Forward+ RTX 3060, 192 guides/24576 fibres, spatial200%, paramètres régionaux 50/100/100, micro-mèches 50%/6mm/35%, 1179648 sommets, 2211840 triangles, aucune omission. Caméra, instance mesh et document invariants. Les six images à intensité zéro sont pixel-identiques aux six correspondantes du lot shader précédent. Première série arrêtée suite à une correction des marges et de la précision du volume; série finale avec SHA256 vérifiées avant/après. Aucune erreur shader GPU observée. Volume dense : cellule6.180mm, 927782 échantillons, 14766 cellules occupées sur110592, tau max3.904, zéro saturation, erreur relative masse encodée .03579 %, calcul initial1868.414ms. Le coût des rayons par pixel est supplémentaire et non benchmarké en jeu.

Mesures luma moyenne et écart-type image-space sur masque de pixels majoritairement fibres; ce dernier est une mesure de dispersion, pas un score de réalisme.

| Éclairage / vue | Luma 0 / 50 / 100% | Écart-type 0 / 50 / 100% |
|---|---|---|
| Doux face |72.63 /63.89 /58.72|22.48 /25.02 /26.71|
| Doux dessus |83.27 /73.48 /67.82|21.94 /25.49 /27.65|
| Contre-jour face |56.93 /46.89 /42.51|17.19 /19.27 /20.67|
| Contre-jour profil |70.18 /58.24 /53.18|16.67 /19.29 /20.81|
| Latéral+ombre face |53.07 /46.11 /42.21|18.57 /20.80 /22.09|
| Latéral+ombre dessus |68.72 /59.37 /54.84|17.57 /21.40 /22.94|

Les images montrent une profondeur sombre plus marquée en particulier au profil, avec des reflets qui restent visibles. 50% conseillé pour essai; défaut 0. Le grain et la couverture frontale demeurent insuffisants. Pas de photoréalisme, VRAM mesurée, benchmark FPS, dynamique ou mobile qualifiés. Rapport et preuves build/human/groom-optical/captures-final/, analyse reproductible analyze_optical_review.py. Prochaine priorité : optimisation des reconstructions réellement modifiées (cache par étapes, profilage), puis LOD. Code local non committé, socle 793b0e2 non poussé; pas de fusion/CI générale. Issue #69 ouverte.
