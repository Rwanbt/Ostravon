# Groom Studio — feuille de route restante après intégration du Character Lab

Date : 2026-12-12. Baseline groom : 69762ae, feat/groom-layered-coverage. Ce document priorise les livrables utilisables ; il ne remplace pas les preuves H0–H5 ni les critères historiques. Les priorités et seuils ci-dessous sont une proposition de travail, pas des résultats acquis.

## État vérifié

| Phase | Déjà réalisé | Encore ouvert |
|---|---|---|
| H0 | Masters jusqu'à 98 304 sources, lisse/3A/4C ; récupération des repères 4C | Export préparé robuste, génération annulable/asynchrone, budgets froid/mémoire, attaches haute densité |
| H1 | Implantation, fonds UV, guides éditables, couverture dense statique sur fixtures neutres | Raies/rasage, bordures naturelles, morphologies et coiffures diverses en conditions gameplay |
| H2 | Rubans GPU directs, matériau avancé, oracle Cycles, boucles 4C indépendantes | Réalisme des volumes et distributions, cheveux longs et autres profils, saturation du volume optique, diffusion et ombres |
| H3 | Cache résident, 50/25 %, atlas 13 vues signé, LOD automatique 65/90 px | LOD moyen conservant couverture, atlas profondeur/relighting, transitions angulaires, streaming et budget mémoire |
| H4 | Solveur de guides historique, transfert GPU expérimental, mouvement secondaire isométrique | Vrai solveur multi-profils et contacts, attaches, longueurs, cheveux longs, collisions en mouvement |
| H5 | Test statique 12 clones partageant ressources, viewport 11,077→1,310 ms GPU | Personnage animé, profils distincts, FPV/TPV, réseau, budgets de scène et plateformes |

La baisse GPU mesurée est celle du viewport 798×571 RTX3060, pas un FPS MMORPG ni un gain de VRAM démontré. Les modes expérimentaux ne sont pas validés comme défaut de production.

## P0 — Livrer une chaîne complète de création vers le jeu (H0/H5)

- [ ] Profil versionné unique : anatomie, peau, visage, document groom, matériaux, identifiants de ressources et réglages persistants. Migration et validation des sauvegardes existantes ; ne pas assimiler le groom historique au groom avancé.
- [ ] Pont explicite Identité ↔ Groom Studio ↔ Animation Lab : appliquer et réappliquer l'anatomie sans écraser un groom, prévisualiser le même groom sur le squelette animé, conserver undo/redo et sauvegardes. La navigation actuelle ne partage que la copie initiale et garde les brouillons indépendants.
- [ ] Préparer/exporter les ressources du groom en dehors du frame loop : géométrie proche, LOD, matériaux, atlas, hash, version et budgets. Cache disque par identité de contenu, atomicité, annulation et contrôle des limites.
- [ ] Monter un personnage local jouable dans une scène d'intégration isolée : tête, rig, cheveux suivant l'animation et contrôleur LOD ; vérifier FPV/TPV, caméra et fallback si ressource invalide. Ne pas remplacer le mannequin du gameplay par défaut sans validation.
- [ ] Interface de joueur simple : choix des presets, longueur/densité/couleur, sauvegarde/rechargement ; garder la sculpture et les diagnostics avancés en atelier.

Porte : créer une identité personnalisée, coiffer, sauvegarder, relancer le client, recharger le même profil, afficher le groom sur le personnage animé sans régénération par frame ni perte silencieuse. Un preset réellement jouable suffit pour ce premier jalon.

## P1 — Terminer la qualité capillaire sur un ensemble représentatif (H1/H2)

- [ ] Matrice courte : lisse court/long, ondulé, 3A, 4C, rasé/dégradé et une coiffure attachée ; morphologies tête large/étroite ; teintes claires/foncées.
- [ ] Corriger la forme macro, la distribution et les plaques résiduelles des boucles ; ajuster l'implantation, la raie, les baby hairs, le taper et le frizz à calibre physique constant.
- [ ] Corriger la saturation d'encodage du volume optique (38,47 % mesurée sur le master 4C historique), réponse pigmentaire, transmission, anisotropie, auto-ombrage directionnel et ombres plus crédibles. Éviter la simple augmentation d'épaisseur ou l'occultation opaque du cuir chevelu.
- [ ] Vérifier les attaches, mèches protégées, tresses/chignons et accessoires sur le chemin avancé GPU ; garder le fallback pour les cas non supportés.
- [ ] Préparer une petite bibliothèque de presets de référence réellement réalistes et exploitables, avec revue visuelle au repos et en mouvement, plusieurs distances et éclairages. Utiliser Cycles comme diagnostic indépendant quand utile.

