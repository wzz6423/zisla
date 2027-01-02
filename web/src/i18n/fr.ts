import type { SiteContent } from '../content';

export const fr: SiteContent = {
  meta: {
    documentTitle: 'zisla · Espace de travail dynamique',
    description:
      'zisla est un espace macOS natif pour les tâches IA, les bilans quotidiens et le montage, avec compagnons personnalisés, captures et autorisations réunis.',
    ogTitle: 'zisla · Mettez ce qui se passe là où vous pouvez le voir',
    ogDescription:
      'Gardez vos tâches IA et votre journée en vue, enregistrez et montez sur Mac, importez votre compagnon et gérez les autorisations au même endroit.',
  },
  tagline: 'Espace de travail dynamique natif pour macOS',
  header: {
    navAriaLabel: 'Navigation principale',
    brandHomeAriaLabel: 'Accueil zisla',
    menuOpenLabel: 'Ouvrir le menu de navigation',
    menuCloseLabel: 'Fermer la navigation',
    menuButtonTitle: 'Ouvrir la navigation',
    navItems: {
      help: "Aide",
      showcase: 'Fonctions',
      ai: 'Flux IA',
      download: 'Télécharger',
      changelog: 'Journal des modifications',
      faq: 'FAQ',
      developers: 'Développeurs',
    },
    downloadCta: 'Télécharger',
    downloadCtaAriaLabel: 'Aller à la section de téléchargement',
    languageLabel: 'Langue de l’interface',
    themeLabel: 'Apparence',
    themeModes: { auto: 'Automatique (système)', light: 'Mode clair', dark: 'Mode sombre' },
  },
  hero: {
    eyebrow: 'ESPACE DE TRAVAIL MACOS NATIF',
    title:
      'zisla<br><em>Ce qui se passe,<br>là où vous pouvez le voir.</em>',
    lede: 'Regroupez tâches IA, médias, fichiers et agenda en haut de l’écran. Après une copie, une barre d’actions rapides distincte en affiche un aperçu et propose l’étape suivante. Elle apparaît quand il faut et s’efface ensuite.',
    downloadCta: 'Télécharger',
    downloadCtaAriaLabel: 'Télécharger',
    sourceCta: 'Voir le code',
    sourceCtaAriaLabel: 'Voir le code source de zisla sur GitHub',
    hints: [
      'Amenez le pointeur en haut de l’écran, sans cliquer',
      'Après une copie, Command+N lance l’étape suivante',
      'Se referme toute seule, sans interrompre votre travail',
    ],
  },
  proof: {
    ariaLabel: 'Aperçu du produit',
    items: {
      modules: { title: '{count} modules en haut', desc: 'Activez les flux dont vous avez besoin' },
      os: { title: 'macOS 14+', desc: 'Une expérience de bureau native' },
      displays: { title: 'Multi-écran', desc: 'Écrans à encoche comme écrans externes' },
      local: { title: 'Local d’abord', desc: 'L’état IA ne lit jamais vos conversations' },
    },
  },
  showcase: {
    eyebrow: 'UN SEUL POINT D’ENTRÉE / FLUX QUOTIDIENS',
    title: 'Les flux du quotidien, <span>installés en haut de l’écran.</span>',
    lede: 'Des tâches IA au presse-papiers, à l’agenda et à l’état du système, zisla réunit des flux de bureau dispersés derrière un seul point d’entrée.',
    ariaLabel: 'Catalogue des fonctions de zisla',
    summaryMono: '{modules} MODULES / {groups} CATÉGORIES',
    summaryLede:
      "Ces fonctions reflètent le code source actuel, y compris des développements non encore publiés. Consultez les notes de votre version installée pour connaître leur disponibilité.",
    summaryNote:
      '{modules} modules en haut de l’écran et {features} fonctions indépendantes, des aperçus de fenêtres et captures à la gestion de l’IA et aux apps recommandées.',
    groupNames: {
      island: 'Flux en haut de l’écran',
      ai: 'Flux IA',
      daily: 'Informations du quotidien',
      tools: 'Utilitaires',
    },
    groupCount: '{count} modules',
    pointsAriaLabel: 'Points clés de {name}',
    modules: {
      dashboard: {
        name: 'Accueil',
        caption:
          'Les cartes dynamiques n’apparaissent que pendant une session de concentration, une tâche IA, un téléchargement ou une carte d’état active : rien n’occupe l’écran quand il ne se passe rien. L’accueil regroupe les tâches IA en cours par application et affiche directement les cartes d’état envoyées via zislactl card-update avec leurs actions rapides facultatives.',
        points: ['Apparaît au besoin', 'Progression en temps réel', 'Mise en page adaptative'],
      },
      shelf: {
        name: 'Casier',
        caption: "Gardez vos fichiers sur l’étagère pour chercher, sélectionner et partager. Créez un ZIP ou PDF, redimensionnez ou convertissez les images, puis envoyez vers les notes ou le studio. Faites un clic droit sur un élément du casier pour l’épingler sur le bureau. L’option « Garder les captures mises de côté modifiables » est activée par défaut. Choisissez « Poursuivre l’édition » sur la carte de la capture dans l’étagère. Les Préréglages de dépôt copient ou déplacent les fichiers, créent des ZIP, placent les originaux dans la corbeille, redimensionnent ou convertissent les images, convertissent l’audio et ouvrent Transfert sur le réseau local. Partagez les fichiers sélectionnés sur le réseau local par code QR ou par lien réutilisable, valable de 1 à 60 minutes. Les deux appareils doivent rester sur le même réseau local pour le téléchargement.",
        points: ['Recherche, actions groupées et Préréglages de dépôt', 'Images vers PDF et Notes rapides', 'Montage vidéo dans le studio'],
      },
      clipboard: {
        name: 'Presse-papiers',
        caption:
          "Parcourez et cherchez l’historique local, y compris le texte des images. Filtrez par type ou application, gardez des favoris et envoyez vers les notes rapides. Activez le Collage dans l’ordre pour collecter textes, images et fichiers dans l’ordre de copie et les coller un par un via des raccourcis personnalisables ou la barre des menus.",
        points: ["Historique dans l’île", "Filtre par type", "File de collage dans l’ordre"],
      },
      aiMonitor: {
        name: 'Suivi IA',
        caption:
          'Rassemble les tâches et l’état des CLI IA, apps de bureau et IDE. Les données chiffrées fiables alimentent les tendances de tokens et la carte des contributions ; choisissez une date pour voir les tokens d’entrée, de sortie et totaux par fournisseur et modèle. Consultez l’historique dans les réglages, exportez-le entièrement en .xlsx ou effacez-le. Affiche les quotas réels, leur réinitialisation et les alertes de quota faible, dont les fenêtres 5h/7d et les budgets Grok Build en dollars lorsqu’ils sont disponibles. Ne lit pas le texte des invites ni des réponses. Les présentations compactes affichent aussi les quotas restants sous forme d’anneaux. Choisissez les régions des comptes indépendamment ; les relevés quotidiens et les couleurs du quota restant concordent dans toutes les présentations. Les quotas Gemini et Claude/GPT d’Antigravity ont un suivi, un affichage et des alertes indépendants. Les quotas de conversation de Gemini App utilisent un Cookie web du compte Google choisi ; Gemini CLI reste distinct. L’historique des jetons inclut l’utilisation enregistrée dans les bases de données locales des conversations d’Antigravity. Grok Build importe au départ jusqu’à 168 jours d’utilisation, puis lit les ajouts avec un chevauchement de 24 heures. Les quotas mensuels tiers Google AI Ultra sont suivis indépendamment par agent sous OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini et fx · Gemini ; Amp · Gemini est indiqué comme non pris en charge localement.',
        points: ['Tâches de plusieurs outils IA', 'Historique par modèle et export .xlsx', 'Quotas et dates de réinitialisation'],
      },
      keyboardSound: {
        name: 'Sons de clavier',
        caption:
          'Joue 20 sonorités de clavier mécanique intégrées à chaque frappe globale, avec volume réglable et variation naturelle de hauteur, plus un son de relâchement pour les sonorités qui le prévoient. Avec les statistiques de saisie locales activées, vous consultez dans l’île le résumé du jour, les tendances, l’historique, la chronologie par app et une carte thermique par touche incluant F1-F12. Les totaux vocaux, la durée de dictée, la vitesse et le temps économisé figurent aussi sur le tableau de bord du clavier. Les nouvelles configurations activent les sons et les statistiques, avec des interrupteurs séparés.',
        points: [
          '20 sonorités intégrées',
          'Son de relâchement et variation de hauteur',
          'Statistiques activables séparément',
        ],
      },
      download: {
        name: 'Téléchargeur',
        caption:
          "Collez un lien ou laissez zisla repérer les liens du presse-papiers une fois l’option activée. Choisissez un format vidéo ou audio disponible et utilisez les Cookies d’un navigateur installé lorsqu’un téléchargement Douyin les nécessite. Enregistrez dans le dossier par défaut ou celui de votre choix, avec l’icône de la source, la progression en pourcentage et une animation d’ondulation à la fin. Choisissez le dossier de téléchargement dans Réglages → Emplacement de sauvegarde, indépendamment des captures et enregistrements. Les liens Bilibili téléchargent la partie choisie. Gérez les composants dans Réglages → Composants requis, avec la possibilité de mettre à jour chaque jour ceux déjà installés. Le composant officiel yt-dlp inclut l’imitation du navigateur. Zisla la vérifie hors ligne avant l’installation ou le remplacement ; aucune installation séparée de curl-impersonate n’est nécessaire. Un proxy facultatif prend en charge les téléchargements multimédias, les requêtes CLI IA et les outils gérés.",
        points: [
          'Choisir les formats vidéo ou audio disponibles',
          'Cookies de navigateur pour Douyin',
          'Icône de source et progression',
        ],
      },
      agenda: {
        name: 'Agenda et météo',
        caption:
          'Affiche la météo de votre position et de six lieux choisis au maximum. Consultez, ajoutez ou supprimez des événements et rappels, puis marquez les rappels comme terminés. Les événements avec un lien de réunion affichent un compte à rebours 10 minutes avant le début et permettent de rejoindre en un clic. Créez une note de réunion ou associez et dissociez des notes contextuelles existantes. L’heure de mise à jour de la météo apparaît dans l’en-tête, à gauche du bouton d’actualisation. Si la météo est incomplète, d’autres sources complètent le résultat le plus détaillé ; les données disponibles restent affichées si le reste ne peut pas être obtenu.',
        points: ['Météo et calendrier', 'Compte à rebours de 10 minutes', 'Rejoindre et associer des notes'],
      },
      mail: {
        name: 'Mail',
        caption:
          'Lit les comptes activés dans Mail. Consultez la boîte de réception, marquez un message ou tous les messages affichés dans la liste comme lus, répondez, rédigez et déplacez des messages dans la Corbeille depuis l’île. Choisissez des pièces jointes pendant la rédaction ; les autorisations manquantes sont clairement indiquées. La boîte de réception s’actualise en arrière-plan toutes les 5 minutes. La liste des messages défile uniquement à la verticale ; les expéditeurs, objets et aperçus trop longs sont tronqués en fin de ligne. La barre de défilement reste visible tant que la liste peut défiler, sans modifier la largeur des lignes. Si le message sélectionné figure encore dans la liste, il s’affiche de nouveau à la réouverture de l’île.',
        points: ['Comptes de Mail', 'Répondre et rédiger dans l’île', 'Autorisations expliquées'],
      },
      quickNotes: {
        name: 'Notes rapides',
        caption:
          'Adossé à l’app Notes du système : consultez, modifiez, créez et supprimez des notes avec un aperçu Markdown en direct, et rejoignez d’un geste les neuf premières notes avec Command+1 à 9. Les brouillons sont réécrits dans Notes automatiquement. Prévisualisez les pièces jointes manuscrites et modifiez le texte qui les précède ou les suit en conservant les originaux. Naviguez entre les notes avec Command et les flèches. Le texte collé reprend la typographie native du corps de texte.',
        points: [
          'Les données restent dans Notes',
          'Éditeur Markdown',
          'Brouillons réenregistrés seuls',
        ],
      },
      volumeMixer: {
        name: 'Mixeur de volume par application',
        caption: 'Réglez séparément le volume et la sourdine des apps qui diffusent du son. Nécessite macOS 14.4 ou ultérieur et l’autorisation d’enregistrement audio du système. Les réglages de volume sont mémorisés par application ; les sources audio périmées disparaissent à l’arrêt de la lecture. Réglez côte à côte le volume de sortie et la luminosité dans le mixeur de l’îlot, ou coupez le micro par défaut. Les alertes d’utilisation de la caméra et du micro apparaissent dans l’îlot replié. Lorsqu’une autre app utilise le micro alors qu’il est coupé, l’îlot affiche brièvement son état de sourdine. Chaque app affiche son icône, son nom, son curseur de volume et son bouton de sourdine sur une ligne. Pour chaque écran externe, le volume est à gauche et la luminosité à droite sur la même ligne.',
        points: ['Volume par app', 'Sourdine séparée', 'macOS 14.4+'],
      },
      toolbox: {
        name: 'Utilitaires',
        caption:
          'Minuteur de concentration, maintien de l’écran éveillé, nettoyage de l’écran ou du clavier avec blocage des touches F1-F12, téléprompteur, miroir et Corbeille sur une même page. Mettez le Pomodoro en pause, reprenez-le, réinitialisez-le et suivez sa progression dans les vues compactes horizontale et verticale. Lancez le nettoyage des fichiers inutiles depuis les utilitaires avec vos réglages de nettoyage système, puis suivez la progression et le résultat dans l’îlot. Le nom du minuteur ne vaut que pour la session en cours et revient au nom par défaut à la fin ou après annulation. Sur l’île repliée, le soleil indique que l’écran reste allumé et l’ordinateur portable que la mise en veille pour inactivité est bloquée. Lancez plusieurs comptes à rebours nommés en parallèle de Pomodoro. Mettez chacun en pause, reprenez-le ou annulez-le. L’encoche affiche le prochain à se terminer et l’îlot flottant jusqu’à deux lignes. Activer le maintien de l’écran éveillé désactive le réglage de veille du système. Désactiver la fonction réactive ce réglage si le minuteur de maintien de l’écran éveillé est à l’arrêt. Ce réglage reste actif après la fermeture de zisla ; rouvrez zisla et désactivez directement la fonction pour rétablir la veille normale. « Mac et écran éveillés (minuteur) » fait partie de la Boîte à outils, sans interrupteur distinct. Il garde l’écran allumé et empêche la mise en veille du Mac en cas d’inactivité ou lorsque le capot est fermé, pendant la durée choisie (30 minutes par défaut). Accordez l’autorisation d’administrateur si elle est demandée. Vous pouvez consulter le temps restant ou écourter le minuteur. Dans la boîte à outils en style skeuomorphique, les icônes Nettoyage de l’écran, Nettoyage du clavier, Nettoyage des fichiers inutiles et Corbeille restent d’un blanc pur au repos. L’intérieur des icônes Écran, Clavier et Corbeille reste transparent jusqu’au survol, à l’activation ou au démarrage d’une animation.',
        points: [
          'Minuteur de concentration',
          'Bloque F1-F12 pendant le nettoyage',
          'Téléprompteur et miroir · fermeture avec × en haut à droite · redimensionnement centré et fondu vers le contenu de l’îlot à la fermeture',
        ],
      },
      system: {
        name: 'État du système',
        caption:
          "Surveille CPU, GPU, mémoire, disque, réseau, ventilateurs et température NVMe SMART disponible. Consultez l’historique à la minute sur une période choisie, exportez-le en .xlsx ou effacez-le dans les réglages. Vérifiez santé, cycles, température et capacité de la batterie, charge des appareils proches et IPv4/IPv6 publiques. Choisissez des modes d’alimentation automatiques sur secteur ou batterie, avec économie d’énergie à 20 % ou moins en option. Chargez immédiatement à 100 % lorsque macOS le permet. Vérifiez caches, journaux, préférences résiduelles et espaces IA orphelins avant de les mettre à la Corbeille ; le nettoyage peut aussi être planifié tous les 7, 15 ou 30 jours. Le nettoyage planifié est désactivé par défaut ; choisissez les éléments fiables seuls ou tous les éléments traitables, y compris ceux à vérifier. Exécutez le nettoyage en arrière-plan et consultez sa progression et ses résultats dans l’île. Repérez les applications installées en double et les fichiers laissés par leurs mises à jour. Les icônes de suivi peuvent être séparées, fusionnées sur deux lignes ou réunies en une icône d’état. Les graphiques chargent la plage de dates choisie ; les exports conservent l’historique complet. Configurez le changement automatique du mode d’alimentation dans Réglages → État du système et nettoyage → Mode d’alimentation.",
        points: [
          'Surveillance au niveau de la puce',
          'Graphiques d’historique et export .xlsx',
          'Vérifier avant de mettre à la Corbeille',
        ],
      },
    },
  },
  extensions: {
    eyebrow: 'DANS L’ÎLE ET AUTOUR',
    title: 'Loin de l’île, <span>toujours un outil de bureau.</span>',
    lede: 'Captures, outils d’image et d’audio, dictée, médias, téléchargements du navigateur et gestion de l’IA apparaissent là où ils sont faciles à atteindre.',
    ariaLabel: 'Fonctions de bureau indépendantes',
    summaryMono: 'AU-DELÀ DE L’ÎLE',
    summaryLede: 'Les fonctions les plus utilisées, chacune à sa place naturelle.',
    summaryNote:
      'Aperçus de fenêtres, captures et actions rapides restent à portée de main ; les apps recommandées permettent de découvrir d’autres outils de bureau.',
    features: {
      floatingIsland: {
        title: 'Une île flottante adaptée à votre disposition',
        description: 'Utilisez la position de la caméra ou choisissez un emplacement sur un bord de l’écran. La position personnalisée est conservée entre les modes. Les présentations compactes horizontales et verticales adaptent leur longueur aux icônes, tâches IA, téléchargements et médias, avec une option pour afficher plus d’informations. Réorganisez les modules par glisser-déposer dans Réglages → Disposition de Dynamic Island, ou rétablissez l’ordre par défaut. La même page permet de définir la priorité des informations d’état compactes. Lorsque plusieurs écrans sont connectés, Réglages → Général → Modes des écrans permet de choisir pour chaque écran le mode Dynamic Island (position de la caméra ou personnalisée), le mode encoche ou le masquage. Avec un seul écran, ce réglage est masqué et l’apparence globale s’applique ; la reconnexion rétablit la configuration de chaque écran. Le déploiement, les actions rapides, l’enregistrement et les messages temporaires remplacent uniquement l’îlot de leur écran. Vous pouvez choisir les écrans qui affichent les notifications d’activité. Pour chaque écran affichant l’îlot, choisissez séparément le matériau replié : noir, verre dépoli ou Liquid Glass. Les écrans sans choix individuel utilisent le matériau global. Lorsque l’îlot est déployé, appuyez sur Commande+Flèche gauche ou Commande+Flèche droite pour parcourir les modules visibles en boucle. « Îlots flottants en mode replié » est désactivé par défaut. À l’encoche ou à la position de la caméra, les messages temporaires, les quotas et la progression des téléchargements apparaissent dans des capsules latérales. Chaque côté accueille au plus une capsule. La mise en sourdine du microphone est un message temporaire qui suit la priorité des rappels temporaires et disparaît automatiquement à la fin de la durée de retour visuel existante. Aucun symbole permanent ne signale un appareil en sourdine. Toutes les capsules ont la même hauteur que celle de mise en sourdine. Les tâches IA de longue durée et les médias restent dans l’îlot principal. Dans les deux modes, l’anneau de quota affiche au centre l’icône du fournisseur. Le mode compact affiche uniquement l’anneau et l’icône ; le mode détaillé ajoute les valeurs. La largeur de la capsule détaillée s’adapte à son contenu. L’animal se décale vers l’extérieur de son côté. Dans l’animation façon iPhone, la capsule s’écarte de l’îlot principal. Le lien s’étire, reste épais du côté de l’îlot principal et s’affine vers la capsule, avec une forme symétrique à gauche et à droite, puis se rétrécit jusqu’à se rompre. Au repos, la capsule est entièrement détachée. Lorsqu’elle disparaît, le mouvement s’inverse et la capsule rejoint l’îlot principal. Les capsules restent visibles dans les captures d’écran. Tous les îlots flottants et liens temporaires reprennent le matériau replié choisi — noir, verre dépoli ou Liquid Glass — y compris le choix propre à chaque écran. Dans Réglages → Général → Style Dynamic Island, « Apparence de Dynamic Island » propose « Skeuomorphique » ou « Plat » (par défaut) ; le mode skeuomorphique offre un minuteur mécanique à tambour métallique gradué et repère fixe, réglable par glissement ou défilement, tout en conservant la silhouette épurée des boutons avec un léger relief vitré, des touches lumineuses au survol ou à l’activation et un effet d’enfoncement à l’appui ; les reflets restent discrets. Le tambour ne permet pas de modifier la durée lorsque le minuteur est en marche ou en pause. « Nettoyer l\'écran » étend le noir depuis le clic jusqu’au plein écran (instantanément avec Réduire les animations) ; « Maintenir l\'écran actif » en mode skeuomorphique conserve le soleil et le texte à gauche ainsi qu’un flux lumineux doré diffus à droite, animé doucement uniquement à l’état actif et immobile avec Réduire les animations. L’îlot déployé et les surfaces vitrées partagées (comme la palette de commandes et les actions rapides) suivent Réglages → Général → Apparence en modes Liquid Glass et Verre dépoli : le mode Clair se fond vers un bas translucide blanc cassé plus lumineux, tandis que le mode Sombre se fond vers un gris fumé (avec des dégradés opaques correspondants lorsque Réduire la transparence est activé). Dans Réglages → Général → Style de Dynamic Island, « Décors de saisons, fêtes et villes » (désactivé par défaut) ajoute des accents discrets dans les coins qui suivent automatiquement la saison en cours, les fêtes et la langue de l’app (ainsi que des effets météo en direct dans le champ de recherche et l’en-tête des Réglages si la météo est activée), et reste immobile avec Réduire les animations. « Miroir des notifications système » (désactivé par défaut, dans Réglages → Fonctionnalités → Infos et notifications) affiche les bannières macOS des autres apps dans la Dynamic Island via un accès Accessibilité piloté par événements, sans interrogation périodique. Cliquez sur l’avis pour ouvrir l’app source ou sur × pour le fermer ; les alertes de Zisla sont exclues.',
        detail: 'Position personnalisée · Icônes persistantes · Informations adaptatives · Une nouvelle connexion remplace l’ancien avis',
      },
      dailyBriefing: {
        title: 'Le bilan de votre journée',
        description: "Choisissez parmi huit modèles, sélectionnez les données d’utilisation, de saisie, du système et d’activité zisla, puis prévisualisez le résultat. Exportez un PNG manuellement ou à une heure quotidienne choisie. L’historique Temps d’écran est utilisé quand il est activé et disponible. Choisissez un dossier d’export indépendant dans Réglages → Emplacement de sauvegarde. Vous pouvez aussi inclure les quotas réels des comptes et l’heure de leur relevé. L’export automatique est programmé à l’heure choisie et réutilise les mesures système existantes.",
        detail: '8 modèles · Contenu au choix · Aperçu et export PNG programmé',
      },
      userCare: {
        title: 'Des rappels pendant le travail',
        description: 'Réglez l’intervalle des rappels de pause, d’hydratation, de mouvement et de repos des yeux. Les messages varient selon le sujet et l’heure de la journée ; les pauses naturelles, le verrouillage et la veille réinitialisent le compteur. La fin d’une séance et les actions sur les notes peuvent aussi afficher un bref retour. Activez ou désactivez ces rappels dans les réglages.',
        detail: 'Intervalle réglable · Messages selon l’heure · Emojis et kaomojis aléatoires',
      },
      contextNotes: {
        title: 'Des notes liées à un lieu',
        description: 'Enregistrez une note modifiable pour une page web, une fenêtre ou le bureau et retrouvez-la en y revenant. Joignez une capture de fenêtre, gérez les notes dans l’étagère et programmez des rappels répétés d’une heure à trois jours, ou désactivez-les.',
        detail: 'Notes contextuelles · Captures de fenêtres · Rappels récurrents',
      },
      recording: {
        title: 'Enregistrer et monter dans le studio',
        description: "Enregistrez écran, fenêtre ou zone, montez les pistes et sous-titres avec effets portrait/voix, puis exportez. HDR compatible et import depuis l’étagère. Vous pouvez inclure la Dynamic Island en enregistrant tout ou partie de l’écran. Cette option est désactivée par défaut et ne concerne pas l’enregistrement d’une seule fenêtre. La barre d’enregistrement ouvre un télésouffleur toujours au premier plan, exclu de la vidéo par défaut.",
        detail: 'Effets de portrait et de voix · Traînées colorées du curseur · Lecture et export multipistes',
      },
      permissions: {
        title: 'Les autorisations au même endroit',
        description: "Consultez les états dans Réglages → Autorisations, lancez les demandes prises en charge ou ouvrez la page système correspondante. L’état des autorisations se met à jour après l’octroi de l’accès. Une aide au glisser-déposer facilite l’ajout de l’application quand il est nécessaire. L’anneau dans Réglages → Autorisations indique le nombre d’autorisations accordées sur le total.",
        detail: "État des autorisations · Demandes et liens",
      },
      imageTools: {
        title: 'Outils d’image',
        description: 'Neuf outils locaux dans les réglages : compression ; conversion PNG, JPEG, WebP, AVIF et JPEG XL ; redimensionnement et recadrage ; comparaison du format le plus léger ; rotation et miroir ; filigranes ; mosaïque et flou ; reconnaissance de texte et de tableaux ; détourage. Exportez par lots ou en ZIP, avec un dossier dédié dans Réglages → Emplacement de sauvegarde. Placez un filigrane texte ou image une seule fois ou en répétition sur toute la page, avec réglage de la couleur (texte uniquement), de la position (placement unique), de la taille, de l’opacité, de la rotation et de l’espacement (répétition).',
        detail: '9 outils locaux · Cinq formats · Export par lots et ZIP · Animations propres à chaque opération',
      },
      audioTools: {
        title: 'Outils audio',
        description: 'Vingt-sept opérations locales dans les réglages : conversion, compression, découpe, segmentation, assemblage et mixage, extraction audio d’une vidéo, normalisation LUFS, fondus, vitesse et hauteur, réduction du bruit et suppression des silences, égaliseur, dynamique, canaux et tags. FFmpeg et ffprobe sont nécessaires ; choisissez un fichier ou un dossier pour l’export.',
        detail: '27 opérations locales · Montage et mixage · FFmpeg et ffprobe · Animations propres à chaque opération',
      },
      pdf: {
        title: 'Outils PDF',
        description: "Accessible dans les réglages. 13 opérations entièrement locales : fusionner, diviser, faire pivoter, recadrer, convertir des images et fichiers Office, convertir en images, exporter le texte, ajouter un filigrane texte ou image, numéroter les pages, chiffrer, supprimer un mot de passe et modifier les métadonnées. Une seule page d’ajout de filigrane réunit texte et image. Choisissez une position unique ou une répétition sur toute la page et réglez la couleur (texte uniquement), la position (placement unique), la taille, l’opacité, la rotation et l’espacement (répétition). Le texte du document reste sélectionnable. L’export avec filigrane conserve la page cible, la position et le zoom des liens internes du PDF.",
        detail: '13 outils locaux · Fusion dans votre ordre · Rien ne quitte votre Mac · Animations propres à chaque opération',
      },

      windowPreviews: {
        title: 'Voir une fenêtre, cliquer pour y passer',
        description:
          'Prévisualisez les fenêtres depuis le Dock ou avec Command-Tab, puis cliquez sur une carte pour activer la fenêtre. Elles restent classées de la plus ancienne (à gauche) à la plus récente (à droite), et survoler une carte du Dock affiche brièvement la fenêtre en surimpression avant le clic. Les nouvelles configurations activent cette fonction ; gérez-la et ses autorisations dans les réglages. Les fenêtres fermées ou en double sont filtrées ; les aperçus du Dock restent masqués quand un menu contextuel est ouvert.',
        detail: 'Dock et Command-Tab · Changer de fenêtre en un clic · Réglable',
      },
      capture: {
        title: 'Captures, captures défilantes et épinglage',
        description: 'Avec « Sélection intelligente de zone », « Rectangle » et « Surligneur » suivent le texte et les liens au fil des lignes. Le rayon des coins du rectangle est réglable. ' +
          'Capturez, épinglez ou assemblez des captures défilantes avec des raccourcis personnalisables. Surlignez, extrayez des zones d’image, arrondissez les coins et conservez les annotations à l’export. Reconnaissez et copiez du texte, traduisez-le puis copiez le résultat, ou exportez les tableaux reconnus en .xlsx. Rangez les captures dans l’étagère. Les réglages vérifient les conflits avec la dictée et les actions rapides. La boîte de dialogue s’ouvre dans le dossier de captures défini dans Réglages → Emplacement de sauvegarde. Les captures épinglées restent en place lors d’une nouvelle capture. Utilisez le défilement automatique lent pour les captures longues et capturez en HDR sur les appareils compatibles. L’accrochage aux fenêtres inclut la fenêtre des réglages de zisla. Les images épinglées suivent la taille de leur cadre lors du zoom par la barre d’outils, le trackpad ou le déplacement d’un coin. L’option « Garder les captures mises de côté modifiables » est activée par défaut. Choisissez « Poursuivre l’édition » sur la carte de la capture dans l’étagère. « Appliquer les modifications » met à jour le même élément et laisse l’éditeur ouvert. Après avoir épinglé une image, lancez une nouvelle capture et survolez l’image épinglée pour ajuster la sélection à sa fenêtre. Le masquage intelligent recherche localement les données sensibles sélectionnées et les couvre par flou ou mosaïque. Réglez l’intensité ; le flou démarre au niveau moyen. La mosaïque remplace la zone couverte par des blocs synthétiques opaques sans échantillonner les pixels d’origine.',
        detail: 'Surlignage et extraction · Reconnaissance, traduction et copie · Coins arrondis et .xlsx',
      },
      voice: {
        title: 'Dictée et mise en forme',
        description:
'Basculez avec une touche ou maintenez-la pour parler, avec la reconnaissance vocale du système, des vocabulaires spécialisés et des mots-clés personnalisés. Utilisez au besoin Ollama, LM Studio ou un modèle distant pour corriger la transcription en préservant le sens et mettre en forme les éléments explicitement énumérés. Réglages → Moniteur système et nettoyage peut supprimer les fichiers audio de plus de 7, 15 ou 30 jours en conservant les transcriptions ; le nettoyage automatique est désactivé par défaut. L’extension officielle facultative « LipSense » (dev.zisla.lip-reading, désactivée par défaut) permet de télécharger séparément des modèles locaux de lecture labiale en anglais et en mandarin, puis libère le modèle inactif. Configurez le raccourci et le mode d’enregistrement dans Réglages → Entrée vocale. Activez LipSense une seule fois dans Réglages → Extensions. La page Entrée vocale affiche l’état de la combinaison et l’accès au modèle. La reconnaissance vocale système gère le chinois et l’anglais. LipSense propose un modèle de lecture labiale pour chacune de ces langues. Le modèle chinois fait environ 1,1 Go et sa licence autorise uniquement la recherche non commerciale. Pour télécharger le modèle de lecture labiale et le vocabulaire, zisla essaie d’abord ModelScope si la région du Mac est la Chine continentale, et Hugging Face ailleurs. En cas d’échec, zisla essaie l’autre source. Téléchargez le modèle dans Réglages → Entrée vocale. Le téléchargement continue après la fermeture des réglages. Suivez sa progression sur une carte dédiée dans l’onglet Accueil de la Dynamic Island. Dans Réglages → Entrée vocale, choisissez une langue de reconnaissance ou suivez celle du système. Téléchargez chaque modèle de lecture labiale séparément. Une fois le modèle correspondant installé et l’accès à la caméra accordé, LipSense combine audio et lecture labiale dans la saisie vocale globale, Glider et Luma / Orbit. Il ajoute dans Saisie vocale le mode par défaut et des raccourcis optionnels (combiné, voix seule, lecture labiale seule). Les poids du modèle mandarin sont réservés à la recherche non commerciale.',
        detail: 'Deux modes d’enregistrement · Vocabulaires et mots-clés · Modèle facultatif',
      },
      media: {
        title: 'Médias et sons d’ambiance du système',
        description:
          'Pilotez la lecture en cours depuis le haut de l’île, ou choisissez un son d’ambiance macOS. La lecture peut s’arrêter d’elle-même au verrouillage, au lancement de l’économiseur d’écran ou à la veille de l’écran. Choisissez une forme d’onde ou une lueur autour de la pochette ; la progression est aussi visible dans les présentations compactes et flottantes. Retrouvez tous les artistes du morceau et suivez les paroles au rythme de la musique. En mode replié, le mode détaillé revient automatiquement au mode compact en l’absence de paroles synchronisées ou lors de la lecture d’une vidéo. Lorsque les métadonnées MediaRemote globales manquent ou pointent vers une autre app, zisla interroge l’app audio active via son identifiant de paquet pour afficher le titre du contenu avant de se rabattre sur le nom de l’app.',
        detail: 'Contrôle de lecture · Paroles synchronisées · Arrêt automatique',
      },
      browserDownloads: {
        title: 'Progression des téléchargements',
        description:
          'Détecte les téléchargements de Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera et Arc, et affiche leur source et leur progression en haut de l’écran. La progression indique le vrai nom du fichier cible lorsque le navigateur le fournit. La seule présence d’un fichier .crdownload dans le dossier temporaire du système ne déclenche pas de carte de téléchargement. Les fichiers .part des outils en ligne de commande ne créent pas de carte de téléchargement du navigateur. Si le fichier temporaire disparaît, sa carte est masquée après environ 0,5 seconde. Une réussite confirmée plus tard propose toujours Ouvrir le dossier.',
        detail: '8 navigateurs · Source identifiée · Avis de fin',
      },
      copyAssistant: {
        title: 'Actions rapides et étapes suivantes',
        description:
          "Une fois activé, le texte, les liens, les fichiers ou les images copiés s’affichent dans une barre distincte en haut de l’écran. Il reconnaît les liens, les noms d’apps installées localement et les noms d’émojis, et peut convertir les montants copiés aux taux de change en temps réel ; chaque étape suivante n’est exécutée qu’après votre confirmation. Ouvrez le dossier d’un fichier via les actions rapides après un téléchargement ou un transfert AirDrop. Les dossiers Chrome par défaut ou choisis sont pris en charge, avec une activation indépendante de la progression des téléchargements. Les adresses IP disposent d’actions distinctes pour la recherche et l’ouverture du lien. Les conversions reconnaissent les unités monétaires mineures et le catalogue utilise Emoji 18.0. Les textes et images enregistrés utilisent le dossier indépendant des actions rapides dans Réglages → Emplacement de sauvegarde. Si une app ne s’ouvre pas, les actions rapides peuvent vérifier son intégrité, sa signature et la politique de sécurité de macOS, puis retirer les attributs de quarantaine et l’ouvrir après validation. Réordonnez les actions de chaque type reconnu dans Réglages → Actions rapides. Les montants prennent en charge les symboles régionaux et les codes de devise préfixés. La détection des commandes prend en charge les here-documents. Choisissez Recherche Yuanbao ou un autre moteur dans Réglages → Actions rapides → Moteur de recherche. Elles peuvent aussi comparer les mots-clés copiés avec Notes rapides et l’historique du presse-papiers (hors correspondances exactes) selon la Priorité de correspondance (Notes rapides d’abord ou Presse-papiers d’abord) dans Réglages → Actions rapides, puis copier l’entrée trouvée pour que vous la colliez. L’option « Avertir si macOS ne peut pas ouvrir une app » est activée par défaut et nécessite l’autorisation Accessibilité. Une action explicite lance les commandes shell copiées dans Terminal ou iTerm, ou discrètement en arrière-plan.",
        detail: 'Reconnaissance locale · Correspondance Notes et presse-papiers · Command+N par défaut',
      },
      aiManagement: {
        title: 'Gestion des CLI IA et des Skills',
        description:
          "Détectez, installez, mettez à jour et supprimez les CLI IA courantes depuis les réglages, et consultez et gérez les Skills locaux, pour passer moins souvent d’un terminal ou d’un outil à l’autre. Activez les mises à jour automatiques des CLI installés compatibles avec la vérification de version et synchronisez les Skills par lien symbolique ou copie.",
        detail: 'Détection et installation · Mise à jour et suppression · Skills locaux',
      },
      pet: {
        title: 'Mascotte de l’île',
        description:
          'Les compagnons restent visibles dans une grille de 6 colonnes, avec les compagnons importés en premier et un défilement vertical dans une zone de 300 points de haut. Importez-les depuis le haut de cette zone et supprimez les compagnons importés depuis leur carte. Les cartes sélectionnées utilisent le même effet Liquid Glass neutre que les réglages d’apparence. La barre de défilement interne reste visible, avec les mêmes effets de fondu et de mise à l’échelle aux bords que la page des réglages. En rotation aléatoire, Intervalle de rotation se trouve juste sous Mode du compagnon, puis vient le choix du côté. En rotation aléatoire, Tout sélectionner devient Tout désélectionner lorsque tous les compagnons sont sélectionnés. Vider la sélection masque le compagnon jusqu’à une nouvelle sélection. ' +
          'Choisissez dans le catalogue enrichi d’animaux et de personnages, ou importez une image, une animation ou une vidéo compatible et nommez votre compagnon. Prévisualisez les compagnons et gardez-en un, ou laissez zisla en tirer un au sort parmi ceux de votre choix à minuit, heure locale, ou à intervalles personnalisés. Placez-le d’un côté de l’île et supprimez les compagnons importés dans les réglages. Animations de 30 secondes maximum, fichiers de 100 MB maximum. Quand vous déployez l’îlot sur un écran, les compagnons des autres écrans restent en place. Consultez l’aperçu de la première image avant d’importer un compagnon.',
        detail: 'Aperçu et rotation aléatoire · Import d’images et vidéos · Suppression des compagnons personnalisés',
      },
      lockScreen: {
        title: 'Informations sur l’écran verrouillé',
        description:
          "Affichez au besoin la date, l’état et la lecture en cours sur l’écran verrouillé de macOS.",
        detail: "Activation au choix · Ne prend jamais le focus",
      },
      agentChat: {
        title: "Luma · Chat d'agent",
        description: "Extension officielle désactivée par défaut. Activez-la dans Réglages → Extensions, puis ouvrez-la depuis la page Luma de Dynamic Island ou la Palette de commandes. Les outils s’exécutent automatiquement avec une chronologie dépliable affichant entrées et résultats ; pour les tâches qui nécessitent une action sur le bureau, `operate_mac` appelle automatiquement Glider s’il est activé et configuré, selon le mode d’autorisation de la discussion et réglez par discussion l’effort de réflexion (ou désactivé), la taille de contexte et les 3 niveaux d’autorisation (Toujours demander / Approuver automatiquement / Accès complet). Un clic droit permet de renommer, grouper par chemin de dossier Finder ou archiver, puis restaurer ou supprimer dans « Discussions archivées ». Propulsé intégralement en Swift HTTP maison, avec modèles locaux, 4 protocoles distants (Compatible OpenAI, OpenAI Responses, Compatible Anthropic, Compatible Gemini), un éditeur de type Magpie (détection du protocole, modèle de test, vérification par modèle, liste multi-modèles, icône personnalisée/récupérée, affichage/masquage de la clé API, fenêtres de contexte détectées) et les passerelles locales CC Switch (15721) ou magpie (3425) sans copier les identifiants. Les automatisations (tâches planifiées) sont accessibles depuis la barre latérale de Luma : planification unique, à intervalle (toutes les N minutes), quotidienne ou hebdomadaire, avec modèle, mode d’autorisation, activation/désactivation par tâche, « Exécuter maintenant » et historique de fil dédié (enregistré dans `Luma/sessions.sqlite`). Sélectionnez du texte d’un message pour le commenter ou y répondre, créez une branche depuis un tour et collez ou joignez des images et des fichiers. Le raccourci de nouvelle discussion (⌃⇧N par défaut) déploie la Dynamic Island et ouvre une nouvelle discussion dans Luma. Choisissez le modèle sous le champ de saisie. Utilisez le + à gauche pour les pièces jointes, Capture d’application et Sélectionner une capture (sélecteur aimanté façon Glider), et le micro à côté du bouton d’envoi pour dicter (⌘D). Raccourcis Capture d’application par défaut : triple appui sur U pour Luma et triple appui sur R pour Orbit. Réenregistrez-les dans les réglages de Luma ou Orbit (une touche simple seule s’active par triple appui, une touche modificatrice seule par double appui et une combinaison de touches à l’appui ; les raccourcis à touche seule nécessitent Surveillance de l’entrée, et les touches pressées restent saisies dans l’app au premier plan). Les captures nécessitent Enregistrement de l’écran, et le texte d’accessibilité (AX) nécessite Accessibilité. Le champ passe de 1 à 5 lignes, puis le texte défile à l’intérieur. Inclut une trajectoire en direct de réflexion et d’exécution inspirée de nanobot (raisonnement en streaming, rail chronologique vertical, durée par étape et cartes dépliables pour les pensées et les entrées/sorties d’outils dans SQLite).",
        detail: "Les discussions et les archives sont enregistrées sur ce Mac.",
      },
      orbit: {
        title: "Orbit · Assistants de bureau (nom provisoire)",
        description: "Extension officielle désactivée par défaut. Activez-la dans Réglages → Extensions puis ouvrez Orbit dans la Dynamic Island pour créer des bots (préréglages officiels official.json hors ligne ou tiers third-party.json). Chaque bot conserve une conversation longue durée, une « Mémoire à long terme » persistante (modifiable et mise à jour via `update_memory`) et un avatar intégré ou image/GIF personnalisé (animé en activité, avec groupes latéraux (sans archivage ; page de réglages Orbit dédiée au raccourci Capture d’application, création/gestion/délégation de bots, compétences partagées, dupliquer/masquer, @ et ⌘K), respecte Réduire les animations), avec voix, brouillons de réunion, pièces jointes, Capture d’application / Sélectionner une capture (sélecteur aimanté façon Glider ; par défaut : triple appui sur U pour Luma et R pour Orbit ; configurable dans les réglages de Luma ou Orbit où une touche simple seule s’active par triple appui et une touche modificatrice seule par double appui avec Surveillance de l’entrée tandis que les touches restent saisies dans l’app au premier plan, et une combinaison à l’appui ; les autorisations Enregistrement de l’écran et Accessibilité s’appliquent) et tâches planifiées. Stocké en local dans la base SQLite Orbit/bots.sqlite, séparément de Luma. Chaque bot gère l’effort de réflexion, la fenêtre de contexte et 3 modes d’autorisation, et appelle automatiquement `operate_mac` via Glider s’il est activé et configuré ou via Computer Use intégré sinon. La mémoire repose désormais sur 3 niveaux (mémoire du Bot, mémoire partagée et journal quotidien) avec `manage_memory`, mémoire automatique, déduplication, rétention de 30 jours, citations avec oubli en un clic et mode privé.",
        detail: "Gérer les bots, leur mémoire longue durée, avatars GIF, voix et tâches planifiées dans la Dynamic Island.",
      },
      localPlugins: {
        title: "Catalogue des extensions",
        description: "Dans Réglages → Extensions, recherchez les liens officiels et tiers par nom, ID ou URL. Importez un dossier ou un fichier ZIP. Cliquez sur Essayer pour afficher le message du manifeste ou sur Supprimer pour retirer l’entrée locale. Activez sur la même page l’extension officielle Glider (nom provisoire, désactivée par défaut) pour guider ou piloter votre Mac à la voix ou au texte avec un modèle compatible image. Le modèle ne reçoit que l’image de la fenêtre cible. Les actions sensibles attendent confirmation. Par défaut, utilisez ⌃⇧A pour la voix, ⌃⇧B pour le texte et ⌃⇧C pour sélectionner une cible. Le champ de saisie est centré sous la Dynamic Island. Le champ de saisie prédit l’action suivante à partir du contexte local et de l’historique ; appuyez sur Tab pour la remplir. Sur un Mac avec puce Apple sous macOS 27 ou version ultérieure, téléchargez Qwen3-VL 2B dans Réglages → Glider. L’onglet Accueil de la Dynamic Island affiche une carte de progression par téléchargement. Glider ouvre l’app indiquée et vérifie l’image de la fenêtre cible et ses commandes d’accessibilité avant chaque étape. Suivez l’état de Glider dans Infos IA → Exécuter la tâche. Esc ferme Glider et arrête la tâche uniquement lorsque le panneau Glider a le focus clavier. Les extensions actives dotées de réglages apparaissent dans un groupe Extensions sous Autre. Dans « Approbation des actions », choisissez « Approbation intelligente » (par défaut) ou « Agir directement ». « Afficher le curseur d’action » (`showCursor`) est activé par défaut. Le curseur indique la cible. Il reste exclu des captures et disparaît à l’arrêt, avec Esc ou lors d’une saisie sécurisée. Esc n’arrête la tâche que lorsque le panneau Glider a le focus clavier. Dans les apps compatibles, Glider peut agir en arrière-plan. Il envoie les entrées à la seule cible vérifiée sans déplacer votre pointeur. Il s’arrête si la cible ne peut pas être vérifiée. Dans les réglages de Glider, cliquez sur « Importer un skill » et sélectionnez un fichier (`.md`/`.markdown`/`.txt`) ou un dossier. Vous pouvez activer, désactiver ou supprimer chaque skill séparément. L’en-tête YAML facultatif accepte des noms d’apps ou des identifiants de paquet dans `apps`. Un champ vide désigne toutes les apps. Les skills servent de conseils. Les règles de sécurité, de confidentialité et de confirmation restent en vigueur. La dictée vocale attend une courte pause pour finaliser la transcription avant l’envoi, puis continue d’écouter la commande suivante jusqu’à ce que vous arrêtiez ou fermiez Glider. Sélectionnez une cible et saisissez « click here 10 times » ou « keep clicking here ». Pendant les clics, donnez une nouvelle instruction ou utilisez « pause », « resume » ou « stop ». Si vous démarrez à la voix, Glider reste à l’écoute pendant les clics. Cliquez sur le micro pour arrêter l’écoute. Les extensions tierces pointant vers des dépôts GitHub, Gitee, GitLab, Codeberg, Bitbucket ou GitCode affichent un bouton Star à côté de leurs actions pour ouvrir le lien du dépôt. Dans les réglages de Glider, ajoutez des paquets .app sous « Applications bloquées » pour empêcher Glider de les capturer, lancer ou contrôler (correspondance par identifiant de paquet insensible à la casse).",
        detail: "Code source · Licences · Import local",
      },
      recommendedTools: {
        title: 'Apps recommandées',
        description:
          'Découvrez OpenScreen (capture et montage vidéo), DockDoor (aperçus de fenêtres et bascule d’apps), Zshell (terminal natif macOS), CC Switch (configuration et proxy pour outils de code IA) et Magpie (agrégation de comptes IA et passerelle locale), installés séparément.',
        detail: 'Découvrir des outils de bureau · Apps tierces · Installation séparée',
      },
      commandPalette: {
        title: 'Palette de commandes',
        description:
          "Recherchez au clavier les modules de l’îlot, les interrupteurs, les réglages et les outils pour ouvrir une destination ou basculer une option. La recherche fonctionne dans toutes les langues prises en charge, ainsi qu’en pinyin chinois complet ou par initiales. Activez Raccourcis Apple dans Autre pour lancer les raccourcis présents sur ce Mac, ou envoyez une demande à un profil de connexion importé d’une IA en ligne de commande et lisez la réponse dans la palette. La palette de commandes est activée par défaut. Son interrupteur se trouve dans Réglages → Fonctions → Fenêtre. Configurez son raccourci et Raccourcis Apple dans Réglages → Infos → Autre, dernière page du groupe Infos. Les choix et raccourcis enregistrés sont conservés. Elle s’ouvre par défaut avec ⇧⌘S ou un raccourci global personnalisé. La palette reprend le réglage de verre dépoli ou de Liquid Glass de l’îlot, avec un haut noir et un bas translucide.",
        detail: 'Recherche multilingue et pinyin · Raccourcis Apple et IA CLI · ⇧⌘S par défaut',
      },
    },
  },
  ai: {
    eyebrow: "ACTIVITÉ IA",
    title: "Suivez les tâches IA, <span>l’usage et les quotas.</span>",
    lede: "Consultez les tâches par application, l’usage des modèles par date et les quotas restants de vos comptes.",
    summaryMono: "TÂCHES / USAGE / QUOTAS",
    summaryLede:
      "Tâches IA, usage et quotas au même endroit.",
    toolsHeading: 'Outils IA pris en charge',
    toolsLede:
      "Détecte les tâches des CLI, applications de bureau et IDE compatibles.",
    toolsAriaLabel: 'Outils IA pris en charge',
    boundariesHeading: "Confidentialité",
    privacyPoints: [
      "L’état des tâches et l’usage restent sur votre Mac",
      "Les prompts et les réponses ne sont pas lus",
      "Les conversations ne sont pas envoyées",
    ],
    bridgeHeading: 'Reliez vos propres tâches',
    bridgeLede:
      "Utilisez zislactl pour afficher vos scripts et vos tâches de compilation dans la barre d’état.",
    zislactlTaskTitle: 'Compilation et publication',
    copyZislactlAriaLabel: 'Copier la commande zislactl',
  },
  flow: {
    eyebrow: 'RYTHME D’INTERACTION',
    title: 'Monter, <span>regarder, puis laisser filer.</span>',
    lede: 'Elle ne prend jamais le focus et se referme dès que vous avez vu.',
    ariaLabel: 'Rythme d’interaction en haut de l’écran',
    summaryMono: 'BARRE D’ÉTAT / 3 ÉTAPES',
    summaryLede: 'S’ouvre quand vous en avez besoin, se referme la lecture faite.',
    summaryNote:
      'Déclenchée par la position du pointeur. Sans rien à montrer, elle n’occupe aucun espace visuel et ne prend jamais le focus de l’app en cours.',
    steps: {
      trigger: {
        phase: 'Déclencher',
        title: 'Amener le pointeur en haut, au centre',
        desc: "Fonctionne sur les écrans à encoche et les écrans externes.",
      },
      review: {
        phase: 'Consulter',
        title: 'Voir l’état actuel d’un coup d’œil',
        desc: 'Médias, fichiers, IA, agenda et outils système sont réunis au même endroit.',
      },
      dismiss: {
        phase: 'Refermer',
        title: 'Reprendre votre travail',
        desc: 'Éloignez le pointeur et elle se referme ; s’ouvrir n’active jamais l’app et ne prend pas le focus.',
      },
    },
  },
  help: {
    "title": "Commencer avec zisla",
    "lede": "Choisissez une tâche, puis suivez son accès, ses étapes, ses autorisations et son dossier de sortie. Ces fonctions reflètent le code source actuel, y compris des développements non encore publiés. Consultez les notes de votre version installée pour connaître leur disponibilité.",
    "labels": {
      "entry": "Accès",
      "shortcuts": "Raccourcis",
      "permissions": "Autorisations",
      "output": "Résultat et stockage"
    },
    "guides": {
      "command-palette": {
        "title": "Palette de commandes",
        "summary": "Recherchez au clavier les modules de l’îlot, les interrupteurs et les outils, ou ouvrez un réglage précis.",
        "entry": "La palette de commandes est activée par défaut. Son interrupteur se trouve dans Réglages → Fonctions → Fenêtre. Configurez son raccourci et Raccourcis Apple dans Réglages → Infos → Autre, dernière page du groupe Infos. Les choix et raccourcis enregistrés sont conservés.",
        "steps": [
          "Ouvrez la palette et saisissez tout ou partie d’un nom. Sélectionnez un résultat pour ouvrir la destination ou basculer l’interrupteur. Recherchez dans une langue prise en charge ou utilisez le pinyin chinois, par exemple baochiliangping, bao chi liang ping ou les initiales bclp. Cliquez sur × pour effacer la recherche et retrouver la liste complète. Le bouton × reste visible lorsque la recherche est vide. Après l’effacement, le champ de recherche conserve le focus.",
          "La palette reprend le réglage de verre dépoli ou de Liquid Glass de l’îlot, avec un haut noir et un bas translucide. Pour inclure la palette ouverte dans une capture, utilisez le raccourci de capture de Zisla et délimitez la palette par glissement.",
          "Dans Réglages → Infos → Autre, activez Raccourcis Apple pour afficher les raccourcis déjà présents sur ce Mac. Sélectionnez un raccourci pour l’exécuter.",
          "Choisissez un profil de connexion importé pour une IA en ligne de commande, saisissez votre demande et choisissez Exécuter. L’outil doit être disponible et le suivi de l’activité et de l’utilisation de l’IA doit être activé."
        ],
        "shortcuts": "Utilisez ⇧⌘S par défaut ou enregistrez un autre raccourci global, par exemple ⌘K. Appuyez de nouveau sur ce raccourci ou sur Esc pour fermer la palette de commandes. Utilisez ↑ et ↓ pour vous déplacer et Retour pour sélectionner.",
        "permissions": "Les raccourcis Apple et l’outil d’IA configuré appliquent leurs propres autorisations et règles de connexion.",
        "output": "macOS exécute le raccourci sélectionné. Les réponses de l’outil d’IA s’affichent dans la palette."
      },
      "clipboard": {
        "title": "Réutiliser un contenu copié",
        "summary": "Retrouvez un élément ou choisissez une action après la copie.",
        "entry": "Îlot → Presse-papiers ; Réglages → Actions rapides.",
        "steps": [
          "Activez l’historique ou les actions rapides et copiez un texte ou lien d’exemple.",
          "Ouvrez le presse-papiers, filtrez ou cherchez, puis double-cliquez sur le contenu d’un élément pour le copier. Lors du chargement de nouvelles entrées, la barre de défilement se superpose à la liste sans réserver de colonne vide. Changer de page ramène la liste en haut. La suppression d’une entrée la fait disparaître en fondu ; avec « Réduire les animations », elle disparaît immédiatement.",
          "Copiez une image d’exemple avec du texte lisible, attendez la reconnaissance locale en arrière-plan, puis cherchez un mot de l’image pour retrouver l’original.",
          "Faites un clic droit sur l’image pour reconnaître ou copier son texte ; annulez si nécessaire pendant la reconnaissance. Celle en arrière-plan ne copie pas le texte automatiquement.",
          "Collez dans l’application cible ; pour une nouvelle copie, choisissez une action dans la fenêtre rapide.",
          "Choisissez le moteur dans Réglages → Actions rapides → Moteur de recherche. Si la région de macOS est la Chine continentale, le moteur par défaut est Recherche Yuanbao. Dans les autres régions, c’est Google. Les mises à jour conservent le choix enregistré.",
          "Dans Réglages → Actions rapides, activez « Correspondance Notes rapides et presse-papiers » et choisissez la Priorité de correspondance (Notes rapides d’abord ou Presse-papiers d’abord). Copier un mot-clé affiche la première entrée correspondante (hors texte identique) ; confirmer copie ce contenu dans le presse-papiers pour un collage manuel.",
          "Après avoir copié une commande shell, choisissez “Exécuter au premier plan” pour l’exécuter dans Terminal ou iTerm, ou “Exécuter en arrière-plan” pour une exécution silencieuse. La copie seule ne lance rien. L’exécution au premier plan peut demander l’autorisation Automatisation."
        ],
        "shortcuts": "Command+1…9 puis Command+0 suivent l’ordre des actions. Pour une nouvelle configuration, Command+N déclenche aussi la première action et Command+Delete ferme la fenêtre. Les choix enregistrés ou effacés sont conservés.",
        "permissions": "Historique et reconnaissance restent locaux. Les déclencheurs souris/touche modificatrice nécessitent Surveillance de l’entrée ; le geste de copie utilise Accessibilité. La traduction utilise le service choisi.",
        "output": "Historique dans les données locales. Le dossier Actions rapides se règle dans Emplacement de sauvegarde ; nouveau défaut : ~/Downloads/quick."
      },
      "clipboard-paste-queue": {
        "title": "Collage dans l’ordre",
        "summary": "Collectez dans l’ordre textes, images et fichiers, doublons compris, puis collez-les un par un. Le collage dans l’ordre est désactivé par défaut. À la fin de la collecte et après chaque collage, la Dynamic Island affiche un aperçu du prochain élément et le nombre d’éléments restants.",
        "entry": "Activez le Collage dans l’ordre dans Réglages → Fonctions → Médias et fichiers. Personnalisez ses raccourcis dans Réglages → Infos → Autre.",
        "steps": [
          "Utilisez une fois le raccourci « Démarrer ou arrêter la collecte », ou choisissez « Démarrer la collecte » depuis l’icône de zisla dans la barre des menus.",
          "Copiez les éléments dans l’ordre voulu, puis utilisez de nouveau le même raccourci ou terminez la collecte depuis la barre des menus. Le Dynamic Island confirme le début et l’arrêt de la collecte ainsi que chaque ajout à la file.",
          "Placez le focus sur une destination qui accepte le collage et choisissez « Coller l’élément suivant » dans la barre des menus ou appuyez sur son raccourci une fois par élément. Utilisez la barre des menus ou le raccourci « Vider la file » pour effacer les éléments restants."
        ],
        "shortcuts": "Les raccourcis par défaut sont ⌃⇧⌘D pour « Démarrer ou arrêter la collecte », ⌃⇧⌘P pour « Coller l’élément suivant » et ⌃⇧⌘R pour « Vider la file ». Chaque raccourci requiert Contrôle, Maj, Commande et une lettre disponible, et peut être effacé à tout moment. Tout raccourci invalide, en conflit ou indisponible est effacé automatiquement et signalé dans Dynamic Island. Commande+V reste le raccourci système de collage.",
        "permissions": "Le collage nécessite l’accès à Accessibilité sur macOS. Command+V colle dans le champ actuel, y compris les champs de mot de passe et les éditeurs personnalisés. La collecte ignore les apps sources exclues dans Actions rapides et les copies marquées comme privées ou temporaires.",
        "output": "Les Actions rapides pour le contenu copié sont mises en pause pendant la collecte et reprennent à la première copie après la fin de la collecte. La file reste en mémoire. La désactivation la vide. Si la cible ou le presse-papiers change avant l’envoi, ou si l’envoi échoue, l’élément reste disponible pour réessayer. Une copie plus récente est conservée. Une copie écrasée entre deux vérifications du presse-papiers est irrécupérable."
      },
      "capture": {
        "title": "Capturer et monter l’écran",
        "summary": "Modifiez une capture ou un enregistrement, puis exportez.",
        "entry": "Barre de menus → Capture/Enregistrement ; Réglages → Enregistrement → Studio.",
        "steps": [
          "Capturez une région ou une fenêtre ; modifiez, copiez, sauvegardez ou rangez-la. Les flèches utilisent le style « Effilé » par défaut. Le sélecteur affiche « Effilé » à gauche et « Ligne » à droite. Les résultats de reconnaissance de texte gardent un espace sous l’icône et de chaque côté, avec un retour à la ligne pour les longues lignes. La hauteur de la fenêtre est limitée ; les résultats longs défilent verticalement à l’intérieur. La copie conserve le texte intégral. L’icône du résultat a des coins arrondis. Les bords de défilement des résultats de reconnaissance et des réglages deviennent progressivement flous ; au début ou à la fin, la première ou la dernière ligne redevient nette. Les listes de courriels et de notes ainsi que les éditeurs de notes de l’îlot dynamique utilisent les mêmes bords de défilement doux. Le texte flouté s’estompe aussi progressivement dans le fond, sans séparation visible ni coupure nette. La transition est plus large dans les éditeurs de notes et couvre aussi le haut de chaque page de l’îlot dynamique ainsi que les deux volets des réglages. Les fenêtres de résultats de reconnaissance de texte s’ouvrent au centre de la zone utile de l’écran actuel. L’alignement des captures inclut aussi la fenêtre des réglages de zisla.",
          "L’option « Garder les captures mises de côté modifiables » est activée par défaut. Choisissez « Poursuivre l’édition » sur la carte de la capture dans l’étagère. « Appliquer les modifications » met à jour le même élément et laisse l’éditeur ouvert. Si cette option est activée, l’image d’origine et ses annotations restent sur ce Mac. Supprimer la capture mise de côté les supprime aussi. La copie et l’exportation utilisent le PNG final. Une fois l’option désactivée, les nouvelles captures mises de côté sont enregistrées uniquement en PNG. Les images d’origine déjà enregistrées restent disponibles. Utilisez « Pipette » pour prélever une couleur et copier son code HEX. La Dynamic Island affiche « Copié dans le presse-papiers » après la copie de l’image ou d’une couleur.",
          "Choisissez écran, fenêtre ou région et activez uniquement les sources audio/caméra nécessaires. Activez « Enregistrer la Dynamic Island Zisla » dans les réglages ou la barre de capture pour inclure l’îlot lors d’un enregistrement d’écran ou de zone.",
          "Ouvrez le télésouffleur dans la barre d’enregistrement et saisissez ou collez votre texte. Faites glisser la poignée supérieure pour le déplacer ou les bords pour le redimensionner. Survolez le panneau pour régler la vitesse, la taille des caractères, l’interligne et l’opacité du texte et du fond, centrer le texte ou le retourner horizontalement. Par défaut, il reste hors champ. Avant de filmer un écran ou une zone, cochez « Enregistrer le télésouffleur » pour l’inclure cette fois-ci.",
          "Arrêtez, montez et prévisualisez dans le studio, puis exportez au format choisi.",
          "Après avoir épinglé une image, lancez une nouvelle capture et survolez l’image épinglée pour ajuster la sélection à sa fenêtre.",
          "Dans l’éditeur de capture ou d’image, choisissez « Rectangle » ou « Surligneur ». Appuyez sur Control+C pour activer ou désactiver « Sélection intelligente de zone ». Survolez le texte, les liens ou les zones rectangulaires détectés sur ce Mac pour les prévisualiser. Cliquez sur un résultat. Faites glisser le pointeur d’une ligne à l’autre pour épouser les retours à la ligne. Sans sélection de texte, vous pouvez tracer un rectangle à la main. Dans les options de « Rectangle », le réglage « Rayon des coins » est sur la même ligne que la couleur et l’épaisseur du trait. Les coins restent droits par défaut. La forme est conservée à l’export PNG et dans les captures mises de côté modifiables. Après avoir sélectionné du texte avec la sélection intelligente de zone, faites glisser les deux poignées aux extrémités pour ajuster la sélection ; elles s’alignent automatiquement sur les limites du texte. Les rectangles et les ellipses ont par défaut un contour rouge et un fond transparent. Sélectionnez le contour ou le remplissage, puis utilisez une couleur prédéfinie, la palette ou la pipette. Vous pouvez aussi ajuster le rayon en faisant glisser la poignée directement sur le rectangle sélectionné. Vous pouvez faire pivoter les ellipses avec la poignée de rotation. Après sélection d’une flèche, le curseur affiche son épaisseur actuelle et applique les changements immédiatement.",
          "Ouvrez « Flou » dans la barre d’outils de l’éditeur de captures, puis choisissez « Masquage intelligent ». La recherche démarre aussitôt. Si la recherche ne donne aucun résultat, « Masquage intelligent » reste sélectionné et la capture reste intacte. Filtrez les résultats dans Catégories à droite. Vous pouvez déplacer ou supprimer chaque zone séparément. Sélectionnez e-mail, numéro de téléphone, adresse IP, adresse web, carte bancaire ou clé d’accès. Choisissez Flou ou Mosaïque et réglez l’intensité. Cette analyse rapide du texte s’effectue sur ce Mac, uniquement sur votre demande. La reconnaissance peut omettre du contenu : vérifiez chaque zone avant de partager. La copie et l’export utilisent l’image avec les effets appliqués. Si vous autorisez la modification des captures conservées, l’image originale et ses annotations restent sur ce Mac. La mosaïque remplace la zone couverte par des blocs synthétiques opaques sans échantillonner les pixels d’origine."
        ],
        "shortcuts": "Control+1 capture ; Control+2 capture longue. Control+Shift+1/2/3 enregistrent écran/fenêtre/région ; Control+Shift+6 ouvre le studio. Modifiables dans les réglages. Pendant la sélection d’une capture, placez le pointeur sur une couleur et appuyez sur C pour copier sa valeur HEX ; l’indicateur de couleur affiche ce raccourci. Après la copie, « Copié » remplace brièvement l’indication, puis celle-ci réapparaît. Dans la timeline du studio, Delete/Forward Delete/Command+Delete supprime les clips sélectionnés ; Command+A sélectionne tout, Command+C copie, Command+X coupe, Command+V colle, Command+Z annule et Command+Shift+Z rétablit. Command+S enregistre le projet. Quand un champ de texte a le focus, les raccourcis d’édition agissent sur son texte. Un clic avec Command active ou désactive la sélection d’un clip.",
        "permissions": "Enregistrement de l’écran requis. Microphone et caméra demandent leurs autorisations, y compris l’aperçu caméra.",
        "output": "Nouveaux dossiers : ~/Downloads/picture pour les captures, ~/Downloads/video pour enregistrements/projets. Réglables séparément. Certains exports nécessitent FFmpeg. L’export MP4 se termine même si le son s’arrête avant la vidéo, en conservant toute la durée du montage et les passages silencieux."
      },
      "shelf": {
        "title": "Transmettre des fichiers par le relais",
        "summary": "Gardez les fichiers prêts sans copier les originaux.",
        "entry": "Îlot → Relais ; glissez vers la zone supérieure.",
        "steps": [
          "Déposez un fichier d’exemple en haut, ou secouez pendant le glissement si ce geste est activé.",
          "Ouvrez le relais et choisissez une catégorie ou les éléments nécessaires.",
          "Glissez vers la destination, affichez dans Finder ou partagez ; une capture rangée peut être exportée en PNG.",
          "Sélectionnez des fichiers ou dossiers et choisissez la compression ZIP dans le menu contextuel ; l’archive revient sur l’étagère.",
          "Sélectionnez les images de l’étagère et choisissez le redimensionnement ou la conversion de format ; lancez les outils d’image pour renvoyer les résultats réussis sur l’étagère.",
          "Sélectionnez des images, vidéos ou fichiers audio et importez-les dans la bibliothèque du studio ; le projet et la chronologie actuels sont conservés.",
          "Le transfert sur le réseau local est activé par défaut. Vous pouvez le désactiver dans Réglages → Infos → Autre → Étagère. Dans le plateau de transfert, faites un clic droit sur un fichier, un dossier ou une capture mise de côté, ou ouvrez Actions après une sélection multiple. Choisissez Transfert sur le réseau local, saisissez une durée de validité de 1 à 60 minutes (10 par défaut), puis cliquez sur Démarrer le partage. La fenêtre de partage s’ouvre au centre de l’écran où se trouve le pointeur et reste centrée lorsque son contenu change de taille.",
          "Cliquez sur Copier le lien pour partager l’URL. Sur un iPhone, un appareil Android ou un PC Windows connecté au même réseau local de confiance, scannez le code QR ou ouvrez le lien copié dans le navigateur, puis cliquez sur Télécharger. Un dossier ou plusieurs éléments sont téléchargés sous forme de ZIP.",
          "Vous pouvez réutiliser le lien jusqu’à son expiration. Si l’un des appareils quitte le réseau local, le lien devient inaccessible. Si les appareils se reconnectent au même réseau avant l’expiration et que le Mac garde son adresse, le lien peut fonctionner à nouveau. Cliquez sur le bouton de fermeture de la barre de titre, appuyez sur Esc ou désactivez la fonction pour révoquer le lien. Les fichiers sont transférés en HTTP non chiffré.",
          "Cliquez sur « Vider l’étagère » dans sa barre d’outils et confirmez pour retirer tous les éléments. Les fichiers d’origine restent dans le Finder.",
          "Les Préréglages de dépôt sont activés par défaut. Configurez-les dans Réglages → Infos → Autre → Étagère. Nommez un préréglage et choisissez la copie dans un dossier, le déplacement dans un dossier, la corbeille, ZIP, la conversion d’images, le redimensionnement d’images, la conversion audio ou Transfert sur le réseau local. Choisissez un dossier de destination pour les opérations qui produisent des fichiers. Déposez les fichiers sur le préréglage dans l’étagère ou la fenêtre ouverte en secouant le pointeur, ou sélectionnez des fichiers dans l’étagère et cliquez sur le préréglage. Déplacer et Corbeille acceptent uniquement les fichiers originaux. La mise à la corbeille demande confirmation. Les références de l’étagère sont retirées après un déplacement réussi. Les images sont réduites proportionnellement au côté le plus long choisi, les petites images gardent leur taille, et le résultat est enregistré en PNG. L’audio est converti au format choisi, M4A par défaut. Transfert sur le réseau local ouvre sa fenêtre de partage. Cliquez sur Démarrer le partage pour créer le lien. Les fichiers existants sont conservés et les nouveaux noms sont numérotés. La conversion et le redimensionnement d’images nécessitent libvips dans les composants de dépendance. La conversion audio nécessite FFmpeg et ffprobe."
        ],
        "shortcuts": "Glissement au pointeur. Le geste de secousse se règle séparément ; aucun raccourci fixe requis.",
        "permissions": "Le sélecteur et les signets sécurisés donnent accès aux fichiers choisis. Une capture nécessite Enregistrement de l’écran.",
        "output": "Les références de l’étagère et les captures mises de côté sont conservées localement. Les préréglages enregistrent leurs résultats dans la destination choisie. Déplacer change l’emplacement du fichier original et Corbeille y place les originaux. Les ZIP du menu contextuel et les résultats réussis des outils d’image reviennent sur l’étagère. Les médias importés rejoignent la bibliothèque du projet d’enregistrement."
      },
      "weather": {
        "title": "Voir la météo la plus complète disponible",
        "summary": "Consultez la météo de votre position ou de lieux enregistrés et complétez les données manquantes.",
        "entry": "Îlot → Agenda ; Réglages → Météo.",
        "steps": [
          "Activez Météo dans Réglages → Fonctionnalités ; recherchez et enregistrez d’autres lieux dans les réglages météo.",
          "Ouvrez Agenda ou actualisez la météo. Si des données manquent, d’autres sources complètent le résultat le plus détaillé.",
          "Si les sources supplémentaires sont indisponibles, conservez les informations disponibles et masquez les mesures manquantes.",
          "Consultez les liens sous la liste météo pour identifier les sources utilisées ; les alertes officielles sont récupérées séparément."
        ],
        "shortcuts": "Utilisez le bouton d’actualisation dans Agenda ; aucun raccourci global fixe.",
        "permissions": "La position actuelle nécessite l’accès à la localisation ; les lieux ajoutés manuellement n’en ont pas besoin. Météo et alertes utilisent le réseau.",
        "output": "La météo reste en mémoire et les lieux enregistrés sont conservés localement. Les données partielles restent affichées si elles ne peuvent être complétées ; les prévisions de plus d’une heure sont masquées."
      },
      "meeting": {
        "title": "Rejoindre une réunion et prendre une note",
        "summary": "Associez une réunion du calendrier à une note de contexte.",
        "entry": "Îlot → Agenda ; activez calendrier et notes de contexte dans Réglages.",
        "steps": [
          "Créez ou ouvrez un événement avec un lien de réunion pris en charge et des horaires valides.",
          "Cliquez sur Rejoindre ; le compte à rebours commence 10 minutes avant.",
          "Créez, sauvegardez ou associez une note depuis l’événement ; rouvrez-la depuis l’agenda ou le relais."
        ],
        "shortcuts": "Boutons de réunion et de note. Pour un autre lieu, maintenez la touche configurée et secouez ; touche par défaut : Command.",
        "permissions": "Calendrier requis. Les notes liées aux fenêtres peuvent nécessiter Accessibilité ; les captures jointes nécessitent Enregistrement de l’écran.",
        "output": "Notes de réunion dans les données locales du relais. Les notes rapides sont une fonction distincte utilisant Apple Notes."
      },
      "ai": {
        "title": "Connecter l’IA et vérifier les quotas",
        "summary": "Suivez tâches, usage enregistré et quotas du compte.",
        "entry": "Réglages → IA ; îlot → Moniteur IA.",
        "steps": [
          "Réglages → AI → Suivi de l’activité et de l’utilisation liste uniquement les agents détectés et lit leurs chemins locaux existants. Chaque interrupteur contrôle la collecte d’activité et de tokens du fournisseur ; les quotas des comptes se règlent séparément. Désactiver la surveillance IA arrête son travail en arrière-plan.",
          "Les interrupteurs de quota restent modifiables sans identifiants. Le statut du fournisseur précise si une connexion ou un mode de facturation est requis. Installez l’application ou la CLI avant d’activer le suivi. Enregistrez les Cookies du site avant d’activer le quota correspondant. Le suivi et l’affichage de Gemini et Claude/GPT dans Antigravity restent séparés. Pour Gemini App, enregistrez le Cookie de gemini.google.com/usage de n’importe quel compte Google à suivre ; Gemini CLI est indépendant. Delta et Zed partagent le budget des modèles hébergés. Dans « Zed / Delta », enregistrez le Cookie de dashboard.zed.dev du compte utilisé dans Delta. Le nouveau Cookie remplace le précédent et définit le compte suivi pour Zed et Delta. Lorsque le suivi des quotas est désactivé, Réglages affiche l’état de connexion détecté. GPT et Codex utilisent le proxy de Réglages → Réseau s’il est activé. Cursor apparaît sous le nom Grok Build et conserve ses réglages. Installez et mettez à jour Antigravity CLI (agy) indépendamment de Gemini CLI. Consultez les quotas d’agy dans Antigravity. Copilot CLI et Qoder peuvent utiliser les sessions locales. Cliquez sur l’icône de clé pour autoriser l’accès au compte ou à la région sélectionnée. Antigravity.app est prioritaire sur Gemini.app lorsque les deux sont lancés, avec repli vers Gemini.app ou la CLI agy uniquement si Antigravity.app est indisponible. Les quotas mensuels tiers Google AI Ultra connectés s’affichent séparément sous OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini et fx · Gemini (autorisation par l’icône de clé pour le trousseau fx) ; Amp · Gemini n’a pas d’API locale vérifiée. Les conversations Antigravity actives (conversation_summaries.db, avec remontée des sous-agents actifs) et les sessions OpenCode v2 (session_v2) sont suivies directement depuis leurs bases SQLite locales en lecture seule.",
          "Consultez prélèvement, réinitialisation et alerte de quota ; affichez l’historique ou exportez en .xlsx. Sur la ligne Qoder, cochez séparément « International » et « Chine ». Le titre, le champ de saisie et les boutons de chaque site restent sur une seule ligne. Lors du défilement, les lignes dépliées rétrécissent légèrement en haut et s’agrandissent en bas. L’option « Réduire les animations » désactive cet effet.",
          "La surveillance IA affiche les bots de Rakazo Desktop en cours d’exécution. Zisla importe sous Pi l’historique des tokens de l’installation native même si l’application de bureau est fermée. Grok Build importe les tours terminés depuis ~/.grok/sessions. Les dates et modèles d’origine sont conservés, sans doublons lors des analyses suivantes.",
          "Les cartes d’état envoyées via zislactl apparaissent directement dans l’onglet Accueil de l’îlot, avec une action rapide facultative. Utilisez card-update pour actualiser la carte du même identifiant, card-list pour afficher les cartes actives et card-remove pour retirer une carte. Une carte reste visible jusqu’à son expiration ou son retrait.",
          "Dans Réglages → AI → CLI et Skills, activez au besoin les mises à jour automatiques des CLI installés dont la vérification de version est prise en charge. Dans Skills, choisissez les destinations et “Lien symbolique” ou “Copie de fichiers”, puis “Synchroniser les Skills maintenant” pour actualiser les copies. Les mises à jour automatiques et les destinations sont désactivées dans une nouvelle configuration. Les interrupteurs des destinations de synchronisation et des Skills détectés se trouvent à la fin de chaque ligne.",
          "La synchronisation des Skills couvre le répertoire utilisateur par défaut de chaque Agent géré ; toutes les destinations restent désactivées par défaut. GLM Coding partage Claude Code (~/.claude/skills). Grok utilise ~/.grok/skills ; OpenCode utilise ~/.config/opencode/skills ; Pi utilise ~/.pi/agent/skills.",
          "Les « Alertes de quota faible » sont temporaires et se ferment automatiquement. Pour garder le quota visible, activez « Informations de quota permanentes » dans Réglages → AI. Cette option est disponible pour les îlots à position personnalisée, ainsi qu’en Mode encoche ou en Position de la caméra lorsque « Îlots flottants en mode replié » est activé. L’affichage permanent reste activé lorsque les tâches IA se terminent.",
          "L’option « Approbation et réponse rapide IA dans l’îlot » (Réglages → IA) est désactivée par défaut. Une fois activée, les tâches IA en attente (`blocked`) affichent Autoriser, Refuser et une réponse rapide qui placent une réponse structurée en file locale pour les hooks `zislactl`, sans lire les invites ni les réponses. Utilisez response-poll avec --consume pour lire les décisions en attente, response-wait --id <id> --timeout <1-3600> dans un hook, et response-clear pour purger les anciennes entrées."
        ],
        "shortcuts": "Utilisez le moniteur ou Réglages, sans raccourci global fixe. zislactl prend les arguments documentés.",
        "permissions": "La détection locale lit un état structuré. Les quotas contactent le fournisseur ; les modifications IA facultatives utilisent le modèle ou CLI choisi.",
        "output": "Tâches et usage : ~/Library/Application Support/zisla/ai-state.sqlite. Quotas issus du fournisseur, sans estimation par token ; données absentes indiquées indisponibles."
      },
      "orbit": {
        "title": "Orbit · Assistants de bureau (nom provisoire)",
        "summary": "Créer des bots avec conversation longue durée, mémoire persistante, avatars image/GIF, voix, pièces jointes, tâches planifiées et contrôle automatique du bureau.",
        "entry": "Activez Orbit dans Réglages → Extensions (désactivée par défaut), puis ouvrez la page Orbit dans la Dynamic Island ou via la Palette de commandes.",
        "steps": [
          "Ouvrez l’éditeur de bot. Le fichier official.json fourni propose des préréglages officiels hors ligne avec aperçu de la source, de l’avatar et des instructions avant d’enregistrer.",
          "Ajoutez des chemins relatifs ou liens HTTPS directs vers des fichiers .md dans ~/Library/Application Support/zisla/Orbit/bots/third-party.json, puis cliquez sur Actualiser dans l’éditeur. Les fichiers .md distants ne se chargent qu’à la sélection sans redirection.",
          "Personnalisez le nom, les instructions, la « Mémoire à long terme » et un avatar intégré ou image/GIF personnalisé. L’avatar s’anime en activité, dort une fois archivé et respecte Réduire les animations ; la mémoire est envoyée à chaque message et modifiable via `update_memory`.",
          "Saisissez une « Tâche planifiée » et une heure, et cochez « Chaque jour » pour la répéter chaque jour. Laissez Zisla ouvert ; l’archivage suspend la planification.",
          "Utilisez + pour « Ajouter une pièce jointe » (images, PDF ou texte UTF-8), « Capture d’application » (image de la fenêtre au premier plan et texte d’accessibilité), « Sélectionner une capture » (sélecteur aimanté façon Glider), lancer « Discussion vocale » (envoi après une pause) ou préparer « Notes de réunion » (la transcription reste en brouillon).",
          "Choisissez le modèle sous le champ de saisie. Utilisez le + à gauche pour les pièces jointes, Capture d’application et Sélectionner une capture (sélecteur aimanté façon Glider), et le micro à côté du bouton d’envoi pour dicter (⌘D). Raccourcis Capture d’application par défaut : triple appui sur U pour Luma et triple appui sur R pour Orbit. Réenregistrez-les dans les réglages de Luma ou Orbit (une touche simple seule s’active par triple appui, une touche modificatrice seule par double appui et une combinaison de touches à l’appui ; les raccourcis à touche seule nécessitent Surveillance de l’entrée, et les touches pressées restent saisies dans l’app au premier plan). Les captures nécessitent Enregistrement de l’écran, et le texte d’accessibilité (AX) nécessite Accessibilité. Le champ passe de 1 à 5 lignes, puis le texte défile à l’intérieur.",
          "Pour contrôler le Mac, le bot appelle automatiquement `operate_mac` selon son mode d’autorisation : Glider s’il est activé et configuré, ou Computer Use intégré avec le modèle du bot si Glider est désactivé.",
          "Modèles et contrôles : Luma et Orbit reposent entièrement sur du Swift HTTP maison et gèrent les modèles locaux ainsi que 4 protocoles distants (Compatible OpenAI, OpenAI Responses, Compatible Anthropic, Compatible Gemini). L’éditeur façon Magpie inclut la détection de protocole, le modèle de sonde, le test par modèle, la liste multi-modèles, l’icône personnalisée/récupérée, l’affichage de la clé API et la détection des fenêtres de contexte ; chaque discussion règle l’effort de réflexion (ou désactivé), la taille de contexte et les 3 modes d’autorisation. Dans « Passerelle locale », sélectionnez CC Switch (15721) ou magpie (3425), actualisez la liste ou saisissez le modèle (sans copier les identifiants)."
        ],
        "shortcuts": "⌘D active la dictée ; ⌘N Nouveau bot ; ⌘Return envoie ; Esc arrête la génération.",
        "permissions": "La voix requiert le micro et la reconnaissance vocale. Capture d’application, Sélectionner une capture, Glider et Computer Use intégré (`operate_mac`) requièrent Enregistrement de l’écran et Accessibilité ; les raccourcis Capture d’application à touche seule requièrent aussi Surveillance de l’entrée. Messages, mémoire et pièces jointes sont envoyés au modèle choisi.",
        "output": "Les bots, conversations, avatars et mémoires sont enregistrés dans SQLite sous ~/Library/Application Support/zisla/Orbit/bots.sqlite, séparément de Luma/sessions.sqlite. Les préréglages personnalisés se trouvent dans ~/Library/Application Support/zisla/Orbit/bots/third-party.json. Orbit n’a pas d’archivage ; Réglages → Orbit configure le raccourci Capture d’application et supprimer un groupe replace ses bots dans Sans groupe."
      },
      "media-tools": {
        "title": "Traiter images, audio et PDF",
        "summary": "Utilisez les outils locaux indépendants sur un exemple.",
        "entry": "Réglages → Outils image / Outils audio / Outils PDF.",
        "steps": [
          "Ajoutez une image, choisissez opération et options, exécutez puis exportez le résultat ou ZIP.",
          "Sélectionnez les images de l’étagère et choisissez le redimensionnement ou la conversion de format ; lancez les outils d’image pour renvoyer les résultats réussis sur l’étagère.",
          "Installez FFmpeg et ffprobe dans les composants, ajoutez un audio, choisissez découpage ou mixage et la destination d’export. En faisant défiler la liste, les libellés et les icônes rétrécissent en haut et s’agrandissent en bas.",
          "Ajoutez les PDF dans l’ordre voulu, exécutez l’opération et sauvegardez. La conversion Office nécessite LibreOffice ou OpenOffice."
        ],
        "shortcuts": "Boutons des outils ; aucun raccourci global fixe.",
        "permissions": "Le sélecteur donne accès aux fichiers et dossiers choisis. Traitement local ; installation des composants par téléchargement.",
        "output": "Nouveaux dossiers : images ~/Downloads/picture, PDF ~/Downloads/pdf, réglables séparément. L’audio utilise la fenêtre d’export."
      },
      "daily-briefing": {
        "title": "Créer un bilan quotidien",
        "summary": "Prévisualisez les statistiques avant l’export PNG.",
        "entry": "Réglages → Bilan quotidien.",
        "steps": [
          "Choisissez le modèle et les statistiques.",
          "Prévisualisez les données disponibles et choisissez le dossier de sortie.",
          "Exportez aujourd’hui ou activez l’export quotidien et son horaire."
        ],
        "shortcuts": "Boutons Aperçu et Export ; aucun raccourci fixe.",
        "permissions": "Activez les fonctions de statistiques concernées. L’historique Temps d’écran peut nécessiter Accès complet au disque ; les quotas consultent le fournisseur.",
        "output": "PNG dans le dossier du bilan ; nouveau défaut ~/Downloads/daily. Une donnée absente ne devient pas un zéro mesuré."
      },
      "desktop": {
        "title": "Prévisualiser une fenêtre et noter son contexte",
        "summary": "Passez à une fenêtre puis laissez une note à cet endroit.",
        "entry": "Réglages → Aperçus de fenêtres / Notes de contexte ; Dock, Command+Tab et relais.",
        "steps": [
          "Activez les aperçus et autorisez-les ; survolez une app du Dock ou utilisez Command+Tab puis cliquez sur sa carte.",
          "Sur une page, fenêtre ou bureau d’exemple, maintenez la touche configurée et secouez ; saisissez et sauvegardez la note.",
          "Revenez au lieu ou ouvrez la note depuis le relais ; ajoutez éventuellement rappel récurrent ou capture de fenêtre."
        ],
        "shortcuts": "Command+Tab change d’app. Les notes utilisent Command maintenu par défaut, modifiable dans Réglages.",
        "permissions": "Aperçus : Accessibilité et Enregistrement de l’écran. Détection de fenêtre : Accessibilité ; captures jointes : Enregistrement de l’écran.",
        "output": "Notes et captures dans les données locales du relais sous ~/Library/Application Support/zisla."
      },
      "timed-idle-sleep": {
        "title": "Mac et écran éveillés (minuteur)",
        "summary": "Gardez l’écran allumé et empêchez la mise en veille en cas d’inactivité ou lorsque le capot est fermé, pendant la durée de votre choix.",
        "entry": "Réglages → Fonctions → Outils et surveillance",
        "steps": [
          "Activez « Boîte à outils » pour utiliser « Mac et écran éveillés (minuteur) » ; aucun interrupteur distinct n’est nécessaire.",
          "Ouvrez la Boîte à outils et cliquez sur « Mac et écran éveillés (minuteur) ». Réglez la durée et cliquez sur « Démarrer ». La durée par défaut est de 30 minutes.",
          "Consultez le temps restant dans la Boîte à outils. Le minuteur garde l’écran allumé et empêche la mise en veille en cas d’inactivité ou lorsque le capot est fermé si vous désactivez « Maintenir l'écran actif ». Cliquez sur × pour terminer plus tôt ou attendez la fin du délai."
        ],
        "shortcuts": "Appuyez sur Retour dans un champ de durée pour démarrer.",
        "permissions": "Accordez l’autorisation d’administrateur si elle est demandée. L’écran intégré peut s’éteindre lorsque le capot est fermé.",
        "output": "Le minuteur rétablit le réglage de veille qu’il a modifié à l’expiration, à l’annulation, à la désactivation de la fonction ou lorsque vous quittez zisla si l’option « Maintenir l'écran actif » est désactivée. Les autres demandes d’alimentation restent actives tant que l’app est ouverte. L’option de maintien de l’écran actif peut laisser le réglage de veille du système désactivé après la fermeture."
      },
      "desktop-pins": {
        "title": "Épingles du bureau",
        "summary": "Gardez des éléments de l’étagère, du presse-papiers, des notes rapides et du calendrier sur le bureau.",
        "entry": "Réglages → Fonctions → Fenêtre → Épingles du bureau",
        "steps": [
          "Faites un clic droit sur un élément dans « Étagère », « Historique du presse-papiers », « Notes rapides » ou « Événements du calendrier », puis choisissez « Épingler au bureau ».",
          "Faites glisser la carte par son en-tête. Faites glisser la poignée en bas à droite ou un bord de la carte pour la redimensionner. Les images gardent leurs proportions d’origine. Faites glisser l’aperçu d’un fichier épinglé vers le Finder ou une autre app. Sélectionnez le texte dans la carte et appuyez sur Command+C pour le copier. Cliquez sur une carte pour la mettre en évidence. Cliquez sur une zone vide du bureau pour mettre toutes les cartes en évidence. Si la transparence est activée, lorsque vous revenez à une fenêtre d’application, les cartes utilisent Liquid Glass sous macOS 26 ou ultérieur et du verre dépoli sous les versions antérieures. Les aperçus abrégés montrent le début et la fin du texte. Cliquez sur la carte et faites défiler son contenu pour lire le texte complet. Choisissez « Modifier » pour modifier le contenu complet.",
          "Choisissez « Toujours au premier plan » pour garder la carte devant les fenêtres des apps. Choisissez « Ne plus garder en haut » pour la ramener sur le bureau. Choisissez « Fermer » pour retirer une carte. Désactivez « Épingles du bureau » pour masquer toutes les cartes. Réactivez l’option pour les restaurer."
        ],
        "shortcuts": "Dans l’éditeur de texte d’une carte, appuyez sur Commande+S ou Commande+Retour pour enregistrer ou Échap pour annuler. Copiez avec Command+C et collez avec Command+V. Annulez avec Command+Z et rétablissez avec Command+Shift+Z. Appuyez sur Command+W pour fermer la carte.",
        "permissions": "Utilise les autorisations existantes pour Notes, Calendrier et Rappels.",
        "output": "Lorsque vous enregistrez les modifications d’une carte du presse-papiers, la carte est mise à jour et une entrée est ajoutée à l’historique. Celles du texte de l’étagère, des notes et du calendrier sont enregistrées dans l’élément d’origine. Les images, vidéos et autres fichiers sont en lecture seule."
      },
      "playback": {
        "title": "Choisir la lecture et mixer les applications",
        "summary": "Sélectionnez la sortie et réglez les apps en lecture.",
        "entry": "Zone média → Sortie audio ; Réglages → Source média ; îlot → Mélangeur.",
        "steps": [
          "Lancez un audio d’exemple et choisissez une sortie disponible.",
          "Choisissez source automatique ou lecteur préféré dans Réglages, réglez l’intervalle de saut (5, 10, 15, 30, 60 s ou désactivé ; 15 s par défaut), puis vérifiez les boutons de lecture et de saut.",
          "Sous macOS 14.4+, ouvrez le mélangeur, autorisez l’audio système et réglez ou coupez une app en lecture."
        ],
        "shortcuts": "Boutons de lecture et curseurs ; aucun raccourci fixe.",
        "permissions": "Le mélangeur nécessite macOS 14.4+ et Enregistrement audio système. Les appareils dépendent des connexions ; Bluetooth peut demander une autorisation.",
        "output": "La sortie est le choix du système. Les volumes par app sont mémorisés localement ; aucun fichier exporté."
      },
      "system-av": {
        "title": "Commandes audio et vidéo du système",
        "summary": "Réglez côte à côte le volume de sortie et la luminosité dans le mixeur de l’îlot, ou coupez le micro par défaut. Les alertes d’utilisation de la caméra et du micro apparaissent dans l’îlot replié. Lorsqu’une autre app utilise le micro alors qu’il est coupé, l’îlot affiche brièvement son état de sourdine. Chaque app affiche son icône, son nom, son curseur de volume et son bouton de sourdine sur une ligne. Pour chaque écran externe, le volume est à gauche et la luminosité à droite sur la même ligne.",
        "entry": "Réglages → Réglages audio et vidéo du système",
        "steps": [
          "Les interrupteurs sont activés par défaut. Utilisez « Réglages → Fonctions → Mixeur de volume des apps » pour activer ou désactiver toute la fonction. Gérez ici les réglages individuels, dont le volume des apps.",
          "Activez DDC/CI dans le menu de l’écran externe. Le mixeur affiche les commandes de luminosité et de volume des haut-parleurs que l’écran et sa connexion prennent en charge.",
          "Dans « Style d’affichage », choisissez « Replié » ou « Déployé en mode compact » pour l’indicateur de volume et de luminosité. Le rétroéclairage du clavier et le verrouillage des majuscules ont des interrupteurs distincts. macOS gère les touches si l’indicateur de l’îlot est indisponible. Le réglage du rétroéclairage du clavier affiche sa luminosité dans l’îlot. Le niveau doit être lisible sur ce clavier. La touche Caps Lock affiche son état activé ou désactivé dans l’îlot. Les indicateurs de volume et de luminosité suivent la priorité « Astuce temporaire ». Ils remplacent temporairement le contenu replié de priorité inférieure sur l’écran concerné, puis le rétablissent à la fin de l’affichage. Le Mode encoche et le Mode Dynamic Island sont pris en charge."
        ],
        "shortcuts": "Utilisez Control–Option–Command–X pour couper ou réactiver le micro. Vous pouvez saisir un nouveau raccourci au même endroit. Les raccourcis enregistrés sont conservés.",
        "permissions": "Le remplacement de l’indicateur de volume et de luminosité exige Surveillance de l’entrée et Accessibilité. Les indicateurs du clavier exigent Surveillance de l’entrée. Le mixage par app utilise Enregistrement audio du système. Consultez les autorisations et ouvrez Réglages Système depuis Réglages → Autorisations.",
        "output": "Les alertes lisent uniquement l’état d’activité. Un micro rouge barré indique que l’entrée par défaut est bien coupée. Lorsque le mixeur est ouvert et la commande de sourdine du micro activée, l’autorisation micro déjà accordée permet un indicateur horizontal dont les graduations suivent le volume de la voix, les graduations non atteintes restant grises. La capture cesse à la fermeture de la page, à la désactivation de la commande, à la mise en sourdine, au verrouillage de l’écran ou au retrait de l’autorisation. Aucun son n’est enregistré. L’indicateur remplit la largeur disponible de la ligne avec des graduations fines. Utilisez l’icône du micro pour couper ou réactiver le son. L’alerte d’utilisation du micro affiche une icône blanche à gauche et uniquement « En cours d’utilisation » à droite, sans bouton de fermeture. Une brève interruption de l’état d’activité ne répète pas l’alerte. Lorsque l’îlot est déployé, la confirmation de mise en sourdine ou de réactivation apparaît à l’intérieur. L’indicateur du microphone affiche l’état de l’entrée : désactivée en sourdine et activée lorsque le son est rétabli."
      }
    },
    "workflowsTitle": "Démonstrations courtes",
    "workflows": {
      "copy-next": {
        "title": "Retrouver, copier et réutiliser",
        "steps": [
          "Cherchez le mot d’exemple « brew » dans l’historique.",
          "Copiez l’élément correspondant.",
          "Collez dans l’application cible. L’extrait montre recherche et copie ; une nouvelle copie permet une action rapide séparée."
        ]
      },
      "drop-output": {
        "title": "Déposer un fichier et préparer la sortie",
        "steps": [
          "Glissez une image d’exemple de Finder vers le relais supérieur.",
          "Ouvrez le relais et sélectionnez l’image.",
          "Glissez vers la cible ou exportez une capture rangée en PNG. L’extrait montre le dépôt dans le relais."
        ]
      },
      "meeting-note": {
        "title": "Passer de la réunion à la note",
        "steps": [
          "Ouvrez la réunion avec son lien de participation.",
          "Choisissez Nouvelle note ou Associer une note existante.",
          "Sauvegardez et rouvrez depuis l’événement ou le relais. L’extrait montre création et association."
        ]
      }
    },
    "excerptLabel": "Lire l’extrait",
    "guideLinkLabel": "Lire le guide",
    "videoNotice": "Extraits de la présentation existante, avec données de démonstration. Les sous-titres vidéo sont en anglais ; les étapes suivent votre langue. La présentation complète de 2 min 40 et les crédits musicaux sont plus bas.",
    "preferencesTitle": "Préférences utiles",
    "preferences": [
      "Dans Réglages → Notifications et bien-être, activez « Afficher l’îlot au repos » pour afficher un îlot avec le matériau replié choisi en mode encoche ou à la position de la caméra en l’absence d’activité. Désactivez l’option pour masquer l’îlot au repos. Les îlots en position personnalisée restent visibles. Si les écrans utilisent des modes différents, le réglage indique les écrans concernés.",
      "Dans Réglages → Compagnon, prévisualisez les compagnons intégrés ou importés. « Compagnon fixe » conserve le même compagnon. La rotation aléatoire inclut tous les compagnons par défaut. Limitez la sélection dans « Compagnons du tirage ». Le tirage a lieu à minuit, heure locale. Pour fixer une durée entre 1 seconde et 99:59:59, choisissez « Personnalisé » sous « Intervalle de rotation ». La durée initiale est de 1 heure. Consultez l’aperçu de la première image avant d’importer un compagnon. Les compagnons restent visibles dans une grille de 6 colonnes, avec les compagnons importés en premier et un défilement vertical dans une zone de 300 points de haut. Importez-les depuis le haut de cette zone et supprimez les compagnons importés depuis leur carte. Les cartes sélectionnées utilisent le même effet Liquid Glass neutre que les réglages d’apparence. La barre de défilement interne reste visible, avec les mêmes effets de fondu et de mise à l’échelle aux bords que la page des réglages. En rotation aléatoire, Intervalle de rotation se trouve juste sous Mode du compagnon, puis vient le choix du côté. En rotation aléatoire, Tout sélectionner devient Tout désélectionner lorsque tous les compagnons sont sélectionnés. Vider la sélection masque le compagnon jusqu’à une nouvelle sélection.",
      "Activez le dépôt par secousse dans Réglages. Les notes de contexte utilisent leur propre touche maintenue.",
      "Choisissez la sortie audio dans la zone média, puis la source automatique ou le lecteur préféré dans Réglages. Ce choix ne répartit pas les applications entre appareils.",
      "Sons et statistiques clavier ont des interrupteurs distincts et utilisent Surveillance de l’entrée. Le mélangeur nécessite macOS 14.4+ et Enregistrement audio système.",
      "Le bilan quotidien propose 8 modèles, une prévisualisation et un export PNG manuel ou journalier, avec un dossier indépendant.",
      "Dans Réglages → Informations système, activez “Séparée”, “Fusionnée” (sur deux lignes), ou les deux. “Icône d’état combinée” réunit batterie, Wi-Fi et mesure en direct ; un clic ouvre le suivi système. Une île placée librement peut aussi afficher ces icônes.",
      "Dans Réglages → Réseau, activez un proxy http, https, socks5 ou socks5h pour les commandes et vérifications de mise à jour des CLI IA, la gestion des dépendances et outils recommandés, et les téléchargements multimédias. L’état de connexion vérifie l’hôte et le port du proxy. Lorsqu’il est activé, ce proxy sert aussi aux requêtes de quota GPT et Codex.",
      "À l’ouverture des réglages, une fine barre de défilement apparaît si le contenu de la barre latérale dépasse la zone visible. Elle reste masquée lorsque tout le contenu tient dans cette zone. Choisissez Quitter en bas de la barre latérale des réglages. Les statistiques de frappe et les activités du bilan quotidien en attente sont enregistrées avant la fermeture. Si l’enregistrement échoue, l’application reste ouverte pour vous permettre de réessayer.",
      "La surveillance de l’activité IA libère la mémoire temporaire après chaque passage d’un détecteur, même en cas d’échec. Désactiver l’animation du couvercle arrête les sondages ; détection multimédia et mixage des applications partagent la surveillance de lecture. Les batteries d’accessoires, le catalogue d’applications et les calendriers s’actualisent toutes les 180 secondes à des moments décalés. Les rappels suivent l’intervalle choisi, 45 minutes par défaut, et réagissent au réveil et au verrouillage.",
      "Le nettoyage ignore les éléments dont l’absence est confirmée et retente une fois un déplacement interrompu vers la corbeille après vérification de sécurité. Les erreurs d’accès restent visibles.",
      "Le nettoyage exclut les éléments protégés contre la suppression, les fichiers de communication tels que les sockets et les dossiers inaccessibles d’autres comptes. L’accès complet au disque ne lève pas ces restrictions. Les dossiers protégés ne sont pas vidés récursivement ; les erreurs d’accès réelles restent visibles.",
      "Si le nettoyage rencontre une erreur d’accès, l’application vérifie l’accès complet au disque avant d’afficher l’assistant d’autorisation. Un accès déjà accordé ne déclenche pas de nouvelle demande ; les erreurs de fichiers restent visibles dans les résultats.",
      "Quitter enregistre les statistiques de frappe et les activités du bilan quotidien sans attendre un arrêt matériel bloqué du mixeur d’applications. Désactiver le mixage pendant que zisla reste ouvert rétablit toujours la lecture avant la fin de l’opération.",
      "Double-cliquez sur le contenu d’un élément de l’historique du presse-papiers pour le copier ; une coche apparaît brièvement sur sa ligne. Un trackpad Force Touch peut aussi produire un léger retour haptique. Ajouter ou retirer un favori affiche une brève confirmation en haut, même lorsque le dernier favori disparaît. Les notes rapides utilisent la même sélection vitrée mobile que la barre latérale des réglages. Les boutons d’action plats affichent un fond et rétrécissent à l’appui ; les pourcentages non muets du mixeur ont un texte plus contrasté. Les filtres du presse-papiers sont centrés dans la barre de titre. En mode Liquid Glass, leur glissement produit la même réfraction colorée que dans les réglages. La page apparaît lorsque l’îlot se déploie et les changements de module conservent leur glissement et leur fondu. Dans le panneau de la batterie, une douce vague de couleur indique le sens du flux d’énergie. Avec « Réduire les animations », le flux reste fixe, les valeurs continuent de s’actualiser et les boutons conservent leur fond d’appui sans changer de taille. Si la recherche du nom du lieu échoue après la localisation, la météo conserve les coordonnées ; l’annulation arrête toujours la requête."
    ]
  },
  download: {
    eyebrow: 'DISPONIBLE QUAND VOUS VOULEZ',
    title: 'Télécharger zisla',
    copy: 'Pour les Mac Apple silicon. Versions, autres architectures et sommes de contrôle sont sur la page de publication. Après installation, zisla peut chercher les nouvelles versions sur le canal choisi : Sparkle vérifie d’abord la signature, puis télécharge, installe et redémarre manuellement ou automatiquement selon vos réglages, et les mises à jour conservent les permissions déjà accordées. Réglages → Retours et mises à jour réunit les retours, les liens GitHub et Gitee, la politique de mise à jour, les informations de version et les actions de mise à jour. La chronologie des notes sur cette page affiche 3 versions par page, avec le texte dans la langue choisie parmi les 17 langues. Une mise à jour terminée affiche une brève notification ; ouvrez cette page pour lire les notes, sans ouverture automatique de leur fenêtre au démarrage. Cliquez sur × pour annuler le téléchargement. Une fois la mise à jour prête, sélectionnez « Redémarrer pour terminer la mise à jour ». Choisissez « Vérifier les mises à jour » dans la commande compacte de cette page, puis « Télécharger la mise à jour » si une nouvelle version est disponible ; la recherche, la progression du téléchargement et le redémarrage restent sur cette page, sans fenêtre de mise à jour séparée.',
    primaryCta: 'Télécharger',
    primaryCtaAriaLabel: 'Télécharger',
    releaseCta: 'Voir la publication',
    releaseCtaAriaLabel: 'Voir les détails de la publication sur GitHub',
    brewMono: 'HOMEBREW / UNE COMMANDE',
    brewNote: 'Sparkle met zisla à jour lui-même : brew upgrade ne remplace l\'app que si la version installée est réellement plus ancienne que celle du tap, car depuis Homebrew 5.1.6 c\'est la version inscrite dans l\'app qui est lue. Nommer le cask, comme dans brew upgrade --cask zisla, se fonde sur les registres de Homebrew et peut vous ramener à la version du tap après une mise à jour Sparkle. Le tap ne sert que des versions stables. Ce tap est tiers et l\'app n\'est pas notarisée : au premier lancement, choisissez « Ouvrir quand même » dans Réglages Système → Confidentialité et sécurité.',
    copyBrewCommandAriaLabel: 'Copier la commande d\'installation Homebrew',
    notes: {
      system: {
        term: 'Système',
        value: 'macOS 14 ou version ultérieure · les Mac Apple silicon sont la configuration prise en charge aujourd’hui',
      },
      install: { term: 'Installation', value: 'Montez le DMG et déposez l’app dans Applications' },
      package: { term: 'Paquet', value: 'Apple Silicon (arm64) · DMG' },
      architectures: { term: 'Autres architectures', value: 'Page de publication' },
      mirror: { term: 'Miroir', value: 'Gitee Releases' },
    },
  },
  changelog: {
    releaseNotes: {
      'v0.1.28': [
        "Ouvrez un prompteur toujours au premier plan depuis la barre de capture. Déplacez-le, redimensionnez-le, réglez le défilement, la taille du texte, l’interligne et l’opacité, ou inversez le texte horizontalement. Son enregistrement est désactivé par défaut.",
        "Le masquage intelligent détecte sur ce Mac les types de texte sensible sélectionnés et les recouvre d’un flou ou d’une mosaïque réglable. Vérifiez les marques avant de partager la capture.",
        "La Dynamic Island affiche un aperçu du prochain élément à coller et le nombre d’éléments restants. L’historique du presse-papiers utilise des barres de défilement superposées, revient en haut après un changement de page et anime la suppression d’un élément.",
        "Suivez les quotas de Delta via le budget partagé avec Zed. Enregistrez le Cookie du compte dashboard.zed.dev dans Zed / Delta ; son remplacement change le compte suivi pour les deux applications.",
        "Les sélecteurs adoptent des commandes Liquid Glass compactes et déplaçables. La copie affiche une coche et fournit un retour haptique sur les trackpads compatibles ; les favoris affichent une confirmation. La sélection des notes déplace son effet de verre, et les boutons et le flux d’énergie respectent Réduire les animations.",
        "Les outils d’image et d’audio animent l’opération sélectionnée. Zoomez dans les comparaisons d’images pour examiner les détails et faites défiler les opérations audio sans couper le dernier élément.",
        "Les éléments temporaires du presse-papiers portent un nom plus clair et les copies Unicode dont les octets diffèrent restent distinctes. Les titres des notes rapides sélectionnées restent blancs. Le Shelf corrige des plantages et les dossiers en double après rechargement des signets.",
        "L’export des enregistrements s’arrête à la fin du média et respecte l’annulation. Les téléchargements conservent leurs fichiers pendant le multiplexage. La gestion des durées, du repli de localisation météo et des diagnostics traduits est plus fiable.",
        "La surveillance au repos, le cache des icônes et les comptes à rebours réduisent le travail en arrière-plan. Le briefing quotidien conserve le temps d’écran imbriqué ; les statistiques de frappe et les fichiers de session IA partiels conservent leur comportement de nouvelle tentative.",
        "Le site suspend les particules hors écran et respecte Réduire les animations. La navigation de l’aide suit le guide visible et l’introduction en pause se redessine après redimensionnement.",
      ],
      'v0.1.27': [
        'Avec ⇧⌘S, cherchez un module, un réglage ou un outil. La palette de commandes peut aussi lancer un raccourci Apple ou interroger une CLI d’IA configurée.',
        'Partagez les fichiers de l’étagère sur le réseau local par code QR ou par lien valable de 1 à 60 minutes. Déposez les fichiers sur un préréglage pour les déplacer, les compresser ou les convertir.',
        'Collez textes, images et fichiers dans l’ordre de copie, doublons compris. Les actions rapides recherchent les mots copiés dans les notes rapides et l’historique du presse-papiers.',
        'Choisissez le matériau de l’îlot replié par écran. Près de l’encoche ou de la caméra, masquez l’îlot inactif ou affichez téléchargements et quotas sur les côtés. Le style skeuomorphe inclut une minuterie mécanique.',
        'Reprenez une capture mise de côté ou cadrez la suivante sur une image épinglée. Utilisez des flèches effilées ou Control+C avec le rectangle ou le surligneur pour suivre plusieurs lignes. La pipette indique le raccourci de copie.',
        'Répétez un filigrane de texte ou d’image sur les photos et PDF. Les liens internes du PDF conservent leur cible. Vous pouvez inclure l’îlot dans les enregistrements d’écran ou de zone.',
        'Réglez le volume et la luminosité ou coupez le micro par défaut dans le mixeur. Gardez le Mac éveillé pour une durée définie. Le lecteur affiche tous les artistes et les paroles synchronisées.',
        'Installez des modules locaux depuis un dossier ou un ZIP. Publiez des cartes d’état avec actions sur l’accueil via zislactl. Synchronisez les Skills avec tous les agents gérés.',
        'Choisissez d’afficher les quotas en permanence. Le moniteur d’IA retrouve les données de Rakazo et Grok Build et laisse plus de place aux tâches.',
        'Au premier lancement, le ciel passe du matin à la nuit. Les rappels varient selon l’heure. Consultez l’historique multilingue des versions et recevez un bref avis après chaque mise à jour.',
        'L’îlot s’ouvre et se ferme plus facilement. Les vérifications en arrière-plan et la consommation de mémoire diminuent. Les développeurs peuvent enregistrer les mesures du processeur, de la mémoire, du disque, du réseau et des threads en JSONL.',
      ],
      'v0.1.26': [
        'Épinglez sur le bureau des éléments du casier, de l’historique du presse-papiers, des notes rapides ou du calendrier. Déplacez ou redimensionnez les cartes, modifiez le texte pris en charge ou gardez une carte au-dessus des fenêtres.',
        'Retrouvez une image copiée grâce au texte reconnu sur votre Mac. Compressez les éléments sélectionnés dans le casier en ZIP, redimensionnez ou convertissez des images, ou envoyez des médias au studio d’enregistrement.',
        'Choisissez le mode et la position de l’îlot pour chaque écran, ou masquez-le sur un écran. Commande+Flèche gauche et Commande+Flèche droite parcourent les modules visibles. Le fondu s’affiche lorsque « Réduire les animations » est désactivé. Dans les notes rapides, Commande+Flèche haut passe de la première note à la dernière, et Commande+Flèche bas revient de la dernière à la première.',
        'Lancez plusieurs comptes à rebours nommés en parallèle de Pomodoro et gérez chacun séparément. Lorsque l’îlot est réduit, le soleil indique que l’écran reste allumé, et l’ordinateur portable que la suspension pour inactivité est bloquée.',
        'Prévisualisez vos compagnons, puis gardez-en un ou choisissez ceux qui alterneront au hasard à minuit, heure locale, ou à un intervalle de votre choix.',
        'Suivez séparément les quotas Gemini et Claude/GPT dans Antigravity. Les quotas de chat de Gemini App sont distincts de Gemini CLI. L’historique des jetons récupère la consommation dans Antigravity, les journaux locaux de Gemini CLI et les sessions Codex archivées.',
        'Les actions rapides ajoutent Recherche Yuanbao. Une nouvelle configuration choisit par défaut Recherche Yuanbao si macOS est réglé sur la Chine continentale, et Google ailleurs. Les mises à jour conservent le moteur de recherche choisi.',
        'La météo complète ses données auprès d’autres sources et affiche l’heure de mise à jour à côté du bouton d’actualisation. Mail reste utilisable pendant l’actualisation en arrière-plan. L’îlot reste réactif lors de la mise en pause de QQ Music.',
        'Les cartes de téléchargement ignorent les événements périmés et les fichiers système temporaires. L’îlot se déploie dans l’espace plein écran actif. Le nettoyage du disque trouve davantage de sauvegardes de tâches d’agents et de doublons masqués. Les statistiques de frappe effectuent moins de calculs par touche.',
        'Le site propose une aide pas à pas dans les 17 langues et un film de présentation de deux minutes mis à jour.',
      ],
      'v0.1.25': [
        'Lancez le nettoyage des fichiers inutiles depuis les utilitaires avec vos réglages existants. La progression et les résultats apparaissent dans l’îlot ; les messages de résultat de l’IA restent lisibles avant le retour du suivi du nettoyage.',
        'Le contenu des captures épinglées suit la taille du cadre lors du zoom par la barre d’outils, le trackpad ou le déplacement d’un coin, y compris pour les images HDR.',
        'La météo affiche une seule date de mise à jour pour la liste et regroupe les sources sans entrées répétées.',
        'Les statistiques de frappe retrouvent leur barre de défilement verticale et le tableau de bord reste dans sa zone visible.',
        'Les outils audio s’adaptent à la zone visible des réglages, avec un défilement séparé pour la liste des opérations et le panneau d’édition.',
        'Le mélangeur de volume des applications masque les sources audio inactives, conserve les réglages de volume et de sourdine et permet de relancer une détection audio en échec.',
      ],
      'v0.1.24': [
        'L’historique du presse-papiers permet la recherche et le regroupement par application source. Les actions rapides reconnaissent les commandes contenant des here-documents.',
        'Le nettoyage système peut s’exécuter en arrière-plan avec progression et résultats dans l’île. Le nettoyage du disque repère les applications installées en double et les fichiers laissés par les mises à jour.',
        'Tous les dossiers de sortie peuvent être rétablis par défaut en une action. Les groupes et l’ordre des pages des réglages ont été réorganisés.',
        'L’enregistrement HDR est disponible sur les appareils compatibles. La reconnaissance de texte, la traduction et les aperçus HDR des captures sont rétablis ; l’accrochage aux fenêtres inclut celle des réglages.',
        'Les notes rapides se parcourent avec Command et les flèches. Le texte collé garde la typographie native du corps de texte.',
        'Les réglages des quotas IA proposent des régions indépendantes. L’historique quotidien et les couleurs du quota restant concordent entre cartes déployées et notifications compactes. L’annulation d’un tour Kimi efface les erreurs ; une actualisation d’abonnement annulée ne lit plus les identifiants.',
        'Les aperçus filtrent les fenêtres fermées et les doublons, respectent leur identité lors d’un recours alternatif et restent masqués pendant l’ouverture des menus contextuels du Dock.',
        'La surveillance des médias actualise les sources périmées et termine l’activité audio quand les échantillons cessent. Le volume par application est conservé ; les fondus suivent le temps des échantillons décodés. Les sons et statistiques du clavier traitent mieux l’absence de lecture ou de données.',
        'Les autorisations se mettent à jour après l’octroi de l’accès, avec une aide pour faire glisser l’application. Les messages d’échec des outils recommandés restent lisibles.',
      ],
      'v0.1.23': [
        'Les outils image ajoutent neuf opérations locales : compression, conversion entre cinq formats, redimensionnement et recadrage, comparaison du format le plus léger, rotation et symétrie, filigranes, mosaïque et flou, reconnaissance de texte et de tableaux, et suppression du fond. Exportez par lots ou en ZIP et choisissez des dossiers distincts pour les outils PDF et image.',
        'Les outils audio ajoutent 27 opérations locales de conversion, montage, découpage, assemblage, mixage, extraction audio, normalisation LUFS, effets, canaux et métadonnées. FFmpeg et ffprobe sont nécessaires ; choisissez un fichier ou dossier d’export.',
        'Le suivi des comptes IA affiche les quotas restants en anneaux, les heures de réinitialisation et les alertes de quota faible dans les présentations de l’îlot, y compris les fenêtres 5h/7d et les budgets USD de Cursor lorsqu’ils sont disponibles. Les bilans quotidiens peuvent inclure les quotas réels et leur heure de relevé.',
        'Sélectionnez une date dans les tendances IA ou la carte thermique pour voir les tokens d’entrée, de sortie et totaux par fournisseur et modèle. Consultez, exportez tout l’historique en .xlsx ou effacez-le dans Réglages. L’accueil regroupe les tâches IA par application et l’îlot affiche les résultats d’export des bilans.',
        'Les événements avec un lien de réunion affichent un compte à rebours dès 10 minutes avant le début et un bouton pour rejoindre. Créez une note de réunion ou liez et déliez des notes contextuelles. Mail permet de marquer toute la boîte de réception comme lue.',
        'La zone de dépôt ajoute recherche, filtres et sélection multiple pour copier, partager ou envoyer vers les notes rapides. Convertissez les images en PDF, reconnaissez leur texte pour une note et ouvrez les vidéos sélectionnées dans le studio d’enregistrement.',
        'Choisissez des modes d’alimentation automatiques distincts sur secteur et sur batterie, avec maintien facultatif du mode économie d’énergie à 20% ou moins. Chargez immédiatement à 100% lorsque macOS le permet. Réglages donne accès à l’historique système, à son export .xlsx et à son effacement.',
        'Les présentations Pomodoro compactes horizontales et verticales ajoutent progression, pause, reprise et remise à zéro. Survoler les commandes conserve l’îlot replié, y compris en présentation verticale avec davantage d’informations.',
        'Les captures longues ajoutent le défilement automatique lent de la fenêtre choisie. La capture HDR est disponible sur les appareils compatibles et l’édition conserve les réglages de rendu et d’export des images.',
        'Les actions rapides peuvent réparer une app qui ne s’ouvre pas après vérification de son intégrité, de sa signature et de la politique de sécurité macOS. Réordonnez les actions par type, consultez davantage d’exemples et utilisez les symboles monétaires régionaux ou codes préfixés. Les recherches de vols, trains et colis sont prioritaires.',
        'Réglages sépare la disposition de Dynamic Island, le bilan quotidien, les notifications et conseils, et le workflow en pages distinctes. Réordonnez les priorités compactes et activez au besoin la mise à jour quotidienne des composants installés. Le nettoyage des enregistrements rejoint Moniteur système et nettoyage et conserve les transcriptions.',
        'Les téléchargements affichent le vrai nom du fichier cible lorsqu’il est disponible. Le rendu au repos, les scans IA, le chargement de l’historique système et la lecture en studio consomment moins de ressources. Les logos IA compacts, cartes de quota et animations de résultat sont ajustés ; le défilement météo, les dépôts, les écritures Mail et la conservation du presse-papiers sont corrigés.',
        'L’accueil ajoute une visite de 160 secondes lancée au clic, avec un lien vers la vidéo originale. Le site reste utilisable sans WebGL et les apps recommandées incluent désormais l’espace de travail terminal Zshell.',
      ],
      'v0.1.22': [
        'Le studio ajoute lissage de la peau, luminosité, affinement du visage et du corps, préréglages vocaux ajustables et écoute facultative du microphone. Les effets se règlent avant l’enregistrement et pendant le montage.',
        'Les traînées fluides du curseur ont une couleur au choix. La lecture dans le studio restitue le montage avec ses pistes, effets et sons.',
        'Réglages → Emplacement de sauvegarde sépare téléchargements, captures, enregistrements, actions rapides et bilans quotidiens. La mise à jour conserve les anciens emplacements, puis chaque dossier peut être changé indépendamment.',
        'Le nettoyage facultatif déplace les fichiers inutiles à la Corbeille tous les 7, 15 ou 30 jours. Choisissez les éléments fiables ou tous les éléments traitables, y compris ceux à vérifier ; il est désactivé par défaut. L’analyse ajoute les dossiers de travail IA sans session conservée, en protégeant les sessions conservées et les dossiers récents.',
        'L’historique du presse-papiers peut supprimer automatiquement les entrées de plus de 7, 15 ou 30 jours tout en conservant les favoris. Cette option est désactivée par défaut.',
        'Les notes rapides prévisualisent les pièces jointes manuscrites et permettent de modifier le texte avant ou après via Notes, en conservant les pièces jointes originales.',
        'Le suivi IA masque les quotas d’abonnement restants, garde l’usage quotidien et améliore le défilement des graphiques et les libellés des mois. Les réglages de batterie rejoignent l’état du système.',
        'Quiet.md rejoint les apps recommandées pour les notes locales, avec installation et gestion dans les réglages.',
        'Bilibili télécharge la partie choisie et accepte davantage de liens. La suppression dans le calendrier vise l’occurrence récurrente choisie. Les captures épinglées restent visibles entre captures, avec des libellés d’outils plus lisibles et des badges de taille plus fiables.',
      ],
      'v0.1.21': [
        'La surveillance système conserve par défaut tout l’historique à la minute, existant et nouveau, jusqu’à son effacement manuel. Les graphiques par période et l’export .xlsx restent disponibles.',
        'Téléchargements, enregistrements et captures d’écran partagent un emplacement. Les captures s’enregistrent depuis le dossier de téléchargement actuel ; le réglage d’emplacement propre aux enregistrements, qui faisait doublon, a été supprimé.',
        'L’emplacement d’affichage des états et son entrée de recherche n’apparaissent que pour les pilules positionnées librement. La ligne est masquée si une encoche ou une pilule à la caméra ne peut utiliser que la barre des menus.',
        'Le compte à rebours des actions rapides utilise une barre de progression en bas dans les dispositions avec encoche. Les pilules conservent la progression sur tout le pourtour.',
      ],
      'v0.1.20': [
        'Choisissez parmi huit modèles, sélectionnez les données d’utilisation, de saisie, du système et d’activité zisla, puis prévisualisez le résultat. Exportez un PNG manuellement ou à une heure quotidienne choisie. L’historique Temps d’écran est utilisé quand il est activé et disponible ; une donnée absente n’est pas présentée comme un zéro mesuré.',
        'Réglez l’intervalle des rappels de pause, d’hydratation, de mouvement et de repos des yeux. Les messages suivent l’heure de la journée ; les pauses naturelles, le verrouillage et la veille réinitialisent le compteur. La fin d’une séance et les actions sur les notes peuvent aussi afficher un bref retour. Activez ou désactivez ces rappels dans les réglages. Enregistrez une note modifiable pour une page web, une fenêtre ou le bureau et retrouvez-la en y revenant. Joignez une capture de fenêtre, gérez les notes dans l’étagère et programmez des rappels répétés d’une heure à trois jours, ou désactivez-les.',
        'Utilisez la position de la caméra ou choisissez un emplacement sur un bord de l’écran. La position personnalisée est conservée entre les modes. Les présentations compactes horizontales et verticales adaptent leur longueur aux icônes, tâches IA, téléchargements et médias, avec une option pour afficher plus d’informations. Choisissez une forme d’onde ou une lueur autour de la pochette ; la progression est aussi visible dans les présentations compactes et flottantes.',
        'Choisissez dans le catalogue enrichi d’animaux et de personnages, ou importez une image, une animation ou une vidéo compatible et nommez votre compagnon. Placez-le d’un côté de l’île et supprimez les compagnons importés dans les réglages. Animations de 30 secondes maximum, fichiers de 100 MB maximum.',
        'Enregistrez un écran, une fenêtre ou une zone avec son système, microphone et caméra facultatifs. Montez vidéos, sons, images et textes sur plusieurs pistes ; ajoutez animations, zooms et sous-titres avec un aperçu net. Choisissez le format original, 16:9, 9:16, 1:1 ou 4:3. Exportez vidéo, GIF, Live Photo ou audio ; certains formats nécessitent FFmpeg. Les propositions IA facultatives sont prévisualisées avant application.',
        'Capturez, épinglez ou assemblez des captures défilantes avec des raccourcis personnalisables. Surlignez, extrayez des zones d’image, arrondissez les coins et conservez les annotations à l’export. Reconnaissez et copiez du texte, traduisez-le puis copiez le résultat, ou exportez les tableaux reconnus en .xlsx. Rangez les captures dans l’étagère. Les réglages vérifient les conflits avec la dictée et les actions rapides.',
        'La détection des tâches Cursor est ajoutée, avec l’usage numérique et les quotas d’abonnement disponibles de Cursor et Muse Code ; les longues exécutions d’outils Cursor restent visibles. Les adresses IP disposent d’actions distinctes pour la recherche et l’ouverture du lien. Les conversions reconnaissent les unités monétaires mineures et le catalogue utilise Emoji 18.0.',
        'Réglez séparément le volume et la sourdine des apps qui diffusent du son. Nécessite macOS 14.4 ou ultérieur et l’autorisation d’enregistrement audio du système. Accessible dans les réglages, en dehors du carrousel de l’île. Consultez les états dans Réglages → Autorisations, lancez les demandes prises en charge ou ouvrez la page système correspondante. L’accueil initial utilise la même liste et indique les réglages manuels. Les totaux vocaux, la durée de dictée, la vitesse et le temps économisé figurent aussi sur le tableau de bord du clavier. Les nouvelles configurations activent les sons et les statistiques, avec des interrupteurs séparés. Choisissez des fichiers à joindre lors de la rédaction. Consultez les notes de version avant l’installation et après le redémarrage.',
      ],
    },
    eyebrow: 'Journal des modifications',
    title: 'Les changements de chaque version de zisla : nouveautés, améliorations et corrections.',
    lede: 'Les changements de chaque version de zisla : nouveautés, améliorations et corrections.',
    ariaLabel: 'historique des versions de zisla',
    releaseCountLabel: 'versions',
    latestLabel: 'dernière',
    shippedLabel: 'publié',
    latestBadge: 'Dernière',
    noteLabel: 'version',
    pagerAriaLabel: 'Pages du journal des modifications',
    pageLabel: 'Page {page}',
    prevPageLabel: 'Précédent',
    nextPageLabel: 'Suivant',
  },
  faq: {
    eyebrow: 'QUELQUES RÉPONSES NETTES',
    title: 'Questions fréquentes.',
    lede: 'Autorisations, confidentialité et compatibilité.',
    items: {
      audience: {
        question: 'À qui zisla s’adresse-t-il ?',
        answer:
          'Aux utilisateurs de Mac qui veulent réunir IA, médias, fichiers et agenda. Les écrans sans encoche sont pris en charge aussi.',
      },
      aiPrivacy: {
        question: 'zisla lit-il mes conversations avec l’IA ?',
        answer:
          'Non. Le suivi de l’état IA lit uniquement l’état des tâches, jamais le texte des invites ni des réponses.',
      },
      copyAssistant: {
        question: 'Les actions rapides ouvrent-elles ou envoient-elles ce que je copie ?',
        answer:
          'Non. Une fois activé, la reconnaissance et l’aperçu se font entièrement sur votre Mac, et zisla n’exécute une étape qu’après votre clic ou votre raccourci.',
      },
      permissions: {
        question: 'De quelles autorisations système zisla a-t-il besoin ?',
        answer: '<p>Réglages → Autorisations regroupe les états, les demandes et les liens vers les Réglages Système. Certaines autorisations nécessitent une configuration manuelle. Vous choisissez les demandes à lancer ; l’accueil initial propose aussi ces commandes.</p><p>L’enregistrement de l’écran et du son système, le microphone et la caméra servent aux captures, à l’enregistrement, au mixeur et au miroir selon la fonction. La dictée utilise aussi la reconnaissance vocale. Calendriers, Rappels, Localisation, Bluetooth et Automatisation servent aux fonctions associées. Ajouter une ville météo manuellement ne nécessite pas la localisation.</p><p>Les nouvelles configurations activent sons du clavier et statistiques, désactivables séparément. La surveillance de l’entrée est nécessaire pour les événements globaux. Les statistiques gardent uniquement comptes, codes de touches, dates et noms d’apps, jamais le texte saisi. L’accessibilité sert à l’insertion, aux gestes, au nettoyage et aux fenêtres.</p><p>L’accès complet au disque peut être nécessaire pour l’index local du courrier et l’historique Temps d’écran des bilans quotidiens. Le sélecteur de fichiers accorde l’accès au dossier choisi. Désactivez les fonctions dans zisla ou révoquez les autorisations dans Réglages Système → Confidentialité et sécurité.</p>',
      },
      localVoice: {
        question: 'Comment utiliser un modèle local pour corriger une transcription vocale ?',
        answer: `
      <p>Ollama, LM Studio et les autres services locaux compatibles avec OpenAI sont pris en charge.</p>
      <ol>
        <li>Téléchargez ou chargez le modèle souhaité dans votre application de modèles locaux, puis démarrez son service.</li>
        <li>Ouvrez Réglages → Voix → Modèles locaux, ajoutez et activez une configuration, choisissez Ollama ou LM Studio, puis saisissez l’URL du service. Pour un autre service compatible avec OpenAI, choisissez également LM Studio. Laissez API Key vide si le service ne demande pas d’authentification.</li>
        <li>Sélectionnez un modèle détecté automatiquement, puis choisissez cette configuration dans Modèle d'organisation vocale → Utiliser le modèle.</li>
      </ol>
      <p>zisla suggère un modèle Gemma 4 QAT selon votre puce et la mémoire vive totale. Le modèle recommandé n’est ni téléchargé ni chargé automatiquement.</p>
    `.trim(),
      },
      network: {
        question: 'zisla se connecte-t-il à Internet ?',
        answer:
          'La météo, la vérification signée des mises à jour, les téléchargements que vous lancez et la mise en forme vocale distante facultative utilisent le réseau au besoin. Si les paroles synchronisées manquent, le titre et l’artiste actuels sont envoyés à LRCLIB ; sans résultat correspondant, l’application consulte aussi NetEase Cloud Music, Kuwo Music, Kugou Music et QQ Music pour obtenir les paroles et les crédits complets des artistes. La détection des liens du presse-papiers se fait entièrement sur votre Mac et ne lance jamais de téléchargement d’elle-même. Le modèle local corrige le texte après la transcription ; la reconnaissance vocale Apple peut toujours utiliser le réseau, selon la langue et la prise en charge du système. Le suivi activé des quotas IA interroge aussi les services des fournisseurs sélectionnés.',
      },
      multiDisplay: {
        question: 'zisla prend-il en charge plusieurs écrans ?',
        answer:
          'Oui : plusieurs écrans, les Spaces et les apps en plein écran classique, et l’ouverture ne prend jamais le focus. Lorsque le navigateur est en plein écran, survolez l’îlot pour le déployer dans le même espace. Lorsque plusieurs écrans sont connectés, Réglages → Général → Modes des écrans permet de choisir pour chaque écran le mode Dynamic Island (position de la caméra ou personnalisée), le mode encoche ou le masquage. Avec un seul écran, ce réglage est masqué et l’apparence globale s’applique ; la reconnexion rétablit la configuration de chaque écran. Le déploiement, les actions rapides, l’enregistrement et les messages temporaires remplacent uniquement l’îlot de leur écran. Vous pouvez choisir les écrans qui affichent les notifications d’activité. Pour chaque écran affichant l’îlot, choisissez séparément le matériau replié : noir, verre dépoli ou Liquid Glass. Les écrans sans choix individuel utilisent le matériau global.',
      },
      intel: {
        question: 'Puis-je l’utiliser sur un Mac Intel ?',
        answer:
          'Une version pour machines Intel peut exister, mais la compatibilité n’est pas garantie. Les Mac Apple silicon sont la configuration prise en charge aujourd’hui.',
      },
      storage: {
        question: 'Où zisla stocke-t-il ses données ?',
        answer:
          'Les données locales se trouvent dans ~/Library/Application Support/zisla/. Les statistiques de saisie sont conservées à part dans ~/Library/Application Support/zisla/typing-stats.sqlite3. Les notes rapides utilisent l’app Notes du système. Réglages → Emplacement de sauvegarde propose des dossiers indépendants pour les téléchargements, les outils PDF et image, les captures, les enregistrements, les actions rapides et les bilans quotidiens. La mise à jour conserve les emplacements déjà choisis ; chaque dossier peut ensuite être modifié séparément. Rétablissez tous les dossiers d’enregistrement par défaut en une seule action.',
      },
    },
  },
  developers: {
    eyebrow: 'OPEN SOURCE PAR DÉFAUT',
    title: 'Ressources pour développeurs.',
    lede: 'Sous licence PolyForm Noncommercial 1.0.0 : usage non commercial uniquement, telle quelle ou compilée depuis les sources.',
    docs: {
      macos: {
        title: 'Guide de développement macOS',
        description: 'Fonctions, compilation, tests et capture CPU/CPI, mémoire, réseau, disque et threads en JSONL pour débogage/version officielle',
      },
      architecture: {
        title: 'Architecture et performances',
        description: 'Déclenchement en haut de l’écran, fenêtres et performances',
      },
      cli: { title: 'Intégration CLI', description: 'Commandes et champs de zislactl' },
      releasing: {
        title: 'Signature et publication',
        description: 'Signature, notarisation et processus de publication',
      },
      contributing: {
        title: 'Guide de contribution',
        description: 'Environnement, branches, commits et exigences des pull requests',
      },
    },
    quickStartMono: 'DÉMARRAGE RAPIDE / SOURCES',
    quickStartHeading: 'Lancez depuis les sources, ou reliez vos propres tâches.',
    copyRunCommandAriaLabel: 'Copier la commande de lancement depuis les sources',
    githubRepoLabel: 'Dépôt GitHub',
    giteeRepoLabel: 'Dépôt Gitee',
    checksumLabel: 'SHA-256',
    performancePoints: [
      'Prend en charge plusieurs écrans, les Spaces et les apps en plein écran classique ; l’ouverture n’active jamais l’app et ne prend pas le focus',
      "Utilise un fond opaque lorsque « Réduire la transparence » est activé",
      'Liquid Glass sur macOS 26 et versions ultérieures, avec repli automatique sur les matériaux natifs sur macOS 14 et 15',
    ],
  },
  film: {
    title: "Film de présentation",
    videoAriaLabel: "Film de présentation de zisla",
    openVideoLabel: "Ouvrir la vidéo",
    playbackError: "Impossible de lire la vidéo.",
    musicLabel: "Musique",
    excerptLabel: "Extrait",
  },
  footer: {
    brandHomeAriaLabel: 'Retour à l’accueil de zisla',
    previewChannelLabel: 'Canal Preview',
    tagline: 'Open source, natif, et sous votre contrôle.',
  },
  pageLoadError: { message: "Cette page n’a pas pu être chargée. Rechargez-la pour réessayer.", reloadLabel: "Recharger" },
  common: {
    copyCommandTitle: 'Copier la commande',
    copiedAriaLabel: 'Copié',
  },
  toast: {
    runCommandCopied: 'Commande de lancement copiée',
    zislactlCopied: 'Commande zislactl copiée',
    brewCommandCopied: 'Commande d\'installation Homebrew copiée',
  },
};
