# zisla

**Français** | [Langues de la documentation](../README.md)

**zisla est un espace de travail macOS natif qui apparaît lorsque vous en avez besoin, puis s'efface.** Déplacez le pointeur en haut, au centre de l'écran, pour ouvrir un espace léger réunissant les travaux d'IA en cours, les médias, le transfert de fichiers, les téléchargements et les utilitaires du bureau. Les écrans sans encoche utilisent la même zone d'état simulée.

Ces fonctions reflètent le code source actuel, y compris des développements non encore publiés. Consultez les notes de votre version installée pour connaître leur disponibilité.

Implémentation actuelle : **macOS 14+**. Apple Silicon est la configuration prise en charge ; les paquets de publication Intel peuvent fonctionner, mais leur compatibilité n'est pas garantie.

[Voir la présentation complète des fonctionnalités — 2:40 · 1080p / 60 fps](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

[![Voir le film de lancement de zisla](../../../web/public/media/zisla-launch-poster.webp)](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

Musique : « Funkorama » de Kevin MacLeod · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) · [Source](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100474).

## Pourquoi le haut de votre écran est sa place

- **À la demande, sans prendre le focus.** Déployez l'interface depuis le bord supérieur, épinglez-la si nécessaire et poursuivez votre travail dans l'application actuelle. L’option « Îlots flottants en mode replié », désactivée par défaut, affiche les messages temporaires, les quotas et la progression des téléchargements de part et d’autre de l’encoche ou de la caméra.
- **Un seul endroit pour le travail en cours.** Consultez la lecture multimédia, les tâches d'IA, les téléchargements, les minuteurs, les courriels, l'état du système et la batterie sans ouvrir un tableau de bord complet.
- **L'activité de l'IA sans accès aux conversations.** zisla lit uniquement les événements structurés et les métadonnées d'activité locales nécessaires pour déterminer l'état des tâches. Il ne lit jamais les invites ni le contenu des réponses.
- **Les commandes restent locales.** Les modules, l'historique du presse-papiers et les actions rapides ont des interrupteurs indépendants ; les autorisations ne sont demandées qu'à la première utilisation d'une fonctionnalité.

## Ce qu'il peut faire

Comme le miroir, le prompteur se ferme avec le bouton × en haut à droite. À la fermeture du miroir ou du prompteur, le contenu de l’outil s’estompe et celui de l’îlot apparaît progressivement. La surface reste centrée horizontalement lorsque sa largeur et sa hauteur changent. Avec Réduire les animations activé, le contenu change immédiatement.

### Faciliter le travail sur le bureau

| Fonctionnalité | Description |
| --- | --- |
| Lecture en cours | Affiche la pochette, le titre, la progression, les paroles et les commandes de lecture ; Core Audio peut identifier l'application qui produit réellement le son lorsque les métadonnées manquent. |
| Transfert et partage | Déposez des fichiers, des médias ou des liens sur la zone de déclenchement supérieure pour les conserver dans le plateau de transfert, les afficher dans le Finder ou ouvrir le menu de partage de macOS. Compressez les fichiers et dossiers sélectionnés en ZIP, redimensionnez ou convertissez les images sélectionnées dans les outils d'image et renvoyez les résultats réussis au plateau, ou importez les images, vidéos et fichiers audio sélectionnés dans la bibliothèque du studio d'enregistrement en conservant son projet et sa chronologie actuels. L’option « Garder les captures mises de côté modifiables » est activée par défaut. Choisissez « Poursuivre l’édition » sur la carte de la capture dans l’étagère. Le transfert sur le réseau local permet de partager les fichiers sélectionnés dans un navigateur par un lien réutilisable jusqu’à son expiration. Après avoir épinglé une image, lancez une nouvelle capture et survolez l’image épinglée pour ajuster la sélection à sa fenêtre. Le masquage intelligent recherche localement les données sensibles sélectionnées et les couvre par flou ou mosaïque. Réglez l’intensité ; le flou démarre au niveau moyen. La mosaïque remplace la zone couverte par des blocs synthétiques opaques sans échantillonner les pixels d’origine. Les rectangles et les ellipses ont par défaut un contour rouge et un fond transparent. Sélectionnez le contour ou le remplissage, puis utilisez une couleur prédéfinie, la palette ou la pipette. |
| Presse-papiers et notifications | Enregistre facultativement l'historique local du presse-papiers, reconnaît les nouveaux liens localement et affiche les médias, l'activité d'IA, les téléchargements du navigateur, les minuteurs, les courriels et les mises à jour dans l'état replié. Les actions rapides facultatives affichent après chaque copie une petite notification en forme d'îlot, avec un aperçu enrichi et des actions intelligentes (ouvrir, afficher dans le Finder, rechercher, traduire, calculer, enregistrer). Après un téléchargement du navigateur ou la réception d'un fichier AirDrop, le même raccourci peut ouvrir son dossier. Les nouvelles images de l'historique sont mises en file pour une reconnaissance de texte sur l'appareil ; recherchez leur texte pour retrouver l'image d'origine, ou faites un clic droit sur une image pour reconnaître ou copier son texte. Les Actions rapides peuvent aussi rechercher les mots-clés copiés dans Notes rapides et l’historique du presse-papiers selon votre ordre de priorité et copier le résultat à coller. |
| Collage dans l’ordre | Collectez dans l’ordre textes, images et fichiers, doublons compris, puis collez-les un par un. Le collage dans l’ordre est désactivé par défaut. À la fin de la collecte et après chaque collage, la Dynamic Island affiche un aperçu du prochain élément et le nombre d’éléments restants. |
| Espace de travail quotidien | Comprend la météo, le calendrier, les rappels, Mail.app, les notes Markdown stockées dans Apple Notes, les informations de l'écran verrouillé et des compagnons de bureau facultatifs. Consultez l’aperçu de la première image avant d’importer un compagnon. Prévisualisez les compagnons et gardez-en un, ou laissez zisla en tirer un au sort parmi ceux de votre choix à minuit, heure locale, ou à intervalles personnalisés. Les compagnons restent visibles dans une grille de 6 colonnes, avec les compagnons importés en premier et un défilement vertical dans une zone de 300 points de haut. Importez-les depuis le haut de cette zone et supprimez les compagnons importés depuis leur carte. Si la météo est incomplète, d’autres sources complètent le résultat le plus détaillé ; les données disponibles restent affichées si le reste ne peut pas être obtenu. Les cartes sélectionnées utilisent le même effet Liquid Glass neutre que les réglages d’apparence. La barre de défilement interne reste visible, avec les mêmes effets de fondu et de mise à l’échelle aux bords que la page des réglages. En rotation aléatoire, Intervalle de rotation se trouve juste sous Mode du compagnon, puis vient le choix du côté. En rotation aléatoire, Tout sélectionner devient Tout désélectionner lorsque tous les compagnons sont sélectionnés. Vider la sélection masque le compagnon jusqu’à une nouvelle sélection. |
| Épingles du bureau | Gardez des éléments de l’étagère, du presse-papiers, des notes rapides et du calendrier sur le bureau. |

### Rendre le travail de l'IA visible

Sur la ligne Qoder, cochez séparément « International » et « Chine ». Le titre, le champ de saisie et les boutons de chaque site restent sur une seule ligne. Lors du défilement, les lignes dépliées rétrécissent légèrement en haut et s’agrandissent en bas. L’option « Réduire les animations » désactive cet effet.

zisla surveille l'activité locale de Codex, Claude Code, Pi, Rakazo, GitHub Copilot, Gemini, Grok, Kimi Code, Qwen Code, Qoder, ZCode, Zed Agent, Delta, Orca, TRAE, OpenCode, Harnext, WorkBuddy, WorkBuddy AI et d'autres sources prises en charge. Il affiche les tâches, leur état, les tendances de tokens, les cartes thermiques de contributions et les notifications latérales. Les interrupteurs d’activité et d’utilisation par fournisseur s’appliquent uniquement aux agents locaux détectés. Désactiver un fournisseur arrête sa collecte d’activité et d’utilisation ; désactiver la surveillance IA arrête le travail en arrière-plan. L’utilisation de Grok Build est lue par incréments avec un chevauchement de 24 heures et les caches bornés libèrent les données temporaires. Les interrupteurs de quota restent modifiables sans identifiants. Le statut du fournisseur précise si une connexion ou un mode de facturation est requis. Installez l’application ou la CLI avant d’activer le suivi. Enregistrez les Cookies du site avant d’activer le quota correspondant. Le suivi et l’affichage de Gemini et Claude/GPT dans Antigravity restent séparés. Pour Gemini App, enregistrez le Cookie de gemini.google.com/usage de n’importe quel compte Google à suivre ; Gemini CLI est indépendant. Delta et Zed partagent le budget des modèles hébergés. Dans « Zed / Delta », enregistrez le Cookie de dashboard.zed.dev du compte utilisé dans Delta. Le nouveau Cookie remplace le précédent et définit le compte suivi pour Zed et Delta. Lorsque le suivi des quotas est désactivé, Réglages affiche l’état de connexion détecté. GPT et Codex utilisent le proxy de Réglages → Réseau s’il est activé. Cursor apparaît sous le nom Grok Build et conserve ses réglages. Installez et mettez à jour Antigravity CLI (agy) indépendamment de Gemini CLI. Consultez les quotas d’agy dans Antigravity. Copilot CLI et Qoder peuvent utiliser les sessions locales. Cliquez sur l’icône de clé pour autoriser l’accès au compte ou à la région sélectionnée.

Pour les outils sans source d'activité locale stable, `zislactl` permet aux scripts, à la CI et aux hooks d'outils de signaler la progression, l'utilisation et les notifications en conservant l'état du protocole sur ce Mac. Les réglages peuvent aussi détecter, installer, mettre à jour et supprimer les CLI d'IA courantes et gérer les Skills locaux. Consultez la [référence d'intégration CLI](mac/Docs/cli-reference.md) pour les fournisseurs et les commandes.

