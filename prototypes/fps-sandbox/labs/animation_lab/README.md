# Animation Lab — qualification des poses et des appuis

Le laboratoire d'animation peut afficher une grille plate optionnelle à `Y=0`.
Elle sert uniquement de repère visuel pour lire une pose (hauteur du bassin,
position des appuis, orientation du corps) : un pas de 1 m sur ±4 m, l'axe X en
rouge et l'axe Z en bleu.

## Activation

La grille est **désactivée par défaut**, donc la scène neutre et les captures de
référence reproductibles restent identiques tant qu'on ne l'active pas.

- Au clavier : touche `G` pour basculer la grille pendant l'exécution.
- En édition : cocher la propriété exportée `reference_grid_enabled` du nœud
  `AnimationLab` (la valeur par défaut reste `false`).
- Par script ou par test :

```gdscript
lab.set_reference_grid(true)   # afficher
lab.set_reference_grid(false)  # masquer
lab.reference_grid_visible()   # état courant
```

La grille est construite dans `preview.stage` sous le nœud `ReferenceGrid`, sans
ombre portée, sans collision et sans matériau partagé avec le personnage.

## Limites

- C'est un repère **visuel**, pas un sol physique : aucune collision n'est
  ajoutée, aucune IK ni résolution de contact n'est appliquée.
- La grille ne prouve pas que les pieds ou les mains touchent le sol ; une pose
  peut flotter ou traverser le plan `Y=0`. Toute affirmation de contact doit
  venir d'une mesure numérique, pas de cette image.
- Le laboratoire ne charge volontairement pas le backend de groom ; la grille ne
  change rien à ce périmètre.

## Référence avant correction IK

Depuis le dossier du prototype, sous Godot 4.7.2 :

```powershell
godot --headless --script res://tools/human/animation/probe_animation_contacts.gd -- "--out=$env:TEMP/ostravon-animation-baseline.json"
$env:OSTRAVON_HUMAN_CAPTURE_DIR = "$env:TEMP/ostravon-animation-reference"
godot --rendering-method forward_plus --script res://tools/human/animation/capture_animation_lab.gd -- --reference-grid
```

La sonde compare la hauteur d'une approximation par la cheville à celle des
sommets skinnés des pieds : 30 clips, 24 phases, quatre morphologies. Les deux
runs de référence donnent la même empreinte (`caa29e626c4a139102f2586cfbb898c592e244afc721cb305145d52212ee5dbf`).
Sur le corps neutre, l'approximation et les sommets divergent sur 161 des 1 440
échantillons pied-phase. En particulier, `Walk` compte 12 phases d'appui par
pied selon les sommets, contre 7 à gauche et 1 à droite selon l'approximation.
`Idle` présente une pénétration de semelle d'environ 11 mm. Ces valeurs
décrivent le retargeting brut, pas des critères d'acceptation.

Le calcul des sommets est un skinning CPU indépendant ; il n'a pas encore été
comparé à un bake moteur en rendu réel. Le déplacement horizontal d'un pied
dans un clip sur place ne mesure pas un glissement monde : il manque un profil
de déplacement. De même, une pose de franchissement n'est pas qualifiée par
rapport au seul plan `Y=0` : il manque la géométrie du support.

## Essai IK vertical sur Walk

```powershell
godot --headless --script res://tools/human/animation/probe_animation_contacts.gd -- --clips=Walk --samples=48 --walk-vertical-ik "--out=$env:TEMP/ostravon-walk-ik.json"
```

L'option ne modifie que l'expérience dans la sonde, pas le laboratoire. La
correction sur quatre morphologies n'agit que sur six phases par pied (sur 48),
avec des rampes aux bords des fenêtres. La pénétration maximale du pied gauche
sur ces seules phases passe de 5,7 à 3,6 mm au neutre et de 9,9 à 5,6 mm pour
la grande taille extrême. La semelle est remesurée après IK ; elle suit la
translation verticale demandée avec au plus 0,09 mm d'écart sur cet ensemble
de sommets. La pose aux deux extrémités de la boucle est identique ; la
continuité de vitesse et les contacts hors fenêtre restent à qualifier.

