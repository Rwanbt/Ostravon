# Comparatif des méthodes A et B — OST-TECH-02

**Date :** 20 décembre 2026 · **Statut :** mesures techniques terminées, recette humaine en attente.

## 1. Protocole

- **Même cahier des charges** : `bridge_bay_spec.json` (trame 2,00 m, poteau 0,22 × 2,50 m, poutre 2,00 m, platelage 0,14 m, garde-corps 1,10 m, 14 ancres, 7 boîtes de collision, budget 12 000 triangles, 5 matériaux).
- **Même bibliothèque de construction** : `tools/blender_qualification/ost_tech_02/bridge_core.py` (graines fixes). Ce choix contrôle volontairement la géométrie pour isoler l'effet de la **méthode d'exécution** ; il ne faut pas en conclure que MCP « produit le même maillage par nature ».
- **Même Blender** : 5.3.0 (`02f0899d78e3`), même matériaux sources (4 matériaux B.2 en lecture seule + fer forgé original).
- **Méthode A** : une commande headless `blender --background --factory-startup --python-exit-code 1 --python build_variant_a.py -- ...` ; aucune skill, aucun MCP.
- **Méthode B** : Blender 5.3.0 en interface, addon MCP en profil isolé, serveur `mcp-for-blender 2.6.7` en stdio, safe mode et télémétrie coupée ; `run_method_b.py` pilote 16 appels MCP (statut addon, préparation, 8 étapes de construction, présentation, `get_scene_info`, 2 `look`, export, statistiques) ; les skills EL4CTEO sont utilisées **après** la production MCP pour la QA et le contrôle d'export (aucune modification de géométrie par les skills).
- **Même validation** : inspection GLB indépendante, `check_export`, import Godot 4.7.2 et suite headless 96 vérifications.

## 2. Résultats mesurés

| Indicateur | A — Blender Python headless | B — MCP + Skills | Preuve / commentaire |
| --- | --- | --- | --- |
| Temps de production (machine, run final) | **0,6715 s** | **4,7029 s** (16 appels MCP) | `variant_a/report/timing.json`, `variant_b/report/timing.json`. B inclut handshake MCP, statut addon (0,645 s), construction, `get_scene_info`, 2 captures `look` (2,42 s à elles deux), export et statistiques. Le temps de réflexion de l'agent et la latence de génération de code ne sont pas inclus. |
| Nombre d'interventions humaines pendant le run | **0** (1 commande) | **0** (1 commande de replay) | Les deux runs finaux sont non interactifs ; B a nécessité 16 allers-retours de protocole au lieu d'une invocation directe. |
| Tokens | **non accessible par méthode** | **non accessible par méthode** | Le harnais de session n'expose pas de compteurs de tokens par variante. Proxy reproductible côté MCP : **49 727 caractères** de code/envoyés + réponses enregistrés dans `transcript.jsonl` (dont 34 899 caractères pour le premier chargement de la bibliothèque). |
| Erreurs / corrections | 2 erreurs de mise au point du script (chemin matériaux, sélection en arrière-plan) ; 0 erreur au run final. | **8 erreurs de mise au point** (5 refus safe mode, 3 traitements client MCP) ; **0 erreur au run final, 16/16 appels réussis**. | Voir `rapport-blender-mcp.md` §7. S'y ajoutent des corrections géométriques communes pilotées par la QA (soudure, retraits 4 mm, colliers, poteaux rectilignes). |
| Qualité de la géométrie | 5 088 triangles, 2 732 sommets, 7 composants, 0 dégénéré, 0 face inversée, 0 bord non-manifold ; lacet/chantournement discrets, bois de bout, écorce résiduelle, 8 contreventements et 4 contrefiches. | **Identique** : 5 088 triangles, 2 732 sommets, 7 composants, mêmes contrôles. | `stats.json`, `glb_inspection.json`, `qa_check` ; différence de rendu hero Blender **nulle** (extremum RVB 0,0). |
| Qualité des matériaux | 5 PBR : pin fumé, pin usé, bois de bout, écorce, fer forgé ; métal 0,72 sur le fer, 0 ailleurs. | **Identique** | Validation Godot : albedo/normal/roughness présents, tailles 512/256, 5 noms exacts. |
| Qualité des UV | UV0 métriques tuilées : bois 883 px/m, bout 2 133 px/m, écorce 602 px/m, fer 731 px/m ; pas d'UV1. | **Identique** | `texel_density` (moyennes 1 019,5–1 720,9 px/m à 512 px supposés) ; avertissement de chevauchement UV attendu, pas d'atlas unique. |
| Nombre de triangles | **5 088** (budget 12 000) | **5 088** | `glb_inspection.json`, `check_export`. |
| Nombre de matériaux | **5** | **5** | 3 matériaux par objets bois, 1 pour le fer ; 17 surfaces/draw calls estimés par `mesh_stats` avant batching. |
| Tailles des textures | 4 matériaux bois en 512 × 512, fer en 256 × 256 ; 20 nœuds d'image sources, **14 images uniques** dans le GLB (5 baseColor, 4 normal dont une mutuelle, 5 AO+roughness combinées), **2 306 103 octets**. | **Identique** | `glb_inspection.json`, `mesh_stats` (22,7 Mo de VRAM non compressée estimée). |
| Taille du GLB | **2 626 824 octets** (2,63 Mo), sha256 `47f35b19…` | **2 626 864 octets** (2,63 Mo), sha256 `de03465d…` | Écart de 40 octets dû aux métadonnées/noms de variante ; même contenu géométrique. |
| Taille du `.blend` source | 1 234 494 octets | 1 241 569 octets | Images empaquetées, caméras et éclairage de présentation inclus. |
| Reproductibilité | **Forte** : script + bibliothèque hachés, graines fixes, 1 commande, aucune dépendance à une session live. | **Moyenne** : rejouable par `run_method_b.py` + `transcript.jsonl`, mais dépend d'un Blender GUI vivant, du serveur MCP 2.6.7, du venv et du safe mode ; une modification interactive non enregistrée n'est pas reproductible. | La source de vérité reste `bridge_core.py` dans les deux cas. |
| Facilité de modification ultérieure | Édition de `bridge_core.py` / `build_variant_a.py`, relance headless ; pas d'état de scène caché. | L'inspection et la retouche à chaud sont plus directes (`look`, `get_scene_info`, appels ciblés) ; mais toute correction durable doit être reportée dans le code puis rejouée. | La valeur de B est l'observation interactive, pas la maintenance de la source. |
| Coût d'infrastructure | Blender seul. | Blender + venv Python (31 paquets) + addon + safe mode + client MCP ; socket local à protéger. | Voir `installations-et-desinstallation.md`. |

