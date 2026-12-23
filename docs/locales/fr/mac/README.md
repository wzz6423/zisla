# zisla pour macOS

Les tâches d’image, de PDF et d’audio affichent des animations propres à chaque opération : cadenas pour le chiffrement, tampon pour le filigrane, contenu qui se resserre pour la compression et forme d’onde qui évolue pour le montage audio. Les compteurs restent visibles. Réduire les animations affiche une illustration fixe. Depuis la racine du dépôt, exécutez `ZISLA_DEBUG_MOTION=processing make update` pour ouvrir Réglages sur Outils d’image. Chaque page d’opération affiche son animation de traitement. Utilisez la barre latérale des réglages pour passer entre les outils d’image, PDF et audio et voir les 49 animations. Ce mode ne traite aucun fichier. Exécutez `make update` sans la variable pour revenir au fonctionnement normal.

**Français** | [Langues de la documentation](../../README.md)

Ce répertoire contient l'implémentation macOS de zisla. Déplacez le pointeur en haut, au centre de l'écran, pour déployer l'îlot ; éloignez-le pour le masquer. L'application utilise AppKit `NSPanel`, SwiftUI et des services pilotés par les événements, sans fenêtre transparente permanente de zone de déclenchement ni boucle de rendu lorsqu'elle est masquée.

Ces fonctions reflètent le code source actuel, y compris des développements non encore publiés. Consultez les notes de votre version installée pour connaître leur disponibilité.

Les cibles Swift, l'identifiant du paquet, le dossier de données locales et `zislactl` utilisent tous l'identifiant zisla. Les mises à niveau migrent automatiquement les données et préférences locales des versions précédentes.

macOS 14 et versions ultérieures sont pris en charge. macOS 26 utilise Liquid Glass ; macOS 14/15 utilisent le matériau natif du système.

À l’ouverture des réglages, une fine barre de défilement apparaît si le contenu de la barre latérale dépasse la zone visible. Elle reste masquée lorsque tout le contenu tient dans cette zone. Choisissez Quitter en bas de la barre latérale des réglages. Les statistiques de frappe et les activités du bilan quotidien en attente sont enregistrées avant la fermeture. Si l’enregistrement échoue, l’application reste ouverte pour vous permettre de réessayer.

## Fonctionnalités

### 12 modules de l'îlot

Lorsqu’une autre app utilise le micro alors qu’il est coupé, l’îlot affiche brièvement son état de sourdine.

Sur la ligne Qoder, cochez séparément « International » et « Chine ». Le titre, le champ de saisie et les boutons de chaque site restent sur une seule ligne. Lors du défilement, les lignes dépliées rétrécissent légèrement en haut et s’agrandissent en bas. L’option « Réduire les animations » désactive cet effet.

| Module | Fonctionnalités implémentées |
| --- | --- |
| Accueil | Résume à la demande le minuteur Pomodoro actuel, la première tâche d'IA active, les téléchargements natifs et la progression de plusieurs téléchargements de navigateurs. |
| Sons et statistiques du clavier | 20 sons de clavier intégrés ; activation indépendante des statistiques de frappe locales, tendances, chronologie par application et carte thermique par touche. |
| Transfert | Faites glisser des fichiers, des médias ou des liens vers la zone supérieure pour les conserver dans le plateau de transfert, les afficher dans le Finder ou ouvrir le partage système. Les captures conservées ont des cartes bleues de largeur double et leur propre catégorie, avec copie d'image, export PNG et suppression. Compressez les fichiers et dossiers sélectionnés en ZIP, redimensionnez ou convertissez les images sélectionnées dans les outils d'image et renvoyez les résultats réussis au plateau, ou importez les images, vidéos et fichiers audio sélectionnés dans la bibliothèque du studio d'enregistrement en conservant son projet et sa chronologie actuels. Le masquage intelligent recherche localement les données sensibles sélectionnées et les couvre par flou ou mosaïque. Réglez l’intensité ; le flou démarre au niveau moyen. La mosaïque remplace la zone couverte par des blocs synthétiques opaques sans échantillonner les pixels d’origine. |
| Presse-papiers | Conserve un historique local consultable, filtre par image, URL et fichier et marque les favoris ; l'historique et les actions rapides (y compris la détection locale des liens) ont des interrupteurs indépendants. Les nouvelles images de l'historique sont mises en file pour une reconnaissance de texte sur l'appareil ; recherchez leur texte pour retrouver l'image d'origine, ou faites un clic droit sur une image pour reconnaître ou copier son texte. La reconnaissance en cours peut être annulée ; la reconnaissance en arrière-plan ne copie pas automatiquement le texte. |
| Surveillance de l'IA | Regroupe les tâches actives, états, tendances de tokens, cartes thermiques de contributions et notifications latérales des CLI, applications de bureau et IDE pris en charge. |
| Téléchargements | Utilise `yt-dlp` pour la vidéo et l'audio ; sans `ffmpeg`, AVFoundation encapsule les pistes compatibles et une solution de repli Bilibili en lecture seule est disponible. Les téléchargements affichent la progression en pourcentage et une animation d’ondulation à la fin. |
| Agenda | Affiche la météo de la position actuelle et de six lieux enregistrés au maximum ; consultez, créez et supprimez les événements et rappels et marquez les rappels comme terminés. L’heure de mise à jour de la météo apparaît dans l’en-tête, à gauche du bouton d’actualisation. Si la météo est incomplète, d’autres sources complètent le résultat le plus détaillé ; les données disponibles restent affichées si le reste ne peut pas être obtenu. |
| Courrier | Lit les comptes Mail.app sélectionnés pour consulter les boîtes de réception, marquer les messages lus, répondre, rédiger et déplacer les messages dans la corbeille. La boîte de réception s’actualise en arrière-plan toutes les 5 minutes. Le marquage groupé s’applique aux messages déjà affichés dans la liste actuelle. La liste des messages défile uniquement à la verticale ; les expéditeurs, objets et aperçus trop longs sont tronqués en fin de ligne. La barre de défilement reste visible tant que la liste peut défiler, sans modifier la largeur des lignes. Si le message sélectionné figure encore dans la liste, il s’affiche de nouveau à la réouverture de l’île. |
| Notes | Utilise Apple Notes comme seule source de données pour consulter, modifier, créer et supprimer des notes Markdown avec aperçu en direct et écriture automatique. |
| Mixeur de volume des applications | Sur macOS 14.4+, règle le volume et coupe le son de chaque application en lecture et mémorise son volume ; nécessite l'autorisation d'enregistrement du son système. |
| Utilitaires | Fournit un minuteur Pomodoro avec une alerte sonore et une notification locale à la fin d'une session, maintien en éveil, prévention de la veille après inactivité, nettoyage de l'écran et du clavier, prompteur, miroir de caméra et vidage confirmé de la corbeille. Le nom du minuteur ne vaut que pour la session en cours et revient au nom par défaut à la fin ou après annulation. Sur l’île repliée, le soleil indique que l’écran reste allumé et l’ordinateur portable que la mise en veille pour inactivité est bloquée. Activer le maintien de l’écran éveillé désactive le réglage de veille du système. Désactiver la fonction réactive ce réglage si le minuteur de maintien de l’écran éveillé est à l’arrêt. Si vous quittez zisla alors que cette fonction est active, la mise en veille du système reste désactivée. Pour la rétablir, rouvrez zisla, puis activez et désactivez la fonction. Réglages → Fonctions → Outils et surveillance. Activez « Boîte à outils » pour utiliser « Mac et écran éveillés (minuteur) » ; aucun interrupteur distinct n’est nécessaire. Ouvrez la Boîte à outils et cliquez sur « Mac et écran éveillés (minuteur) ». Réglez la durée et cliquez sur « Démarrer ». La durée par défaut est de 30 minutes. Consultez le temps restant dans la Boîte à outils. Le minuteur garde l’écran allumé et empêche la mise en veille en cas d’inactivité ou lorsque le capot est fermé si vous désactivez « Maintenir l'écran actif ». Cliquez sur × pour terminer plus tôt ou attendez la fin du délai. Accordez l’autorisation d’administrateur si elle est demandée. L’écran intégré peut s’éteindre lorsque le capot est fermé. Le minuteur rétablit le réglage de veille qu’il a modifié à l’expiration, à l’annulation, à la désactivation de la fonction ou lorsque vous quittez zisla si l’option « Maintenir l'écran actif » est désactivée. |
| Système | Affiche le CPU, le GPU, la mémoire, le disque, le réseau, la température et les ventilateurs ; libère la mémoire et analyse les caches, journaux et données temporaires supprimables sans risque ; inclut la santé de la batterie et les niveaux des accessoires. | Les graphiques chargent la plage de dates choisie ; les exports conservent l’historique complet. Configurez le changement automatique du mode d’alimentation dans Réglages → État du système et nettoyage → Mode d’alimentation. |

Comme le miroir, le prompteur se ferme avec le bouton × en haut à droite. À la fermeture du miroir ou du prompteur, le contenu de l’outil s’estompe et celui de l’îlot apparaît progressivement. La surface reste centrée horizontalement lorsque sa largeur et sa hauteur changent. Avec Réduire les animations activé, le contenu change immédiatement.

**Commandes audio et vidéo du système**

Réglages → Réglages audio et vidéo du système

