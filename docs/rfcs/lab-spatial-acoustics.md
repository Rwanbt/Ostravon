# Proposition — calibration acoustique du laboratoire existant

Statut : **A1 à A3.4 publiés sur la branche audio au commit `8903f99` ; A3.5–A3.7 implémentés et soumis à publication ; recette automatique réussie, premier retour d’écoute d’Erwan positif, recette complète et Windows ouverts ; A4–A5 proposés**. Base étudiée : `dev` à `5582227`,
Godot 4.7.2. La validation humaine du sprint, de la nage et de la référence
de mix reste ouverte. A2 a été poursuivi sur demande explicite ; les réglages restent expérimentaux et la recette humaine est toujours ouverte. Ce document ne constitue pas un arbitrage définitif.

## Motivation et référence mesurée avant A1

Les sons de tir du joueur sont non positionnels. Les sons observés d'autres
avatars, les impacts et les pas utilisent déjà des `AudioStreamPlayer3D`.
Avant A1, leur atténuation n’était pas calibrée par profil. Les tirs observés et
impacts sont plafonnés à 60 m, pas, manipulations et rechargements à 25 m.
Le moteur utilise par défaut le modèle inverse, `unit_size=10`, `max_db=3`,
filtre distant à 5 kHz / -24 dB ; aucun masque acoustique dédié n'est défini.
Le choix de l'écoute suit la caméra active par défaut.

Le prototype de correction des niveaux de présentation applique les mêmes
7 dB de réserve que l'audition. La sonde Dummy de référence spatiale, avec un
clip fixe et la référence de tir +6 dB, donne les crêtes suivantes après
limiteur (une exécution, pas une mesure de SPL ou de sonie) :

| Distance | Crête normalisée |
|---:|---:|
| 1 m | 0.891254 |
| 5 m | 0.568381 |
| 10 m | 0.241730 |
| 20 m | 0.091478 |
| 40 m | 0.022372 |
| 59 m | 0.000754 |
| 61 m | 0 |

