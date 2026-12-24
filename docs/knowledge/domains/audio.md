# Audio, voix et sound design

**Portée :** production audio, voix, effets sonores, sound design procédural.
**État OSTRAVON associé :** CHT-AUDIO en pause ; diagnostic de l'absence de son au Jalon A non résolu ; voix hors périmètre V1 sauf accord.

## 1. Règles

- **Trois problèmes distincts à ne jamais mélanger** : (1) génération de voix (TTS / clone sous licence) ; (2) génération d'effets sonores ; (3) dialogue dynamique.
- **Enregistrement d'abord** pour les lignes clés, vocalisations et personnages importants. Le TTS sous licence est réservé aux lignes à forte cardinalité et faible enjeu d'immersion (pings : noms d'objets, de lieux, de directions ; barks répétitifs).
- **Contrat d'acteur** : un contrat de prise de son ne couvre pas automatiquement l'entraînement ou le clonage TTS ; clause écrite séparée (périmètre, fonctionnalités, durée, rémunération, approbation, ré-enregistrement, fin).
- **Aucun clonage** d'une voix réelle sans licence écrite ; tracer chaque ligne : hash du texte, voix, moteur/modèle/version, référence de contrat, date, revue humaine, ligne livrée TTS ou ré-enregistrée.
- **Effets sonores** : privilégier enregistrement terrain / foley + règles procédurales (surface, état, environnement, inventaire) ; pas de génération audio comme solution par défaut.
- **Licences des modèles** : séparer licence du code, des poids et des voix/données ; exclure de la chaîne commerciale les poids non commerciaux (XTTS-v2, F5-TTS, Fish Speech, Spark-TTS, ChatTTS, Llasa) ; Chatterbox retiré (août 2026).
- **Disclosure** : les lignes TTS livrées sont du son pré-généré au sens de la section 3 du Content Survey Steam (voir `workflows/asset-development.md`).

## 2. Sources

- `REA-Game:research/tooling/industry-ai-production/analysis/04-embark-audio-and-voice.md` (pratique Embark, licences TTS 2026).
- `REA-Game:games/inzoi/analysis/04-on-device-ai-and-npc.md` (TTS ONNX, 16/24 kHz, côté inZOI).
- `REA-Game:research/tooling/ai-production-tools-2026/analysis/05-audio.md` (Audio Studio MCP — veille, non intégré).
- `engineering/audio-architecture.md`, `assets/audio-banks.md` (côté dépôt).

## 3. À vérifier avant toute voix

1. Diagnostic du son absent au Jalon A terminé.
2. Besoin nommé (ping, barks, cinématique) et budget.
3. Licence du moteur/modèle/voix et référence de contrat tracées dans la provenance.
