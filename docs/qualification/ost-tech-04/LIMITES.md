# Limites identifiées — OST-TECH-04

## Méthode et évaluation

1. **Notes non aveugles et internes** : les cycles ont été évalués par le même agent qui les a produits, en connaissant les versions ; aucune comparaison en aveugle n'a été organisée. Les notes sont des estimations, pas une validation humaine.
2. **Analyse visuelle limitée à 12 captures conservées** (plus des intermédiaires supprimés) et aux rendus Blender/MCP ; éclairage studio Blender et ciel procédural Godot, sans environnement forestier réel (pas de végétation, pas de feuillage, pas de météo).
3. **Séquence** : 3 images échantillonnées d'une traversée latérale de 1,56 m ; **aucune analyse vidéo continue**. Les images montrent la parallaxe mais ne valident pas le ressenti de mouvement.
4. **Performance** : mesure Godot grossière (90 images, caméra fixe, 3,33 ms/image des deux côtés, probablement limitée par la synchronisation) ; pas de mesure GPU/VRAM dédiée, pas de profilage d'une scène forestière complète. Le test OST-TECH-02 d'origine (96 assertions) n'a pas été rejoué sur les GLB QL ; le test dédié (91 assertions) couvre dimensions, ancres, composants et boîtes de collision de la spec.
5. **Normales / UV** : vérifiés par construction (mêmes primitives, couverture UV métrique) et par le rendu, sans outil QA Blender Skills supplémentaire ni analyse de texel density.

## Blender MCP durable

6. **Serveur MCP de la session en cours** : le processus serveur MCP Python déjà chargé par OpenCode avait été lancé depuis le venv temporaire OST-TECH-02 avant la mise à jour de `opencode.json`. Les appels directs `tools.blender.*` ont fonctionné contre Blender relancé via `start.ps1` avec le profil durable ; la prise en compte du nouveau chemin côté serveur MCP d'OpenCode sera visible au redémarrage de session. Le venv temporaire `%TEMP%\ost-tech-02` n'a pas été supprimé (hors périmètre, processus en cours).
7. **Sécurité** : le socket local reste sans authentification (limite amont) ; le safe mode est un validateur d'entrée, pas un sandbox. L'environnement durable reste local et à usage expérimental.
8. **Dépendance externe** : les scripts supposent Python 3.12, `uv` et Blender 5.3.0 aux chemins documentés (paramétrables dans `install.ps1`).

## Asset et direction artistique

9. **Écart au budget de matériaux** : 7 matériaux contre 5 dans la spec OST-TECH-02 (+2 dérivés bois, fer renommé), soit +41 % de poids GLB (3,70 vs 2,63 Mo). Les 24 images embarquées sont des dérivés compressés des cartes existantes et une texture procédurale 256 px.
10. **Usure encore générique** : pas de nœuds peints, pas de salissures par zones de contact réelles, pas de mousse en décalque ; l'assombrissement des pieds est une bande de 0,50 m sur les faces extérieures. La part « usure de chant / chanfrein » du Cycle 3 est marginale à distance de jeu.
11. **Ferrures** : géométrie volontairement simple (sangles droites, boulons hexagonaux, pattes rectangulaires) ; le fer procédural `iron_forged_v3` est un bruit FFT simple sans motifs de forge historiquement crédibles (marques de marteau directionnelles, soudures).
12. **Répétition** : variée par échelle et sens du fil UV et 3 rôles bois, mais on peut encore reconnaître la même texture source sur les grandes faces ; pas de nouvel asset photographique.
13. **Material Maker** : non utilisé (facultatif) ; aucun matériau OST-TECH-03 intégré, aucun Forest Floor V02.

## Sources et périmètre

14. Sources du vault/REA non lues intégralement (voir §2 du rapport) ; `OST-REF-CONSOL-01` introuvable sous ce nom exact. Aucune prétention de consultation au-delà de ce qui est listé.
15. La scène Godot de comparaison montre une travée isolée sur un pad, pas la composition en pente 3 travées avec paliers B.2 de la scène OST-TECH-02 ; la compatibilité d'assemblage repose sur l'identité de bbox, d'ancres et de collisions vérifiée par le test.
16. La Quality Loop V0.1 n'est **pas adoptée** et aucune extension (construction, végétation, rochers, matériaux, machines, environnements, animations, gameplay) n'a été développée.
