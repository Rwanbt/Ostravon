# Character Lab — accès client et navigation

Menu principal → Character Lab → Identité / Groom Studio / Animation Lab.

La scène `labs/character_lab/character_workshop.tscn` est une enveloppe de navigation des trois scènes existantes. Identité contient 303 contrôles de morphologie, tête/visage, peau, pilosité historique et animations de prévisualisation. Groom Studio conserve ses outils avancés ; Animation Lab reste indépendant du backend capillaire (53 os et 30 clips dans le fixture testé). À la première ouverture d'un atelier spécialisé, l'identité de départ est copiée via le schéma DNA 8 ; les brouillons restent indépendants, il ne s'agit pas d'une synchronisation en direct ni d'un transfert du groom avancé au personnage de jeu. Les trois scènes autonomes restent inchangées.

Chargement paresseux, un seul atelier visible et actif à la fois, SubViewport et traitement suspendus hors onglet ; ressources déjà ouvertes conservées en mémoire jusqu'à la fermeture. Navigation bloquée pendant une génération d'atlas. Retour au menu explicite avec confirmation : sauvegardes locales existantes à utiliser avant de quitter ; aucune sauvegarde automatique ni écrasement. Aucun changement de gameplay.

Exports clients Linux et Windows : inclusion des ressources humaines, scènes et scripts dépendants, JSON de rig/implantation et binaire racines. Le preset serveur dédié reste inchangé et n'affiche pas l'entrée Character Lab. Le menu compact adapte l'espacement des sept actions. Export de production du jeu non remplacé.

Validation : import Godot réussi ; 28/28 assertions Forward+ RTX3060 (navigation complète, quatre captures, anatomie copiée, restauration des brouillons, suspension des viewports, verrou de capture et retour) ; 24/24 depuis un PCK Linux exporté et exécuté hors du projet, 133 Mio de pack de test ; 188/188 suite settings/menu et dispositions 1920×1080, 1280×720, 1152×648. Total 240 assertions sur ces exécutions. Windows configuré mais pas exécuté sous Windows. Pas de test réseau ni de validation du groom avancé sur personnage animé.

Captures réelles : [menu](groom-review/character-lab-menu.jpg), [Groom Studio intégré](groom-review/character-lab-groom.jpg). Fichiers bruts locaux dans build/human/character-workshop-review (racine dépôt).

Suite priorisée : [roadmap Groom restante](GROOM_STUDIO_REMAINING_ROADMAP.md). L'identité unifiée et le pont vers un avatar jouable constituent P0.

## Unification création / ateliers

La création rapide est désormais le premier onglet du Character Lab, unique entrée du menu. Aperçu automatique, profil partagé, retour jouable unifié. Voir [CHARACTER_UNIFIED_WORKSHOP.md](CHARACTER_UNIFIED_WORKSHOP.md), qui remplace les anciennes descriptions de navigation.