Les cartes d’état envoyées via zislactl apparaissent directement dans l’onglet Accueil de l’îlot, avec une action rapide facultative.

### Gérer les petites tâches utiles

| Domaine | Outils inclus |
| --- | --- |
| Téléchargements et documents | Téléchargement de vidéos et de fichiers audio avec `yt-dlp` ; fusion, division, rotation, recadrage, conversion, rendu, export de texte, filigranes, numéros de page, chiffrement, déverrouillage et modification des métadonnées PDF en local. Les filigranes texte ou image sur les images et PDF peuvent être uniques ou répétés sur toute la page, avec couleur (texte uniquement), position (placement unique), taille, opacité, rotation et espacement (répétition) réglables. téléchargements affichent la progression en pourcentage et une animation d’ondulation à la fin. |
| Concentration et présentation | Minuteur Pomodoro avec une alerte sonore et une notification locale à la fin d'une session, mode de maintien en éveil, prévention de la veille après inactivité, nettoyage de l'écran et du clavier, prompteur et miroir de caméra. Le nom du minuteur ne vaut que pour la session en cours et revient au nom par défaut à la fin ou après annulation. Sur l’île repliée, le soleil indique que l’écran reste allumé et l’ordinateur portable que la mise en veille pour inactivité est bloquée. Activer le maintien de l’écran éveillé désactive le réglage de veille du système. Désactiver la fonction réactive ce réglage si le minuteur de maintien de l’écran éveillé est à l’arrêt. Si vous quittez zisla alors que cette fonction est active, la mise en veille du système reste désactivée. Pour la rétablir, rouvrez zisla, puis activez et désactivez la fonction. Réglages → Fonctions → Outils et surveillance. Activez « Boîte à outils » pour utiliser « Mac et écran éveillés (minuteur) » ; aucun interrupteur distinct n’est nécessaire. Ouvrez la Boîte à outils et cliquez sur « Mac et écran éveillés (minuteur) ». Réglez la durée et cliquez sur « Démarrer ». La durée par défaut est de 30 minutes. Consultez le temps restant dans la Boîte à outils. Le minuteur garde l’écran allumé et empêche la mise en veille en cas d’inactivité ou lorsque le capot est fermé si vous désactivez « Maintenir l'écran actif ». Cliquez sur × pour terminer plus tôt ou attendez la fin du délai. Accordez l’autorisation d’administrateur si elle est demandée. L’écran intégré peut s’éteindre lorsque le capot est fermé. Le minuteur rétablit le réglage de veille qu’il a modifié à l’expiration, à l’annulation, à la désactivation de la fonction ou lorsque vous quittez zisla si l’option « Maintenir l'écran actif » est désactivée. |
| Système et batterie | Configurez le changement automatique du mode d’alimentation dans Réglages → État du système et nettoyage → Mode d’alimentation. |
| Saisie vocale | Raccourcis globaux d'enregistrement et de transcription, organisation facultative des transcriptions en local ou à distance et historique vocal local. |

