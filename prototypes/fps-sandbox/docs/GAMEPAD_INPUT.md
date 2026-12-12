# Réglages manette

## Caméra et déplacement

La zone morte intérieure ignore la dérive au repos. La zone extérieure détermine à partir de quelle déviation le stick atteint toute sa vitesse. La courbe règle la finesse des mouvements près du centre. Le stick de déplacement utilise sa propre zone morte.

La vitesse maximale et les multiplicateurs horizontal et vertical sont indépendants à la hanche et en visée. Un multiplicateur de 1 conserve la vitesse de base ; 0,5 la divise par deux sur l’axe concerné.

L’accélération fait monter progressivement la vitesse après une déviation du stick. Le boost ajoute un surcroît de vitesse seulement si le stick reste au-delà du seuil pendant le délai configuré. Un multiplicateur de boost de 1 le désactive. Les deux temporisations sont réinitialisées en recentrant le stick ou en quittant le contrôle de la caméra.

Les valeurs ajoutées sont neutres par défaut : un ancien profil conserve ses réglages et son comportement. Le boost et l’accélération ne suivent aucune cible et ne constituent pas une aide à la visée.

## Assignations et combos

Dans **Paramètres → Manette**, le style des glyphes peut suivre la manette détectée ou être forcé sur Xbox ou PlayStation. Les noms accessibles restent disponibles à côté des symboles.

Pour ajouter un combo, choisir son action dans l’éditeur et lancer la capture. Sur une seule manette, maintenir les modificateurs dans l’ordre souhaité, puis appuyer sur le déclencheur final. **Start** enregistre ; **Select** ou **Échap** annule. Le combo s’ajoute à l’assignation simple sans la remplacer. Si le déclencheur appartient déjà à une autre action, l’éditeur nomme le conflit avant de demander une confirmation : en l’acceptant, les deux actions peuvent se déclencher.
