# Maintenance du Knowledge Bridge — procédure légère

État : 2026-12-18. Objectif : garder le bridge fiable, portable et peu coûteux
en entretien, sans dupliquer les trois sources de vérité.

## 1. Répartition des responsabilités

| Espace | Rôle | Ce que le bridge en fait |
| --- | --- | --- |
| **REA-Game** | Source de vérité des recherches externes (faits, preuves, limites) | Cite les chemins `REA-Game:…` et un commit de référence ; ne recopie pas les rapports |
| **Vault Ostravon** (privé) | Source des décisions, de la vision et de l'architecture Ostravon | Ne recopie rien de privé ; une fiche ne mentionne que le statut public/non adopté et renvoie l'agent au Vault via `OSTRAVON_VAULT_PATH` |
| **Dépôt Ostravon** | Source de vérité de l'implémentation technique | Référence les chemins, branches et tests ; décrit l'état constaté avec `OST-CODE`/`OST-DOC` |
| **Knowledge Bridge** | Index, sélection, synthèse opérationnelle et liens | Contient `INDEX.md`, fiches, workflows, registre et procédures ; **jamais** une copie de ces trois espaces |

## 2. Déclencheurs de mise à jour

| Événement | Action légère |
| --- | --- |
| `REA-Game` `main` avance (nouveau commit, dossier ajouté, rapport déplacé) | Mettre à jour le commit et le volume dans `SOURCE_REGISTRY.md` ; vérifier les chemins avec le script ; ne mettre à jour que les fiches des domaines dont les rapports ont changé |
| Une décision du Vault change (contrat adopté/refusé, expérimentation validée) | Mettre à jour le classement/statut public dans la fiche ou `APPLICATION_MAP.md` sans recopier le contenu privé ; si le détail reste privé, l'indiquer |
| Une branche/worktree Ostravon est fusionnée, renommée ou supprimée | Mettre à jour le tableau de `SOURCE_REGISTRY.md`, les chemins de code et les notes « worktree local non fusionné » ; relancer le script |
| Une connaissance Ostravon est validée par une mesure/test | Mettre à jour la fiche domaine propriétaire et `GAPS.md` ; ajuster `BACKLOG.md`/`APPLICATION_MAP.md` si une proposition change de statut |
| Un outil ou une expérimentation est évoqué (ex. Action Forge, Mesh to Motion) | Rester au statut **non validé** tant qu'il n'existe pas de cadrage, de mesures et de décision humaine ; documenter le contexte attendu sans supposer ses capacités |
| Un chemin personnel, un secret ou un contenu privé est détecté | Le retirer immédiatement et conserver l'information seulement dans le Vault/la configuration locale |

## 3. Procédure de vérification (≤ 10 minutes)

1. Lancer le contrôle local, sans réseau ni dépendance :

   ```bash
   python tools/check_knowledge_bridge.py --rea-root <chemin-checkout-REA-Game>
   # ou définir REA_GAME_PATH ; sans checkout REA, les vérifications externes sont ignorées avec un avertissement
   python tools/check_knowledge_bridge.py --strict   # en revue finale : avertissements bloquants
   ```

2. Le script vérifie :
   - les liens Markdown relatifs de `docs/knowledge/` ;
   - l'existence de chaque référence littérale `REA-Game:<chemin>` (si le
     checkout REA-Game est disponible) ;
   - la cohérence du commit REA-Game enregistré dans `SOURCE_REGISTRY.md` avec
     `git -C <REA-Game> rev-parse HEAD` (avertissement si différent) ;
   - la présence des fichiers requis (`docs/knowledge/`, V0.2 dont
     `ROUTING_MATRIX.md`, `TECHNOLOGY_REGISTRY.md`, `TOOL_SELECTION.md`,
     `PROVENANCE_REGISTRY.md`, `provenance-registry.json`,
     `OPENCODE_SKILLS.md`, `VALIDATION_V02.md`, `REPORT_V02.md`, skill et
     commande OpenCode, sections `AGENTS.md`) ;
   - la validité de `provenance-registry.json` (JSON, champs obligatoires,
     statuts autorisés, identifiants uniques) ;
   - l'absence de chemins absolus machine dans le bridge, la skill et la
     commande.