### Points d'accès et procédures actuels

Lorsqu’une autre app utilise le micro alors qu’il est coupé, l’îlot affiche brièvement son état de sourdine.

L'îlot comporte 12 modules : Accueil, Transfert, Presse-papiers, Surveillance de l'IA, Sons du clavier, Téléchargements, Agenda, Courrier, Notes, Mixeur de volume des applications, Utilitaires et Système. Les détails de la batterie se trouvent dans Système ; l'affichage de l'écran verrouillé est distinct. Ouvrez les outils PDF, image et audio depuis les réglages ; ouvrez le studio d'enregistrement depuis les réglages ou la barre des menus. Réglez côte à côte le volume de sortie et la luminosité dans le mixeur de l’îlot, ou coupez le micro par défaut. Les alertes d’utilisation de la caméra et du micro apparaissent dans l’îlot replié. Chaque app affiche son icône, son nom, son curseur de volume et son bouton de sourdine sur une ligne. Pour chaque écran externe, le volume est à gauche et la luminosité à droite sur la même ligne.

- **Enregistrement et création :** Enregistrez un écran, une fenêtre ou une région avec, au choix, le son système, le microphone et la caméra. Modifiez les sous-titres, les zooms, les effets de portrait et de voix sur plusieurs pistes, prévisualisez, puis exportez une vidéo, un GIF, une Live Photo ou du son. Les outils d'image proposent 9 opérations locales ; les outils audio en proposent 27.
  La barre d’enregistrement ouvre un télésouffleur toujours au premier plan, exclu de la vidéo par défaut.
