# Conception de l'architecture et des performances

**Français** | [Langues de la documentation](../../../README.md)

## Déclenchement au bord supérieur

L'état masqué n'a aucune fenêtre transparente. `PointerEdgeMonitor` installe des observateurs globaux et locaux `NSEvent` pour les déplacements de souris et les glissements ; `ScreenLayoutEngine` utilise uniquement la géométrie pour déterminer si le pointeur entre dans la zone de 6 px en haut, au centre de chaque écran.

Chaque écran dispose d'une identité stable associant `NSScreenNumber` à son `CGDirectDisplayID`. La disposition s'ancre sur `screen.frame.maxY`, ce qui prend en charge les coordonnées négatives, les écrans superposés verticalement et les écrans externes sans encoche.

Lorsque plusieurs écrans sont connectés, Réglages → Général → Modes des écrans permet de choisir pour chaque écran le mode Dynamic Island (position de la caméra ou personnalisée), le mode encoche ou le masquage. Avec un seul écran, ce réglage est masqué et l’apparence globale s’applique ; la reconnexion rétablit la configuration de chaque écran. Le déploiement, les actions rapides, l’enregistrement et les messages temporaires remplacent uniquement l’îlot de leur écran. Vous pouvez choisir les écrans qui affichent les notifications d’activité. Pour chaque écran affichant l’îlot, choisissez séparément le matériau replié : noir, verre dépoli ou Liquid Glass. Les écrans sans choix individuel utilisent le matériau global.

Dans Réglages → Notifications et bien-être, activez « Afficher l’îlot au repos » pour afficher un îlot avec le matériau replié choisi en mode encoche ou à la position de la caméra en l’absence d’activité. Désactivez l’option pour masquer l’îlot au repos. Les îlots en position personnalisée restent visibles. Si les écrans utilisent des modes différents, le réglage indique les écrans concernés.

« Îlots flottants en mode replié » est désactivé par défaut. À l’encoche ou à la position de la caméra, les messages temporaires, les quotas et la progression des téléchargements apparaissent dans des capsules latérales. Chaque côté accueille au plus une capsule. La mise en sourdine du microphone est un message temporaire qui suit la priorité des rappels temporaires et disparaît automatiquement à la fin de la durée de retour visuel existante. Aucun symbole permanent ne signale un appareil en sourdine. Toutes les capsules ont la même hauteur que celle de mise en sourdine. Les tâches IA de longue durée et les médias restent dans l’îlot principal. Dans les deux modes, l’anneau de quota affiche au centre l’icône du fournisseur. Le mode compact affiche uniquement l’anneau et l’icône ; le mode détaillé ajoute les valeurs. La largeur de la capsule détaillée s’adapte à son contenu. L’animal se décale vers l’extérieur de son côté. Dans l’animation façon iPhone, la capsule s’écarte de l’îlot principal. Le lien s’étire, reste épais du côté de l’îlot principal et s’affine vers la capsule, avec une forme symétrique à gauche et à droite, puis se rétrécit jusqu’à se rompre. Au repos, la capsule est entièrement détachée. Lorsqu’elle disparaît, le mouvement s’inverse et la capsule rejoint l’îlot principal. Les capsules restent visibles dans les captures d’écran. Tous les îlots flottants et liens temporaires reprennent le matériau replié choisi — noir, verre dépoli ou Liquid Glass — y compris le choix propre à chaque écran.

Dans une version de débogage, `ZISLA_DEBUG_COLLAPSED_BUBBLES=1 make run` injecte une activité IA, des quotas et des téléchargements simulés. Utilisez `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed make update` pour les valeurs détaillées des quotas. `make run` et `make update` transmettent cette variable d’environnement uniquement aux versions de débogage. Utilisez `ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP=1 make update` pour répéter la même séquence d’apparition et de disparition, avec une pause entre les phases. Vous pouvez la combiner avec `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed` pour afficher les valeurs des quotas. Cette animation ne modifie pas le réglage Réduire les animations de macOS.

## Fenêtre

L'îlot principal conserve un seul `.borderless + .nonactivatingPanel` :