La variante `--walk-wide-windows` couvre 30 phases par pied sur 48. Sur la
grande taille extrême, les minima actifs passent de −29,1 à −1,5 mm à gauche
et de −28,6 à −8,5 mm à droite. En contrepartie, la correction ajoute jusqu'à
0,592 m/s près d'un bord de fenêtre et l'écart de suivi de la semelle atteint
3,18 mm. Ce compromis ne justifie pas un branchement de cette variante dans le lab.

La variante `--walk-three-tap` lisse cycliquement la pénétration mesurée et ne
commande qu'un déplacement vers le haut. Sur les quatre morphologies testées,
le pic de vitesse de correction descend à 0,342 m/s et la pire pénétration
résiduelle à 3,9 mm. Le corps neutre conserve toutefois davantage de pénétration
qu'avec les fenêtres larges (2,51 contre 0,94 mm). La correction peut relever
un pied en balancement de 4 mm : il ne s'agit pas d'un verrouillage d'appui.

La touche `K` affiche l'aperçu IK vertical, désactivé par défaut. Il rejoue
la calibration à 48 phases du lissage trois points uniquement pour `Walk`
sur quatre identités calibrées : neutre, petite taille (`height=-0.65`,
`gender=-0.55`, `weight=0.45`), grande taille musclée (`height=0.55`,
`muscle=0.70`, `shoulders=0.50`) et taille maximale (`height=1.0`). Les autres
paramètres doivent être à zéro. Entre les phases, une interpolation cubique
cyclique conserve les valeurs calibrées et raccorde la vitesse de correction.
Il n'y a pas d'interpolation entre morphologies. Activez le contrôle en
pause, puis lancez la lecture : la correction reste active à la reprise et
à l'arrêt, sans rembobiner. Un changement de clip ou de morphologie la
désactive. Le lab publie la pose après correction et ne recalcule pas les
sommets de semelle en temps réel. Aucun déplacement de racine n'est ajouté ;
le glissement en monde n'est pas mesuré.

`check_walk_swing_gate.gd` compare une atténuation progressive de la correction
quand la semelle brute est déjà au-dessus du sol. Sur les quatre morphologies
et les 48 phases testées, elle ne change pas la pire pénétration mesurée, mais
augmente le pic de vitesse de correction estimé de 0,342 à 0,395 m/s pour le
pied gauche à la taille maximale. Cette variante reste dans le test.

```powershell
godot --headless --script res://tools/human/animation/check_walk_vertical_lab.gd
```

Pour reproduire les captures du raccord avec le traitement réel du lab à 60 Hz,
utilisez un dossier de sortie absolu hors du projet :

```powershell
godot --rendering-method forward_plus --fixed-fps 60 `
  --script res://tools/human/animation/capture_walk_seam.gd -- `
  "--out=$env:TEMP/ostravon-walk-seam" --drive=lab-process
```

Le manifeste consigne les phases, les corrections et les empreintes des PNG.
Les captures ne mesurent pas le contact ni le glissement en monde.

## A/B statique `Idle` (opt-in)

La case **Static Idle grounding (A/B)** applique un décalage vertical statique
au modèle pour poser la semelle la plus basse sur `Y=0`. Elle est **décochée et
masquée par défaut** pour que la scène et les captures de référence restent
identiques. Elle ne s'active que pour `Idle`, à l'arrêt, sur une morphologie
calibrée (`neutral`, `height=-1`, `height=+1`). Le décalage vient d'une table de
mesures par phase de la semelle réelle (sommets skinnés dominés par
`foot_l`/`ball_l` et `foot_r`/`ball_r`), pas d'une approximation par la
cheville. La table couvre 24 phases ; entre deux phases, le décalage est
interpolé linéairement et n'est exact qu'aux phases mesurées. La pose finale
reste publiée par le chemin existant du laboratoire : `HumanPoseFrame` ne
change que par `body_world_transform.origin.y` ; les os, les offsets de repos
et l'orientation du pied sont inchangés.

- Au clavier : `I` révèle les contrôles et bascule l'A/B.
- En édition : cocher la propriété exportée `idle_grounding_controls_enabled`
  du nœud `AnimationLab` pour afficher la case dès le chargement.
- Par script : `lab.set_idle_grounding(true)`, `lab.set_idle_grounding(false)`,
  `lab.grounding_applied()`, `lab.grounding_offset()`.

La lecture en continu n'est pas corrigée : la case se désactive pendant la
lecture et ne revient pas toute seule ensuite. Les autres clips et les
morphologies non mesurées ne reçoivent aucun décalage — le prototype ne devine
pas une correction.

La table est injectée dans
`systems/character/animation/human_idle_grounding.gd`. Pour la régénérer après
un changement d'asset ou de morphologie calibrée, depuis le dossier du
prototype :

```powershell
godot --headless --path . `
  --script res://tools/human/animation/check_idle_grounding.gd -- --emit
```