- **Mixage et lecture :** macOS 14.4+ permet le réglage du volume et la mise en sourdine par application. Choisissez la sortie audio dans la zone multimédia et les préférences du lecteur dans les réglages.
- **Bureau et réunions :** Aperçus de fenêtres du Dock et de Command+Tab, notes contextuelles de page web/fenêtre/bureau, compte à rebours de réunion de 10 minutes, accès aux réunions et notes associées. Secouez le pointeur en faisant glisser des fichiers pour afficher la zone de dépôt de l'étagère.
- **Bulletin quotidien :** 8 modèles, aperçu, export PNG manuel ou programmé, choix des indicateurs et dossier d'enregistrement indépendant. Le briefing quotidien est exporté uniquement à l’heure définie et réutilise les événements d’échantillonnage système existants.
- **Comptes d'IA :** Consultez les quotas disponibles des comptes pris en charge, les heures de réinitialisation, les alertes de quota faible et les heures d'échantillonnage ; exportez l'historique local des tokens au format `.xlsx`. Les quotas Gemini et Claude/GPT d’Antigravity ont un suivi, un affichage et des alertes indépendants. Les quotas de conversation de Gemini App utilisent un Cookie web du compte Google choisi ; Gemini CLI reste distinct. La surveillance IA affiche les bots de Rakazo Desktop en cours d’exécution. Zisla importe sous Pi l’historique des tokens de l’installation native même si l’application de bureau est fermée. Grok Build importe les tours terminés depuis ~/.grok/sessions. Les dates et modèles d’origine sont conservés, sans doublons lors des analyses suivantes. Les « Alertes de quota faible » sont temporaires et se ferment automatiquement. Pour garder le quota visible, activez « Informations de quota permanentes » dans Réglages → AI. Cette option est disponible pour les îlots à position personnalisée, ainsi qu’en Mode encoche ou en Position de la caméra lorsque « Îlots flottants en mode replié » est activé. L’affichage permanent reste activé lorsque les tâches IA se terminent.
- **Actions rapides :** Les actions de la fenêtre utilisent `Command+1` à `Command+0` dans l'ordre. Le déclencheur supplémentaire par défaut des nouvelles configurations est `Command+N` pour la première action. Les mises à niveau conservent les raccourcis enregistrés et les déclencheurs effacés. Si la région de macOS est la Chine continentale, le moteur par défaut est Recherche Yuanbao. Dans les autres régions, c’est Google. L’option « Avertir si macOS ne peut pas ouvrir une app » est activée par défaut et nécessite l’autorisation Accessibilité.
- **Préréglages de dépôt** — Les Préréglages de dépôt sont activés par défaut. Configurez-les dans Réglages → Infos → Autre → Étagère. Nommez un préréglage et choisissez la copie dans un dossier, le déplacement dans un dossier, la corbeille, ZIP, la conversion d’images, le redimensionnement d’images, la conversion audio ou Transfert sur le réseau local. Choisissez un dossier de destination pour les opérations qui produisent des fichiers. Déposez les fichiers sur le préréglage dans l’étagère ou la fenêtre ouverte en secouant le pointeur, ou sélectionnez des fichiers dans l’étagère et cliquez sur le préréglage. Déplacer et Corbeille acceptent uniquement les fichiers originaux. La mise à la corbeille demande confirmation. Les références de l’étagère sont retirées après un déplacement réussi. Les images sont réduites proportionnellement au côté le plus long choisi, les petites images gardent leur taille, et le résultat est enregistré en PNG. L’audio est converti au format choisi, M4A par défaut. Transfert sur le réseau local ouvre sa fenêtre de partage. Cliquez sur Démarrer le partage pour créer le lien. Les fichiers existants sont conservés et les nouveaux noms sont numérotés. La conversion et le redimensionnement d’images nécessitent libvips dans les composants de dépendance. La conversion audio nécessite FFmpeg et ffprobe.
- Cliquez sur « Vider l’étagère » dans sa barre d’outils et confirmez pour retirer tous les éléments. Les fichiers d’origine restent dans le Finder.

- **Catalogue des extensions:** Dans Réglages → Extensions, recherchez les liens officiels et tiers par nom, ID ou URL. Le catalogue se trouve dans `mac/Resources/PluginDirectory.json`. Importez un dossier ou un fichier ZIP. Cliquez sur Essayer pour afficher le message du manifeste ou sur Supprimer pour retirer l’entrée locale.
- **Glide (extension officielle, désactivée par défaut) :** Activez Glide (nom provisoire) dans Réglages → Extensions. Choisissez un modèle local ou un canal avec clé API prenant en charge les images pour guider ou piloter votre Mac par texte ou par voix (`⌘D` lorsque le panneau est actif). Nécessite les autorisations Enregistrement de l’écran et Accessibilité. Seule la capture actuelle est envoyée par tour, les requêtes d’image bloquent les redirections HTTP, les actions sensibles attendent confirmation et deux appuis sur Esc en 1 seconde arrêtent la tâche. Les extensions actives dotées de réglages apparaissent dans un groupe Extensions sous Autre.