Dans cette référence historique, la proximité pouvait déclencher le limiteur même au trim de référence.
Le panoramique favorise le canal correspondant (rapport RMS d'environ 2).
Le seuil actuel est trop restrictif pour être considéré comme un réglage
final du monde. Aucun rayon d'occlusion ni retour réverbéré n'est ajouté ici.

## A1 — calibration expérimentale locale

Le module `LabSpatialAudio` possède les huit profils de présentation. Le
modèle inverse et le filtre distant natif restent inchangés. La valeur de
`max_db` est absolue avant le trim du bus : Godot plafonne la somme
atténuation + volume de l'événement. Elle est donc calculée à partir du
gain de l'événement (plus le plafond relatif du profil), et non fixée
indépendamment du volume. Voir [code Godot](https://github.com/godotengine/godot/blob/master/scene/3d/audio_stream_player_3d.cpp)
et les mesures du moteur épinglé.

| Catégorie | Référence inverse (m) | Portée max (m) | Gain proche relatif max (dB) |
|---|---:|---:|---:|
| Tirs | 8 | 250 | 0 |
| Pas du lab | 10 | 25 | 24 |
| Impacts corps | 3 | 40 | 0 |
| Impacts cibles | 5 | 100 | 0 |
| Impacts monde | 4 | 80 | 0 |
| Rechargement | 2 | 25 | 0 |
| Manipulations | 1,5 | 15 | 0 |
| Mêlée | 2 | 20 | 0 |

Les pas conservent leur distance de référence et leur portée existantes ;
le plafond relatif évite une amplification illimitée si la caméra rejoint
la source. Ce n'est pas une nouvelle loi de propagation des pas réseau :
les pas du lab ne sont pas répliqués par ce lot. Les tirs locaux restent 2D.
Les jump pads ne sont pas dans les huit catégories du mixeur ; leur
comportement est inchangé. Les trims, banques et limiter Effects restent
identiques. Aucune nouvelle physique, logique de dégâts, RPC ou dépendance.

Mesure Dummy avec un même échantillon de pistolet et la voix d'un autre
avatar, au trim +6 dB :

| Distance (m) | Ancien | A1 |
|---:|---:|---:|
| 1 | 0,891254 | 0,323298 |
| 5 | 0,568381 | 0,317673 |
| 10 | 0,241730 | 0,242908 |
| 20 | 0,091478 | 0,111408 |
| 40 | 0,022372 | 0,049939 |
| 61 | 0 | 0,029288 |
| 100 | 0 | 0,014118 |
| 150 | 0 | 0,006265 |
| 200 | 0 | 0,002347 |
| 249 | 0 | 0,000038 |
| 251 | 0 | 0 |

Premier essai (250 m, plafond absolu -3 dB) : crête 0,838387 à 1 m
et 0,891255 à +12 dB ; le test de réserve échouait. Révision avec plafond
relatif : 0,323298 à +6 dB, 0,645064 à +12 dB (ratio 1,995), sans
atteindre -1 dBFS. Sonde A1 : 27/27 ; référence historique 26/26.
Tests d'intégration : 21/21 profils spatiaux, 21/21 gains et 29/29
audio/mobilité. Mesure acoustique complète de chaque catégorie et
écoute comparative à deux restent à faire ; seul le tir distant a
été mesuré ici. Les portées sont des valeurs de calibration, non
des limites perceptives ou des règles de détection. A2 a été poursuivi séparément ; aucune recette humaine n’est présumée acquise.

## A2 — occlusion directe expérimentale

`LabOcclusionVoice` réutilise le lecteur 3D de Godot et les profils A1.
Les sons distants de combat et les impacts passent par une file locale
d'une impulsion en attente par lecteur : avant le premier son, la prochaine
itération physique échantillonne le trajet. À 60 Hz, cela ajoute au plus
un tick de planification nominal (hors retard moteur). Les rafales
réutilisent l'état de la voix active ; les impacts recyclés annulent
l'ancien son et réinitialisent son état. Aucun traitement n'est déclenché
par la lecture normale sur un serveur headless.

Une requête de visibilité utilise la couche monde 1, exclut les zones
et les ancêtres collision de la caméra et de la source. Au plus deux
personnages intermédiaires peuvent être ignorés par recast (trois rayons
au total par échantillon) ; si cette limite est dépassée, le trajet
reste non masqué pour cette estimation. Les extrémités sont raccourcies
de 4 cm pour ne pas considérer systématiquement la surface d'émission
comme un mur. Premier obstacle solide seulement : pas de cumul
d'épaisseurs, diffraction, réflexions ou propagation à travers des portails.

Les pertes et fréquences de coupure sont des réglages de présentation
(-16 dB béton/roche/métal, -14 brique, -8 bois, -5 verre, -12 défaut).
Le filtre d'atténuation natif est dépendant de la distance et du niveau
du signal ; il ne s'agit pas d'un filtre passe-bas indépendant. Les
modifications de trajet sont échantillonnées tous les 100 ms pendant
un son actif (premier événement immédiatement au tick suivant),
puis lissées exponentiellement avec une constante de temps de 120 ms.
Pas de requête inactive, hors portée ou en bypass. Budget global et
profilage de nombreux avatars reportés à A5.

**F1 → Audio → Occlusion acoustique (A/B)** : bascule de session pour
les feedbacks de combat du viewport du laboratoire. Les futurs slots
d'impact du même feedback héritent de la bascule. Aucun changement de
trim JSON, ni de banque. Le tir local 2D et les pas locaux restent
inchangés ; les tirs distants se vérifient avec deux joueurs et les
impacts dans le laboratoire existant. Les pads restent hors périmètre.

### Preuves A2

- `acoustic_occlusion_test.gd` : 14/14, premier son déjà masqué,
  matériau, lissage, exclusion des personnages, annulation et cadence.
  23 rayons sur le scénario synthétique, 57 µs cumulées de requêtes
  dans une exécution (hors coût du reste du traitement ; non benchmark).
- `acoustic_occlusion_render_probe.gd` : 10/10 avec pilote Dummy.
  Pistolet fixe à 10 m, pic dégagé 0,242908, béton 0,018663,
  bypass 0,242908. Rapport de crête 0,077. Tons de test à 250 Hz et
  6 kHz : rapports d'amplitude énergétique 0,1790 et 0,0090 ;
  rapport relatif des aigus 0,0502. Pas une mesure de sonie.
- Tests profils 23/23, audio/mobilité 32/32, gains 21/21.
- Un avertissement de ressources de lecture du test accéléré a été
  éliminé en laissant le mixeur audio temps réel traiter l'arrêt
  avant de quitter ; aucune lecture headless ajoutée au serveur.
- Les différences entre matériaux n'ont pas toutes été mesurées
  au rendu, et l'écoute, Windows, les scènes complexes et la
  concurrence de nombreuses sources restent à valider.

## Lots proposés (une PR indépendante par sujet)

| Lot | Périmètre | Preuves attendues |
|---|---|---|
| A1 | Profils de distance par famille de sons, plafonnement du gain proche ; conserver les huit trims | Courbes et captures à 1/5/10/20/40/60 m et à plus grande distance si profil ; volume décroissant ; marge proche ; panoramique |
| A2 | Occlusion expérimentale directe par géométrie, réglage et diagnostic | Même source à même distance visible/masquée ; géométrie excluant avatar et hitboxes ; transitions lissées ; coût mesuré |
| A3 | Propagation indirecte, réflexions précoces, diffraction approchée, diffusion et réverbération tardive | Trajets géométriquement valides, délais et direction, énergie par bande, décroissance, ouvertures et obstacles mobiles, coût mesuré, trims et limiteur préservés |
| A4 | Immersion et différences de milieu (air/eau) dans la piscine existante | Transition autour de la surface sans pompage ; filtrage des sons concernés ; interface et musique préservées |
| A5 | Mise en situation à deux et charge client | Sources proches/lointaines, changement de caméra, obstacles mobiles, déconnexion, budget voix/requêtes, comparaison Windows/Linux |

A1 réutilise le parcours et les cibles du Movement/Gunplay Lab. Les profils
définissent une courbe et une portée de présentation, pas une loi absolue
d'audition ni une distance de détection par l'IA. Les effets locaux ne
modifient ni les dégâts, ni les événements confirmés, ni le protocole.
La référence d'un mètre par unité reste valable. Ne pas remplacer les banques
acceptées ni modifier les profils de mix existants.

A2 doit comparer d'abord une transmission bornée par matériau et visibilité,
avec une simple requête vers la géométrie du monde. Une obstruction n'implique
pas nécessairement un silence absolu. Les estimations doivent rester distinctes
de la vérité physique : pas de simulation de diffraction ou d'épaisseur
annoncée sans mesure. Les calculs ne sont pas dans le callback audio, ni sur
le serveur dédié. Envisager des fréquences de rafraîchissement espacées et
un budget global, puis mesurer avant de choisir un seuil. Ne pas utiliser
les hitboxes de tir comme obstacles acoustiques.

## A3 — propagation acoustique hybride (révision demandée par Erwan)

Exigence humaine : le son rebondit sur les surfaces et peut revenir vers
l'auditeur par un espace libre autour d'un obstacle. L'occlusion seule
n'est pas une propagation complète. Un extérieur avec une façade doit
pouvoir produire une réflexion ; une pièce ouverte ne doit pas recevoir
la même réverbération qu'une pièce fermée. Ne pas limiter ce lot à des
presets déclenchés par une zone. Cette révision n'impose pas de middleware.

### Architecture proposée

1. **Direct et transmission (A2)** : conserver la contribution directe
   atténuée. Ne pas appliquer automatiquement sa perte aux chemins
   indirects valides. Une paroi opaque n'équivaut pas à un silence total.
2. **Réflexions précoces (A3.1–A3.2)** : déterminer des plans candidats à
   partir de la géométrie locale ; source image, point de réflexion,
   contrôle des deux segments et de la surface finie, longueur cumulée,
   retard relatif à l'arrivée directe, direction du dernier segment,
   absorption et diffusion par matériau. Les sources 2D locales devront
   également pouvoir émettre des contributions environnementales
   sans dupliquer leur signal direct. Garder les mêmes prises de son
   sur les chemins issus du même événement (pas de nouveau tir aléatoire).
3. **Contournements (A3.3)** : recherche bornée de chemins par
   ouvertures, coins ou portails ; validation de chaque segment.
   Une approximation de diffraction doit être identifiée comme telle,
   avec perte et filtrage dépendant de la fréquence et de la géométrie.
   Un simple rayon qui traverse un mur n'est pas un contournement.
4. **Absorption, diffusion et champ tardif (A3.4–A3.5)** : estimer l'ouverture du volume,
   les distances aux surfaces et leurs absorptions. Les rebonds répétés
   alimentent un retour diffus, plutôt que multiplier sans limite
   les copies des événements. Séparer premières réflexions et queue
   tardive pour éviter le double comptage. Le métal et le béton ne
   produisent pas nécessairement la même réponse qu'une surface poreuse.
   Évaluer le DSP natif AudioEffectReverb pour le champ tardif, et les
   zones/portails comme aide aux caches et à la continuité spatiale.
   Ne pas confondre une zone de reverb avec un solveur de propagation.
5. **Caches, budgets et recette (A3.6–A3.7)** : limiter les chemins rendus et leur
   énergie totale, prioriser les sources audibles, réutiliser les
   résultats et les invalider lors des mouvements ou portes ouvertes.
   Pas de requête dans le callback audio ni de travail serveur.
   Les réflexions arrivent depuis la dernière surface, avec délai
   relatif calculé sur la longueur réelle ; pas de double atténuation
   de distance. Prévoir un plafond global de rayons, de voix et de
   mémoire, ainsi que l'élimination des contributions faibles.
   Mesurer le coût avant de retenir un budget de production.

Les contributions directes et indirectes doivent suivre le même trim
de catégorie et passer par le limiteur Effects, sans toucher à Music
ou Interface. Une architecture envisageable est un retour wet par
catégorie envoyé dans le bus de cette catégorie ; comparer avec les
envois natifs avant de choisir. Prévoir un bypass distinct des
réflexions et du champ tardif pour mesurer chaque contribution.
Les queues réverbérées doivent décroître naturellement quand la source
s'arrête ; ne pas couper tout le champ lors d'un franchissement de zone.
Les coefficients de matériaux acoustiques sont distincts de la friction
et de la pénétration. Ils restent à calibrer. Les profils physiques
mesurés, l'HRTF et la diffraction quantitative ne sont pas acquis.

### Preuve géométrique A3.1 (historique, désormais reliée à A3.2)

`LabReflectionGeometry` calcule un rebond spéculaire d'ordre 1 par
source image. Six directions cardinales découvrent des plans candidats
autour de l'auditeur, au plus deux rayons valident ensuite les jambes
de chaque trajet : au maximum 18 rayons par appel. Le point doit
correspondre à la surface collision réelle et à sa normale. Les
candidats dupliqués sont écartés. La recherche est incomplète :
un plan non échantillonné, un personnage devant une surface ou un
rebond d'ordre supérieur peuvent masquer une solution. Le paramètre
d'exclusion permet au futur appelant d'ignorer source et auditeur.
Pas de budget global, de cache, de mixage ni de lecteur supplémentaire
à ce stade. Ne pas appeler ce prototype pour chaque voix à chaque tick.

Test Godot 4.7.2 : source (0,1.4,-10), auditeur (0,1.4,0),
obstacle direct en bois, paroi latérale béton x=5 m. Le trajet direct
de 10 m est obstrué, mais le rebond (5,1.4,-5) est valide, longueur
14,1421 m, retard supplémentaire 12,076 ms à 343 m/s. Un obstacle
sur l'une des jambes ou une paroi trop courte invalide le rebond.
Sans géométrie, aucun trajet réfléchi n'est retourné. Test 10/10.
Cette preuve valide la géométrie, pas le rendu audible.

### A3.2 — rendu des premières réflexions de tir

`LabEarlyReflections` est un service local à la scène, créé à la demande
du premier tir. Les tirs locaux et observés utilisent un seul choix
d'échantillon (sans répétition immédiate dans une banque), de pitch et de
variation de gain. Le direct et ses copies réfléchies partagent ce choix.
Les tirs locaux restent centrés, sans atténuation par distance : le
lecteur 3D à panoramique nul partage l'ordonnancement natif du lecteur
réfléchi. Compensation mesurée de +3,0103 dB avant le panoramique
stéréo natif, sans changement du trim Gunshots. Les tirs observés
conservent le trajet direct A2. Seuls les tirs alimentent A3.2 ;
impacts, pas, mêlée, rechargements et autres sons restent en A0–A2.

Pour préserver les retards inférieurs à un bloc du mixeur, les sept
imports de tirs (quatre pistolet, trois P90) sont passés de QOA à PCM
16 bits mono. Les WAV sources et leurs crédits ne changent pas.
La copie réfléchie préfixe des échantillons nuls à la même prise ;
le nombre de frames est arrondi à délai × fréquence × pitch.
Le direct et le réfléchi sont lancés au même tick physique, avant
les notifications natives des lecteurs préalloués. Le délai absolu
de propagation du trajet direct n'est pas ajouté : les retards
sont relatifs à l'événement. En mode A3.2, le tir local peut attendre
le prochain tick physique (16,7 ms nominal à 60 Hz) ; l'écoute
humaine doit vérifier la réactivité. Une file pleine retombe sur
la lecture directe ordinaire.

Le renderer échantillonne des plans jusqu'à 30 m autour de l'écoute,
retient au plus deux réflexions par tir, et limite la somme des
amplitudes à 0,5 de l'événement avant trim. Chaque chemin est atténué
sur sa longueur totale (référence inverse + distance max du profil),
puis panoramiqué depuis son point de rebond, sans deuxième atténuation
de distance. Facteurs de réflexion d'amplitude proposés : métal 0,55,
béton/roche 0,45, brique/verre 0,40, bois 0,28, tissu 0,10 ;
ils ne sont pas des coefficients mesurés. Pas encore de filtre
fréquentiel de réflexion par matériau, de diffusion ni de diffraction.

Budget expérimental global des **réflexions** par scène : 16 événements
en attente, deux événements géométriques par tick, 36 rayons au plus,
24 lecteurs préalloués réutilisables, délai <= 250 ms, copie PCM
<= 256 Kio (6 Mio max de données PCM différées pour le pool).
Les contributions faibles, saturées ou non prises en charge sont
ignorées, sans bloquer le son direct. Le pool direct conserve 12
voix par feedback de tir. Ce choix accroît potentiellement le nombre
de requêtes directes A2 lors des rafales ; le budget global A2
et la charge client restent à mesurer. Aucun raycast serveur, ni
modification du protocole ou des règles de dégâts.

**F1 → Audio → Réflexions précoces (A/B)** : bascule distincte de
l'occlusion et du mix JSON. Elle ne supprime pas un tir direct réservé
en attente. La réinitialisation d'un feedback annule les voix directes,
les événements en attente et les réflexions de ce feedback.
Un trajet est calculé à l'émission, pas recalculé pendant sa queue :
les déplacements importants et modifications de parois nécessiteront
le futur cache/invalidation. Pas de solveur de rebonds multiples.

#### Validation A3.2

- `acoustic_reflection_pipeline_test.gd` : 13/13, contrôle PCM
  stéréo/mono, pitch et durée, amplitude maximale, réservation,
  bypass, reset et saturation de file sans perte du direct.
- `acoustic_reflection_render_probe.gd` : trois exécutions 26/26,
  moteur audio Dummy temps réel. Pistolet à 10 m derrière obstacle :
  crête directe 0,018681 ; avec paroi latérale béton 0,090898.
  Retirer la paroi restitue le direct ; déplacer la paroi inverse
  le panoramique. Tests de l'impulsion locale : 11,848 ms calculés,
  11,020 ms mesurés ; 144,756 ms calculés, 142,766 ms mesurés.
- Comparaison des sept sources PCM sur le lecteur 2D historique
  et le lecteur 3D centré : rapport de crête et d'attaque (10 ms)
  1,0, rapport de norme d'énergie quasi 1,0.
- Échec intermédiaire documenté : les départs retardés par minuteur
  quantifiaient l'arrivée à un bloc du pilote Dummy (4096 frames,
  92,88 ms à 44100 Hz). Un premier pré-délai PCM avec départs
  2D/3D séparés pouvait encore décaler d'un bloc un écho de 12 ms.
  Le lecteur centré 3D, les slots préalloués et le lancement
  coordonné corrigent le cas testé. Les captures n'établissent pas
  une garantie de synchronisation sur tous les pilotes ou sous charge.

Les sondes de rendu utilisent le temps réel (sans --fixed-fps) et
ne font pas partie des suites CI accélérées. Pas de recette Windows,
pas d'écoute humaine ni de mesure CPU sur la scène complexe à ce stade.

### A3.3 — chemins libres par les angles et ouvertures

`LabIndirectGeometry` cherche un trajet en deux segments à partir
d'un obstacle détecté sur la ligne directe. Si cette ligne est libre,
aucune contribution de contournement n'est créée. Si la ligne est
obstruée, une requête inverse tente de déterminer le milieu de
l'intersection lorsque les deux faces appartiennent au même corps.
Depuis ce point, quatre directions dans le plan orthogonal à la
ligne directe, aux rayons 0,75 / 1,5 / 3 / 6 m, proposent des points
de passage. Les deux jambes sont contrôlées sans exclure l'obstacle.
Le premier rayon de recherche fournissant un chemin valide est
retenu, avec le chemin le plus court parmi les points de ce rayon.
La direction d'arrivée est celle du point de passage. La longueur
totale et le retard relatif suivent le même pipeline PCM qu'A3.2.

Ce solveur est une approximation géométrique de diffraction :
il ne détecte pas exhaustivement les arêtes, ne calcule pas les
coefficients de diffraction théoriques, ne traite pas les chemins
à plusieurs points de passage et peut manquer des ouvertures étroites
ou hors de la grille de recherche. Les avatars intermédiaires peuvent
également masquer une solution. Aucune garantie de chemin optimal.
Les trajets sont recalculés à chaque événement retenu, pas en continu
pendant la lecture. Ne pas traiter une porte fermée comme ouverte.

Le facteur d'amplitude décroît de 0,35 à 0,12 avec l'angle de
déviation de 0 à pi. Trois coupures (3500 / 2200 / 1200 Hz)
approchent la perte spectrale croissante, selon des seuils d'angle
de 0,45 et 0,95 rad. Filtre passe-bas à un pôle sur une copie
PCM 16 bits, sans modifier la prise originale. Ces valeurs sont
des paramètres de calibration, non des mesures physiques.
Le cache LRU de 12 couples échantillon/coupure limite les copies
à 256 Kio chacune (3 Mio de PCM filtré au plus, plus les 6 Mio
du pool de copies retardées). Première création mesurée pour
un clip : 9163 µs ; accès répété 8 µs. Coût à froid significatif,
potentiellement plusieurs ms sur le thread physique : évaluer
précalcul hors jeu ou DSP natif dans A3.4/A3.6 avant production.
Ne pas confondre plafond de mémoire PCM et mémoire totale du service.

Le budget existant est partagé : au maximum deux chemins rendus
au total par tir (réfléchis ou contournés), somme relative <= 0,5,
24 voix, 16 événements en attente, deux événements géométriques
par tick. Au plus 34 rayons de contournement au total par tick,
en plus des 36 de réflexion (70 au total), hors rayons A2.
Le second événement utilise seulement le reliquat de ce budget.
La sélection privilégie les contributions les plus fortes dans
ce plafond, donc un trajet géométrique valide peut ne pas être rendu.
Aucune nouvelle banque, aucun changement de bus ni de protocole.
F1 Audio : `Contournements acoustiques (A/B)` indépendant de
`Réflexions précoces (A/B)` et de l'occlusion. Désactiver l'un
préserve les autres et le signal direct réservé.

#### Validation A3.3

- Géométrie 12/12 : mur fini, cloison pleine, porte décalée ouverte,
  fermée puis rouverte, budget réduit. Source-auditeur 10 m,
  trajet autour du mur 10,4403 m / 1,284 ms supplémentaire ;
  point (1,5 ; 1,4 ; -5), 12 requêtes.
- Pipeline 11/11 : coexistence des chemins, amplitude commune,
  routage et échantillon, bypass indépendants, limites sous rafale
  synthétique, cache borné et source intacte. UI audio/mobilité 38/38.
- Sonde Dummy temps réel 13/13 : ouverture à x=3 m, chemin
  11,661903 m, délai calculé 4,8452 ms, déviation 1,0808 rad,
  coupure 1200 Hz. Crêtes : direct seul 0,018681, porte ouverte
  0,061592, fermée 0,018681, rouverte 0,061592. Énergie
  directionnelle dominante à droite. Filtre 2200 Hz testé sur
  PCM synthétique : ratios RMS 250 Hz 0,993655 et 6000 Hz 0,353308.
  Le retard est calculé ; pas de nouvelle mesure d'impulsion de
  diffraction, ni de validation auditive.
- À ce stade historique, l'absorption/diffusion des réflexions par matériau
  et le champ réverbéré tardif n'étaient pas encore implémentés.

### A3.4 — absorption fréquentielle et diffusion

`LabAcousticMaterial` couvre les 23 identifiants de surface connus, avec
un profil indépendant des propriétés balistiques, visuelles et mécaniques :
réflectivité de pression r, fréquence de coupure et part d'énergie diffusée s.
Le rebond spéculaire reçoit r × sqrt(1 − s) ; un échantillon diffus reçoit
r × sqrt(s × w), avec w = cos(incidence) × cos(départ), borné entre 0 et 1.
La somme des carrés de ces deux facteurs ne dépasse donc pas r² avant
atténuation de trajet, filtrage et plafond commun. Ce n'est pas un bilan
énergétique de la pièce : les directions non échantillonnées sont perdues.

| Surface | r | Coupure (Hz) | s |
|---|---:|---:|---:|
| Métal | 0,55 | 10000 | 0,08 |
| Béton | 0,45 | 6000 | 0,35 |
| Pierre | 0,45 | 6000 | 0,60 |
| Bois | 0,28 | 3500 | 0,35 |
| Tissu | 0,10 | 1200 | 0,50 |

Ces valeurs sont des hypothèses de présentation, pas des coefficients
mesurés. Un seul point diffus est échantillonné par plan découvert, avec
validation du segment source et du segment auditeur, normale orientée vers
les deux, et séparation minimale de 30 cm du point spéculaire retenu.
Chaque trajet conserve sa direction et sa longueur propre. Pas de champ
diffus isotrope, de rebonds multiples, ni de réverbération tardive.

Le filtrage spectral natif remplace les copies PCM filtrées à froid
d'A3.3 : cinq bus passe-bas (1200, 2200, 3500, 6000, 10000 Hz) alimentent
Gunshots puis Effects. Ils servent aux réflexions et aux contournements ;
le cache de PCM filtré est supprimé, mais les copies retardées restent
bornées. Aucun nouveau trim ni modification des enregistrements sources.
F1 Audio → `Matériaux et diffusion (A/B)` revient au rebond spéculaire
historique sans filtrage des matériaux, indépendamment du bypass A3.3.

Au maximum 24 rayons de réflexion par événement, deux événements par tick,
34 rayons de contournement par tick, soit 82 rayons indirects au total
(A2 séparé). Deux trajets rendus par tir, 24 voix, 16 événements en attente,
somme relative des amplitudes <= 0,5 ; le direct reste prioritaire.
Le classement peut éliminer un trajet diffus pourtant valide.

#### Validation A3.4

- Géométrie et intégration : 16/16, couverture des matériaux, partage
  énergétique, visibilité de chaque jambe et budget. Pierre : longueur
  spéculaire 14,142136 m, diffuse 16,180340 m ; facteurs 0,284605 et
  0,233102. Rafale synthétique : 42 rayons maximum observés sur un tick,
  quatre chemins rendus ; ce n'est pas un benchmark CPU.
- Sonde Dummy temps réel : 20/20. Crêtes normalisées direct masqué seul
  0,018681 ; métal 0,105785 ; pierre 0,056034 ; tissu 0,018680.
  Les deux arrivées de la pierre sont directionnelles ; le bypass est
  réversible. Sur les seules voix indirectes géométriques, deux tons
  de même amplitude à 250 et 6000 Hz donnent un rapport d'amplitude
  énergétique aigu/grave de 0,829430 pour le métal et 0,054483 pour
  le tissu. Cette comparaison normalise la perte de niveau globale ;
  elle n'est ni une mesure de SPL ni une courbe d'absorption physique.
- Régression locale Godot 4.7.2 : 39 suites et 13 scénarios ENet,
  1450 vérifications réussies, trois contrôles négatifs correctement rejetés.
- Sondes temps réel relancées après A3.4 : contournements 13/13,
  réflexions 26/26, équivalence du direct 7/7, sans échec.
- Restent à valider : écoute humaine Windows/Linux, valeurs de matériau,
  mesures de coût en charge et généralisation au-delà des tirs.

### A3.5 — Réverbération et rebonds multiples

`LabLateFieldGeometry` explore six rayons inverses autour de l'auditeur.
Chaque rayon atteint une première surface réelle, repart selon la loi
spéculaire et recherche une deuxième surface. Le dernier segment entre
la source et cette deuxième surface doit être visible, toucher la même
surface finie avec la bonne normale et rester dans l'hémisphère sortant.
La deuxième réflexion est diffuse au sens de l'approximation A3.4.
Deux rebonds sont donc validés ; les ordres supérieurs sont représentés
par le DSP, et non tracés individuellement. Les ouvertures manquées
par les six directions cardinales ne sont pas détectées.

Les amplitudes des trajets sont le produit de leurs facteurs de matériau
et de l'atténuation sur la longueur totale. La moyenne des énergies
échantillonnées est convertie en amplitude ; elle est encore réduite
par l'indice de fermeture, défini par les surfaces rencontrées (sur
douze segments possibles). La réflectivité énergétique et la longueur
des segments, en comptant zéro pour les fuites/non-continuations,
déterminent un indice de décroissance. Un même volume n'est donc pas
traité de la même façon selon les matériaux ou les ouvertures.
Ce n'est pas une mesure de RT60 ni un estimateur complet du volume.