Porte : pas de racines perdues/doubles, aucune inflation arbitraire, couverture dense géométrique de référence >90% lorsque la recette l'exige (pas de seuil sur la bordure naturellement clairsemée), pas de défaut évident de silhouette, plaques, raie ou peau à travers. Les mesures de couverture ne remplacent pas la revue de réalisme.

## P2 — Optimisation et LOD réellement utilisables en jeu (H3)

- [ ] Choisir une représentation proche validée par famille de cheveux (rubans/tubes pour courbes serrées, cartes/mèches si elles préservent la projection).
- [ ] Remplacer le thinning moyen insuffisant par une représentation agrégée conservant la couverture et l'éclairage directionnel. Ne plus répéter les heuristiques de sous-sélection sans gain visible.
- [ ] Atlas distant : capturer profondeur et informations d'éclairage exploitables, réduire les transitions d'angle, préserver occlusion de la tête, normaliser alpha/mips, gérer angles non couverts et fallback. Hystérésis 65/90 px actuelle = point de départ, pas seuil de production.
- [ ] Préparer LOD hors frame loop, cache partagé et borné par hash, streaming/éviction, mesurer VRAM réelle et coût d'upload ; ne pas garder systématiquement tous les LOD géométriques résidents pour chaque identité.
- [ ] Mesurer zoom, orbite, mouvement animé, scintillement et transitions ; fixer seuils de qualité et budgets au moyen de mesures appariées, pas du nombre de triangles seul.

Porte : transitions sans reconstruction synchrone ni artefact évident, LOD stables dans le jeu, coût GPU/CPU et mémoire mesurés à 1080p et sur plusieurs configurations. Éclairage et cas non pris en charge doivent avoir un repli explicite.

## P3 — Physique capillaire (H4)

- [ ] Conserver le mouvement secondaire borné en fallback à faible coût.
- [ ] Simuler des axes macro/guide rods à résolution adaptée aux textures avec contraintes de longueur, courbure, inertie, gravité et damping, pas de déplacement additif non contraint.
- [ ] Transporter les repères et détails de boucle autour des axes, préserver racines, attaches, torsion et longueur ; valider interpolation CPU/GPU.
- [ ] Collisions tête, cou, épaules et corps, puis accessoires/casque et attaches ; contrôle contre peau posée et pas uniquement capsules.
- [ ] Qualification poses et animations idle/marche/course/saut/roulade, cheveux longs et bouclés, arrêt/teleport ; métriques de longueur, pénétration, stabilité et budget. L'XPBD 4C 12 guides a échoué au pas 32 ; ne pas considérer la rotation secondaire comme une simulation complète.
- [ ] LOD de simulation : seulement les personnages visibles/proches, pas fixe borné, interpolation et fallback ; GPU/compute si le profilage le justifie.

Porte proposée : aucun échec ou divergence sur les séquences de référence prolongées, attaches stables, erreurs de longueur et pénétration documentées avec tolérances validées, absence de clipping visible, coûts compatibles avec la scène jeu.

## P4 — Qualification MMORPG et livraison (H5)

- [ ] Personnages distincts animés, coiffures et morphologies variées, 1/5/20/50 acteurs, approche/éloignement et changement de vue. Mesurer temps CPU/GPU P50/P95/P99, VRAM, RAM, draw calls, chargement, upload et transitions, isoler le coût marginal des cheveux.
- [ ] Budgets de rendu par plateforme à établir sur scènes représentatives (RTX3060, RTX4070 laptop, GPU plus modeste ; profils Linux/Windows, mobile séparément). Objectif de fluidité total à 60 Hz = 16,67 ms par frame, budget cheveux à allouer après mesure, pas garantie de FPS.
- [ ] Réseau/persistance : références d'assets et paramètres versionnés validés, limites de taille/densité, cache et distribution ; éviter de synchroniser les milliers de courbes ou de simuler toutes les fibres côté serveur. État de secours en cas d'incompatibilité. Tester reconnexion et joueurs distants.
- [ ] CI, tests de régression et exports clients avec ressources brutes ; serveur sans ateliers/assets humains tant qu'il n'en a pas besoin. Contrôle consommation mémoire, temps de démarrage et profil compatible.
- [ ] Documentation du format, workflow de création, intégration et budgets pour Scott. Séparer défauts bloquants de qualité optionnelle ; activer un défaut production uniquement après revue et accord.

