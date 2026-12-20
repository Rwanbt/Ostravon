# Recette humaine courte — OST-TECH-04

**But :** comparer à hauteur de joueur la passerelle originale OST-TECH-02 (gauche) et la meilleure version Quality Loop V0.1, Cycle 3 (droite).

## Lancer

```powershell
$godot = 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$gv = 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\_worktrees\ost-tech-02\tools\blender_qualification\ost_tech_02\godot_validation'
& $godot --path $gv --resolution 1280x720 res://labs/quality_loop_compare_ost_tech_04.tscn
```

(La scène s'ouvre aussi avec F5 si elle est définie comme scène principale, ou via l'éditeur Godot.)

## Commandes

| Touche | Vue |
| --- | --- |
| 1 | Vue générale : original (gauche) vs Cycle 3 (droite) |
| 2 | Détail original (même cadrage que la caméra `detail_a` OST-TECH-02) |
| 3 | Détail Cycle 3 (même cadrage miroir) |
| 4 | Hauteur de joueur, original |
| 5 | Hauteur de joueur, Cycle 3 |
| 6 | Traversée animée à hauteur de joueur sur le Cycle 3 (aller-retour) |
| Échap | Quitter |

## Points à vérifier (5 minutes)

1. **Platelage** : le centre est-il grisé/varié de façon crédible, sans planches trop blanches ni motif répétitif évident ?
2. **Abouts de planches** : les cernes sont-ils à une échelle plausible (plus de blocs « liège ») ?
3. **Pieds de poteaux** : l'assombrissement humide des 0,50 m inférieurs est-il naturel, pas uniformément « sale » ?
4. **Ferrures** (vues 2, 3, 6) : sangles sur poutres, boulons et pattes de contrefiche sont-ils lisibles et crédibles (fer forgé sombre, rouille localisée, pas de motif tartan) ?
5. **Structure** : dimensions, proportions, garde-corps, ancrages et modularité inchangés ?
6. **Rendu Godot** : cohérence avec la forêt d'Ostravon, pas de scintillement ni d'artefact ?

## Décision attendue de Scott

- **Quality Loop V0.1** : à adopter / amender / rejeter comme méthode.
- **Passerelle Cycle 3** : à retenir comme candidate / à retravailler / à rejeter (rappel : 7 matériaux au lieu de 5, +41 % de poids GLB).
- Rappel : aucune fusion, aucune adoption, aucun EXP-FOR-01C n'a été lancé.

## Comparatifs statiques (si Godot indisponible)

`docs/qualification/ost-tech-04/captures/11_comparatif_blender_cycles.png`
`docs/qualification/ost-tech-04/captures/12_comparatif_godot_avant_apres.png`