Un seul retour tardif centré par tir, à délai relatif >= 50 ms et
<= 250 ms, est envoyé vers l'un de trois bus natifs wet-only
(`AcousticLateShort`, `AcousticLateMedium`, `AcousticLateLong`).
Le choix dépend de l'indice de décroissance (seuils 0,10 et 0,25 s),
pas d'une zone ou d'un preset assigné à la scène. Les ressources DSP
sont fixes pour éviter de modifier brutalement les queues déjà actives :
room size 0,2/0,5/0,8, damping 0,85/0,65/0,35 ; ces paramètres restent
à calibrer. Les queues se terminent naturellement quand les entrées
s'arrêtent, y compris au bypass ; aucun dry additionnel dans le DSP.

**F1 Audio → Réverbération et rebonds multiples (A/B)** : désactivé
par défaut durant la recette pour préserver la référence A3.4. Bascule
de session indépendante des réflexions précoces, des matériaux A3.4
et des contournements. Le retour tardif utilise toujours les profils
de matériau afin d'estimer la perte de rebond. Aucun nouveau trim.
Bus tardifs → Gunshots → Effects → Master, comme les retours précoces.
Pas de zone obligatoire, ni d'asset ni de dépendance supplémentaire.

18 rayons tardifs au maximum par événement, soit 118 rayons indirects
par tick avec les lots précédents (48 réflexion + 34 contournement
+ 36 tardif ; A2 séparé). Au plus deux chemins précoces et un retour
tardif par événement ; même pool de 24 voix, 16 événements en attente,
amplitude tardive <= 0,15, somme relative commune <= 0,5, suppression
des contributions sous le seuil 0,005. Les premières réflexions
sont réduites proportionnellement si la réserve du retour tardif
est nécessaire ; elles restent inchangées en bypass. Le direct
reste prioritaire. Les trajectoires et le choix DSP sont figés au
départ de chaque événement ; pas de recalcul sur une queue en cours.

