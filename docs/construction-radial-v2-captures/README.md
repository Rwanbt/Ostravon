# Captures réelles — menu radial de construction V2

Générées par `tests/construction_radial_v2_render_test.gd` (Godot 4.7.2
Forward+ D3D12, sans `--headless`, fenêtre 1280×720), dossier de sortie
`docs/construction-radial-v2-captures/`.

- `v2_radial_overview.png` : radial ouvert sur la scène P0.1.6, miniatures 3D
  réelles chargées, catégorie Toits / Pentes 1/15.
- `v2_radial_roof_subcategory.png` : sous-catégorie toiture « Débords » 4/15,
  pièce `Débord de toit — 26°`, badge `26° · débord`.
- `v2_radial_roof_variant.png` : variante `Demi-toit largeur — 26°`, badge
  `26° · demi-largeur`, dimensions `1,00 × 1,11 × 2,00 m · 26°`.
- `v2_radial_glb_workbench.png` : pièce GLB réelle `workbench`, miniature et
  aperçu central 3D agrandi, `Coûts : à définir`.
- `v2_radial_fallback.png` : état de secours juste après l'ouverture (glyphes
  de secteur en attendant les miniatures, aperçu central déjà rendu).

Détails d'architecture, mesures et limites : voir
`prototypes/fps-sandbox/ui/construction/README_RADIAL_V2.md`.
