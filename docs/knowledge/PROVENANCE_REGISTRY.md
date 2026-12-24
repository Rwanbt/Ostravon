# Registre de provenance et licences — Ostravon V0.2

État : 2026-12-20. Registre initial, opérationnel et évolutif. Les données
structurées sont dans [`provenance-registry.json`](provenance-registry.json) ;
cette fiche explique comment les lire et les tenir à jour. Ce registre n'est
pas un avis juridique et ne remplace ni les licences officielles ni une revue
humaine.

## 1. Principes

1. **Tracer, pas deviner** : pour chaque outil, poids, asset ou texture, noter
   la source, la version, la licence, la date de vérification et l'asset
   Ostravon concerné.
2. **Séparer les couches** : licence du code, licence des poids, licence des
   assets, droits sur les sorties et obligations de redistribution sont distincts.
   Un dépôt public ou une licence MIT sur le code ne blanchit pas les poids.
3. **Ne pas condamner automatiquement une sortie** : un outil ou un poids
   restreint n'entraîne pas automatiquement l'illégalité de tout asset produit.
   Inversement, une sortie n'est pas réputée libre parce que l'outil l'est.
   Enregistrer les outils et poids réellement utilisés, conserver l'asset, et
   renvoyer les cas ambigus à une revue humaine.
4. **Aucune suppression sans décision** : un asset existant n'est jamais
   supprimé sur la seule base d'une inférence de licence.
5. **Pas de poids dans Git** : les poids, caches, environnements et dépendances
   volumineuses restent locaux ; le registre ne contient que des métadonnées.

## 2. Champs du registre JSON

`id`, `nom`, `categorie`, `source`, `auteur`, `version`, `licence_code`,
`licence_poids`, `licence_assets`, `conditions_redistribution`,
`conditions_commerciales`, `restrictions_territoriales`, `dependances`,
`assets_ostravon_concernes`, `niveau_preuve`, `statut`, `date_verification`.

Statuts autorisés :

- **Compatible selon les informations vérifiées** — usage envisagé compatible
  avec les sources lues, sous réserve des obligations de notice.
- **Attribution nécessaire** — licence imposant une attribution ou un crédit
  identifiable (ex. CC-BY) ; aucun composant actif dans ce registre initial.
- **À vérifier** — usage possible mais conditionné à une revue humaine ou à une
  clarification (ex. DINOv3, TRELLIS.2/direct3d tant que l'encodeur n'est pas
  tranché).
- **Usage expérimental uniquement** — utilisable en essai isolé hors chaîne
  commerciale (ex. RGB MoCap et ses poids tiers à ce stade).
- **Incompatible avec l'usage envisagé** — restriction incompatible avec la
  chaîne commerciale/France/UE visée (ex. Hunyuan3D 2.1, poids non commerciaux
  utilisés comme outils de production).
- **Informations insuffisantes** — sources contradictoires ou non disponibles
  (ex. Pixal3D à ce jour).

## 3. Composants prioritaires