#### Validation A3.5

- Géométrie/pipeline : 16/16 au dernier passage ciblé. Le test
  couvre aussi la connexion source obstruée et le choix du bus
  long dans un volume métallique de 26 × 10 × 26 m.
  Pièce 10 × 4 × 10 m,
  béton : 6 trajets connectés, fermeture 1, amplitude 0,047712,
  indice de décroissance 0,151326 s. Même pièce tissu :
  amplitude 0,002470, indice 0,052478 s (sous le seuil audible
  expérimental). Trois parois retirées : fuite échantillonnée
  0,583333, 2 trajets, amplitude 0,008050, indice 0,042763 s.
- Capture Dummy 8/8 : impulsion de bruit de 20 ms, retour
  tardif seul, durée observée au-dessus de -40 dB du pic :
  béton 742 ms, bois 516 ms, béton ouvert 516 ms. Normes
  d'amplitude énergétique 0,155618 / 0,054185 / 0,023500.
  Ces durées ne sont pas des RT60. Le trim -6 dB réduit le
  retour du facteur attendu ; bypass sans nouvelle entrée et
  résidu négligeable, PCM d'origine intact. Les mesures
  dépendent du pilote et des paramètres DSP.
- Régression complète : 40 suites locales et 13 scénarios ENet,
  1467 vérifications, sortie 0. Cette campagne incluait les 14
  assertions initiales de géométrie ; les deux assertions
  supplémentaires ont été validées ensuite dans le test ciblé 16/16,
  sans changement du code de présentation.
