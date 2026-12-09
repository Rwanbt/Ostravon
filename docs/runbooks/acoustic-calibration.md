# A3.7 — Recette acoustique reproductible

**Statut :** laboratoire et preuves automatiques disponibles ; premier retour d’écoute d’Erwan positif ; recette humaine détaillée
ouverte. Les seuils de présentation et coefficients sont des candidats de
calibration, pas des constantes physiques mesurées ni des règles compétitives
approuvées.

## Préparation

Depuis le menu principal du prototype, choisir **Laboratoire acoustique**.
Le laboratoire n'a pas besoin d'un serveur. Il ne lance aucun son à l'ouverture.
Il utilise les enregistrements existants et la même chaîne de présentation des
tirs observés que le jeu. Les volumes Master, Effects et trims courants restent
inchangés ; le rapport inclut leurs valeurs. Commencer à faible volume, utiliser
le même casque et niveau pour chaque A/B ; arrêter si l'écoute est inconfortable.
Éviter de modifier l'égaliseur, le surround virtuel ou la normalisation entre A/B.

Depuis l'éditeur Godot 4.7.2, ouvrir
`res://labs/acoustic_lab/acoustic_lab.tscn` et lancer la scène. En ligne de
commande, depuis `prototypes/fps-sandbox` :

```bash
godot --path . res://labs/acoustic_lab/acoustic_lab.tscn
```

Les contrôles permettent de fixer un clip (quatre pistolet, trois SMG),
le scénario, la distance/direction, les matériaux et ouvertures disponibles.
Le marqueur orange représente la source ; il peut être masqué. L'auditeur
est la caméra de référence, non un avatar jouable. La surface décorative du
terrain dégagé n'a pas de collision pour obtenir une référence sans réflecteur.
Les parois des autres scènes possèdent des collisions réelles et visibles.

## Procédure A/B

1. Sélectionner le scénario et conserver **Pistolet 1** au début.
2. Choisir le mode de référence, jouer un tir. Après un intervalle de
   décroissance de 0,5 s, le laboratoire capture 1,6 s sur le bus Effects
   après le limiteur. Ne pas modifier le volume pendant la mesure.
3. Noter le ressenti puis copier le relevé JSON. Une capture indisponible
   n'est pas une preuve de silence. Si un résidu est signalé, attendre
   davantage et répéter. La fenêtre finie ne garantit pas de capturer toute
   la queue d'un grand espace.
4. Changer **une seule** variable (mode, matériau, porte, distance ou direction),
   puis répéter. Les mesures de la norme stéréo ne sont ni des LUFS, ni des dB SPL,
   ni un RT60 ; le pic numérique n'est pas une mesure de sonie.
5. Refaire les scénarios avec un clip SMG fixe. Les autres échantillons sont
   disponibles pour détecter les cas particuliers, pas pour changer de
   référence entre deux mesures.

Les modes distinguent le direct sans occlusion (atténuation et panoramique
natifs conservés), l'occlusion seule, les réflexions avec/sans réponse
matériau, les contournements, le champ tardif et le traitement complet
avec/sans cache. Les modes isolés conservent le direct, sauf son occlusion
explicitement désactivée. Les rapports donnent trajets et paramètres tardifs,
pas une décomposition mesurée de chaque contribution dans le mix total.

## Grille d'écoute — à remplir par Erwan et Scott

