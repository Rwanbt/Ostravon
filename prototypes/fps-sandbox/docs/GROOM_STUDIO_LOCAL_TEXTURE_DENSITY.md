# Groom Studio — textures locales, aperçu densifié et contacts différés

## Coiffage
Pinceau Boucler : les dix profils sont disponibles localement. Le guide conserve ses deux premiers points et sa longueur totale; les segments libres sont subdivisés si nécessaire (8 échantillons par période, 8 mm max), avec plafond de 64 points et refus explicite plutôt que sous-échantillonnage. Influence angulaire progressive, macro-direction estimée à partir du profil source, transport du repère transverse. Le profil cible catégoriel est enregistré par guide, même en cas d'influence partielle. Allonger et Peigner utilisent désormais ce profil local. La texture n'est pas une simulation microscopique ni une garantie de dégagement de la peau.

Format imbriqué schema3/rooted_curves_v2, version des données 3; migration du schema2/rooted_curves_v1 et du document standalone antérieur par héritage du profil global. Ancien V7 préservé. Undo/redo/cancel atomiques sur géométrie et profils, y compris modifications de profil seul. Tests : 181 assertions locales, 107 document, 821 forme (worker).

## Première densification
Expansion déterministe des 96 guides édités aux 768 racines canoniques (672 courbes enfants). Parent le plus proche compatible en orientation, calculé sur anatomie neutre et conservé lors des morphs; translation vers le follicule exact et rotation minimale de la normale parent vers la normale enfant. Chaque segment conserve sa longueur. Aperçu optionnel, filaire et non persistant. En simulation, les enfants non simulés sont masqués. Il ne s'agit pas encore d'interpolation multi-guides, ni de fibres physiques, de gestion de clumps/tresses ou de collision des enfants. Des discontinuités entre groupes et des pénétrations restent possibles. L'aperçu utilise la pose d'auteur au repos; il ne constitue pas un nouveau mode de skinning animé.

Mesures headless : construction de l'aperçu 4,575 puis 4,780 ms (96 guides/768 courbes); pas un frame-time GPU. Test synthétique 18 assertions; test intégré 75 393 assertions (vérifications par segment sur quatre morphologies, retour neutre, édition et génération). Vérifie les racines, parent stable, longueurs, édition de texture locale, undo/redo, save/load, croissance selon profil local, masquage des enfants en simulation et restauration.

## Contacts animés : préparation différée exacte
Topologie de référence immuable, cache des normales et de la validité des faces/arêtes/sommets à la demande par révision de pose. Les normales utilisent les mêmes formules et l'ordre de sommation que le calcul complet. Les requêtes sur coutures séparées ou invalidées conservent le statut incertain. La lecture publique des sommets renvoie une copie pour éviter une mutation externe silencieuse. Les diagnostics globaux de topologie restent coûteux et ne sont pas utilisés comme chemin normal à chaque image.

Comparaison sur 12 poses, 4 morphologies, 2 247 504 comparaisons de caractéristiques géométriques et 9 228 requêtes : zéro divergence, 277 assertions. P50/p95 :

| Mesure | Avant complet | Après différé |
|---|---:|---:|
| Préparation de contacts | 85,222 / 126,848 ms | 0,029 / 0,041 ms |
| Premier contact avec préparation | 85,320 / 126,999 ms | 0,184 / 0,260 ms |
| Lot de 769 requêtes avec préparation | 175,439 / 212,222 ms | 94,239 / 106,529 ms |

Le travail différé est inclus dans le coût réel des requêtes; ne pas confondre préparation et coût total. Comparaison facultative : définir GROOM_EAGER_REFERENCE vers la copie pré-optimisation build/human/groom-g2g3/contact-opt/body_pick_surface_before.gd puis lancer human_groom_posed_surface_test.gd depuis le projet. Le test standard n'exige pas cette copie locale. Log comparison.log dans le même dossier.

Test dynamique animé de 12 poses (1 guide 6 cm) : résultat géométrique identique, 69 assertions. P95 total 129,245 ms (mesure prime du lot précédent) -> 43,080 ms; refit 29,143 ms, préparation 0,025 ms, solve 16,816 ms (percentiles indépendants). CPU headless, aucune garantie de temps réel. Les coûts de refit intégral et de résolution restent à traiter; pas de CCD ni de preuve globale de non-pénétration.

## Validation et limites
Import Godot 4.7.2 et huit suites ciblées réussis (texture locale, document, expansion, atelier, dynamique animée, solveur, collision, contrat humain). Les trois nouvelles suites sont inscrites au registre; logs build/human/groom-density/final/ et studio-final.log. Aucun commit/push du code. Pas de nouvelle validation visuelle GPU, de CI complète ni de modification de l'animation. Prochaine priorité : groupements et coiffures attachées, interpolation maîtrisée des fibres, shading réaliste, puis qualification performance/LOD. Optimisations animées à poursuivre contre la référence exacte.

Régressions finales surface : 50 pick, 229 pose, 166 contact, 1186 dynamique statique, 69 dynamique animée, toutes réussies; logs build/human/groom-g2g3/contact-opt/final-*log.