- Restent à valider : écoute des tirs en situation, Windows,
  charge CPU et mémoire réelle (y compris les trois bus),
  situations complexes et directions non échantillonnées,
  propagation d'ordre supérieur et calibration. Pas de preuve
  de qualité finale du champ réverbéré.

### A3.6 — Cache acoustique et optimisation

Deux caches indépendants, locaux au service de présentation :

- `LabAcousticRayCache` mémorise les résultats (y compris les rayons
  sans impact) par origine et extrémité exactes et liste exacte des RID
  exclus. Les trois solveurs indirects partagent les mêmes paramètres
  de collision ; les six rayons de découverte sont communs aux
  réflexions et au champ tardif. Pas de quantification spatiale.
  Maximum 118 entrées, vidées à la fin de chaque batch synchrone et
  automatiquement lors d'un changement de tick ou d'espace physique.
  Aucun hit, miss, collider ou trajet n'est réutilisé entre deux ticks.
  Les matériaux sont relus pendant chaque résolution ; déplacement,
  apparition, retrait ou changement de collision d'un obstacle sont
  donc pris en compte au tick suivant, sans registre de portes.
- `LabAcousticDelayCache` conserve au plus douze variantes PCM en LRU,
  indexées par ressource et nombre exact d'octets de silence (pitch
  compris). Comparaison des octets sources, fréquence et stéréo à
  chaque réutilisation ; clips bouclés et formats non pris en charge
  exclus. Aucun changement de délai ou de pitch, aucune copie
  filtrée à froid. Chaque variante retardée <= 256 Kio ; comptage
  conservateur du snapshot source + copie retardée <= 6 Mio pour
  le cache. Les 24 lecteurs peuvent conserver au plus 6 Mio de PCM
  retardé supplémentaire ; ces plafonds ne sont pas des mesures de
  mémoire totale (objets Godot, assets, DSP et allocateur exclus).