| ID | Scène et comparaison | Résultat attendu à examiner | Statut |
|---|---|---|---|
| R01 | Terrain, direct, 1/10/40/100/200/251 m | Niveau décroissant, portée utile compatible avec le gameplay ; absence de nouveau signal à 251 m | À écouter |
| R02 | Terrain, 10 m, gauche/droite, repère masqué | Direction identifiable sans regarder ; faire au moins 10 essais de chaque côté avec un tiers qui choisit l'ordre | À écouter |
| R03 | Façade, direct/occlusion puis réflexions | Façade perceptible, pas d'écho artificiellement dominant | À écouter |
| R04 | Mur, occlusion seule puis réflexions ; retirer la paroi latérale | Retour latéral malgré le masque direct, disparition du retour quand la paroi est retirée | À écouter |
| R05 | Même géométrie, métal/bois/roche/tissu ; réponse matériau A/B | Variation de niveau, timbre et diffusion cohérente, transitoire non dénaturée | À écouter |
| R06 | Angle et porte, occlusion puis contournement ; porte ouverte/fermée/rouverte | Retour par l'ouverture, fermeture sans trajet fantôme, restitution au retour | À écouter |
| R07 | Pièce béton, fermé/ouvert, auditeur intérieur/extérieur ; occlusion seule/champ tardif/complet | Enveloppement et décroissance distincts, pas de réverbération uniformément forte en plein air | À écouter |
| R08 | Entrepôt métallique / tunnel / tissu | Grande pièce distincte de la petite absorbante, tunnel avec fuite ; vérifier la queue et l'intelligibilité | À écouter |
| R09 | Même scène et clip, cache A/B | Pas de différence perceptible hors variation de temps de traitement | À écouter |
| R10 | Arena/Movement Lab : déplacement réel, tirs locaux/distants, portes/obstacles si disponibles | Réverbération crédible en déplacement, direct lisible, aucune coupure parasite ; les trajets d'un tir restent figés à l'émission | À écouter |
| R11 | Partie à deux, rafales et tirs simultanés, autres sons | Indices tactiques stables, sons directs préservés, pas de transitoire trompeuse derrière un mur en surcharge ; UI/musique indépendantes | À écouter |
| R12 | Charge en jeu, réglages graphiques et audio identiques | P95/pic du service acoustique F1, FPS et frametimes, mémoire du processus ; isoler autant que possible le coût DSP | À mesurer |

Ne pas déduire une validation humaine d'une mesure numérique. Les transitions
R10–R11 demandent le jeu réel ; le laboratoire contrôlé permet seulement
des comparaisons entre émissions à des positions définies. Les seuils de
localisation, sonie, rapport direct/retour et coût final seront fixés après
recette humaine, pas arbitrairement dans le prototype.

## Relevé par machine et plateforme

```text
Commit / build :
Date / testeur :
Machine / OS / pilote audio / sortie / casque :
Réglages graphiques / fréquence et nombre de canaux audio :
Master / Effects / trims / traitements OS :
ID du test / scène / clip / mode A / mode B :
Écoute (localisation, timbre, décroissance, masquage, gêne) :
Verdict : OK / à corriger / non testé
Relevé JSON A et B :
FPS / frametime / diagnostic F1 / mémoire (pour R12) :
Anomalie reproductible et conditions :
```

Effectuer au minimum Linux et Windows sur les deux postes disponibles.
Les observations du testeur et les mesures doivent référencer le même build.
Ne pas modifier les coefficients ou sauvegarder un nouveau mix avant
d'avoir identifié la comparaison qui échoue. Les décisions de calibration
doivent conserver les valeurs avant/après, leur motif et un nouveau test.

## Contrôle automatique

Depuis `prototypes/fps-sandbox` :

```bash
godot --headless --path . --editor --import
godot --headless --path . --fixed-fps 60 --script res://tests/acoustic_lab_test.gd
godot --headless --path . --audio-driver Dummy --script res://tests/acoustic_lab_render_probe.gd
godot --headless --path . --audio-driver Dummy --script res://tests/acoustic_late_field_render_probe.gd
godot --headless --path . --audio-driver Dummy --script res://tests/acoustic_material_render_probe.gd
godot --headless --path . --fixed-fps 60 --script res://tests/acoustic_cache_load_probe.gd
```

Sous Windows, remplacer `godot` par le chemin vers l'exécutable console Godot
4.7.2 ; les arguments sont identiques. Utiliser le runner partagé
`tests/run_all.sh` ou `tests/run_all.ps1` pour la régression complète.
Les sondes de capture doivent fonctionner en temps réel, sans `--fixed-fps`.
Le pilote Dummy capture le mix interne mais ne rend pas le son au casque.
Les mesures DSP de processus, les performances GPU et l'écoute sur appareil
réel restent distinctes des tests du solveur.

## Limites à traiter avant une validation de production

- Champ tardif à deux rebonds tracés, ordres supérieurs approximés par DSP.
- Géométrie échantillonnée et ouvertures potentiellement manquées.
- Pas de propagation tardive pour les familles autres que les tirs.
- Aucun cache géométrique persistant entre ticks ; rendement PCM dépendant
  des variantes, pics CPU synthétiques encore élevés.
- Le budget A2 peut momentanément laisser un nouveau direct non masqué en
  surcharge. C'est un défaut potentiel de lisibilité compétitive : ne pas
  approuver R11 sans le vérifier.
- Les trois réverbérations natives ont un état DSP global ; la mesure
  totale du processus ne permet pas d'isoler leurs coûts.