Porte : scénario de jeu reproductible avec identité sauvegardée et groom rendu sur avatars animés, aucun crash/erreur ni perte de données, budget total et mémoire établis sur machines cibles, comparaison visuelle approuvée. Préparer PR vers dev ; pas de merge implicite.

## Ordre recommandé

P0 d'abord, en parallèle de P1 sur quelques coiffures représentatives. P2 et P3 avancent sur le personnage intégré, P4 mesure les vrais coûts et sert de porte de livraison. Chaque itération doit produire une fonction utilisable ou résoudre un blocage mesuré. Limiter les comparateurs à ceux qui changent une décision technique. Conserver les références historiques et documenter les échecs. Ne pas attendre un réalisme parfait d'une coiffure pour démarrer le jeu.

### P1 checkpoint — compact 4C and HDR optical encoding

See [GROOM_STUDIO_P1_COMPACT_HDR.md](GROOM_STUDIO_P1_COMPACT_HDR.md). Mode15 and HDR opt-in; geometry and mass metrics improved, four-family review reveals remaining sparse frontal coverage on other profiles.

### P1 — raie et implantation ciblée

See [GROOM_STUDIO_P1_PART_BAND.md](GROOM_STUDIO_P1_PART_BAND.md): explicit part field and separate 7–18mm sampling preference, both opt-in. Real short/long coverage improvements but crown tradeoff remains; no production defaults.

### P1 — préservation du sommet et irrégularité frontale

See [GROOM_STUDIO_P1_CROWN_EDGE.md](GROOM_STUDIO_P1_CROWN_EDGE.md): opt-in crown attenuation and bounded irregularity inside the scalp mask. Final crown100 recovers +4.270/+6.165 percentage points of whole-top coverage (short/long) versus part+band, but remains below the no-part baseline. Edge redistribution is measurable; frontal edge improvement is not demonstrated. Nine CPU suites (19,493 assertions) and six actual GPU probes (204 checks, including interim short50 mask) pass. Final short/long capture comparisons archived. Continue with targeted crown/edge shape and long-hair realism, not another uncontrolled density increase; no production defaults.

### P1 — première bibliothèque avancée

Voir [GROOM_STUDIO_P1_ADVANCED_LIBRARY.md](GROOM_STUDIO_P1_ADVANCED_LIBRARY.md) : huit recettes anatomiques, guides persistants et miniatures réelles, longueur 75–125%, création unifiée. Qualification visuelle encore insuffisante au budget avatar actuel de 3 072 fibres ; priorité suivante : densité d’aperçu/rendu exploitable et préparation plus fluide, avant extension de la bibliothèque.

### Réorientation artistique — huit portraits approuvés

La première bibliothèque P1 est refusée visuellement. Les huit nouvelles cibles (parité 4 hommes/4 femmes) et les deux premiers prototypes sont détaillés dans [GROOM_REFERENCE_REPRODUCTION.md](GROOM_REFERENCE_REPRODUCTION.md). Aucun prototype accepté visuellement ni ajouté au créateur ; priorité à la reconstruction de chaque silhouette.


### P1 — huit géométries de référence et transport distal

Voir [GROOM_REFERENCE_REPRODUCTION.md](GROOM_REFERENCE_REPRODUCTION.md), deuxième cycle. Les huit prototypes sont maintenant définis, non exposés au créateur. Le transport des longueurs et la génération directe des 768 racines corrigent deux causes d'écartement des mèches ; validation CPU ciblée et captures Forward+ de diagnostic. Fidélité des silhouettes, mèches/boucles et réponse optique encore insuffisantes, aucune validation artistique. Garder les réglages expérimentaux opt-in et mesurer ensuite le coût réel en jeu avant intégration.


### P1 — revue utilisateur et priorité féminine

Crop texturé et afro court acceptés sur les captures V3 ; préserver les générateurs et réglages associés. Les six autres sont refusés, priorité aux quatre féminines. Les générateurs V4, les nouveaux tests de mèches et le probe de morphologie féminine sont décrits dans [GROOM_REFERENCE_REPRODUCTION.md](GROOM_REFERENCE_REPRODUCTION.md). Continuer à qualifier le profil, le drapé et la lisibilité des boucles avant toute intégration.