3. Corriger toute erreur (lien cassé, chemin REA inexistant, fichier
   d'intégration manquant, chemin personnel).
4. En cas d'avertissement de commit REA changé : inspecter seulement les
   fichiers modifiés depuis l'ancien commit (`git -C <REA-Game> diff --name-only
   <ancien>..<nouveau>`) ; ouvrir les rapports des domaines touchés et mettre à
   jour les fiches concernées ; reporter le nouveau commit et la date dans
   `SOURCE_REGISTRY.md`.
5. Si la skill ou la commande a changé : vérifier que les chemins cités
   (`docs/knowledge/INDEX.md`) existent et que le frontmatter est valide ;
   consigner le contrôle dans le journal ci-dessous.
6. Consigner la mise à jour dans le journal (date, périmètre, résultat du
   script, commit).

## 4. Règles de détection des références obsolètes

- **Bloquant** : lien Markdown cassé, référence `REA-Game:…` absente du
  checkout, fichier requis manquant, `AGENTS.md` sans section Knowledge Bridge,
  chemin machine/secret détecté.
- **À revoir** : commit enregistré différent du HEAD REA-Game, ou rapport
  déplacé/renommé sans impact sur les fiches ; une revue ciblée suffit.
- **Signal manuel** : un statut `proposé`/`non adopté`/`non validé` reste
  marqué comme tel tant que la décision humaine correspondante n'est pas
  enregistrée dans son espace de vérité (Vault ou autorité de travail).
- **Pas de surveillance lourde** : pas de scan périodique du corpus complet,
  pas de serveur, pas de base vectorielle, pas de dépendance payante. Le
  contrôle est déclenché à la demande ou avant une revue/commit.

## 4 bis. Principes de documentation (Diátaxis)

Diátaxis (https://diataxis.fr/, consulté le 22/12/2026) distingue tutoriels
(apprentissage), guides pratiques (objectif), références (information) et
explications (compréhension). Appliquer ces principes progressivement aux
nouveaux ajouts du Knowledge Bridge et aux procédures existantes, sans
restructurer le Vault ni le bridge. Une fiche domaine reste une synthèse
opérationnelle ; un workflow est un guide pratique ; un registre est une
référence. Éviter de dupliquer une même instruction entre plusieurs fiches et
renvoyer vers la source propriétaire. Ne recopier aucun texte protégé.

## 5. Journal de maintenance

| Date | Périmètre | Contrôle | Commit de référence Ostravon / REA-Game | Notes |
| --- | --- | --- | --- | --- |
| 2026-12-18 | Création V0.1 + validation finale | `tools/check_knowledge_bridge.py --strict` (voir `OPERATIONAL_VALIDATION_V01.md`) | Ostravon `docs/knowledge-bridge-v01` / REA-Game `b6cf471` | Contrôles confidentialité, portabilité, découverte skill/commande et 3 scénarios opérationnels |
| 2026-12-20 | Consolidation V0.2 : GRB-002, OST-TECH-01, registres et 5 exercices | `tools/check_knowledge_bridge.py --rea-root <REA-Game> --strict` (voir `VALIDATION_V02.md`) | Ostravon `docs/knowledge-bridge-v02` / REA-Game `4aa0f48` | 7 nouveaux documents, registre de provenance JSON, matrice de routage, mise à jour OpenCode v2.6.6 ; validation documentaire uniquement |
| 2026-12-22 | Consolidation opérationnelle V0.2 : documentation Qwen, workflow asset/baseline, 11 ressources P0, examen REA #38–#42, GAPS | `python tools/check_knowledge_bridge.py --rea-root <REA-Game>` et `--strict` : OK (0 erreur, 0 avertissement) | Ostravon `origin/dev` `1cf2050` (KB V0.2, arbre `971ebf0`) / REA-Game `9eae60d` | Sources P0 vérifiées le 22/12 ; FP-02.2 laissé hors V0.2 en attente de recette humaine ; validation documentaire uniquement |