La limite de deux événements indirects par tick est inchangée.
En surcharge, les deux événements retenus parmi les 16 admis
sont choisis par une estimation de niveau et distance (égalité FIFO).
La lecture directe garde l'ordre original ; si la file est déjà pleine
le nouveau tir conserve son direct sans travail indirect.
Le plafond logique reste 118 rayons indirects/tick ; les raycasts
effectifs, réutilisations et requêtes logiques sont comptés séparément.
Le cache ne permet pas de dépasser le nombre de recherches autorisé.
24 lecteurs indirects, trois retours maximum par événement avec A3.5.

Le budget A2 devient partagé par viewport : 96 rayons/tick maximum.
Une voix réserve trois rayons avant un échantillon complet et rend
le reliquat inutilisé. Si la réserve manque, une voix active conserve
sa dernière cible de filtrage et réessaie au tick suivant. Un nouveau
tir démarre sans occlusion connue, puis est corrigé progressivement.
Ce mode dégradé évite de supprimer les tirs, mais peut laisser passer
leur attaque à travers une paroi lors d'une surcharge ; il devra être
évalué en A3.7 (pas une règle de perception compétitive validée).
Plafond combiné théorique dans un viewport du lab : 214 rayons/tick.
Ce n'est pas un budget global de toutes les scènes ou de tous les
viewports. La polyphonie des voix directes reste propre aux émetteurs.

