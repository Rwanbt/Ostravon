# Groom Studio — H0 master 98 304 fibres

## Contrat et portée

Plan H0–H5 validé le 11 décembre 2026 dans le vault, issue #69. Nouveau profil manuel "98 304 racines · master (atelier)" uniquement en mode Volume + Racines individuelles. Les anciens profils 24 576 et 49 152 sont inchangés (préfixes d'échantillonnage, budgets respectifs 1,2 M / 2,4 M sommets). Le master est borné à 4,8 M sommets et 16 points/fibre depuis l'interface, pas un budget de jeu.

Le noyau volumétrique crée directement un ArrayMesh à plusieurs surfaces par lots de 24 576 racines maximum, sans reconstruire ni recopier une surface complète entre lots. Répartition déterministe des IDs croissants, cap longitudinal global conservateur, validation des pins et refus atomique d'un lot omis ou invalide; aucun mesh partiel publié. Les lots de 49 152 fibres et moins gardent le chemin monolithique précédent. Les cartes et LOD réduits acceptent les IDs du master; les tubes hybrides peuvent avoir plusieurs surfaces et reçoivent tous le matériau actif. Pas de changement du document auteur, gameplay, animation ou réseau.

Cette première découpe ne rend pas encore le calcul asynchrone ou annulable. L'échantillonnage, les stencils et l'expansion conservent leurs caches par étape mais travaillent encore sur toute la population; mémoire GPU réelle et frame-time non qualifiés. L'ombre optique existante reste plafonnée à 4 M échantillons, grille 48³ et tau encodé <=4; elle est disponible sur la fixture master mais peut saturer ou refuser d'autres coiffures. Pas de nouvelle garantie physique.

## Qualification Forward+

Banc existant `tests/human_groom_master_density_test.gd -- --capture` (hérite du test de haute densité), RTX 3060, Godot 4.7.2, 798 × 571, même coiffure lisse 192 guides et paramètres que le rapport haute densité. Rayon nominal 40 µm, scale ×1, flux, clump, pigmentation et lumière identiques; 8 captures + 8 masques, 38 assertions, zéro échec. Les micro-clumps peuvent se modifier selon la population. Aucun changement de document, aucune omission. Préfixe de bindings et largeurs 49 152 exacts.

| Mesure | 49 152 | 98 304 |
|---|---:|---:|
| Sommets | 2 359 296 | 4 718 592 |
| Triangles | 4 423 680 | 8 847 360 |
| Racines antérieures | 12 966 | 25 865 |
| Temps reconstruction CPU | 20,01 s | 39,55 s |
| Construction mesh | 5,61 s | 11,65 s |
| Échantillonnage | 4,07 s | 7,31 s |
| Face | 66,64 % | 77,61 % |
| Profil | 95,14 % | 97,55 % |
| Dessus | 99,40 % | 99,99 % |
| Dos | 99,97 % | 100 % |

RSS maximal du processus sur le banc GPU : 3 234 124 KiB (~3,08 Gio), durée totale 85,51 s, includes both profiles and captures; not isolated memory footprint of master. Ce ne sont pas des mesures FPS. Les pourcentages sont des proxies pixel-majoritaires du scalp visible dans le cadrage, pas une transmittance physique. Aucun pixel majoritairement cheveu sur ROI visage frontal; dessus, petite ROI visage 93,03→98,11 %, à contrôler. La vue couleur montre encore du grain et une bordure frontale clairsemée. H0 n'atteint pas la cible visuelle et ne prétend pas résoudre H1/H2.

Preuves locales `build/human/groom-master/captures/density-review.json` et `capture.log`. Suite H1 : couverture originale dérivée des racines, puis H2 : couches couvrantes et fibres extérieures, séparation des métriques peau/fibres. Les mesures de runtime, de morphologies/attaches master, annulation et cache spatial restent à qualifier.

Test master headless 21/21, y compris LOD 1, cartes et hybride sans protection; 152,77 s, RSS maximal 1 546 048 KiB. Quatre régressions : volumetric mesh 4643, hybride 25, surface samples 148817, workspace 222, zéro échec. La CI du checkpoint a0fe773 a validé toutes les suites Groom mais échoué sur network parity; scénario réseau hors périmètre, pas de correction réseau dans ce lot.