## 3. Qualité visuelle

- Rendus Blender (`captures/blender/variant_a|b/`) : même éclairage, mêmes caméras, images **pixel pour pixel identiques** (contrôle `ImageChops.difference` : boîte nulle, extrema `((0,0),(0,0),(0,0))`).
- Captures Godot (`captures/godot/`) : vue générale B (gauche) / A (droite), détails A et B, passerelle en pente 3/4, première personne, dessus.
- Planches côte à côte : `captures/comparaison/blender_hero_a_vs_b.png`, `captures/comparaison/godot_detail_a_vs_b.png`.
- **Interprétation** : avec le même code de construction, MCP et les skills n'apportent **aucun gain de qualité** sur l'asset final. Le gain observé est méthodologique : `qa_check` a révélé des coplanaires invisibles au rendu et a permis de les corriger ; `look` a fourni une inspection rapide.

## 4. Validité de la comparaison

- **Biais contrôlé** : la méthode B réutilise la même bibliothèque procédurale que A ; le comparatif mesure donc le coût de la couche MCP/skills, pas la qualité d'une modélisation « faite main » via MCP. Une modélisation entièrement improvisée via MCP serait moins reproductible et non comparable.
- **Temps** : les 4,70 s de B incluent deux captures `look` (2,42 s) et le statut addon (0,645 s) qui ne sont pas nécessaires à la production pure ; même en les retirant, B reste plusieurs fois plus lent que A (protocole, validation safe mode, transport stdio/socket).
- **Tokens** : non mesurables par méthode dans cette session ; le proxy en caractères MCP est fourni sans le convertir arbitrairement en tokens.
- **Skills** : `qa_check`, `mesh_stats`, `texel_density`, `review_shots`, `check_export` n'ont pas servi à produire la géométrie ; ils l'ont contrôlée. Leur coût est hors temps MCP de production.

## 5. Conclusion du comparatif

À spécifications égales et avec une bibliothèque partagée, **A et B produisent le même asset au bit près en rendu et au triangle près en géométrie**. A est environ **7× plus rapide** en temps machine, plus simple et plus reproductible. B est utile pour **voir, inspecter et itérer** en session, et les skills EL4CTEO pour **contrôler** un asset avant export/import. La recommandation qui en découle est un usage facultatif encadré, pas un remplacement de la méthode A.