| Composant | Statut | Point clé | Assets Ostravon concernés / action |
| --- | --- | --- | --- |
| Godot, Terrain3D, Jolt, Recast, meshoptimizer, FastNoiseLite | Compatible selon les informations vérifiées | MIT/Zlib, notices dans Godot/addon | Moteur, addon Terrain3D, physique et optimisation ; conserver les notices |
| ComfyUI | Compatible selon les informations vérifiées | GPL-3.0 ; outil local externe séparé | Aucun code ComfyUI dans le jeu ; ne pas lier le binaire au jeu |
| TRELLIS.2 | À vérifier | Code et poids MIT ; encodeur DINOv3 séparé | Brouillons locaux de props/rochers/débris ; tracer chaque asset, pas de production commerciale avant revue DINOv3 |
| DINOv3 | À vérifier | Clause ITAR/armement/armes à feu ; pas de conclusion automatique | Encodeur des graphes TRELLIS.2/Direct3D-V3/Pixal3D ; revue juridique humaine requise |
| Direct3D-V3 | À vérifier | Code/poids MIT mais graphe local avec DINOv3 | Banc local de branche morte ; pas d'asset d'arme produit avec cette chaîne |
| MoGe-2 | Incompatible avec l'usage envisagé | Poids amont CC-BY-NC-SA-4.0 ; le code MIT ne s'applique pas aux poids | Poids locaux et branche de prototype ; sorties existantes à revoir au cas par cas, pas de suppression automatique |
| Pixal3D | Informations insuffisantes | LICENSE Hugging Face actuelle lue MIT, ancienne version académique/non commerciale avec exclusion UE, gate UE encore annoncé, issues ouvertes #33/#18483 | Poids locaux ; hors chaîne commerciale en attendant une clarification écrite |
| Hunyuan3D 2.1 | Incompatible avec l'usage envisagé | Licence excluant l'UE, le Royaume-Uni et la Corée du Sud (y compris sorties hors territoire) | Non installé ; exclu de la chaîne France/UE |
| RGB MoCap + GEM-X | Usage expérimental uniquement | Code propre MIT ; GEM-X NVIDIA Open Model License, SOMA-X Apache-2.0, détecteur HumanArt à clarifier ; runtimes optionnels non commerciaux non installés | Clip de minage expérimental non bouclé/non intégré ; tracer les clips et poids avant toute redistribution |
| Textures et arbres CC0 (Poly Haven, ambientCG, Tevy, Quaternius UAL) | Compatible selon les informations vérifiées | CC0 1.0 ; conserver provenance et empreintes | Textures/arbres des laboratoires locaux et kits Asset Factory ; tracer lors de l'intégration |

## 4. Points nécessitant une revue juridique humaine

1. **DINOv3** : applicabilité de la clause ITAR/armement/armes à un jeu contenant
   des armes ; décider avant tout usage commercial de TRELLIS.2, Direct3D-V3 ou
   des assets déjà produits avec cette chaîne.
2. **Pixal3D** : conflit entre la licence Hugging Face actuelle et l'historique
   académique/non commercial, accès UE et dépendances ; obtenir une clarification
   écrite ou maintenir hors production commerciale.
3. **RGB MoCap** : redistribution éventuelle de l'application, des poids GEM-X et
   du détecteur HumanArt ; statut des clips de mouvement produits ; ne pas
   installer les runtimes optionnels non commerciaux dans la chaîne commerciale.
4. **MoGe-2** : usage des poids non commerciaux ; statut des sorties existantes
   produites par des graphes de prototype, sans conclusion automatique.
5. **Assets générés existants** : inventorier les assets produits et les
   dépendances réellement utilisées (outil, poids, date) avant toute décision de
   conservation, remplacement ou retrait ; aucune suppression sur inférence.

## 5. Tenue du registre

- Toute nouvelle entrée doit être ajoutée dans `provenance-registry.json` avec un
  `id` unique et un `statut` parmi la liste autorisée.
- `tools/check_knowledge_bridge.py` vérifie la présence du fichier, son JSON, les
  champs obligatoires et les statuts autorisés.
- Mettre à jour `date_verification` et `niveau_preuve` à chaque revue ; citer la
  source officielle plutôt qu'un résumé secondaire.
- Ne jamais conclure « interdit » ou « libre » sans source explicite et ne jamais
  supprimer un asset existant sur une simple inférence.

## 6. Ajouts du 21/12/2026 (qualification)

| Composant | Statut | Point clé |
| --- | --- | --- |
| godot-cli 0.32.0 | Compatible selon les informations vérifiées | MIT ; CLI isolée, pilote P1/P2, `--no-prepare-save`, pas de MCP |
| Blender Agent Skills 2.1.1 | Compatible selon les informations vérifiées | MIT ; `qa_check` / `check_export` ciblés sur copies, pas d'import global |
| Blender Game Skills | Compatible selon les informations vérifiées | MIT ; veille, non testé dans le pilote |
| NVIDIA Audio2Face-3D | À vérifier | SDK MIT, poids NVIDIA Open Model, Audio2Emotion lié à Audio2Face, pas de plugin Godot |
| NVIDIA Parakeet v2/v3 | Attribution nécessaire | Poids CC-BY-4.0 ; variantes récentes NVIDIA Open Model License |
| NobodyWho | À vérifier | EUPL-1.2, Godot 4.6+, modèle GGUF hors `.pck`, non installé |

Détail des essais : [`QUALIFICATION_2026-12-21.md`](QUALIFICATION_2026-12-21.md).