- Il utilise le niveau `.statusBar` et ne recouvre ni l'écran verrouillé ni le menu système.
- `.canJoinAllSpaces + .fullScreenAuxiliary` prend en charge Spaces et les applications plein écran ordinaires.
- Le déploiement au survol n'appelle jamais `NSApp.activate` et ne détourne donc pas le focus de l'application actuelle.
- L'état masqué utilise `orderOut`, de sorte qu'une fenêtre transparente n'occupe pas la zone de la barre des menus.

Les panneaux de notification gauche et droit sont créés à la demande et masqués dès que leurs files sont vides.

Les cartes utilisent des panneaux sans activation. Par défaut, elles se placent au-dessus des icônes du bureau et sous les fenêtres ordinaires. Zisla enregistre les épingles dans desktop-pins, dans son dossier de données. Les cartes de l’étagère, des notes et du calendrier référencent les originaux. Celles du presse-papiers conservent une copie locale.

La palette utilise un panneau indépendant qui ne change pas l’application active. L’ouverture volontaire lui donne le focus clavier. Lorsque l’intégration est active, la sélection transmet son UUID à `/usr/bin/shortcuts` comme argument distinct. Zisla capture la palette dans les images des écrans et ferme le panneau avant d’afficher la sélection de capture.

## Transfert sur le réseau local

Le plateau ouvre une écoute HTTP au démarrage du partage. Elle se lie à une adresse IPv4 Wi-Fi ou Ethernet et vérifie le sous-réseau du destinataire. Le lien aléatoire autorise plusieurs téléchargements de la sélection jusqu’à son expiration. Chaque téléchargement ferme sa propre connexion. L’écoute et le descripteur de fichier sont libérés à l’expiration, à l’annulation, si l’écoute ou la lecture échoue, ou à la fermeture de l’application. Les fichiers ZIP temporaires sont retirés du répertoire après l'ouverture.

## État et concurrence

- AppKit, l'état SwiftUI et le contrôle des fenêtres restent sur `MainActor`.
- Le nettoyage exclut les éléments protégés contre la suppression, les fichiers de communication tels que les sockets et les dossiers inaccessibles d’autres comptes. L’accès complet au disque ne lève pas ces restrictions. Les dossiers protégés ne sont pas vidés récursivement ; les erreurs d’accès réelles restent visibles.
- Quitter enregistre les statistiques de frappe et les activités du bilan quotidien sans attendre un arrêt matériel bloqué du mixeur d’applications. Désactiver le mixage pendant que zisla reste ouvert rétablit toujours la lecture avant la fin de l’opération.
- La surveillance en arrière-plan ouvre le capteur du couvercle et crée la couche d’animation uniquement si l’animation est activée ; sa désactivation ou la suspension de session arrête les sondages. La détection multimédia et le mixage des applications partagent un moniteur de lecture. Les processus audio inactifs ignorent les requêtes PID du microphone.
- Le nettoyage signale les éléments dont l’absence est confirmée sans augmenter le nombre d’éléments déplacés ni les octets libérés. Un déplacement interrompu vers la corbeille est retenté une seule fois après vérification de l’identité originale du fichier et de son admissibilité. Les erreurs d’autorisation restent des erreurs.
- Le LaunchAgent de débogage démarre avec `make run` ou `make update`, redémarre après une sortie anormale et reste arrêté après une fermeture réussie. `make stop` supprime toujours les ressources gérées.
- `CodexSessionActivityDetector` interroge chaque processus ancêtre commun une fois par analyse. Les résultats ne sont pas conservés pour l’analyse suivante, qui vérifie à nouveau les changements de processus.
- Après un échec d’accès à un fichier, le nettoyage vérifie l’accès complet au disque actuel. Seul un accès refusé ou non encore demandé ouvre l’assistant ; un accès accordé ou un état inconnu conserve l’erreur sans nouvelle demande.
- `AIStateMonitor` libère les objets Foundation temporaires après chaque passage d’un détecteur d’activité, même en cas d’échec. Les résultats et les chemins surveillés restent disponibles après cette libération.
- Les téléchargements, la météo et les requêtes GitHub utilisent des actors.
- `VideoDownloadFaviconStore` partage la requête en cours pour chaque hôte normalisé. Annuler une attente n’annule pas la requête commune ; celle-ci est retirée à la fin, avec le cache et l’ordre des solutions de repli inchangés.
- `FocusModeStatusStore.Reader` réutilise le JSON analysé tant que l’identité, la taille et les dates de modification et de changement du fichier restent identiques. Chaque interrogation vérifie toujours l’expiration avec l’heure actuelle. Pendant les interrogations, la disponibilité est publiée uniquement lorsqu’elle change ; les interrogations sans changement ne déclenchent donc pas de rafraîchissement des vues de l’application.
- L'état d'IA écrit par les hooks est surveillé via les événements du système de fichiers des répertoires. Chaque source de session compare la date de modification et la taille du dernier fichier local de session ou d'activité et réutilise le cache d'analyse si rien n'a changé.
- La détection automatique lit seulement les événements structurés, marqueurs d'état fixes et métadonnées nécessaires pour déterminer l'état des tâches. Elle ne lit pas les invites ni les réponses, et l'échec d'un parseur de fournisseur ne bloque pas les autres.
- Les quotas des comptes IA sont relevés séparément auprès des fournisseurs. Les quotas Gemini et Claude/GPT d’Antigravity gardent leurs propres périodes de réinitialisation et alertes. Le quota de conversation ordinaire de Gemini App utilise le Cookie web enregistré du même compte Google ; Gemini CLI conserve son OAuth local. Les quotas manquants ne sont jamais estimés.
- Les délais de repli utilisent des `Task` annulables et un jeton de génération afin qu'une ancienne tâche ne puisse pas masquer un îlot déjà rouvert.
- L'état masqué n'utilise ni `TimelineView`, ni minuteur à 60 Hz, ni soumission continue d'animations.
- La correspondance de contenu enregistré des Actions rapides (`ClipboardAssistantSavedContentMatcher`) ne s’exécute de manière différée que lorsqu’aucun détecteur plus spécifique ne correspond, interroge Notes rapides et l’historique SQLite selon la priorité choisie en excluant les auto-correspondances exactes, vérifie l’autorisation d’Automatisation existante avant tout accès silencieux à Apple Notes afin de ne jamais afficher de fenêtre ni lancer Notes, et empêche le redéclenchement via le `changeCount` du presse-papiers lors de la copie du résultat.