**F1 Audio → Cache acoustique (A/B)** : activé par défaut ; bypass
des deux caches, mêmes solveurs et même mix. **Actualiser le diagnostic
acoustique** affiche rayons, cache PCM, événements écartés, pic de voix,
P95 et maximum du temps écoulé des 120 derniers ticks actifs du
service ; les compteurs A2 sont affichés séparément. Pas de collecte
à vide ni de calcul géométrique sur le callback DSP/serveur dédié.

#### Validation A3.6

- Test dédié 30/30 : égalité des résultats, exclusions et déplacement
  millimétrique, ouverture/fermeture, couche et matériaux, invalidation
  PCM, LRU et priorités. Rafale directe 104 voix : 94 traitées
  immédiatement, 10 reportées, toutes démarrées et échantillonnées
  après reprise ; pic 94 rayons, total 104.
- Ryzen 7 2700, Linux Godot 4.7.2, 120 ticks actifs par configuration,
  16 événements identiques soumis/tick, deux retenus, A3.5 activé,
  réinitialisation des voix entre rafales. Sans cache : 10 320 demandes
  et raycasts, P95 1824 µs, max 10788 µs ; avec cache : 10 320 demandes,
  4440 raycasts (57 % évités), 717 réutilisations PCM, P95 1088 µs
  (40,4 % de baisse), max 1201 µs, payload PCM retenu 367176 octets.
  Le benchmark favorise les rafales répétées ; le bénéfice varie
  lorsque les sources, pitchs ou positions diffèrent. Les temps sont
  des durées écoulées sur le callback physique, pas du CPU DSP/GPU,
  ni une garantie de performance en monde ouvert.
- Sonde hétérogène séparée `acoustic_cache_load_probe.gd` (2/2) :
  16 sources distinctes, auditeur mobile, sept clips et pitch variable,
  120 ticks par mode. 10116 demandes dans chaque mode, 10116 vs 8676
  raycasts (14,2 % évités), 720 retours dans les deux modes. P95
  2472 vs 1835 µs (25,8 % de baisse), pics 13947 vs 13210 µs.
  Aucun hit PCM, 1474374 octets retenus : l'intérêt du cache exact
  de délai dépend fortement de la répétition des variantes. Les
  pics de durée ne sont pas négligeables ; admission adaptative
  du cache PCM et profilage en jeu à évaluer selon les mesures.
- Sondes temps réel Dummy : matériaux et cache A/B 24/24,
  pic 0,056034 et norme énergétique 0,786504 identiques à six décimales
  avec ou sans cache chaud ; champ tardif 8/8, contournements 13/13,
  réflexions 26/26, direct 7/7, occlusion 10/10. UI/mobilité 48/48
  au dernier passage ciblé.
- Régression complète : 41 suites locales et 13 scénarios ENet,
  1502 vérifications, sortie 0. Une assertion UI supplémentaire
  sur le diagnostic a ensuite passé le test ciblé 48/48.
- Pas de cache spatial persistant inter-ticks ni de partitionnement
  du monde à ce stade. Validation du rendu réel, CPU DSP et mémoire
  du processus en charge avec des sources indépendantes réelles,
  comportement concurrentiel du budget A2, Windows et écoute humaine
  restent nécessaires avant un objectif de production.

### A3.7 — Calibration et recette auditive

Scène indépendante `labs/acoustic_lab/acoustic_lab.tscn`, accessible
depuis le menu principal, sans serveur ni personnage actif. Neuf
configurations visibles et reproductibles : terrain sans réflecteur,
façade, mur/retour latéral, angle, porte décalée, pièce béton,
entrepôt métallique, tunnel et pièce absorbante. Les géométries
construites possèdent des collisions réelles ; la surface décorative
du terrain n'en a pas pour obtenir la référence sans obstacle.
Contrôles de distance, direction, porte, paroi et matériau selon
la scène. L'auditeur est placé à des positions de référence, non
déplacé par un contrôleur FPS. Le jeu réel reste nécessaire pour
la recette des déplacements et des tirs simultanés.

Huit modes, du direct sans occlusion au traitement complet,
avec bascules d'isolement et de cache. Sept clips existants joués
à pitch et gain fixes via `GunplayFeedback._play_reflective_shot`
et une voix observée. Lecture uniquement sur action volontaire ;
pas de changement des préférences ou des trims. Capture temporaire
sur Effects, après limiteur, retirée en quittant la scène. Fenêtre
1,6 s et décroissance préalable 0,5 s ; avertissement si résidu
détecté, mesures de crête/normes stéréo, géométrie, chemins et
diagnostic exportables en JSON. Ce ne sont ni des LUFS, ni des
dB SPL, ni un RT60.