Les interrupteurs sont activés par défaut. Utilisez « Réglages → Fonctions → Mixeur de volume des apps » pour activer ou désactiver toute la fonction. Gérez ici les réglages individuels, dont le volume des apps. Activez DDC/CI dans le menu de l’écran externe. Le mixeur affiche les commandes de luminosité et de volume des haut-parleurs que l’écran et sa connexion prennent en charge. Dans « Style d’affichage », choisissez « Replié » ou « Déployé en mode compact » pour l’indicateur de volume et de luminosité. Le rétroéclairage du clavier et le verrouillage des majuscules ont des interrupteurs distincts. macOS gère les touches si l’indicateur de l’îlot est indisponible. Chaque app affiche son icône, son nom, son curseur de volume et son bouton de sourdine sur une ligne. Pour chaque écran externe, le volume est à gauche et la luminosité à droite sur la même ligne. Les indicateurs de volume et de luminosité suivent la priorité « Astuce temporaire ». Ils remplacent temporairement le contenu replié de priorité inférieure sur l’écran concerné, puis le rétablissent à la fin de l’affichage. Le Mode encoche et le Mode Dynamic Island sont pris en charge.

Utilisez Control–Option–Command–X pour couper ou réactiver le micro. Vous pouvez saisir un nouveau raccourci au même endroit. Les raccourcis enregistrés sont conservés. Le remplacement de l’indicateur de volume et de luminosité exige Surveillance de l’entrée et Accessibilité. Les indicateurs du clavier exigent Surveillance de l’entrée. Le mixage par app utilise Enregistrement audio du système. Consultez les autorisations et ouvrez Réglages Système depuis Réglages → Autorisations. L’anneau dans Réglages → Autorisations indique le nombre d’autorisations accordées sur le total. Les alertes d’utilisation de la caméra et du micro apparaissent dans l’îlot replié. Les alertes lisent uniquement l’état d’activité. Un micro rouge barré indique que l’entrée par défaut est bien coupée. Lorsque le mixeur est ouvert et la commande de sourdine du micro activée, l’autorisation micro déjà accordée permet un indicateur horizontal dont les graduations suivent le volume de la voix, les graduations non atteintes restant grises. La capture cesse à la fermeture de la page, à la désactivation de la commande, à la mise en sourdine, au verrouillage de l’écran ou au retrait de l’autorisation. Aucun son n’est enregistré. L’indicateur remplit la largeur disponible de la ligne avec des graduations fines. Utilisez l’icône du micro pour couper ou réactiver le son. L’alerte d’utilisation du micro affiche une icône blanche à gauche et uniquement « En cours d’utilisation » à droite, sans bouton de fermeture. Une brève interruption de l’état d’activité ne répète pas l’alerte. Lorsque l’îlot est déployé, la confirmation de mise en sourdine ou de réactivation apparaît à l’intérieur. L’indicateur du microphone affiche l’état de l’entrée : désactivée en sourdine et activée lorsque le son est rétabli.

Le réglage du rétroéclairage du clavier affiche sa luminosité dans l’îlot. Le niveau doit être lisible sur ce clavier. La touche Caps Lock affiche son état activé ou désactivé dans l’îlot.

### Transfert sur le réseau local

1. Le transfert sur le réseau local est activé par défaut. Vous pouvez le désactiver dans Réglages → Infos → Autre → Étagère. Dans le plateau de transfert, faites un clic droit sur un fichier, un dossier ou une capture mise de côté, ou ouvrez Actions après une sélection multiple. Choisissez Transfert sur le réseau local, saisissez une durée de validité de 1 à 60 minutes (10 par défaut), puis cliquez sur Démarrer le partage. La fenêtre de partage s’ouvre au centre de l’écran où se trouve le pointeur et reste centrée lorsque son contenu change de taille.
2. Cliquez sur Copier le lien pour partager l’URL. Sur un iPhone, un appareil Android ou un PC Windows connecté au même réseau local de confiance, scannez le code QR ou ouvrez le lien copié dans le navigateur, puis cliquez sur Télécharger. Un dossier ou plusieurs éléments sont téléchargés sous forme de ZIP.

Vous pouvez réutiliser le lien jusqu’à son expiration. Si l’un des appareils quitte le réseau local, le lien devient inaccessible. Si les appareils se reconnectent au même réseau avant l’expiration et que le Mac garde son adresse, le lien peut fonctionner à nouveau. Cliquez sur le bouton de fermeture de la barre de titre, appuyez sur Esc ou désactivez la fonction pour révoquer le lien. Les fichiers sont transférés en HTTP non chiffré.

### Collage dans l’ordre

Collectez dans l’ordre textes, images et fichiers, doublons compris, puis collez-les un par un. Le collage dans l’ordre est désactivé par défaut. À la fin de la collecte et après chaque collage, la Dynamic Island affiche un aperçu du prochain élément et le nombre d’éléments restants.

Activez le Collage dans l’ordre dans Réglages → Fonctions → Médias et fichiers. Personnalisez ses raccourcis dans Réglages → Infos → Autre.

1. Utilisez une fois le raccourci « Démarrer ou arrêter la collecte », ou choisissez « Démarrer la collecte » depuis l’icône de zisla dans la barre des menus.
2. Copiez les éléments dans l’ordre voulu, puis utilisez de nouveau le même raccourci ou terminez la collecte depuis la barre des menus. Le Dynamic Island confirme le début et l’arrêt de la collecte ainsi que chaque ajout à la file.
3. Placez le focus sur une destination qui accepte le collage et choisissez « Coller l’élément suivant » dans la barre des menus ou appuyez sur son raccourci une fois par élément. Utilisez la barre des menus ou le raccourci « Vider la file » pour effacer les éléments restants.

Les raccourcis par défaut sont ⌃⇧⌘D pour « Démarrer ou arrêter la collecte », ⌃⇧⌘P pour « Coller l’élément suivant » et ⌃⇧⌘R pour « Vider la file ». Chaque raccourci requiert Contrôle, Maj, Commande et une lettre disponible, et peut être effacé à tout moment. Tout raccourci invalide, en conflit ou indisponible est effacé automatiquement et signalé dans Dynamic Island. Commande+V reste le raccourci système de collage. Le collage nécessite l’accès à Accessibilité sur macOS. Command+V colle dans le champ actuel, y compris les champs de mot de passe et les éditeurs personnalisés. La collecte ignore les apps sources exclues dans Actions rapides et les copies marquées comme privées ou temporaires.

Les Actions rapides pour le contenu copié sont mises en pause pendant la collecte et reprennent à la première copie après la fin de la collecte. La file reste en mémoire. La désactivation la vide. Si la cible ou le presse-papiers change avant l’envoi, ou si l’envoi échoue, l’élément reste disponible pour réessayer. Une copie plus récente est conservée. Une copie écrasée entre deux vérifications du presse-papiers est irrécupérable.

### Fonctionnalités transversales

- **Épingles du bureau** — Réglages → Fonctions → Fenêtre → Épingles du bureau. Faites un clic droit sur un élément dans « Étagère », « Historique du presse-papiers », « Notes rapides » ou « Événements du calendrier », puis choisissez « Épingler au bureau ». Faites glisser la carte par son en-tête. Faites glisser la poignée en bas à droite ou un bord de la carte pour la redimensionner. Les images gardent leurs proportions d’origine. Faites glisser l’aperçu d’un fichier épinglé vers le Finder ou une autre app. Sélectionnez le texte dans la carte et appuyez sur Command+C pour le copier. Cliquez sur une carte pour la mettre en évidence. Cliquez sur une zone vide du bureau pour mettre toutes les cartes en évidence. Si la transparence est activée, lorsque vous revenez à une fenêtre d’application, les cartes utilisent Liquid Glass sous macOS 26 ou ultérieur et du verre dépoli sous les versions antérieures. Les aperçus abrégés montrent le début et la fin du texte. Cliquez sur la carte et faites défiler son contenu pour lire le texte complet. Choisissez « Modifier » pour modifier le contenu complet. Dans l’éditeur de texte d’une carte, appuyez sur Commande+S ou Commande+Retour pour enregistrer ou Échap pour annuler. Copiez avec Command+C et collez avec Command+V. Annulez avec Command+Z et rétablissez avec Command+Shift+Z. Choisissez « Toujours au premier plan » pour garder la carte devant les fenêtres des apps. Choisissez « Ne plus garder en haut » pour la ramener sur le bureau. Choisissez « Fermer » pour retirer une carte. Désactivez « Épingles du bureau » pour masquer toutes les cartes. Réactivez l’option pour les restaurer. Appuyez sur Command+W pour fermer la carte. Lorsque vous enregistrez les modifications d’une carte du presse-papiers, la carte est mise à jour et une entrée est ajoutée à l’historique. Celles du texte de l’étagère, des notes et du calendrier sont enregistrées dans l’élément d’origine. Les images, vidéos et autres fichiers sont en lecture seule.
- **Lecture en cours :** MediaRemote affiche la pochette, le titre, la progression, les paroles défilantes et les commandes ; Core Audio identifie la véritable source audio en solution de repli. Les sources en pause, arrêtées ou muettes sont masquées.
- **Téléchargements des navigateurs :** Affiche la source et la progression pour Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera et Arc dans l'accueil, l'état replié et les notifications latérales. La seule présence d’un fichier `.crdownload` dans le dossier temporaire du système ne déclenche pas de carte de téléchargement.
- **Saisie vocale :** Prend en charge les raccourcis à bascule ou à maintien, les raccourcis globaux personnalisés, la reconnaissance vocale système, l'organisation locale ou distante des transcriptions et l'historique local des enregistrements.
- **Actions rapides :** Après chaque copie, une petite notification en forme d'îlot affiche un aperçu enrichi et des actions intelligentes : ouvrir les liens, afficher les fichiers dans le Finder, rechercher avec un moteur au choix, traduire, calculer, créer des événements à partir de dates reconnues et enregistrer les textes longs ou les images. Après un téléchargement du navigateur ou la réception AirDrop, le même raccourci peut ouvrir le dossier contenant le fichier ; ce comportement dépend des actions rapides indépendamment de la progression des téléchargements. Reconnaît les URL, chemins, courriels, numéros de téléphone, couleurs CSS avec échantillons en direct, calculs, dates et heures, textes dans une langue différente du système, extraits de code, textes bruts avec comptages, images avec miniatures et références de fichiers. Déclencheurs : boutons d'action, raccourci supplémentaire par défaut Command+N ou touche modificatrice/bouton latéral de souris configuré. Propose aussi un geste de copie rapide par maintien du bouton gauche et clic droit, désactivé par défaut, une liste d'applications exclues, des interrupteurs par type de reconnaissance et un mode de rappel léger.
  L’option « Avertir si macOS ne peut pas ouvrir une app » est activée par défaut et nécessite l’autorisation Accessibilité.
  Choisissez le moteur dans Réglages → Actions rapides → Moteur de recherche. Si la région de macOS est la Chine continentale, le moteur par défaut est Recherche Yuanbao. Dans les autres régions, c’est Google. Les mises à jour conservent le choix enregistré.
  Les Actions rapides prennent en charge « Correspondance Notes rapides et presse-papiers » : lorsque vous copiez un mot-clé, zisla recherche les entrées contenant ce texte dans Notes rapides et l’historique du presse-papiers (en excluant les correspondances identiques) selon la Priorité de correspondance choisie dans Réglages → Actions rapides (Notes rapides d’abord ou Presse-papiers d’abord). L’action par défaut copie le résultat dans le presse-papiers sans redéclencher les Actions rapides afin que vous puissiez le coller vous-même.