## Détection des médias

MediaRemote fournit le titre, la pochette, la progression et les commandes. Les propriétés d'objets de processus de Core Audio 14.4+ confirment l'existence d'un flux de sortie actif et fournissent une application source de repli si les métadonnées manquent. Les listes de processus et l'état de sortie utilisent des observateurs de propriétés et une vérification périodique bornée ; aucun contenu audio n'est capturé et aucune autorisation d'enregistrement d'écran ou d'accessibilité n'est demandée. Les sources en pause, arrêtées ou muettes ne restent pas dans la zone multimédia. Les observateurs Core Audio de la liste des processus et de la sortie sont ajoutés et retirés en série hors du thread principal, et les résultats des sessions périmées sont ignorés.

## Enregistrement et mixage des applications

L'enregistrement d'écran et le mixeur de volume des applications sont distincts de la détection des métadonnées. L'enregistrement demande l'autorisation d'enregistrement d'écran et celles des microphone/caméra activés, conserve les médias sélectionnés localement et gère les projets dans le dossier d'enregistrement choisi. Le mixeur utilise des taps Core Audio sur macOS 14.4+ et nécessite l'autorisation d'enregistrement du son système.

Les exports GIF à une ou plusieurs pistes utilisent `RecordingExportFrameProviding` pour lire et composer les images. `RecordingExportGIFWriter` partage la boucle, la progression et la finalisation ; les règles de sortie et d’enregistrement restent inchangées. La compression GIF utilise une table de recherche fixe de 32 KiB pour ses codes limités à 12 bits, tout en conservant la palette, la durée et les contrôles d’annulation existants.

L’export MP4 se termine même si le son s’arrête avant la vidéo, en conservant toute la durée du montage et les passages silencieux.