Puis remplacer `DEFAULT_CALIBRATION` par la table imprimée et relancer :

```powershell
godot --headless --path . `
  --script res://tools/human/animation/check_idle_grounding.gd
```

Ce contrôle vérifie aussi la `HumanPoseFrame` finale sur `neutral` et les deux
extrêmes de taille, sur les 24 phases, ainsi que le chemin laboratoire. Il ne
s'agit ni d'une IK, ni d'un sol physique, ni d'un correcteur de mouvement.

## Aperçu des transitions

La touche `B` affiche et active le fondu local de 0,2 s entre deux clips.
Il est désactivé par défaut. Le mélange conserve les longueurs des segments
et publie la pose finale via `HumanPoseFrame`. Le contrôle de phase et un
changement de morphologie interrompent le fondu et rééchantillonnent le clip.
Les mesures dans `check_locomotion_transitions.gd` portent sur les articulations,
pas sur les contacts ou le glissement.

## Qualification du poignet sur repères neutres

La touche `M` affiche le contrôle expérimental de placement des poignets.
Activez-le sur un clip en pause : deux repères abstraits sont placés à 60 %
de la portée de chaque bras, dans la direction du poignet de la pose brute.
La désactivation restaure la pose brute à la même phase. Les repères ne
représentent ni une prise ni un contact de la main.

Par défaut, la main conserve son orientation globale. Dans le menu affiché
avec le contrôle `M`, choisir **Sampled forearm-relative** pour comparer avec
l'orientation relative à l'avant-bras du clip, y compris pendant l'aperçu.
À la phase 0,50 d'`Idle`, le second mode retrouve l'angle local du clip sans
déplacer le poignet. Les captures Forward+ montrent un pli moins marqué sur
cette seule pose ; elles ne valident pas les limites articulaires.

Depuis le dossier du prototype, reproduire la comparaison à caméra fixe :

```powershell
godot --rendering-method forward_plus `
  --script res://tools/human/animation/capture_wrist_modes.gd -- `
  "--out=$env:TEMP/ostravon-wrist-modes"
```

L'outil passe par le menu du lab et écrit les trois PNG ainsi qu'un manifeste
contenant les orientations, les positions des repères et les empreintes des
images. La sortie doit être un dossier absolu hors du projet.

`check_hand_contacts.gd` vérifie l'atteinte du repère par l'origine du
poignet et la borne de portée. Les captures A/B montrent toutefois une
flexion excessive quand la main conserve son orientation globale.
`check_wrist_orientation.gd` compare cette politique à la rotation de repos
relative à l'avant-bras : l'écart d'orientation est de 32 à 37 degrés sur les
quatre morphologies testées, sans déplacement de l'origine du poignet. Cela
ne valide ni la paume, ni la prise, ni les limites articulaires.

`check_wrist_pose_policy.gd` compare ces orientations sur trois clips : la
rotation relative à l'avant-bras échantillonnée dans le clip s'écarte moins
de l'orientation globale conservée que la rotation de repos, sans déplacement
mesurable du poignet. `check_dual_hand_contacts.gd` vérifie 48 poses sur quatre
morphologies : les deux poignets atteignent leurs repères et l'ordre des
résolutions ne change pas la pose finale. Ces repères ne simulent ni un objet
saisi ni les collisions.

## Lancer la qualification locale

Depuis la racine du dépôt, avec Godot 4.7.2 et le projet déjà importé :

```powershell
pwsh -File prototypes/fps-sandbox/tools/human/animation/run_animation_qualification.ps1 `
  -GodotPath '<chemin absolu vers Godot console>' `
  -EvidenceDir "$env:TEMP/ostravon-qualification"