- **Gestion des CLI et Skills :** Détecte, installe, met à jour et supprime les CLI d'IA courantes et gère les Skills locaux depuis les réglages.
- **Compagnons de bureau :** Dans Réglages → Compagnon, prévisualisez les compagnons intégrés ou importés. « Compagnon fixe » conserve le même compagnon. La rotation aléatoire inclut tous les compagnons par défaut. Limitez la sélection dans « Compagnons du tirage ». Le tirage a lieu à minuit, heure locale. Pour fixer une durée entre 1 seconde et 99:59:59, choisissez « Personnalisé » sous « Intervalle de rotation ». La durée initiale est de 1 heure. Placez le compagnon à gauche ou à droite de l’îlot. Quand vous déployez l’îlot sur un écran, les compagnons des autres écrans restent en place. Consultez l’aperçu de la première image avant d’importer un compagnon. Les compagnons restent visibles dans une grille de 6 colonnes, avec les compagnons importés en premier et un défilement vertical dans une zone de 300 points de haut. Importez-les depuis le haut de cette zone et supprimez les compagnons importés depuis leur carte. Les cartes sélectionnées utilisent le même effet Liquid Glass neutre que les réglages d’apparence. La barre de défilement interne reste visible, avec les mêmes effets de fondu et de mise à l’échelle aux bords que la page des réglages. En rotation aléatoire, Intervalle de rotation se trouve juste sous Mode du compagnon, puis vient le choix du côté. En rotation aléatoire, Tout sélectionner devient Tout désélectionner lorsque tous les compagnons sont sélectionnés. Vider la sélection masque le compagnon jusqu’à une nouvelle sélection.
- **Mises à jour :** Le canal Release ou Preview sélectionné résout une fois par exécution le code pays de la sortie Internet publique. `CN` vérifie d'abord l'appcast signé de Gitee et réessaie GitHub une fois ; les autres codes vérifient GitHub d'abord, puis Gitee une fois. Si la recherche échoue, Gitee reste prioritaire. Sparkle télécharge, vérifie, installe et relance ensuite les mises à jour. Changer de canal concerne les vérifications automatiques et manuelles. Les vérifications automatiques des versions de l’app et des CLI sont quotidiennes ; les CLI partagent un seul calendrier. Les vérifications manuelles restent disponibles. Réglages → Retours et mises à jour réunit les retours, les liens GitHub et Gitee, la politique de mise à jour, les informations de version et les actions de mise à jour. La chronologie des notes sur cette page affiche 3 versions par page, avec le texte dans la langue choisie parmi les 17 langues. Une mise à jour terminée affiche une brève notification ; ouvrez cette page pour lire les notes, sans ouverture automatique de leur fenêtre au démarrage. Cliquez sur × pour annuler le téléchargement. Une fois la mise à jour prête, sélectionnez « Redémarrer pour terminer la mise à jour ». Choisissez « Vérifier les mises à jour » dans la commande compacte de cette page, puis « Télécharger la mise à jour » si une nouvelle version est disponible ; la recherche, la progression du téléchargement et le redémarrage restent sur cette page, sans fenêtre de mise à jour séparée.
- **Apparence et interaction :** Les réglages suivent le système ou utilisent l'apparence claire ou sombre. L'îlot prend en charge les surfaces transparentes ou dépolies, le déploiement épinglé, plusieurs écrans, Spaces et les écrans externes sans encoche. Lorsque le navigateur est en plein écran, survolez l’îlot pour le déployer dans le même espace. « Îlots flottants en mode replié » est désactivé par défaut. À l’encoche ou à la position de la caméra, les messages temporaires, les quotas et la progression des téléchargements apparaissent dans des capsules latérales. Chaque côté accueille au plus une capsule. La mise en sourdine du microphone est un message temporaire qui suit la priorité des rappels temporaires et disparaît automatiquement à la fin de la durée de retour visuel existante. Aucun symbole permanent ne signale un appareil en sourdine. Les tâches IA de longue durée et les médias restent dans l’îlot principal. Dans les deux modes, l’anneau de quota affiche au centre l’icône du fournisseur. Le mode compact affiche uniquement l’anneau et l’icône ; le mode détaillé ajoute les valeurs. L’animal se décale vers l’extérieur de son côté. Les capsules se séparent et fusionnent façon iPhone, avec des liens épais côté îlot principal et affinés vers la capsule, symétriques à gauche et à droite, et restent visibles dans les captures d’écran. Tous les îlots flottants et liens temporaires reprennent le matériau replié choisi — noir, verre dépoli ou Liquid Glass — y compris le choix propre à chaque écran.
- Dans Réglages → Général → Style Dynamic Island, « Apparence de Dynamic Island » propose « Skeuomorphique » ou « Plat » (par défaut) ; le mode skeuomorphique offre un minuteur mécanique à tambour métallique gradué et repère fixe, réglable par glissement ou défilement, tout en conservant la silhouette épurée des boutons avec un léger relief vitré, des touches lumineuses au survol ou à l’activation et un effet d’enfoncement à l’appui ; les reflets restent discrets. Le tambour ne permet pas de modifier la durée lorsque le minuteur est en marche ou en pause. « Nettoyer l'écran » étend le noir depuis le clic jusqu’au plein écran (instantanément avec Réduire les animations) ; « Maintenir l'écran actif » en mode skeuomorphique conserve le soleil et le texte à gauche ainsi qu’un flux lumineux doré diffus à droite, animé doucement uniquement à l’état actif et immobile avec Réduire les animations. Dans la boîte à outils en style skeuomorphique, les icônes Nettoyage de l’écran, Nettoyage du clavier, Nettoyage des fichiers inutiles et Corbeille restent d’un blanc pur au repos. L’intérieur des icônes Écran, Clavier et Corbeille reste transparent jusqu’au survol, à l’activation ou au démarrage d’une animation.
- **Valeurs par défaut :** Les nouvelles installations activent les modules fonctionnels par défaut. Chaque fonctionnalité, indicateur replié, notification latérale, indicateur de barre des menus et comportement de mise à jour est réglable indépendamment ; les installations existantes conservent leur configuration.
- Lorsque plusieurs écrans sont connectés, Réglages → Général → Modes des écrans permet de choisir pour chaque écran le mode Dynamic Island (position de la caméra ou personnalisée), le mode encoche ou le masquage. Avec un seul écran, ce réglage est masqué et l’apparence globale s’applique ; la reconnexion rétablit la configuration de chaque écran. Le déploiement, les actions rapides, l’enregistrement et les messages temporaires remplacent uniquement l’îlot de leur écran. Vous pouvez choisir les écrans qui affichent les notifications d’activité. Pour chaque écran affichant l’îlot, choisissez séparément le matériau replié : noir, verre dépoli ou Liquid Glass. Les écrans sans choix individuel utilisent le matériau global.
- Dans Réglages → Notifications et bien-être, activez « Afficher l’îlot au repos » pour afficher un îlot avec le matériau replié choisi en mode encoche ou à la position de la caméra en l’absence d’activité. Désactivez l’option pour masquer l’îlot au repos. Les îlots en position personnalisée restent visibles. Si les écrans utilisent des modes différents, le réglage indique les écrans concernés.

### Outils autonomes et procédures

