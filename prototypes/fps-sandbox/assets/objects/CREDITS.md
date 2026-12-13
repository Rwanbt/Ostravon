# Crédits — modèles et icônes d'inventaire

Les modèles listés ici sont des créations originales produites localement par
l'Asset Factory d'Ostravon (décembre 2026). Aucun modèle, poids, texture ou
maillage tiers n'est redistribué dans ce dépôt : seules les sorties générées
sont versionnées.

## Fichiers

| Fichier du dépôt | Production Asset Factory | SHA-256 |
|---|---|---|
| `lab_axe.glb` | `ostravon-industrial-axe` | `7F0F4350FE32B615241F5B3C77F4D8A8FD2D1D8D50843B2C9AB416FA48082CA0` |
| `lab_pickaxe.glb` | `pickaxe` | `314E14F1C0765F5D4D6864EC0715AF3CB480C6E11B8FF030BD34542F6731AB7E` |
| `lab_stone.glb` | `ostravon-rough-stone` | `C19D7A26C37AB140DB275569C3C84DB0E9A0661D81FD2726F9632A3184688A41` |
| `lab_iron_ore.glb` | `ostravon-iron-ore` | `5B08C7FE63EC42AD2BD5A0C67DF8A2EE24BA75A2FEEA5EE7F3F460EB86E1FFAA` |
| `lab_bandage.glb` | `ostravon-medical-bandage` | `C3694D4E70BC72E6D22B037F91B48A93502F9F8CDB746FB219A115C24AC448C3` |
| `lab_wood.glb` | `ostravon-small-logs` | `5C9ED655FD68537B11D84F1B6C845534E2DB585F1E7C189E2204675DF626A96D` |

Les icônes `assets/ui/inventory/lab_*.png` sont des rendus de ces mêmes
modèles. Les PNG `lab_*_Image_*.png` sont les textures embarquées dans les GLB.

## Gisements physiques (Mining V0.2)

| Fichier du dépôt | Production Asset Factory | SHA-256 |
|---|---|---|
| `ostravon-stone-deposit.glb` | `ostravon-stone-deposit` | `E982EB6DA376F477EFEF1CA74BB5556F84DFF45E99D612EB665CCF5481835D34` |
| `ostravon-iron-deposit.glb` | `ostravon-iron-deposit` | `919C2D659886385FB340EB8890AB40DD8EAFCD132BF379E39782850768EB0C46` |

Structure conforme à `docs/MINING_DEPOSIT_ASSET_CONTRACT.md` : `Base` posée au sol, puis
`Frag_01` … `Frag_10` (pierre) et `Frag_01` … `Frag_08` (minerai de fer), pivot de chaque
fragment au centre de sa géométrie, aucune collision sur les fragments au repos. La
collision de la base résiduelle est définie dans les manifestes
`ostravon-*-deposit.manifest.json`, versionnés à côté des GLB et lus par le jeu. Les PNG
`ostravon-*-deposit_*.png` sont les textures embarquées extraites à l'import.

## Gisements cellulaires (Mining V0.3+)

| Fichier du dépôt | Production Asset Factory | SHA-256 |
|---|---|---|
| `ostravon-stone-cell-deposit.glb` | `ostravon-stone-cell-deposit` | `F3376B5AFF902A24FA19148BD5E59A1F6F54CC57FEE9448488C7C6EA1EA78CA1` |
| `ostravon-fer-cellulaire-v01.glb` | `ostravon-fer-cellulaire-v01` | `374F15051459F6DCDE37C49A2AD63D0E3F8C77C9C8F0D6D55F587D8DDA51ECAA` |

`Base` posée au sol, puis `Cell_01` … `Cell_NN`, un maillage fermé par cellule et une
enveloppe convexe par cellule décrite dans `ostravon-*-cell*.manifest.json` et
`ostravon-fer-cellulaire-v01.manifest.json`. Le fer cellulaire dérive du gisement de fer
V0.2 (`ostravon-iron-deposit`) conservé ci-dessus comme source historique. Les textures
`ostravon-fer-cellulaire-v01_*.png` sont les textures PBR embarquées extraites à
l'import.

Matériaux dérivés des V0.2 d'Ostravon. Cartes de fracture `Rock063` d'ambientCG,
**CC0**, réutilisées depuis le kit récolte et construction V0.1. Découpe et contrôle
locaux ; les rapports de génération, empreintes et validations sont conservés hors du
dépôt dans `Asset-Factory/productions/ostravon-*-deposit/`.
## Ajout local — grenade HE-FRAG