```

Le rapport `qualification.json` et les journaux sont écrits hors du dépôt.
Cette commande regroupe les contrôles d'animation en mode headless ; elle
ne remplace ni les suites historiques ni la revue des captures Forward+.

## Visibilité des maillages aux morphologies extrêmes

Le [signalement sur #64](https://github.com/Rwanbt/Ostravon/issues/64#issuecomment-7619348815)
est reproductible en Forward+ via `check_morph_culling.gd`. Les limites par
maillage calculées sur la pose et les morphs rétablissent le rendu dans les
17 cas de disparition observés, à caméra et pose identiques. Une enveloppe
construite sur 16 phases de `Walk` couvre le corps aux 8 phases de contrôle,
mais manque quelques sommets du visage jusqu'à 1,003 mm sur le grand profil.
Le calcul CPU complet prend environ 293 ms par pose. L'aperçu du lab utilise
plutôt des volumes par os construits au changement de morphologie et mis à
jour après la pose. Il est désactivé et masqué par défaut ; activer
`visibility_bounds_controls_enabled` dans l'inspecteur pour afficher le
contrôle. La désactivation restaure les limites d'origine. Le test
`check_lab_visibility_bounds.gd` vérifie les interactions en headless et les
profils signalés en Forward+. Aucun volume de diagnostic surdimensionné ni
aucune marge fixe n'est appliqué.

## Aperçu des bornes de visibilité (opt-in)

La case **Fitted visibility bounds (A/B)** applique des bornes de visibilité
calculées par joint pour la morphologie courante. Elle est **décochée et
masquée par défaut** : sans activation, le laboratoire conserve exactement ses
`custom_aabb` bruts et la scène de référence ne change pas.

L'aperçu n'accepte que la disposition V8 prise en charge : cinq maillages
skinnés, 53 os, chaque maillage enfant direct du squelette et transformée
globale égale à celle du squelette. Une autre disposition est refusée et la
case reste décochée. Les enveloppes sont reconstruites lors d'un changement de
morphologie ; le déplacement de pose ne fait que transformer leurs boîtes, sans
rescanner les sommets à chaque image. Désactiver la case restaure les bornes
d'origine.

```powershell
godot --rendering-method forward_plus --path . \
  --script res://tools/human/animation/check_lab_visibility_bounds.gd
```

Le contrôle vérifie les profils exacts, la restauration de l'état, l'absence de
reconstruction par image et les cas de disparition en gros plan. Le rendu
Forward+ est une vérification de coordonnées ; la preuve de containment reste
le contrôle CPU de `check_joint_envelope.gd`. Ni les bornes de diagnostic
surdimensionnées ni une marge fixe ne sont adoptées.

## Lots séparés avant intégration

- **Root motion** : définir l'espace et le signe du déplacement extrait,
  puis comparer les trajectoires, le raccord de vitesse et les appuis avec un
  profil de déplacement explicite. Ne pas déduire le déplacement monde d'un
  clip sur place. Aucun branchement au contrôleur FPS dans ce lot.
- **Sockets** : commencer par des repères neutres à partir des os nommés de
  la pose finale. Vérifier la stabilité d'orientation et l'erreur de portée
  aux extrêmes morphologiques avant toute intégration d'un accessoire. Aucun
  changement des os canoniques ni du contrat `HumanPoseFrame`.
- **Rig facial** : tester des expressions sur une ressource d'animation
  séparée, sans modifier les données d'identité. Qualifier les mélanges, le
  retour au neutre et l'isolation des instances. Si de nouveaux os ou cibles
  sont requis, l'adoption passe par une revue commune avant changement du GLB.
