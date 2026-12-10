# Réticules et viseurs

## Personnaliser et partager

1. Ouvrir **Paramètres → Réticules et viseurs**. Dans **Profils**, choisir puis appliquer Ostravon Precision (défaut d’usine), Ostravon Precision Green ou Ostravon Classic.
2. Choisir **Distance**, **Mêlée** ou **Optiques**. Les modifications s’appliquent en direct. Dans l’aperçu, **Mouvement** déplace le point projeté simulé et **Tir** augmente la dispersion. La mêlée du prototype est une attaque rapide, pas un emplacement d’arme équipé.
3. Pour conserver une variante, saisir un nom puis **Enregistrer**. Pour la partager, **Copier** produit un code texte ; le destinataire le colle dans **Code de partage** puis choisit **Importer**. Un code refusé ne modifie pas le profil actif.

**Réinitialiser la section** restaure ses valeurs d’usine. **Tout réinitialiser** restaure le profil actif sans effacer les profils nommés. La dispersion réagit au jeu même lorsque le mouvement dynamique est désactivé.

## Profil validé en jeu et marqueurs de touche

Le profil Ostravon Précision enregistré pendant la recette devient le défaut d’usine. Ce profil est repris littéralement dans le code, et un contrôle automatique vérifie qu’il correspond octet pour octet au fichier sauvegardé. Les préférences explicitement enregistrées ne sont pas remplacées.

| Élément | Valeur d’usine |
| --- | --- |
| Point central à distance | point, rayon 1, blanc, 95 %, contour noir 20 %, épaisseur 0 |
| Dispersion | +, longueur 10, décalage 12, base 1,5, pointe 0, blanc 35 %, contour noir 25 % |
| Réticule statique | +, longueur 8, décalage 8, base 1, pointe 0,5, centre du trait 0,2 d’épaisseur 2, blanc 85 %, contour noir 1 %, épaisseur 1 |
| Mêlée | personnalisée : anneau de rayon 6 en point central, dispersion en anneau de longueur 12, statique masqué, couleur de portée activée |
| Reflex | point vert, échelle 0,75, opacité 80 % |
| Lunette | + noir de longueur 320 jusqu’au bord, point central vert de rayon 0,75, six graduations noires de 0,5 d’épaisseur, devant la croix |
| Marqueurs | croix pointues, 85 % d’opacité, sans contour, 0,16 à 0,24 s |

Une couleur de lunette noire est volontaire : elle rend la croix lisible sur ciel clair sans masquer la scène.

La section **Marqueurs de touche** personnalise la forme, les dimensions, les couleurs, les opacités, le contour et la durée de quatre variantes. Sélectionner une variante et rejouer son aperçu. En jeu, le HUD observe les impacts confirmés ; toute élimination utilise le même marqueur, même à la tête. La variante critique non létale requiert un résultat de combat signalé explicitement comme critique : le prototype n’en produit pas actuellement. Aucun changement de dégâts, de balistique ou d’autorité réseau.

## Reflex et lunette

Le reflex du profil de recette est un point vert à 100 %. Les deux optiques sont réglables séparément et restent centrées sur l’écran. Arme rangée, le HUD utilise l’apparence de mêlée si elle est personnalisée.

**Géométrie des branches + et ×** (distance, mêlée, reflex, lunette, marqueurs) : chaque branche est l’enveloppe convexe de trois segments, l’extrémité intérieure, l’extrémité extérieure et le centre du trait.

| Réglage | Effet |
| --- | --- |
| Largeurs intérieure et extérieure égales | Rectangle |
| Largeurs différentes | Trapèze |
| Une extrémité à 0 | Triangle |
| Les deux extrémités à 0 | Losange : sa largeur est la **largeur au centre du trait**, son sommet se place avec la **position du centre du trait** (0 = intérieur, 1 = extérieur) |

Une largeur au centre inférieure au profil droit n’a pas d’effet ; supérieure, elle bombe la branche. Quand la dernière extrémité ouverte passe à 0 dans le menu, la largeur supprimée devient la largeur au centre : le triangle devient un losange au lieu de disparaître.