Linux Godot 4.7.2 : test scène 28/28, sonde temps réel Dummy 33/33,
répétée avec Vulkan Forward+ RTX 3060 à 960 × 540, plafond 60 FPS,
pilote Dummy : 33/33. Pics du même clip Pistolet 1, trim +6 dB,
Effects 0 dB : 1/10/40/100/200/251 m =
0,324815 / 0,243953 / 0,050122 / 0,014167 / 0,002355 / 0.
À 10 m, côté gauche norme G/D 2,597274 / 1,651321, inversion
symétrique à droite. Mur masqué : 0,018681 sans réflexion,
0,105785 avec paroi latérale métallique, 0,018681 après retrait.
Porte : 0,053412 ouverte, 0,018681 fermée, 0,053412 rouverte.
Pièce béton : six connexions tardives fermée, quatre ouverte,
zéro à la position extérieure choisie. Entrepôt : route longue ;
tunnel : quatre connexions, fuite détectée ; tissu : retour
tardif géométrique inférieur au béton. Le signal total contient
le direct ; ne pas assimiler sa crête à la seule réverbération.

Campagne complète : 42 suites locales et 13 scénarios ENet,
1532 vérifications, sortie 0. Le passage Forward+ a mesuré
907180 Kio de RSS maximale du processus, 11,87 s CPU utilisateur
et 2,26 s système sur 52,97 s écoulées. Ce chiffre inclut moteur,
assets, rendu, capture et DSP ; ni VRAM, ni coût audio isolé,
ni benchmark de charge en partie. Deux avertissements Wayland
de décoration/icône, sans erreur de script.

**Recette humaine partielle :** Erwan a testé le laboratoire sur son poste Linux et a indiqué « ça passe » avant d’autoriser le commit, le push et la PR vers dev. Ce retour global ne valide pas individuellement R01–R12 ni Windows. Pour compléter la recette, suivre
[`docs/runbooks/acoustic-calibration.md`](../runbooks/acoustic-calibration.md)
sur Windows et Linux, comparer à niveau constant et fournir les
relevés. Aucun nouveau seuil de présentation ni réglage DSP
approuvé ; champ tardif toujours opt-in dans le jeu. Ne pas déclarer
A3 intégralement validé ni passer à une calibration compétitive
avant les retours humains et mesures en charge.

### Critères pour terminer A3

- Comparer scène dégagée, façade extérieure, mur avec paroi latérale,
  angle, porte ouverte/fermée, entrepôt, tunnel, petite pièce absorbante.
- Réflexion audible avec trajet direct obstrué ; supprimer la paroi
  ou bloquer une jambe doit supprimer cette contribution.
- Vérifier impulsions, positions d'arrivée, délais, décroissance,
  rapport direct/réfléchi, bandes spectrales et absence de clipping.
- Vérifier réversibilité A/B, changements de géométrie, transition
  intérieur/extérieur et respect des trims, de l'interface et de la musique.
- Contrôler stabilité du budget en rafale, plusieurs sources, plusieurs
  surfaces et déplacement. Test humain sur les deux machines.
- Conserver les sources audio acceptées et la simulation réseau intacte.

Références : Savioja et Svensson (2015), [Overview of geometrical room
acoustic modeling techniques](https://doi.org/10.1121/1.4926438) ;
[Steam Audio SDK, guide de programmation](https://valvesoftware.github.io/steam-audio/doc/capi/guide.html)
pour la séparation direct, réflexions et pathing ; [Godot AudioEffectReverb](https://docs.godotengine.org/en/stable/classes/class_audioeffectreverb.html)
pour le DSP tardif natif. Aucun code tiers repris, aucune dépendance ajoutée.

A4 sépare immersion de l'auditeur et immersion de la source. Le filtrage de
distance natif n'est pas nécessairement suffisant pour un son proche masqué.
Évaluer une solution de filtrage par source avant d'ajouter un bus ou une
dépendance. Garder les préférences audio et l'UI indépendantes du milieu.

## Questions à arbitrer après la recette

- Portées de présentation, niveau et directivité de chaque famille, notamment
  les événements très proches ; lisibilité du jeu versus réalisme.
- Référence d'écoute en troisième personne : caméra ou tête de l'avatar.
- Routage du signal filtré et wet en respectant les trims de catégorie.
- Limites CPU/voix : mesurer sur les deux machines avant de fixer un budget.
- Les sons environnementaux enregistrés et un éventuel système de propagation
  plus avancé sont des sujets distincts ; aucun middleware tiers n'est retenu.

## Références publiques

- [AudioStreamPlayer3D](https://docs.godotengine.org/en/stable/classes/class_audiostreamplayer3d.html) :
  atténuation, filtre de distance, écoute et portée.
- [Area3D](https://docs.godotengine.org/en/stable/classes/class_area3d.html) :
  masque audio et envoi de réverbération.
- [AudioEffectReverb](https://docs.godotengine.org/en/stable/classes/class_audioeffectreverb.html) :
  effet de réverbération sur bus.
- [Audio streams](https://docs.godotengine.org/en/stable/tutorials/audio/audio_streams.html) :
  distinction positionnel / non positionnel. Le tutoriel signale une mise à
  jour 4.7 incomplète ; vérifier les propriétés avec le moteur épinglé.

Les sources de recherche privées et leurs limites restent dans le vault.


## Suite après la revue A3.7

Erwan privilégie le réalisme physique. A3 reste une référence expérimentale ;
les lots A3.8–A3.11 préparent et comparent Nexus Resonance (Steam Audio) et
OMG Audio avant le choix de moteur. Voir [recette comparative](../runbooks/acoustic-benchmark.md).
Le choix définitif reste ouvert ; A4 et A5 ne sont pas avancés dans ce lot.

Le checkpoint du 9 décembre 2026 confirme les deux builds Linux et un rendu
natif réel, mais pas une architecture finale. Voir [ADR-0007 proposée](../adr/0007-acoustic-native-qualification.md)
et le runbook actualisé. A3.12 dispose d'une base physique offline sourcée ;
A3.13/A3.14 et la migration ne sont pas déclarés livrés.