| Fichier du dépôt | Provenance | SHA-256 |
|---|---|---|
| `lab_frag_grenade.glb` | concepts Gemini (3 vues) + maillage `grenade explosive 40K.glb` fourni, texturation Blender 5.3 (décembre 2026) | `6B550A2A66D9A2693E957FDB39C45F8AB7D5344DDAC3F268A92C801F19DD9A99` |

Le maillage source (40 000 triangles, sans UV ni matériau) a été fourni sous
`grenade explosive 40K.glb`. Les images de référence générées par Gemini ont
servi à projeter les couleurs sur le maillage : nettoyage du fond, dépliage par
projection orthographique, atlas 2048², usure d'origine conservée, peinture
olive rehaussée et LED cyan émissif. Le GLB final et les deux textures extraites
par Godot (`lab_frag_grenade_atlas.png`, `lab_frag_grenade_emissive.png`) sont
versionnés ; les concepts Gemini et la scène Blender restent hors du dépôt.

## Ajout local — grenade fumigène

| Fichier du dépôt | Provenance | SHA-256 |
|---|---|---|
| `lab_smoke_grenade.glb` | concepts Gemini (6 vues) + maillage `grenade fumigène.glb` fourni, correction du double anneau et texturation Blender 5.3 (décembre 2026) | `CBD8642A5AB1AF76CB5C5E4E0C3C019389328471F7E9F5AAD8F1D66282C91BD6` |

Le maillage source portait deux anneaux, un de chaque côté du bouchon, au lieu
d'un seul. La face-pont qui reliait le bouchon au vestige d'anneau a été supprimée,
ainsi que la face oblique qui les reliait encore ; les deux ouvertures sont
ensuite capées séparément, sans recréer de liaison. Le résultat est fermé et
manifold : 37 774 triangles, 0 bord ouvert, 0 arête non-manifold.

La texture n'est plus projetée depuis les concepts : elle est peinte à partir de
la géométrie du maillage (position, normale, courbure, occlusion), si bien que
chaque zone suit les contours réels du modèle. Le dépliage est un atlas 2048²
sans chevauchement (1 983 charts, 563 px par unité). Les zones olive, métal
sombre, acier de l'anneau, bandes blanches et jaunes, bande LED et usure
d'arêtes sont calculées par texel. Les textures extraites par Godot
(`lab_smoke_grenade_paint_basecolor.png`, `lab_smoke_grenade_paint_orm.png`,
`lab_smoke_grenade_paint_emissive.png`) sont versionnées ; les concepts et la
scène Blender restent hors du dépôt.

## Chaîne de production

Z-Image-Turbo (image de référence) → BiRefNet (détourage) → TRELLIS.2
Preview 512 (maillage, dépliage UV, textures) → Blender 5.3 (orientation,
échelle, pivot, matériau PBR) → Godot 4.7.2 (validation du GLB).

Les rapports de génération, empreintes et validations sont conservés hors du
dépôt dans `Assets-Ostravon/Asset-Factory/productions/`.

## Licences des modèles et outils

| Composant | Licence | Usage |
|---|---|---|
| Z-Image-Turbo, encodeur Qwen3-4B et VAE (paquet Comfy-Org) | Apache-2.0 | génération des images de référence |
| BiRefNet | MIT — © 2024 ZhengPeng | détourage |
| TRELLIS.2 | MIT — © Microsoft Corporation | reconstruction 3D |
| DINOv3 ViT-L | DINOv3 License (Meta) | conditionnement image de TRELLIS.2 |
| ComfyUI | GPL-3.0 | outil de génération, non distribué |
| Blender | GPL | outil de post-traitement, non distribué |
| Godot | MIT | outil de validation, non distribué |

La DINOv3 License autorise l'usage, la reproduction, la distribution et les
œuvres dérivées ; les sorties sont fournies « en l'état », sans garantie. Les
poids DINOv3, TRELLIS.2, BiRefNet et Z-Image ne sont pas distribués dans ce
dépôt.

## Portée

Ces notices documentent la provenance des assets. Elles ne modifient pas et
n'accordent aucune licence pour le reste du dépôt, qui reste sans licence
jusqu'à décision explicite des deux développeurs.

Les autres familles d'assets ont leurs propres crédits :
`assets/audio/CREDITS.md` et `docs/CHARACTER_ASSETS.md`.
