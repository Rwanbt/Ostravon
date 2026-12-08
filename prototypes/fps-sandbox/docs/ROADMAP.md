# Feuille de route technique

## 0.1.1 · Fondations

- Structurer le projet Godot et fournir le Movement Lab comme scène principale.
- Définir les repères métriques et les parcours de référence pour tester les collisions et les futurs déplacements.

## Déplacement local

- Introduire un contrôleur FPS GDScript avec des réglages mesurables pour la marche, le saut et l’accroupissement.
- Le faire apparaître sur le marqueur du Movement Lab. Valider les escaliers, les pentes, les distances de saut et les hauteurs de passage sur la carte.
- P0.2.2 : fiabiliser la montée et la descente d’escaliers à faible accélération, ajouter le profil expérimental Ostravon Hybrid et persister les réglages F1 entre les sessions.

## Environnement

- E0.1 : variante visuelle du Movement Lab avec bibliothèque de matériaux PBR, textures CC0, ciel et éclairage naturel. Voir [ENVIRONMENT_ASSETS.md](ENVIRONMENT_ASSETS.md).
- Valider le rendu et les FPS sous Forward+ dans l'éditeur ; comparer 1K et 2K selon le budget GPU et le budget mobile.

## Première boucle de jeu

- Construire une petite zone d’exploration et valider une boucle locale de collecte et de construction.
- Définir les formats de données et les règles de sauvegarde à partir des besoins observés sur cette boucle.

## Monde partagé et persistant

- Prototyper un serveur faisant autorité et mesurer la réplication des déplacements.
- Tester la persistance du monde et la reprise après interruption avant d’étendre la simulation.
- Introduire progressivement le PvE, le PvP, l’économie et la simulation de civilisation dans des scénarios mesurables.