Les branches effilées sont lissées par un dégradé d’un pixel sur leurs bords ; sans lui, une pointe de 2 à 4 px de large se réduisait à un moignon suivi d’un trait d’un pixel, en forme de « T ».

L’aperçu interactif dessine dans l’espace de l’écran de jeu : réticules à leur taille réelle en pixels, lunette en miniature de l’écran entier. Mesure du rapport branche/rayon de lunette (échelle 1) : 0,476 en jeu contre 0,473 dans l’aperçu pour une longueur de 150 ; 0,995 contre 0,991 pour 320.

**Lunette** : la longueur des branches + et × va jusqu’à 320 unités, contre 64 ailleurs. Le rayon de l’ouverture vaut environ 313 unités à toute résolution, donc une longueur de 313 atteint le bord ; au-delà, les branches s’arrêtent au cercle au lieu de recouvrir le masque. Le **point central** de lunette s’active séparément, avec sa couleur et son rayon (1,35 par défaut, taille du point historique). Classic garde le point rouge historique. Les graduations horizontales sous le centre ont un **élargissement par graduation** (4 par défaut, négatif pour les rétrécir, 0 pour des graduations identiques). Ce sont des repères visuels, sans calibration automatique par distance, munition ou FOV. Elles ont leur propre **couleur**, une **largeur au milieu** et une **largeur aux extrémités** commune aux deux bouts : extrémités plus étroites → hexagone, à 0 → losange pointu, plus larges → deux trapèzes dos à dos. **Graduations devant la croix** choisit si elles passent au-dessus ou en dessous des branches ; le point central reste toujours au-dessus.

**Reflex et lunette partagent le même éditeur** en quatre blocs :

| Bloc | Réglages |
| --- | --- |
| Symbole | forme (par défaut, point, anneau, +, ×, **T**, **chevron ʌ**), couleur, opacité, échelle, longueur, décalage, largeurs intérieure/extérieure, centre du trait ; ouverture du chevron en degrés depuis la verticale |
| Contour | couleur, opacité, épaisseur ; s’applique au symbole, à l’anneau et au point central |
| Anneau | affichage, couleur, rayon, épaisseur ; se combine avec n’importe quelle forme |
| Point central | affichage, couleur, rayon ; dessiné au-dessus de tout le reste |

Le **T** est une barre horizontale avec un pied vers le bas. Le **chevron** part de son sommet au point visé ; ses deux branches sont jointes par une coupe en onglet sur l’axe, sans décalage ni centre de trait, pour former un ʌ continu. Les lignes du menu n’apparaissent que pour les formes qui les utilisent. Le reflex Precision (point vert) garde son apparence : anneau, point central et contour désactivés par défaut.

## Architecture et stockage

`PlayerPreferences` possède le profil actif et les profils nommés. Le modèle valide formes, couleurs et limites ; le HUD lit une copie actualisée par signal. Le renderer partagé ne lit ni l’arme ni les préférences globales. L’adaptateur conserve l’échantillon existant du point projeté, le rayon de dispersion basé sur le FOV, son lissage, les fondus ADS et les hitmarkers. La mêlée utilise le signal de présentation `fired` déjà émis en solo et à la confirmation réseau, sans requête physique ni RPC supplémentaires.

Le format `preferences.json` v4 ajoute `crosshair: { active, profiles }`. Chaque profil contient `ranged`, `melee` et `optics`. Les deux premiers ont `dynamic`, `center`, `spread`, `static` ; `melee` a aussi `custom`. Chaque couche a `enabled`, `shape`, `color`, `opacity`, `outline_color`, `outline_opacity`, `outline_thickness` ; `center` ajoute `radius`, et les deux autres `length`, `thickness`, `gap`. `optics` contient `override_color`, `color`, `shape`, `scale`. Les couleurs sont des triplets RVB normalisés. Le conteneur `profiles` associe des noms de 32 caractères maximum à 32 profils au plus. Les écritures réutilisent le délai de 0,4 s et le remplacement atomique de Preferences. Si l’ancien réglage F1 explicite existe et qu’aucune préférence de réticule n’a été enregistrée, il est repris dans un profil historique ; F1 ne l’applique plus.