- Recherchez au clavier les modules de l’îlot, les interrupteurs et les outils, ou ouvrez un réglage précis. La palette de commandes est activée par défaut. Son interrupteur se trouve dans Réglages → Fonctions → Fenêtre. Configurez son raccourci et Raccourcis Apple dans Réglages → Infos → Autre, dernière page du groupe Infos. Les choix et raccourcis enregistrés sont conservés. La palette reprend le réglage de verre dépoli ou de Liquid Glass de l’îlot, avec un haut noir et un bas translucide. [Palette de commandes](https://wzz6423.github.io/zisla/help.html?lang=fr#guide-command-palette)

- Dans Réglages → AI → CLI et Skills, activez au besoin les mises à jour automatiques des CLI installés dont la vérification de version est prise en charge. Dans Skills, choisissez les destinations et “Lien symbolique” ou “Copie de fichiers”, puis “Synchroniser les Skills maintenant” pour actualiser les copies. Les mises à jour automatiques et les destinations sont désactivées dans une nouvelle configuration. Les interrupteurs des destinations de synchronisation et des Skills détectés se trouvent à la fin de chaque ligne.
- La synchronisation des Skills couvre le répertoire utilisateur par défaut de chaque Agent géré ; toutes les destinations restent désactivées par défaut. GLM Coding partage Claude Code (~/.claude/skills). Grok utilise ~/.grok/skills ; OpenCode utilise ~/.config/opencode/skills ; Pi utilise ~/.pi/agent/skills.
- Dans Réglages → Informations système, activez “Séparée”, “Fusionnée” (sur deux lignes), ou les deux. “Icône d’état combinée” réunit batterie, Wi-Fi et mesure en direct ; un clic ouvre le suivi système. Une île placée librement peut aussi afficher ces icônes.
- Dans Réglages → Réseau, activez un proxy http, https, socks5 ou socks5h pour les commandes et vérifications de mise à jour des CLI IA, la gestion des dépendances et outils recommandés, et les téléchargements multimédias. L’état de connexion vérifie l’hôte et le port du proxy. Lorsqu’il est activé, ce proxy sert aussi aux requêtes de quota GPT et Codex.
- Après avoir copié une commande shell, choisissez “Exécuter au premier plan” pour l’exécuter dans Terminal ou iTerm, ou “Exécuter en arrière-plan” pour une exécution silencieuse. La copie seule ne lance rien. L’exécution au premier plan peut demander l’autorisation Automatisation.

[L'aide utilisateur](https://wzz6423.github.io/zisla/help.html?lang=fr#help) — L’aide indique les points d’accès, les étapes, les autorisations et les emplacements de sauvegarde. Le [guide macOS](mac/README.md) indique les dossiers d'enregistrement des outils et leurs dépendances.

## Premiers pas

### Installer l'application

Téléchargez le dernier DMG depuis [GitHub Releases](https://github.com/wzz6423/zisla/releases) ou [Gitee Releases](https://gitee.com/wzz6423/zisla/releases), montez-le et faites glisser `zisla.app` dans `Applications`.

Homebrew constitue une autre méthode d'installation :

```bash
brew install --cask wzz6423/tap/zisla
```

Homebrew récupère la version correspondant à votre puce ; un Mac Apple Silicon ou Intel ne télécharge donc que sa propre architecture. Le cask provient du tap tiers `wzz6423/tap`, et non du dépôt de casks de Homebrew ; l'installer signifie donc faire confiance à ce tap.

Après le lancement, déplacez le pointeur en haut, au centre de l'écran actuel, ou choisissez **Afficher l'îlot** depuis l'icône de la barre des menus. Les paquets ne sont pas notariés ; quelle que soit la méthode d'installation, le premier lancement nécessite **Ouvrir quand même** dans **Réglages Système > Confidentialité et sécurité**, ou la suppression manuelle de l'attribut de quarantaine :

```bash
xattr -d com.apple.quarantine /Applications/zisla.app
```

### Mettre à jour l'application

Réglages → Retours et mises à jour réunit les retours, les liens GitHub et Gitee, la politique de mise à jour, les informations de version et les actions de mise à jour. La chronologie des notes sur cette page affiche 3 versions par page, avec le texte dans la langue choisie parmi les 17 langues. Une mise à jour terminée affiche une brève notification ; ouvrez cette page pour lire les notes, sans ouverture automatique de leur fenêtre au démarrage. Cliquez sur × pour annuler le téléchargement. Une fois la mise à jour prête, sélectionnez « Redémarrer pour terminer la mise à jour ». Choisissez « Vérifier les mises à jour » dans la commande compacte de cette page, puis « Télécharger la mise à jour » si une nouvelle version est disponible ; la recherche, la progression du téléchargement et le redémarrage restent sur cette page, sans fenêtre de mise à jour séparée. zisla se met à jour via Sparkle, quelle que soit la méthode d'installation. L'installation Homebrew mérite une précision : `brew upgrade` ne remplace l'application que si la copie installée est réellement plus ancienne que celle du tap, car Homebrew 5.1.6 et versions ultérieures lisent la version dans le paquet de l'application. Homebrew laisse ainsi Sparkle fonctionner sans conserver une installation périmée. Une commande nommant le cask utilise en revanche les enregistrements d'installation de Homebrew et peut remettre une application mise à jour par Sparkle à la version du tap :  Les vérifications des mises à jour et des versions CLI s’exécutent au plus une fois par jour et fusionnent les boucles CLI en double.

```bash
brew upgrade --cask zisla
```

Le tap ne distribue que les versions stables ; les versions Preview restent sur Releases, donc `brew upgrade` ne vous fait jamais passer à une préversion. Nommer le cask lorsque vous utilisez une Preview la remplace par la version stable actuelle. Sparkle ne rétrograde jamais : revenir au canal Release conserve la version Preview jusqu'à ce qu'une version stable la dépasse. `brew uninstall --cask zisla` supprime l'application, et `brew uninstall --zap --cask zisla` supprime également ses données locales.

### Exécuter depuis les sources

Sur un Mac à puce Apple, utilisez Xcode 27.2 (Swift 6.4.2 et SDK macOS 27.2) avec Metal Toolchain pour compiler et tester dans le même environnement que la CI.

```bash
cd mac
swift run zisla
```

Le téléchargeur nécessite `yt-dlp` ; `ffmpeg` est facultatif. La conversion Office vers PDF nécessite LibreOffice ou OpenOffice. Les instructions de compilation, de test et de création de paquets figurent dans le [guide de développement macOS](mac/README.md).


Les batteries d’accessoires, le catalogue d’applications et les calendriers s’actualisent toutes les 180 secondes à des moments décalés. Les rappels suivent l’intervalle choisi, 45 minutes par défaut, et les événements de réveil et de verrouillage plutôt qu’un sondage toutes les 30 secondes.

## Conçu pour rester discret

- Dans Réglages → Général → Style Dynamic Island, « Apparence de Dynamic Island » propose « Skeuomorphique » ou « Plat » (par défaut) ; le mode skeuomorphique offre un minuteur mécanique à tambour métallique gradué et repère fixe, réglable par glissement ou défilement, tout en conservant la silhouette épurée des boutons avec un léger relief vitré, des touches lumineuses au survol ou à l’activation et un effet d’enfoncement à l’appui ; les reflets restent discrets. Le tambour ne permet pas de modifier la durée lorsque le minuteur est en marche ou en pause. « Nettoyer l'écran » étend le noir depuis le clic jusqu’au plein écran (instantanément avec Réduire les animations) ; « Maintenir l'écran actif » en mode skeuomorphique conserve le soleil et le texte à gauche ainsi qu’un flux lumineux doré diffus à droite, animé doucement uniquement à l’état actif et immobile avec Réduire les animations. Dans la boîte à outils en style skeuomorphique, les icônes Nettoyage de l’écran, Nettoyage du clavier, Nettoyage des fichiers inutiles et Corbeille restent d’un blanc pur au repos. L’intérieur des icônes Écran, Clavier et Corbeille reste transparent jusqu’au survol, à l’activation ou au démarrage d’une animation.
- Double-cliquez sur le contenu d’un élément de l’historique du presse-papiers pour le copier ; une coche apparaît brièvement sur sa ligne. Un trackpad Force Touch peut aussi produire un léger retour haptique. Ajouter ou retirer un favori affiche une brève confirmation en haut, même lorsque le dernier favori disparaît. Les notes rapides utilisent la même sélection vitrée mobile que la barre latérale des réglages. Les boutons d’action plats affichent un fond et rétrécissent à l’appui ; les pourcentages non muets du mixeur ont un texte plus contrasté. Les filtres du presse-papiers sont centrés dans la barre de titre. En mode Liquid Glass, leur glissement produit la même réfraction colorée que dans les réglages. La page apparaît lorsque l’îlot se déploie et les changements de module conservent leur glissement et leur fondu. Dans le panneau de la batterie, une douce vague de couleur indique le sens du flux d’énergie. Avec « Réduire les animations », le flux reste fixe, les valeurs continuent de s’actualiser et les boutons conservent leur fond d’appui sans changer de taille. Si la recherche du nom du lieu échoue après la localisation, la météo conserve les coordonnées ; l’annulation arrête toujours la requête. Lors du chargement de nouvelles entrées, la barre de défilement se superpose à la liste sans réserver de colonne vide. Changer de page ramène la liste en haut. La suppression d’une entrée la fait disparaître en fondu ; avec « Réduire les animations », elle disparaît immédiatement.
- Prend en charge plusieurs écrans, Spaces et les applications plein écran ordinaires sans activer l'application ni détourner le focus de l'application actuelle.
- Lorsque plusieurs écrans sont connectés, Réglages → Général → Modes des écrans permet de choisir pour chaque écran le mode Dynamic Island (position de la caméra ou personnalisée), le mode encoche ou le masquage. Avec un seul écran, ce réglage est masqué et l’apparence globale s’applique ; la reconnexion rétablit la configuration de chaque écran. Le déploiement, les actions rapides, l’enregistrement et les messages temporaires remplacent uniquement l’îlot de leur écran. Vous pouvez choisir les écrans qui affichent les notifications d’activité. Pour chaque écran affichant l’îlot, choisissez séparément le matériau replié : noir, verre dépoli ou Liquid Glass. Les écrans sans choix individuel utilisent le matériau global.
- Dans Réglages → Notifications et bien-être, activez « Afficher l’îlot au repos » pour afficher un îlot avec le matériau replié choisi en mode encoche ou à la position de la caméra en l’absence d’activité. Désactivez l’option pour masquer l’îlot au repos. Les îlots en position personnalisée restent visibles. Si les écrans utilisent des modes différents, le réglage indique les écrans concernés.
- L'état masqué n'a aucune fenêtre transparente permanente de zone de déclenchement et n'exécute aucune boucle de rendu ; la surveillance globale des événements et les vérifications géométriques déclenchent le déploiement.
- Utilise un seul matériau système et passe à un fond opaque lorsque Réduire la transparence est activé.
- L’îlot déployé et les surfaces vitrées partagées (comme la palette de commandes et les actions rapides) suivent Réglages → Général → Apparence en modes Liquid Glass et Verre dépoli : le mode Clair se fond vers un bas translucide blanc cassé plus lumineux, tandis que le mode Sombre se fond vers un gris fumé (avec des dégradés opaques correspondants lorsque Réduire la transparence est activé).
- Détecte une encoche physique à partir de la zone de sécurité du système ; les écrans externes sans encoche utilisent une superposition de même contour.

Consultez la [conception de l'architecture et des performances](mac/Docs/architecture.md) pour les compromis d'implémentation.

## Confidentialité et autorisations

zisla ne demande une autorisation que lorsqu'une fonctionnalité activée en a besoin pour la première fois. Vous pouvez désactiver les modules dans les réglages et révoquer les autorisations dans les Réglages Système de macOS à tout moment. L’anneau dans Réglages → Autorisations indique le nombre d’autorisations accordées sur le total.

| Domaine | Limites |
| --- | --- |
| Activité de l'IA | Lit uniquement les événements structurés et les métadonnées d'activité locales. Les invites et le contenu des réponses ne sont jamais lus. |
| Presse-papiers et fichiers | L'historique du presse-papiers et les actions rapides sont des interrupteurs locaux distincts ; les actions rapides gèrent la détection locale des liens du presse-papiers ainsi que les téléchargements terminés du navigateur et les fichiers AirDrop reçus indépendamment de l'interrupteur de progression des téléchargements. La reconnaissance se fait entièrement sur l'appareil ; l'ouverture des liens et l'exécution des actions suivent uniquement un clic explicite ou une pression du déclencheur. Le transfert utilise des signets à portée de sécurité et ne copie pas le fichier original. |
| Notes, Courrier et voix | Notes et Courrier utilisent AppleScript/JXA avec l'autorisation d'automatisation. La voix n'est enregistrée que pendant l'utilisation active ; l'organisation des transcriptions envoie le texte uniquement au modèle local, au fournisseur distant ou au profil CLI sélectionné. |
| Téléchargements du navigateur et médias | Utilise les informations publiques de progression des fichiers de macOS, les métadonnées MediaRemote et l'état de sortie Core Audio. Ne lit pas les bases de données d'historique des navigateurs. Si les paroles synchronisées manquent, le titre et l'artiste actuels sont envoyés à LRCLIB ; sans résultat correspondant, l'application consulte aussi NetEase Cloud Music, Kuwo Music, Kugou Music et QQ Music pour obtenir les paroles et les crédits complets des artistes. Les formes d'onde système et le mixage des applications traitent le son localement ; l'enregistrement ne sauvegarde le son que lorsque la source correspondante est activée. |
| Réseau | La météo, la recherche d'IP publique, la sélection du miroir de mise à jour, les téléchargements, les vérifications activées des quotas de comptes d'IA et l'installation de dépendances/CLI contactent leurs services. La traduction, le nettoyage vocal et les modifications d'enregistrement par IA facultatifs utilisent le fournisseur ou la CLI sélectionnés. La reconnaissance vocale Apple peut utiliser le réseau selon le système et la langue. |

### Autorisations par fonctionnalité

zisla demande l'autorisation requise lors de la première utilisation d'une fonctionnalité. Si vous avez auparavant refusé l'accès, ouvrez l'élément correspondant dans **Réglages Système > Confidentialité et sécurité** et autorisez `zisla` ; les noms peuvent varier selon la version de macOS.

| Autorisation ou réglage système | Quand elle est nécessaire | Portée autorisée |
| --- | --- | --- |
| Contrôle de l'appareil et accès aux données (Accessibilité sur certaines versions) | Insertion automatique des transcriptions vocales dans le champ de texte de l'application actuelle | Lit et localise les champs non protégés par mot de passe, puis transmet la transcription via les API d'accessibilité ou `Cmd+V`. Sans autorisation, la transcription est tout de même copiée dans le presse-papiers. |
| Microphone | Saisie vocale ou activation du microphone du studio | Capture le microphone sélectionné pour l'enregistrement ou l'écoute activée. |
| Reconnaissance vocale | Conversion de la parole enregistrée en texte | Traite uniquement la parole enregistrée activement. La saisie vocale nécessite les autorisations Microphone et Reconnaissance vocale. |
| Accès complet au disque | Consultation des courriels lorsque Mail.app ne s'exécute pas | Lit l'index local de `~/Library/Mail` pour afficher les comptes, expéditeurs, objets, résumés, dates et états de lecture. Cette voie d'accès à l'index Mail nécessite une autorisation. |
| Automatisation | Lecture, rédaction, réponse, marquage ou suppression des messages Mail.app ; lecture et écriture dans Apple Notes | Autorise zisla à contrôler les applications système correspondantes. Les autorisations de Courrier et de Notes peuvent être révoquées séparément dans les Réglages Système. |
| Calendriers ; Rappels | Utilisation du module Agenda | Lit et gère les événements de calendrier et les rappels avec des autorisations distinctes. |
| Service de localisation | Météo de la position actuelle | Demande une seule fois la position actuelle, sans suivi continu. Les lieux ajoutés manuellement ne nécessitent pas d'accès à la position. |
| Caméra | Ouverture du miroir ou activation de l'aperçu/enregistrement caméra du studio | Utilise la caméra sélectionnée pendant que la fonctionnalité correspondante est active. |
| Surveillance de l'entrée | Sons du clavier, statistiques de frappe, nettoyage du clavier et raccourcis de touches modificatrices seules ou de boutons latéraux de souris | Observe les événements de la fonctionnalité activée ; les statistiques de frappe restent locales. Les raccourcis globaux ordinaires ne nécessitent pas cette autorisation. |
| Bluetooth | Consultation de la batterie des accessoires dans Système → Batterie | Lit uniquement les informations publiques de batterie des appareils connectés ou jumelés. |
| Enregistrement de l'écran et du son système (Enregistrement de l'écran sur les anciennes versions de macOS) | Captures d'écran, aperçus de fenêtres, enregistrement, formes d'onde du son système et mixeur d'applications | Lit les images d'écran et les sources audio sélectionnées. L'enregistrement sauvegarde les sources activées localement ; le mixeur nécessite macOS 14.4+. |
| Notifications | Alertes Pomodoro | Émet une alerte sonore et affiche une notification locale à la fin du minuteur. |
| Dossiers sélectionnés par l'utilisateur (aucune autorisation manuelle requise) | Transfert de fichiers, importation et exportation ou choix d'un dossier de téléchargement | Le sélecteur de fichiers système accorde l'accès au dossier choisi. Ces fonctionnalités ne nécessitent pas l'accès complet au disque. |

Révoquer une autorisation désactive uniquement la fonctionnalité correspondante. Si une fonctionnalité reste indisponible après une modification de réglage, quittez puis rouvrez zisla et réessayez.

Le [guide macOS](mac/README.md) décrit l'ensemble des autorisations et du comportement réseau.

## Documentation

| Document | Objectif |
| --- | --- |
| [Guide de développement macOS](mac/README.md) | Modules, IA, compilation, tests, capture des performances en JSONL pour débogage/version officielle, autorisations et limites. |
| [Guide du site web (anglais)](../../../web/README.md) | Développement local, compilations de production et liens de téléchargement actuels. |
| [Guide du film de lancement (anglais)](../../../promo/README.md) | Aperçu Remotion, rendu, compositions, bandes sonores et licences des ressources. |
| [Conception de l'architecture et des performances](mac/Docs/architecture.md) | Déclenchement au bord supérieur, comportement des fenêtres, concurrence, médias et sécurité des téléchargements. |
| [Référence d'intégration CLI](mac/Docs/cli-reference.md) | Fournisseurs, commandes, champs et codes de sortie de `zislactl`. |
| [Conception des signatures et des publications](mac/Docs/releasing.md) | Signature, notarisation, DMG, canaux de mise à jour et validation des publications. |
| [Guide de contribution](CONTRIBUTING.md) | Environnement de développement, branches, commits et exigences des pull requests. |

## Contribuer

Les issues et les pull requests sont les bienvenues. Lisez d'abord le [guide de contribution](CONTRIBUTING.md). Signalez les problèmes de sécurité en privé via [GitHub Security Advisories](https://github.com/wzz6423/zisla/security/advisories/new), plutôt que d'ouvrir une issue publique.

## Licence

[PolyForm Noncommercial License 1.0.0](../../../LICENSE.md). L'utilisation non commerciale est autorisée ; la vente de ce logiciel et toute autre utilisation commerciale sont interdites.