- **Catalogue des extensions:** Dans Réglages → Extensions, recherchez les liens officiels et tiers par nom, ID ou URL. Le catalogue se trouve dans `mac/Resources/PluginDirectory.json`. Importez un dossier ou un fichier ZIP. Cliquez sur Essayer pour afficher le message du manifeste ou sur Supprimer pour retirer l’entrée locale. Placez `plugin.json` à la racine du dossier. Un ZIP peut contenir le manifeste à sa racine ou dans un seul dossier parent.
- **Glider (extension officielle, désactivée par défaut) :** Activez Glider (nom provisoire) dans Réglages → Extensions. Maintenez le raccourci enfoncé 1 seconde pour parler ou 2 secondes pour écrire ou parler. Glider peut ouvrir des apps et lire de la musique en local. Pour écouter la playlist du jour de QQ Music, saisissez « 打开QQ音乐并播放每日30首 ». Suivez l’état de Glider dans Infos IA → Exécuter la tâche. Choisissez un modèle local ou un canal avec clé API prenant en charge les images pour guider ou piloter votre Mac par texte ou par voix (`⌘D` lorsque le panneau est actif). Nécessite les autorisations Enregistrement de l’écran et Accessibilité. Le modèle ne reçoit que l’image de la fenêtre cible. Les requêtes d’image bloquent les redirections HTTP, les actions sensibles attendent confirmation et Un appui sur Esc ferme Glider et arrête la tâche uniquement lorsque le panneau Glider a le focus clavier. Désactivé par défaut. Utilise l’identifiant officiel `dev.wzz.zisla.desktop-assistant`, impossible à remplacer par un manifeste local. Raccourci par défaut : `L⌃` (modifiable dans les réglages). La vitesse d’action propose Lent, Équilibré (par défaut) et Rapide. Glider continue pendant que vous utilisez d’autres apps. Esc n’arrête la tâche que lorsque le panneau Glider a le focus clavier. La voix est uniquement transcrite sans enregistrer de fichier audio. Protocoles pris en charge : Compatible OpenAI, OpenAI Responses, Compatible Anthropic et Compatible Gemini. Les actions sensibles (envoi, soumission, suppression, achat, partage, Terminal/Réglages/Mots de passe, touches Entrée/Suppr/Enregistrer/Fermer, glisser-déposer ou signalées par le modèle) attendent confirmation. La tâche s’arrête aussi lors de la saisie sécurisée, du verrouillage, de la veille ou d’un changement d’écran, et exclut Zisla de la capture. Les extensions actives dotées de réglages apparaissent dans un groupe Extensions sous Autre. Pendant la lecture, saisissez « 把当前播放的歌曲加入我喜欢，暂停播放，最小化播放器，然后百度搜索周杰伦 » : Glider ajoute le morceau aux favoris, met en pause et réduit le lecteur sur ce Mac, puis attend confirmation avant de rechercher sur Baidu.
  - « Afficher le curseur d’action » (`showCursor`) est activé par défaut. Le curseur indique la cible et l’étape en cours. Il reste exclu des captures et disparaît à l’arrêt, avec Esc ou lors d’une saisie sécurisée.
  - Dans les apps compatibles, Glider peut agir en arrière-plan. Il envoie les entrées à la seule cible vérifiée sans déplacer votre pointeur. Il s’arrête si la cible ne peut pas être vérifiée.
  - Dans les réglages de Glider, cliquez sur « Importer un skill » et sélectionnez un fichier (`.md`/`.markdown`/`.txt`) ou un dossier. Vous pouvez activer, désactiver ou supprimer chaque skill séparément. L’en-tête YAML facultatif accepte des noms d’apps ou des identifiants de paquet dans `apps`. Un champ vide désigne toutes les apps. Les skills servent de conseils. Les règles de sécurité, de confidentialité et de confirmation restent en vigueur.
