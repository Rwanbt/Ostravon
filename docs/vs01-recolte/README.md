# Livraison VS01 — Récolte au sol (orties et galets)

Prise continue réelle, Godot 4.7.2, D3D12 Forward+, 1920×1080, 60 i/s, ouverte par
un clic réel sur le bouton « First Playable (survie primitive) » du menu principal,
avec préférences isolées. Aucune téléportation, aucune injection de ressource.

- `vs01-recolte-prise-continue.mp4` : vidéo de gameplay continue (39,37 s, 2362
  images, H.264 High, yuv420p, 1920×1080, 60 i/s, sans audio).
- `BILAN-VS01-RECOLTE.md` : bilan complet, tableau de validation, chronologie de
  la prise, écarts et limites, commandes de reproduction.
- `apercus/` : 12 arrêts sur image commentés dans le bilan, plus
  `13-etat-final.png` (partie laissée ouverte au départ).
- `ETAT-FINAL.txt` : processus, fenêtre et contrôle visuel de la partie laissée
  ouverte au point de départ.
- `journaux/` : journal horodaté de la prise (`prise-journal.txt`), sortie Godot
  de la prise, journaux du test de recette complémentaire (headless et fenêtré
  D3D12), journal d'import final.
- `validation/` : journaux et rapports JSON de la campagne demandée (import,
  7 suites headless, 2 modes d'ouverture, test fenêtré D3D12).
- `sondes/` : scripts et journaux des sondes ayant servi à qualifier les limites
  observées (instances non ciblables, dérive des branches classiques).

Le test complémentaire `tests/vs01_ground_recipe_test.gd` (75 assertions, headless
et fenêtré D3D12) et l'outil de prise `tools/world_lab_v02/record_vs01_ground_recipe.gd`
sont dans le worktree `Jeux vidéo/_worktrees/ostravon-vs01-env`, sans commit.