Les codes `OSC1:` encapsulent des données JSON en Base64, avec les nombres en virgule fixe à six décimales. Les dimensions sont exprimées en unités de référence 720p ; le facteur de rendu est borné entre 0,7 et 2,5. Le décalage de dispersion de 2 et les valeurs des couches de mêlée désactivées sont des **propositions**, pas des valeurs mesurées sur The Finals. L’ordre de dessin est masque/lunette, dispersion, statique, point central, reflex, hitmarker. Les couches sont composées en alpha source-over ; un contour d’épaisseur zéro ne déclenche pas son dessin. Classic reprend l’aspect historique mais fixe la longueur des bras, auparavant partiellement variable.

## Qualification

- Windows, Godot 4.7.2 stable officiel : référence **1 317** contrôles ; après intégration **1 433** contrôles, dont **113** propres aux réticules et 13 scénarios réseau. Reproduction : `tests/run_all.ps1 <chemin-vers-Godot-console.exe>` depuis ce dossier. Le premier passage intégré a vu deux échecs réseau (`duel`, `aim-hotfix`) ; deux relances ciblées et le passage complet suivant ont réussi. La cause des échecs initiaux n’est pas établie.
- Rendus Forward+ contrôlés à 720p, 1080p et 1440p : Classic identique pixel à pixel à la référence pour la lunette, le reflex et le hitmarker de tête ; 104, 264 et 408 pixels différents en tir sans ADS. Vérifications de l’immobilité du point avec dispersion variable, de la couleur Green et du point de mêlée. Il ne s’agit pas de captures comparatives en situation de jeu.
- CPU 1080p (i7-13620H, RTX 4070 Laptop, Forward+/Vulkan) : trois séries de 100 callbacks après 12 échauffements. P95 du dessin seul sans ADS : ancien 7–10 µs, Precision 44–103 µs, soit +35 à +93 µs en comparant chaque série. Cette mesure exclut la projection, les autres traitements du HUD, le thread de rendu et le GPU. Elle ne valide pas le budget de la chaîne complète ni celui avec aperçu actif.
- Banc étendu en 3840 × 2160 et 3440 × 1440 : lunette Classic, reflex et hitmarker identiques à la référence contrôlée après optimisation. Le chevauchement des trois couches à 50 % sur fond opaque donne `#24488B` contre `#24488C` attendu (un niveau d'écart sur le canal bleu).
- Optimisation de la lunette : le maillage 2D du masque est conservé par surface de dessin et reconstruit seulement si ses dimensions changent. Sur trois séries de 240 callbacks à 1080p, ancien HUD seul : P95 de 410 à 437 µs ; HUD et aperçu actifs : 133 à 173 µs après optimisation, soit −280 à −242 µs par série. Sur le même banc, le surcoût maximal mesuré sans ADS est de +97 µs seul et +117 µs avec aperçu. Ces chiffres portent sur les commandes de dessin, pas sur le temps CPU de la chaîne complète ; le coût de reconstruction lors du redimensionnement n'est pas mesuré.
- Arena Lab solo, Forward+ D3D12, échelle 720p : comparaison framebuffer entre le HUD réel et le contrôle d’aperçu. Masques identiques pour un carré à distance de 100 pixels, un carré de mêlée de 256 pixels et un point vert de 4 pixels à pleine visée (reflex P90 et lunette sniper). L’attaque de mêlée a été déclenchée par l’entrée normale ; les munitions et le slot sont restés inchangés et le réticule à distance est revenu après l’attaque. Les couleurs du carré à distance diffèrent à cause de l’opacité d’état (0,90 dans le HUD contre 1,00 dans l’aperçu).
- Restent à qualifier : calibration sur les captures The Finals non disponibles, parité visuelle des transitions et de la dispersion, périphériques physiques et tactile, reconnexion avec profil personnalisé, coût CPU total du HUD et de l’aperçu. Le vault n’a pas été modifié faute de chemin accessible.