- **Luma · Chat d'agent** (`dev.zisla.agent-chat`) Extension officielle désactivée par défaut. Activez-la dans Réglages → Extensions, puis ouvrez-la depuis la page Luma de Dynamic Island ou la Palette de commandes. Les outils s’exécutent automatiquement avec une chronologie dépliable affichant entrées et résultats ; appelez Glider via `operate_mac` ou « Confier à Glider » et réglez par discussion l’effort de réflexion (ou désactivé), la taille de contexte et les 3 niveaux d’autorisation (Toujours demander / Approuver automatiquement / Accès complet). Un clic droit permet de renommer, grouper par chemin de dossier Finder ou archiver, puis restaurer ou supprimer dans « Discussions archivées » en bas des réglages Luma. Propulsé intégralement en Swift HTTP maison, avec modèles locaux, 4 protocoles distants (Compatible OpenAI, OpenAI Responses, Compatible Anthropic, Compatible Gemini), un éditeur de type Magpie (détection du protocole, modèle de test, vérification par modèle, liste multi-modèles, icône personnalisée/récupérée, affichage/masquage de la clé API, fenêtres de contexte détectées) et les passerelles locales CC Switch (15721) ou magpie (3425) sans copier les identifiants. Les automatisations (tâches planifiées) sont accessibles depuis la barre latérale de Luma et Réglages → Luma : planification unique, à intervalle (toutes les N minutes), quotidienne ou hebdomadaire, avec modèle, mode d’autorisation, activation/désactivation par tâche, « Exécuter maintenant » et historique de fil dédié (enregistré dans `Luma/sessions.json`). Les discussions et les archives sont enregistrées sur ce Mac. Sélectionnez du texte d’un message pour le commenter ou y répondre, créez une branche depuis un tour et collez ou joignez des images et des fichiers.
- **Orbit · Assistants de bureau (nom provisoire)** (`dev.zisla.orbit`) Extension officielle désactivée par défaut. Activez-la dans Réglages → Extensions, puis ouvrez-la dans la Dynamic Island pour choisir un assistant officiel (official.json hors ligne) ou tiers (third-party.json) par discussion, avec avatar animé (respecte Réduire les animations), instructions, discussion vocale, brouillon de réunion, pièces jointes, tâches ponctuelles ou quotidiennes et transfert avec aperçu vers Glider. Enregistré localement dans Orbit/sessions.json, séparément de Luma. Ajoutez vos profils dans ~/Library/Application Support/zisla/Orbit/bots/third-party.json (chemin relatif ou lien HTTPS .md) ; chargement à la sélection uniquement. Chaque discussion permet de régler l’effort de réflexion (ou désactivé), la fenêtre de contexte, les 3 modes d’autorisation (Toujours demander / Approuver automatiquement / Accès complet) et d’appeler Glider via `operate_mac`. [Guide](https://wzz6423.github.io/zisla/help.html?lang=fr#guide-orbit)
- **Studio d'enregistrement :** Ouvrez-le depuis la barre des menus ou les réglages. Enregistrez un écran, une fenêtre ou une région avec, au choix, le son système, le microphone et la caméra. Modifiez la vidéo, le son, les images et le texte sur plusieurs pistes, notamment sous-titres, zooms, animations et effets de portrait et de voix ; prévisualisez avant d'exporter vidéo, GIF, Live Photo ou audio. Certains formats nécessitent FFmpeg ; l'enregistrement HDR dépend de l'appareil. Importez les images, vidéos et fichiers audio de l'étagère dans la bibliothèque multimédia en conservant le projet et la chronologie actuels. Dans la timeline du studio, Delete/Forward Delete/Command+Delete supprime les clips sélectionnés ; Command+A sélectionne tout, Command+C copie, Command+X coupe, Command+V colle, Command+Z annule et Command+Shift+Z rétablit. Command+S enregistre le projet. Quand un champ de texte a le focus, les raccourcis d’édition agissent sur son texte. Un clic avec Command active ou désactive la sélection d’un clip.
  Ouvrez le télésouffleur dans la barre d’enregistrement et saisissez ou collez votre texte. Faites glisser la poignée supérieure pour le déplacer ou les bords pour le redimensionner. Survolez le panneau pour régler la vitesse, la taille des caractères, l’interligne et l’opacité du texte et du fond, centrer le texte ou le retourner horizontalement. Par défaut, il reste hors champ. Avant de filmer un écran ou une zone, cochez « Enregistrer le télésouffleur » pour l’inclure cette fois-ci.
- **Outils d'image, audio et PDF :** Ouvrez les outils autonomes depuis les réglages. Les images disposent de 9 opérations locales et d'un export par lots/ZIP. L'audio dispose de 27 opérations, dont mixage, normalisation LUFS et traitement du bruit, et nécessite FFmpeg et ffprobe. En faisant défiler la liste audio, les libellés et les icônes rétrécissent en haut et s’agrandissent en bas. Le PDF dispose de 13 opérations ; la conversion Office nécessite LibreOffice ou OpenOffice. Dans les outils d’image ou PDF, ouvrez l’ajout de filigrane et choisissez texte ou image, puis une position unique ou une répétition sur toute la page. Réglez couleur (texte uniquement), position (placement unique), taille, opacité, rotation et espacement (répétition) avant d’exporter un fichier distinct ; le texte du PDF reste sélectionnable. L’export avec filigrane conserve la page cible, la position et le zoom des liens internes du PDF.
- **Bulletin quotidien :** Choisissez parmi 8 modèles et sélectionnez les indicateurs dans les réglages, prévisualisez, puis exportez un PNG manuellement ou à une heure quotidienne. Les indicateurs indisponibles ne sont pas présentés comme des zéros mesurés. L’export automatique est programmé à l’heure choisie et réutilise les mesures système existantes.
- **Aperçus des fenêtres :** Survolez le Dock ou changez d'application avec Command+Tab, puis cliquez sur un aperçu pour activer sa fenêtre. Gérez la fonctionnalité et ses autorisations dans les réglages.
- **Notes contextuelles et réunions :** Maintenez le raccourci configuré et secouez le pointeur pour associer une note à une page web, une fenêtre ou au bureau. Les événements avec lien de réunion affichent un compte à rebours 10 minutes avant le début ; rejoignez la réunion, créez une note ou associez une note existante. Gérez les notes contextuelles sur l'étagère.
- **Secouer pour déposer :** Secouez le pointeur pendant le déplacement de fichiers pour révéler la zone de dépôt ; activez ce geste indépendamment dans les réglages.
- **Sortie audio et préférences du lecteur :** Choisissez un périphérique de sortie dans la zone multimédia. Les réglages sélectionnent une source automatique ou un lecteur préféré, la disposition multimédia compacte et les conditions d'arrêt des sons d'ambiance.
- **Quotas d'IA et réinitialisations :** La surveillance et les réglages affichent les quotas des comptes pris en charge, les heures d'échantillonnage et de réinitialisation et les alertes de quota faible, y compris les fenêtres 5h/7d disponibles et les budgets Grok Build en USD. Ces données sont distinctes de l'historique local des tokens. Les quotas Gemini et Claude/GPT d’Antigravity ont un suivi, un affichage et des alertes indépendants. Les quotas de conversation de Gemini App utilisent un Cookie web du compte Google choisi ; Gemini CLI reste distinct. L’historique des jetons inclut l’utilisation enregistrée dans les bases de données locales des conversations d’Antigravity. La surveillance IA affiche les bots de Rakazo Desktop en cours d’exécution. Zisla importe sous Pi l’historique des tokens de l’installation native même si l’application de bureau est fermée. Grok Build importe les tours terminés depuis ~/.grok/sessions. Les dates et modèles d’origine sont conservés, sans doublons lors des analyses suivantes. Grok Build importe au départ jusqu’à 168 jours d’utilisation, puis lit les ajouts avec un chevauchement de 24 heures. Les « Alertes de quota faible » sont temporaires et se ferment automatiquement. Pour garder le quota visible, activez « Informations de quota permanentes » dans Réglages → AI. Cette option est disponible pour les îlots à position personnalisée, ainsi qu’en Mode encoche ou en Position de la caméra lorsque « Îlots flottants en mode replié » est activé. L’affichage permanent reste activé lorsque les tâches IA se terminent. Les interrupteurs de quota restent modifiables sans identifiants. Le statut du fournisseur précise si une connexion ou un mode de facturation est requis. Installez l’application ou la CLI avant d’activer le suivi. Enregistrez les Cookies du site avant d’activer le quota correspondant. Le suivi et l’affichage de Gemini et Claude/GPT dans Antigravity restent séparés. Pour Gemini App, enregistrez le Cookie de gemini.google.com/usage de n’importe quel compte Google à suivre ; Gemini CLI est indépendant. Delta et Zed partagent le budget des modèles hébergés. Dans « Zed / Delta », enregistrez le Cookie de dashboard.zed.dev du compte utilisé dans Delta. Le nouveau Cookie remplace le précédent et définit le compte suivi pour Zed et Delta. Lorsque le suivi des quotas est désactivé, Réglages affiche l’état de connexion détecté. GPT et Codex utilisent le proxy de Réglages → Réseau s’il est activé. Cursor apparaît sous le nom Grok Build et conserve ses réglages. Installez et mettez à jour Antigravity CLI (agy) indépendamment de Gemini CLI. Consultez les quotas d’agy dans Antigravity. Copilot CLI et Qoder peuvent utiliser les sessions locales. Cliquez sur l’icône de clé pour autoriser l’accès au compte ou à la région sélectionnée.
- **Préréglages de dépôt** — Les Préréglages de dépôt sont activés par défaut. Configurez-les dans Réglages → Infos → Autre → Étagère. Nommez un préréglage et choisissez la copie dans un dossier, le déplacement dans un dossier, la corbeille, ZIP, la conversion d’images, le redimensionnement d’images, la conversion audio ou Transfert sur le réseau local. Choisissez un dossier de destination pour les opérations qui produisent des fichiers. Déposez les fichiers sur le préréglage dans l’étagère ou la fenêtre ouverte en secouant le pointeur, ou sélectionnez des fichiers dans l’étagère et cliquez sur le préréglage. Déplacer et Corbeille acceptent uniquement les fichiers originaux. La mise à la corbeille demande confirmation. Les références de l’étagère sont retirées après un déplacement réussi. Les images sont réduites proportionnellement au côté le plus long choisi, les petites images gardent leur taille, et le résultat est enregistré en PNG. L’audio est converti au format choisi, M4A par défaut. Transfert sur le réseau local ouvre sa fenêtre de partage. Cliquez sur Démarrer le partage pour créer le lien. Les fichiers existants sont conservés et les nouveaux noms sont numérotés. La conversion et le redimensionnement d’images nécessitent libvips dans les composants de dépendance. La conversion audio nécessite FFmpeg et ffprobe.
- Cliquez sur « Vider l’étagère » dans sa barre d’outils et confirmez pour retirer tous les éléments. Les fichiers d’origine restent dans le Finder.

- La palette de commandes est activée par défaut. Son interrupteur se trouve dans Réglages → Fonctions → Fenêtre. Configurez son raccourci et Raccourcis Apple dans Réglages → Infos → Autre, dernière page du groupe Infos. Les choix et raccourcis enregistrés sont conservés. Utilisez ⇧⌘S par défaut ou enregistrez un autre raccourci global, par exemple ⌘K. Appuyez de nouveau sur ce raccourci ou sur Esc pour fermer la palette de commandes. Utilisez ↑ et ↓ pour vous déplacer et Retour pour sélectionner. Recherchez dans une langue prise en charge ou utilisez le pinyin chinois, par exemple baochiliangping, bao chi liang ping ou les initiales bclp. Sélectionnez « Maintenir l’écran actif » pour afficher son interrupteur dans la Boîte à outils. Cliquez sur × pour effacer la recherche et retrouver la liste complète. La palette reprend le réglage de verre dépoli ou de Liquid Glass de l’îlot, avec un haut noir et un bas translucide. Pour inclure la palette ouverte dans une capture, utilisez le raccourci de capture de Zisla et délimitez la palette par glissement. [Palette de commandes](https://wzz6423.github.io/zisla/help.html?lang=fr#guide-command-palette) Le bouton × reste visible lorsque la recherche est vide. Après l’effacement, le champ de recherche conserve le focus. Dans Réglages → Infos → Autre, activez Raccourcis Apple pour afficher les raccourcis déjà présents sur ce Mac. Sélectionnez un raccourci pour l’exécuter.

- L’îlot déployé et les surfaces vitrées partagées (comme la palette de commandes et les actions rapides) suivent Réglages → Général → Apparence en modes Liquid Glass et Verre dépoli : le mode Clair se fond vers un bas translucide blanc cassé plus lumineux, tandis que le mode Sombre se fond vers un gris fumé (avec des dégradés opaques correspondants lorsque Réduire la transparence est activé).

- Dans Réglages → AI → CLI et Skills, activez au besoin les mises à jour automatiques des CLI installés dont la vérification de version est prise en charge. Dans Skills, choisissez les destinations et “Lien symbolique” ou “Copie de fichiers”, puis “Synchroniser les Skills maintenant” pour actualiser les copies. Les mises à jour automatiques et les destinations sont désactivées dans une nouvelle configuration. Les interrupteurs des destinations de synchronisation et des Skills détectés se trouvent à la fin de chaque ligne.
- La synchronisation des Skills couvre le répertoire utilisateur par défaut de chaque Agent géré ; toutes les destinations restent désactivées par défaut. GLM Coding partage Claude Code (~/.claude/skills). Grok utilise ~/.grok/skills ; OpenCode utilise ~/.config/opencode/skills ; Pi utilise ~/.pi/agent/skills.
- Dans Réglages → Informations système, activez “Séparée”, “Fusionnée” (sur deux lignes), ou les deux. “Icône d’état combinée” réunit batterie, Wi-Fi et mesure en direct ; un clic ouvre le suivi système. Une île placée librement peut aussi afficher ces icônes.
- Dans Réglages → Réseau, activez un proxy http, https, socks5 ou socks5h pour les commandes et vérifications de mise à jour des CLI IA, la gestion des dépendances et outils recommandés, et les téléchargements multimédias. L’état de connexion vérifie l’hôte et le port du proxy. Lorsqu’il est activé, ce proxy sert aussi aux requêtes de quota GPT et Codex.
- Après avoir copié une commande shell, choisissez “Exécuter au premier plan” pour l’exécuter dans Terminal ou iTerm, ou “Exécuter en arrière-plan” pour une exécution silencieuse. La copie seule ne lance rien. L’exécution au premier plan peut demander l’autorisation Automatisation.

### Ordre des raccourcis des actions rapides

La fenêtre des actions rapides attribue `Command+1` à `Command+9`, puis `Command+0`, selon l'ordre actuel des actions. Le déclencheur supplémentaire par défaut des nouvelles configurations est `Command+N`, qui exécute la première action ; `Command+Delete` ferme la fenêtre. Configurez le déclencheur, le bouton latéral et l'ordre des actions dans les réglages. Les mises à niveau conservent chaque combinaison explicitement enregistrée, y compris l'ancien `Command+1`, les raccourcis personnalisés et les déclencheurs effacés ; seules les nouvelles configurations ou un champ de déclencheur absent adoptent `Command+N`.

### Emplacements d'enregistrement

Réglages → Emplacement d'enregistrement sélectionne des dossiers distincts pour les téléchargements, captures d'écran, outils d'image, enregistrements, PDF, actions rapides et bulletins quotidiens. Les nouvelles configurations utilisent par défaut les sous-dossiers de `~/Downloads` : `picture` pour captures/images, `video` pour enregistrements, `pdf`, `quick` et `daily`. Les outils audio utilisent une boîte d'export pour choisir un fichier ou un dossier. Les fichiers de l'étagère conservent des références aux originaux ; les captures conservées et l'état des notes contextuelles sont gérés localement sous `~/Library/Application Support/zisla`, tandis que les projets d'enregistrement utilisent le dossier d'enregistrement. Le texte des notes rapides est stocké dans Apple Notes.

[L'aide utilisateur et les guides pas à pas](https://wzz6423.github.io/zisla/help.html?lang=fr#help) — L’aide indique les points d’accès, les étapes, les autorisations et les emplacements de sauvegarde.

### Raccourcis et conservation des captures d'écran

Après avoir épinglé une image, lancez une nouvelle capture et survolez l’image épinglée pour ajuster la sélection à sa fenêtre.

Les résultats de reconnaissance de texte gardent un espace sous l’icône et de chaque côté, avec un retour à la ligne pour les longues lignes. La hauteur de la fenêtre est limitée ; les résultats longs défilent verticalement à l’intérieur. La copie conserve le texte intégral. L’icône du résultat a des coins arrondis. Les bords de défilement des résultats de reconnaissance et des réglages deviennent progressivement flous ; au début ou à la fin, la première ou la dernière ligne redevient nette. Les listes de courriels et de notes ainsi que les éditeurs de notes de l’îlot dynamique utilisent les mêmes bords de défilement doux. Le texte flouté s’estompe aussi progressivement dans le fond, sans séparation visible ni coupure nette. La transition est plus large dans les éditeurs de notes et couvre aussi le haut de chaque page de l’îlot dynamique ainsi que les deux volets des réglages. Les fenêtres de résultats de reconnaissance de texte s’ouvrent au centre de la zone utile de l’écran actuel. L’alignement des captures inclut aussi la fenêtre des réglages de zisla.

Les flèches utilisent le style « Effilé » par défaut. Le sélecteur affiche « Effilé » à gauche et « Ligne » à droite.

L'action **Conserver** de la barre d'outils de capture se trouve entre **Épingler** et **Copier**. Elle conserve l'image finale modifiée, annotations et captures défilantes terminées comprises, dans le plateau de transfert sans la copier dans le presse-papiers. Le PNG et les métadonnées, dont l'application d'origine et l'heure de capture, sont stockés localement dans SQLite et persistent après redémarrage. La catégorie **Captures conservées** ne montre que ces cartes.

L’option « Garder les captures mises de côté modifiables » est activée par défaut. Choisissez « Poursuivre l’édition » sur la carte de la capture dans l’étagère. « Appliquer les modifications » met à jour le même élément et laisse l’éditeur ouvert. Si cette option est activée, l’image d’origine et ses annotations restent sur ce Mac. Supprimer la capture mise de côté les supprime aussi. La copie et l’exportation utilisent le PNG final. Une fois l’option désactivée, les nouvelles captures mises de côté sont enregistrées uniquement en PNG. Les images d’origine déjà enregistrées restent disponibles. Utilisez « Pipette » pour prélever une couleur et copier son code HEX. La Dynamic Island affiche « Copié dans le presse-papiers » après la copie de l’image ou d’une couleur.

**Surligneur** suit **Pinceau** et trace un surlignage translucide ; les lignes d'extrémité et marqueurs circulaires sont conservés par défaut et peuvent être désactivés dans son menu. **Extraire** suit **Flouter** et permet l'extraction macOS du sujet ou de l'arrière-plan ainsi que la sélection libre de zones arbitraires. Plusieurs contours conservent l'union des zones, avec Tout sélectionner et Effacer ; les pixels non sélectionnés deviennent transparents et l'extraction est annulable. Le rayon des coins de capture est de 0 par défaut. Faites glisser la poignée au-dessus de la sélection ou utilisez le curseur **Rayon des coins** ; le badge de taille affiche `r`. Les exports PNG ont des coins transparents et remettre le rayon à 0 restaure les pixels d'origine.

Pendant la sélection d’une capture, placez le pointeur sur une couleur et appuyez sur `C` pour copier sa valeur HEX ; l’indicateur de couleur affiche ce raccourci. Après la copie, « Copié » remplace brièvement l’indication, puis celle-ci réapparaît.

Dans l’éditeur de capture ou d’image, choisissez « Rectangle » ou « Surligneur ». Appuyez sur `Control+C` pour activer ou désactiver « Sélection intelligente de zone ». Survolez le texte, les liens ou les zones rectangulaires détectés sur ce Mac pour les prévisualiser. Cliquez sur un résultat. Faites glisser le pointeur d’une ligne à l’autre pour épouser les retours à la ligne. Sans sélection de texte, vous pouvez tracer un rectangle à la main. Dans les options de « Rectangle », le réglage « Rayon des coins » est sur la même ligne que la couleur et l’épaisseur du trait. Les coins restent droits par défaut. La forme est conservée à l’export PNG et dans les captures mises de côté modifiables. Après avoir sélectionné du texte avec la sélection intelligente de zone, faites glisser les deux poignées aux extrémités pour ajuster la sélection ; elles s’alignent automatiquement sur les limites du texte. Les rectangles et les ellipses ont par défaut un contour rouge et un fond transparent. Sélectionnez le contour ou le remplissage, puis utilisez une couleur prédéfinie, la palette ou la pipette. Vous pouvez aussi ajuster le rayon en faisant glisser la poignée directement sur le rectangle sélectionné. Vous pouvez faire pivoter les ellipses avec la poignée de rotation. Après sélection d’une flèche, le curseur affiche son épaisseur actuelle et applique les changements immédiatement.

Ouvrez « Flou » dans la barre d’outils de l’éditeur de captures, puis choisissez « Masquage intelligent ». La recherche démarre aussitôt. Si la recherche ne donne aucun résultat, « Masquage intelligent » reste sélectionné et la capture reste intacte. Filtrez les résultats dans Catégories à droite. Vous pouvez déplacer ou supprimer chaque zone séparément. Sélectionnez e-mail, numéro de téléphone, adresse IP, adresse web, carte bancaire ou clé d’accès. Choisissez Flou ou Mosaïque et réglez l’intensité. Cette analyse rapide du texte s’effectue sur ce Mac, uniquement sur votre demande. La reconnaissance peut omettre du contenu : vérifiez chaque zone avant de partager. La copie et l’export utilisent l’image avec les effets appliqués. Si vous autorisez la modification des captures conservées, l’image originale et ses annotations restent sur ce Mac. La mosaïque remplace la zone couverte par des blocs synthétiques opaques sans échantillonner les pixels d’origine.

| Contexte | Action | Raccourci par défaut |
| --- | --- | --- |
| Global | Capture d'écran | `Control+1` |
| Global | Capture d'écran défilante | `Control+2` |
| Éditeur de capture | Épingler | `Control+1` |
| Éditeur de capture | Conserver | `Control+2` |
| Éditeur de capture | Rectangle | `Control+3` |
| Éditeur de capture | Ellipse | `Control+4` |
| Éditeur de capture | Pinceau | `Control+5` |
| Éditeur de capture | Surligneur | `Control+6` |
| Éditeur de capture | Flèche | `Control+7` |
| Éditeur de capture | Numéro | `Control+8` |
| Éditeur de capture | Texte | `Control+9` |
| Éditeur de capture | Flouter | `Control+0` |
| Éditeur de capture | Extraction | `Control+A` |
| Éditeur de capture | Capture défilante | `Control+B` |
| Éditeur de capture | Sélection intelligente de zone | `Control+C` |
| Éditeur de capture | Copier | `Enter` |
| Éditeur de capture | Enregistrer | `Command+S` |
| Éditeur de capture | Annuler | `Command+Z` |
| Éditeur de capture | Rétablir | `Command+Shift+Z` |

Les réglages de capture affichent et enregistrent les raccourcis globaux et de l'éditeur. Copier, Enregistrer, Annuler et Rétablir sont affichés mais ne peuvent pas être réenregistrés. Les raccourcis enregistrés par l'utilisateur sont conservés à la mise à niveau ; Épingler est une action d'éditeur plutôt qu'un raccourci global distinct, et reste disponible dans son menu.

Les raccourcis par défaut de l'éditeur suivent l'ordre de la barre d'outils : `Control+1` à `Control+9`, puis `Control+0`, `Control+A`, `Control+B` et les lettres suivantes. L'attribution par défaut saute `Q`, `M`, `N` et `W` : appuyer par erreur sur Command pourrait quitter l'application, réduire, ouvrir ou fermer une fenêtre. Les combinaisons enregistrées par l'utilisateur restent autorisées.

Lors d'une mise à niveau, les anciennes dispositions non modifiées, dont celle d'Épingler/Conserver, passent une seule fois aux valeurs ci-dessus. Si un raccourci de capture a été personnalisé, la disposition existante est conservée ; les nouvelles actions choisissent une combinaison Control libre dans le même ordre sûr si leur valeur par défaut entre en conflit. Ces combinaisons initiales peuvent aussi être réenregistrées.


Les batteries d’accessoires, le catalogue d’applications et les calendriers s’actualisent toutes les 180 secondes à des moments décalés. Les rappels suivent l’intervalle choisi, 45 minutes par défaut, et réagissent au réveil et au verrouillage.

### Mouvement et retour haptique

Double-cliquez sur le contenu d’un élément de l’historique du presse-papiers pour le copier ; une coche apparaît brièvement sur sa ligne. Un trackpad Force Touch peut aussi produire un léger retour haptique. Ajouter ou retirer un favori affiche une brève confirmation en haut, même lorsque le dernier favori disparaît. Les notes rapides utilisent la même sélection vitrée mobile que la barre latérale des réglages. Les boutons d’action plats affichent un fond et rétrécissent à l’appui ; les pourcentages non muets du mixeur ont un texte plus contrasté. Les filtres du presse-papiers sont centrés dans la barre de titre. En mode Liquid Glass, leur glissement produit la même réfraction colorée que dans les réglages. La page apparaît lorsque l’îlot se déploie et les changements de module conservent leur glissement et leur fondu. Dans le panneau de la batterie, une douce vague de couleur indique le sens du flux d’énergie. Avec « Réduire les animations », le flux reste fixe, les valeurs continuent de s’actualiser et les boutons conservent leur fond d’appui sans changer de taille. Si la recherche du nom du lieu échoue après la localisation, la météo conserve les coordonnées ; l’annulation arrête toujours la requête. Lors du chargement de nouvelles entrées, la barre de défilement se superpose à la liste sans réserver de colonne vide. Changer de page ramène la liste en haut. La suppression d’une entrée la fait disparaître en fondu ; avec « Réduire les animations », elle disparaît immédiatement.

## Démarrage rapide

Sauf indication contraire, exécutez les commandes SwiftPM et `Scripts/` ci-dessous depuis le répertoire `mac/`.

### Environnement

- macOS 14 ou une version ultérieure pour exécuter l’application
- Sur un Mac à puce Apple, utilisez Xcode 27.2 (Swift 6.4.2 et SDK macOS 27.2) avec Metal Toolchain pour compiler et tester dans le même environnement que la CI.
- Facultatif : `yt-dlp` et `ffmpeg` ; la conversion Office vers PDF nécessite aussi LibreOffice ou OpenOffice

Si `xcrun --find metal` ne trouve pas le compilateur, exécutez `xcodebuild -downloadComponent MetalToolchain`.

Avec Homebrew :

```bash
brew install yt-dlp ffmpeg
brew install --cask libreoffice
```

### Exécuter depuis les sources

```bash
swift run zisla
```

L'application démarre comme accessoire de barre des menus. Déplacez le pointeur dans la zone de 6 px en haut, au centre de l'écran actuel, pour la déployer, ou choisissez « Afficher l'îlot » depuis l'icône de la barre des menus.

Pour tester un intervalle de 5 secondes en mode débogage, lancez `ZISLA_DEBUG_PET_ROTATION_SECONDS=5 make run` à la racine du dépôt, activez la rotation aléatoire et sélectionnez au moins deux compagnons. Lancez `make update` sans la variable pour rétablir l’intervalle enregistré.

### Enregistrer les performances

Depuis la racine du dépôt, utilisez macOS et Python 3. Lancez la version de débogage avec `make run` ou ouvrez la version officielle installée. Sans processus correspondant, le script écrit `waiting` et suit les lancements et redémarrages suivants.

```bash
python3 -B mac/Scripts/monitor-performance.py --variant debug --output ~/Desktop/zisla-debug.jsonl
python3 -B mac/Scripts/monitor-performance.py --variant release --interval 2 --samples 60 --output ~/Desktop/zisla-release.jsonl
```

Sans `--variant`, les deux versions sont suivies. Seule la sélection par version suit les redémarrages. `--pid 12345` suit un processus en cours d’exécution dont les données sont lisibles, ainsi que ses descendants. La capture s’arrête si ce processus se termine ou si son PID est réutilisé. L’intervalle par défaut est d’une seconde ; `--samples` limite le nombre de fenêtres. `Ctrl+C` ou `SIGTERM` arrête la capture. Les dossiers parents sont créés, les fichiers existants refusés et les nouveaux journaux réservés au propriétaire (`0600`).

La clé `total_fields` des métadonnées répertorie les mesures agrégées dans `totals`.

Le JSONL contient les métadonnées et des échantillons horodatés, écrits immédiatement, par processus et avec des totaux : utilisation CPU (100 % = un cœur), temps CPU, cycles, instructions, CPI par intervalle (cycles par instruction), mémoire résidente/physique/verrouillée/virtuelle/maximale, lectures/écritures disque cumulées et débits, écritures logiques, variations et débits TCP/UDP, threads/threads actifs, priorité, défauts de page/entrées de pages, changements de contexte, appels Mach/Unix, messages IPC et réveils. `libproc` fournit les mesures des processus ; les ticks CPU Mach sont convertis en secondes. `nettop` fournit les variations réseau sur l’intervalle configuré.

Les compteurs indisponibles, lignes réseau absentes et totaux incomplets valent `null` ; les erreurs sont conservées. Le CPI dépend du matériel et de macOS. Les descendants sont redétectés à chaque intervalle ; les services détachés/XPC et les processus terminés entre deux captures ne sont pas entièrement attribués. GPU, FPS et puissance en watts sont indisponibles. L’enregistrement ajoute une charge. Les journaux contiennent les chemins exécutables, sans arguments ni adresses réseau.

### Construire une `.app`

```bash
Scripts/generate-icon.sh
Scripts/build-app.sh
open "dist/zisla.app"
```

Pour inclure l'outil auxiliaire officiel `yt-dlp` :

```bash
Scripts/fetch-yt-dlp.sh
Scripts/build-app.sh
```

`fetch-yt-dlp.sh` télécharge une version autonome officielle de `yt-dlp_macos` à version fixe, vérifie le fichier officiel `SHA2-256SUMS` et teste hors ligne l’imitation du navigateur avant de l’installer dans `Tools/yt-dlp`. Cette version inclut `curl_cffi` et curl-impersonate ; Homebrew installe curl-impersonate comme dépendance de sa formule yt-dlp. Zisla vérifie cette capacité avant de remplacer un Helper géré et conserve la version existante si la validation échoue.

## Intégration des outils d'IA

### Détection automatique

zisla lit l'état public ou local stable des sessions des outils pris en charge et extrait uniquement les événements structurés et métadonnées locales nécessaires pour déterminer l'état des tâches. Il ne lit pas les invites ni le contenu des réponses.

| Environnement | Détection automatique |
| --- | --- |
| OpenAI / Anthropic | Codex CLI et Desktop, Claude Code et leurs environnements hôtes |
| GitHub / Google / xAI | GitHub Copilot CLI et VS Code, Gemini CLI et Desktop et Grok CLI |
| Outils indépendants et régionaux | Pi, Kimi Code, Qwen Code, Qoder, ZCode Desktop et CLI, TRAE, OpenCode, Harnext/Harness et WorkBuddy |

L'attente d'une approbation ou d'une réponse utilisateur apparaît en jaune, les erreurs d'outil ou de commande en rouge et l'exécution normale en vert ; les sources simultanées sont regroupées dans l'ordre rouge, jaune, vert. Le sidecar d'exécution Qwen n'est actif que tant que son PID existe, pour éviter les rapports périmés après sa sortie.

Si une application de conversation ne conserve pas d'événements d'activité structurés, le système ne peut pas distinguer de façon fiable une application ouverte inactive d'un modèle en cours de génération. Ces outils, dont ChatGPT, doivent utiliser le hook `zislactl` ci-dessous ; zisla ne simule pas l'activité par un processus résident.

### Protocole local `zislactl`

`zislactl` écrit l'état des tâches et l'historique d'utilisation dans SQLite :

```text
~/Library/Application Support/zisla/ai-state.sqlite
```

L'historique d'utilisation survit aux redémarrages, aux mises à jour remplaçant l'application et à l'effacement des tâches. Il ne disparaît que si l'utilisateur supprime manuellement les données de l'application.

Exemple :

```bash
swift run zislactl update \
  --id build-42 \
  --provider claude \
  --title "Refactor index" \
  --progress 68 \
  --detail "17/25"

swift run zislactl usage \
  --provider claude \
  --input-tokens 12400 \
  --output-tokens 2100 \
  --model claude-opus-4-8

swift run zislactl finish --id build-42 --detail "Complete"
```

Les fournisseurs canoniques comprennent `claude`, `codex`, `gemini`, `grok`, `gpt`, `copilot`, `kimi`, `qwen`, `coder`, `zcode`, `trae`, `opencode`, `pi`, `harness` et `doubao` ; les alias courants sont normalisés automatiquement. Appelez la commande depuis tout hook d'outil, wrapper shell ou script de tâche.

La liste des exécutions d'IA et l'état replié utilisent le logo officiel de chaque outil pour identifier sa source.

Consultez la [référence d'intégration CLI](Docs/cli-reference.md) pour le protocole.

Les cartes d’état envoyées via zislactl apparaissent directement dans l’onglet Accueil de l’îlot, avec une action rapide facultative.

## Progression des téléchargements des navigateurs

zisla écoute les informations publiques de progression de fichiers de macOS dans le dossier Téléchargements et combine les extensions temporaires, les attributs étendus de source et les navigateurs en cours d'exécution pour identifier la source. Il ne lit pas les bases d'historique et ne fait aucune requête réseau pour déterminer la progression ; le marqueur de fin reste visible environ trois secondes. Les actions rapides utilisent la même source et proposent Ouvrir le dossier après l'arrivée d'un transfert réussi à sa destination finale. Leur durée suit le réglage des actions rapides et la dernière notification de copie ou transfert remplace la précédente.

Pour l’extension partagée .part, une vérification des handles de fichiers ouverts en écriture s’effectue en arrière-plan afin de confirmer Firefox comme source. Si l’inspection des processus est indisponible, Firefox doit être ouvert. Lorsqu’un fichier temporaire disparaît, la carte est masquée après environ 0,5 seconde. Les informations sont conservées pour une confirmation de réussite ultérieure.

## Téléchargeur

Les exécutables sont recherchés dans cet ordre :

1. `zisla.app/Contents/Helpers/yt-dlp`
2. `/opt/homebrew/bin/yt-dlp`
3. `/usr/local/bin/yt-dlp`
4. `~/.local/bin/yt-dlp`

L'URL est transmise à `Process` comme valeur argv distincte, sans passer par un shell. La configuration d'exécution et les plugins sont ignorés, `--exec` est désactivé, les limites à un seul élément sont appliquées et le fichier final est vérifié pour rester dans le dossier autorisé.

Sans `ffmpeg` :

- La vidéo privilégie les pistes vidéo AVC/MP4 et audio M4A, puis les encapsule en MP4 avec AVFoundation ; un format monofichier est conservé tel quel.
- L'audio privilégie M4A, sinon conserve le format audio d'origine.
- Si yt-dlp reçoit HTTP 412, ne trouve pas de format ou est indisponible localement, Bilibili utilise son API en lecture seule pour obtenir les pistes DASH et suit la même encapsulation native sans installer d'autre outil.

## Notes

Les notes Markdown de l'îlot utilisent Apple Notes comme seule source de données. Vous pouvez créer, consulter, modifier et supprimer les notes existantes, et pas seulement en ajouter.

- **Liste :** À l'ouverture, JXA (`osascript -l JavaScript`) lit les titres et dates de modification des notes non supprimées et les trie par modification la plus récente. Le retour de Notes actualise la liste ; les notes Supprimées récemment sont masquées. Sélectionnez une note pour la modifier, actualisez, créez une note ou supprimez-la depuis le menu contextuel.
- **Consultation et modification :** AppleScript lit le `plaintext` de la note sélectionnée, source Markdown, dans l'éditeur. Le `TextEditor` natif écrit les changements après environ 0,8 seconde d'inactivité pour éviter un appel AppleScript par frappe. Les nouvelles notes sont créées dans Apple Notes puis sélectionnées.
- **Aperçu :** Le parseur de blocs intégré rend les titres, listes non ordonnées/ordonnées/de tâches, citations, blocs de code, séparateurs, gras, italique, code en ligne, texte barré et liens sous forme d'`AttributedString`.
- **Stockage :** La source Markdown est stockée comme texte ordinaire dans le `body` de la note, avec échappement HTML et lignes vides conservées. La lecture de `plaintext` restaure la source ; Apple Notes affiche le texte brut au lieu de rendre le Markdown.
- **Autorisations :** La première lecture ou écriture déclenche l'autorisation d'automatisation macOS pour Apple Notes ; un refus renvoie une notification d'échec dans la liste ou l'éditeur.

Le module Notes ne conserve pas de seconde copie locale ; Apple Notes est le moteur de stockage.

## Autorisations et confidentialité

- **Calendrier :** Les autorisations Calendrier et Rappels sont demandées séparément à la première ouverture ; événements et rappels sont actualisés après création, suppression ou achèvement.
- **Position :** La météo demande une seule fois la position actuelle, sans suivi continu ; les autres lieux peuvent être recherchés, enregistrés et supprimés dans les réglages.
- **Fichiers et téléchargements :** Les dossiers sélectionnés utilisent des signets à portée de sécurité ; le transfert ne copie pas l'original.
- **Presse-papiers :** Les nouvelles installations activent l'historique et les actions rapides (qui gèrent la détection locale des liens) par défaut avec des interrupteurs indépendants. À chaque `changeCount`, au plus un lien est reconnu localement ; les paramètres de requête ne sont pas journalisés et aucune API d'effacement, de déclaration de type ou d'écriture n'est appelée, donc le presse-papiers universel n'est pas remplacé.
- **Actions rapides :** S'exécutent localement à chaque `changeCount` lorsque activées et traitent les téléchargements terminés et fichiers AirDrop reçus. Le déclencheur peut utiliser la surveillance de l'entrée pour les touches modificatrices seules et les boutons latéraux ; le geste de copie rapide facultatif émet aussi un ⌘C synthétique et nécessite donc Accessibilité. La reconnaissance n'utilise jamais le réseau ; l'ouverture de liens, la recherche, la traduction et l'enregistrement suivent uniquement un clic ou un déclenchement explicite. La liste d'exclusion et les interrupteurs par type contrôlent les notifications de copie ; l'interrupteur des actions rapides contrôle aussi les notifications de transfert terminé.
- **État de l'IA :** La détection automatique lit seulement les événements structurés et métadonnées locales nécessaires pour déterminer l'état des tâches.
- **Voix :** Le microphone et la reconnaissance vocale ne sont accessibles qu'après une action explicite. Les enregistrements, transcriptions brutes et textes organisés sont gérés localement ; le texte organisé est envoyé uniquement au modèle local, au fournisseur distant ou au profil CLI choisi, et les identifiants distants restent dans une base privée.
- **Bluetooth et appareils :** La batterie des accessoires et appareils mobiles Apple approuvés n'est lue que lorsque la vue Batterie de Système est ouverte.
- **Caméra et surveillance de l'entrée :** Le miroir et l'aperçu/enregistrement du studio demandent l'accès caméra. Sons du clavier, statistiques, nettoyage et déclencheurs de touches modificatrices/boutons latéraux utilisent la surveillance de l'entrée ; statistiques locales et interrupteurs indépendants.
- **Écran et son système :** Les captures, enregistrements et aperçus lisent l'écran avec l'autorisation d'enregistrement d'écran. L'enregistrement conserve localement les sources sélectionnées ; les autorisations facultatives microphone/caméra sont demandées uniquement pour les sources activées. Le mixeur nécessite macOS 14.4+ et l'autorisation d'enregistrement du son système et utilise des taps Core Audio locaux.
- **Téléchargements des navigateurs :** La progression publique des fichiers, les fichiers temporaires de téléchargement et les informations sur les processus locaux possédant des handles ouverts en écriture sont consultés. Les requêtes passent par les API libproc de macOS en arrière-plan. L’historique du navigateur et le contenu des pages ne sont pas lus.
- **Médias :** MediaRemote fournit les métadonnées et l'état de sortie des processus Core Audio confirme la lecture. MediaRemote est un framework privé ; la version actuelle ne convient donc pas à une soumission directe au Mac App Store. Sans métadonnées, l'application source audio active est utilisée. La recherche de paroles et de crédits complets des artistes envoie le titre et l’artiste à LRCLIB, NetEase Cloud Music, Kuwo Music, Kugou Music et QQ Music selon les besoins.
- **Réseau :** Les prévisions interrogent China Weather, Open-Meteo et MET Norway selon la région, avec des sources supplémentaires si les données sont incomplètes. Les alertes officielles sont récupérées séparément auprès de China Weather ou WeatherKit. Le canal de mise à jour résout une fois par exécution le code pays de sortie publique via `ipinfo.io/country` : `CN` utilise Gitee puis GitHub, les autres codes GitHub puis Gitee, et l'indisponibilité conserve Gitee d'abord. Le repli Bilibili utilise des informations vidéo en lecture seule, les URL de lecture et son CDN ; la reconnaissance de liens du presse-papiers ne se connecte pas. Les vérifications activées des quotas contactent les fournisseurs sélectionnés ; traduction, modifications d'enregistrement par IA et nettoyage de transcription facultatifs contactent le modèle ou la CLI choisi. La reconnaissance vocale peut utiliser Apple selon le système/la langue. Installer ou mettre à jour dépendances et CLI, rechercher l'IP publique et les actions réseau explicitement choisies envoient aussi des requêtes.
- **Automatisation :** Notes utilise AppleScript/JXA pour lister, consulter, modifier, créer et supprimer les notes Apple Notes. Une autorisation d'automatisation est requise, aucun réseau n'est utilisé et les données restent dans Apple Notes.

## Tests

```bash
swift test
```

## Documentation

- [Conception de l'architecture et des performances](Docs/architecture.md)
- [Référence d'intégration CLI](Docs/cli-reference.md)
- [Conception des signatures et des publications](Docs/releasing.md)
- [Dépendances intégrées au dépôt (anglais)](../../../../mac/Vendor/README.md)
- [Avis relatifs aux tiers (anglais)](../../../../mac/Resources/ThirdPartyLicenses/README.md)

## Limites du système

- macOS n'a pas d'API publique Dynamic Island ; l'encoche physique est déduite de `safeAreaInsets` et de la zone auxiliaire supérieure, tandis que les écrans sans encoche utilisent la même superposition simulée personnalisée.
- Les vidéos DRM, fenêtres de connexion, écran verrouillé et certaines applications plein écran exclusives peuvent ne pas fournir de données de lecture ou autoriser une superposition.
- Les applications sans intégration au centre multimédia peuvent exposer leur source audio mais ne garantissent pas titre, pochette ou progression ; les vidéos en pause, arrêtées ou muettes sont intentionnellement masquées.
- Un navigateur doit publier la progression macOS ou utiliser des fichiers temporaires reconnaissables dans Téléchargements pour que zisla affiche un pourcentage.
- La santé de batterie, température, puissance instantanée et niveaux des accessoires dépendent du matériel, de la connexion et des données macOS ; les champs manquants sont indiqués indisponibles.
- La conversion Office vers PDF nécessite LibreOffice ou OpenOffice ; les autres opérations PDF s'exécutent localement.
- Les paquets ne sont pas notariés et peuvent nécessiter **Ouvrir quand même** au premier lancement. Les versions stables utilisent le même certificat autosigné afin de conserver les autorisations macOS lors des mises à jour ; Sparkle vérifie séparément chaque mise à jour avec la clé publique EdDSA intégrée avant extraction, remplacement et relancement.

## Licence

[PolyForm Noncommercial License 1.0.0](../../../../LICENSE.md). L'utilisation non commerciale est autorisée ; vendre ce logiciel ou l'utiliser commercialement est interdit.
