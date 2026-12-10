# RFC — Canaux vocaux de proximité et entre amis

Statut : proposition d'architecture, exigence fonctionnelle confirmée le 9 décembre 2026. Aucun transport ou backend sélectionné. Référence : ADR-0007 et #50.

## Contrat de routage

- `VoiceProximity` : flux continu mono, source à la bouche de l'avatar, auditeur à la tête locale. Propagation, directivité, occlusion, transmission, réflexions et spatialisation selon le backend qualifié. Aucun double gain, panning ou HRTF. Une porte fermée n'implique pas systématiquement le silence ; la sélection réseau doit couvrir les chemins audibles indirects.
- `VoiceFriends` : canal privé avec adhésion et autorisation vérifiées côté serveur ; indépendant de la distance, de la faction et de la géométrie. Lecture intelligible non spatialisée, hors du moteur acoustique. La portée inter-mondes reste à arbitrer.
- Réception simultanée des deux canaux. Destination d'émission explicite, exclusive par défaut, push-to-talk distinct et indication visuelle. Aucune retransmission involontaire entre canaux. Déduplication du même flux si reçu deux fois, sans fusionner les autorisations.
- Les flux continus ne sont pas des événements de tir répétés : identité de flux, numéro de séquence, horodatage média, début/fin, buffer de jitter borné, annulation à la déconnexion et au changement de scène. Les délais réseau, codec et propagation ne doivent pas être appliqués deux fois.

## Responsabilités

Capture micro locale sur consentement, gain, suppression de bruit et écho à évaluer ; codec vocal basse latence (Opus candidat, non retenu), transport média authentifié et chiffré, séparation des commandes fiables de session et des trames temps réel. Pas de calcul acoustique côté serveur ; autorité sur identité, position, abonnement, invitations, révocation, blocage et quotas. Ne pas envoyer de voix de proximité à des clients hors de l'ensemble d'intérêt acoustique conservateur ; ne jamais faire confiance à une position fournie par le flux vocal. Révocation serveur avant redistribution, sans promesse de rappeler les paquets déjà livrés. Pas d'enregistrement permanent ni de transcription par défaut ; politique de signalement et conservation à arbitrer. Ne pas journaliser les PCM ou secrets en production.

Les deux bus sont indépendants des huit bus d'événements actuels, de la musique et de l'UI. Volume global et par canal, volume par interlocuteur, mute local, blocage, indicateur d'émission/réception, test micro et choix de périphériques. Les limites, permissions OS, reconnects, changement de périphérique et accessibilité doivent être testés sur chaque plateforme cible. Pas de ducking automatique des informations de gameplay par défaut. Le mélange conserve la réserve de dynamique et la protection de sortie.

## Qualification avant intégration

1. Étendre A3.13/A3.14 avec un contrat séparé pour les flux continus et le repère bouche/tête ; ne pas modifier la référence A1–A3.7 ni choisir un moteur par anticipation.
2. Ajouter un stimulus vocal synthétique reproductible et non personnel au banc : flux longs et intermittents, locuteurs mobiles, porte et couloir, canal privé simultané, changement de canal. Tester 1/4/8/16 locuteurs actifs avec les charges de jeu 8/32/128 sources, en conservant la matrice acoustique existante. Les nombres sont des propositions de screening et non des limites gameplay.
3. Mesurer séparément codec, transport, jitter/pertes, simulation, DSP, mémoire, débit, latence bout-en-bout et intelligibilité ; tests casque et plateformes. Préserver les critères #50 ; aucun seuil assoupli. Qualifier la charge serveur et la confidentialité par tests d'autorisation négatifs (non-membre, blocage, révocation, usurpation, sortie de zone, reconnexion).
4. Comparer les transports et codecs libres, licences, maintenance, intégration Godot, compatibilité Windows/Linux/macOS/Android/iOS et coût d'exploitation avant ADR dédiée. Aucun fournisseur ni architecture réseau définitive adoptés ici.
5. Prototype isolé de voix privée puis proximité, tests de coexistence avec le gameplay et validation avant migration A5. Aucun accès micro ou réseau supplémentaire dans le jeu tant que cette étape n'est pas approuvée.

## Questions ouvertes

Portée du canal amis (groupe, monde, inter-mondes), distance et modes chuchoter/parler/crier, interaction avec infiltration, règles de modération et signalement, politique de priorité, budgets et seuils après mesures. Les réglages proposés ne sont pas des arbitrages définitifs.