Le remplacement de l’indicateur de volume et de luminosité exige Surveillance de l’entrée et Accessibilité. Les indicateurs du clavier exigent Surveillance de l’entrée. Le mixage par app utilise Enregistrement audio du système. Consultez les autorisations et ouvrez Réglages Système depuis Réglages → Autorisations. Les alertes d’utilisation de la caméra et du micro apparaissent dans l’îlot replié. Les alertes lisent uniquement l’état d’activité. Un micro rouge barré indique que l’entrée par défaut est bien coupée. Lorsque le mixeur est ouvert et la commande de sourdine du micro activée, l’autorisation micro déjà accordée permet un indicateur horizontal dont les graduations suivent le volume de la voix, les graduations non atteintes restant grises. La capture cesse à la fermeture de la page, à la désactivation de la commande, à la mise en sourdine, au verrouillage de l’écran ou au retrait de l’autorisation. Aucun son n’est enregistré. L’indicateur remplit la largeur disponible de la ligne avec des graduations fines. Utilisez l’icône du micro pour couper ou réactiver le son. L’alerte d’utilisation du micro affiche une icône blanche à gauche et uniquement « En cours d’utilisation » à droite, sans bouton de fermeture. Une brève interruption de l’état d’activité ne répète pas l’alerte. Lorsque l’îlot est déployé, la confirmation de mise en sourdine ou de réactivation apparaît à l’intérieur. L’indicateur du microphone affiche l’état de l’entrée : désactivée en sourdine et activée lorsque le son est rétabli.

## Matériaux

Dans Réglages → Général → Style Dynamic Island, « Apparence de Dynamic Island » propose « Skeuomorphique » ou « Plat » (par défaut) ; le mode skeuomorphique offre un minuteur mécanique à tambour métallique gradué et repère fixe, réglable par glissement ou défilement, tout en conservant la silhouette épurée des boutons avec un léger relief vitré, des touches lumineuses au survol ou à l’activation et un effet d’enfoncement à l’appui ; les reflets restent discrets. Le tambour ne permet pas de modifier la durée lorsque le minuteur est en marche ou en pause. « Nettoyer l'écran » étend le noir depuis le clic jusqu’au plein écran (instantanément avec Réduire les animations) ; « Maintenir l'écran actif » en mode skeuomorphique conserve le soleil et le texte à gauche ainsi qu’un flux lumineux doré diffus à droite, animé doucement uniquement à l’état actif et immobile avec Réduire les animations.

macOS 26 utilise une seule couche SwiftUI `glassEffect` ; macOS 14/15 utilisent une seule couche `NSVisualEffectView`. Réduire la transparence active un fond opaque. L'îlot n'empile pas plusieurs couches de flou ou de matériau.

## Limite de sécurité des téléchargements

Swift démarre `yt-dlp` avec `Process.executableURL` et un tableau d'arguments ; l'URL est toujours une valeur argv distincte après `--`. La configuration d'exécution, les plugins et exec sont désactivés, les flux de sortie sont drainés simultanément et la progression est analysée via une sentinelle JSON.

Une tâche réussit uniquement si le code de sortie est 0, le chemin de sortie existe et le chemin résolu reste dans le dossier autorisé. Chaque tâche nettoie uniquement son propre dossier temporaire nommé par UUID.

## Vérification et téléchargement des mises à jour

Le canal de mise à jour sélectionné résout une fois par exécution le code pays de la sortie Internet publique, puis utilise Sparkle pour récupérer l'appcast signé de la version installée, télécharger le ZIP référencé via HTTPS, vérifier les signatures EdDSA de l'archive et du flux avant extraction, remplacer l'application et la relancer. `CN` commence par Gitee (`update-release` pour Release, `preview` pour Preview) et réessaie une fois le flux GitHub correspondant ; les autres codes commencent par GitHub puis réessaient Gitee une fois. Une recherche indisponible conserve Gitee d'abord ; chaque flux pointe vers un ZIP signé sur son propre hôte. Une publication fournit un appcast par architecture à côté de `appcast.xml` ; une installation monoarchitecture demande celui de sa propre tranche, une tranche x86_64 exécutée par traduction demandant `arm64`, et n'est donc jamais remplacée par la version universelle. Une installation universelle compte les tranches de son exécutable et conserve `appcast.xml`, également utilisé par les versions antérieures aux mises à jour par architecture. Changer le réglage affecte les vérifications automatiques et manuelles et réinitialise le prochain cycle Sparkle. La clé publique intégrée ne contient aucune information de compte ; la clé privée de signature reste dans le trousseau macOS du responsable des publications ou dans un fichier privé sécurisé séparément.
