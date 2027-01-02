# Référence d'intégration de `zislactl`

**Français** | [Langues de la documentation](../../../README.md)

`zislactl` est le protocole local partagé d'état pour les outils d'IA, scripts et tâches de CI intégrés à zisla. Il écrit l'état des tâches, l'utilisation et les notifications comme données structurées et les conserve dans des transactions SQLite pour éviter les écritures partielles. Ce document définit les fournisseurs, commandes et contraintes de champs stables.

## Principes de conception

- L'état est écrit localement et n'envoie jamais les invites, le contenu des réponses ou les identifiants.
- Les mises à jour d'un même ID de tâche sont idempotentes ; les lecteurs voient l'état complet validé de la base.
- Les noms de fournisseurs acceptent des alias de compatibilité mais sont conservés sous leur valeur canonique.

## Persistance locale et limites JSON

Les tâches, utilisations et notifications résident dans `~/Library/Application Support/zisla/ai-state.sqlite`. Les écritures utilisent des transactions SQLite ; le protocole actuel n'écrit pas `ai-state.json`. Effacer les tâches conserve l'historique d'utilisation.

`zislactl` accepte les options de ligne de commande documentées et `list` imprime du texte ligne par ligne. Les intégrations et la configuration utilisent toujours du JSON structuré, y compris les sessions JSON/JSONL des outils externes et l'encodage/décodage JSON des réglages, selon leurs propres règles d'analyse. La CLI elle-même utilise des arguments, une sortie texte et une persistance SQLite.

## Fournisseurs

| Valeur | Alias |
| --- | --- |
| `claude` | `claude-code`, `claude-cli`, `claude-desktop` |
| `codex` | `openai-codex`, `codex-cli`, `codex-desktop` |
| `gemini` | `google-gemini`, `gemini-cli`, `gemini-code-assist` |
| `grok` | `grok-cli`, `xai` |
| `gpt` | `openai`, `chatgpt`, `openai-gpt` |
| `copilot` | `github-copilot`, `copilot-cli`, `copilot-chat` |
| `kimi` | `kimi-code`, `kimi-code-cli`, `kimi-vscode` |
| `qwen` | `tongyi`, `qwen-code`, `qwen-code-cli`, `qwen-vscode` |
| `coder` | `qoder`, `qoder-cli`, `qoderwork`, `qoderwork-cn`, `qoderwake`, `qwen-coder` |
| `zcode` | `z-code`, `zcode-cli`, `zcode-desktop`, `glm`, `glm-coding`, `z-ai`, `z.ai` |
| `trae` | `trae-work`, `traework`, `trae-solo`, `trae-cn` |
| `opencode` | `open-code`, `open_code` |
| `pi` | `pi-coding`, `pi-coding-agent`, `pi-cli`, `pi-agent` |
| `harness` | `harnext`, `harnext-cli`, `harness-cli` |
| `doubao` | `豆包` |
| `delta` | `delta-app`, `delta-desktop`, `zed-delta` |
| `orca` | `orca-desktop`, `orca-ide` |
| `workbuddy` | `workbuddy-desktop` |
| `workbuddy-ai` | `workbuddyai`, `workbuddy ai` |

WorkBuddy et WorkBuddy AI sont des produits distincts pour les marchés national/international,
et non des versions ancienne/récente d'un même client. Leurs fournisseurs canoniques, stockages, icônes
et liens profonds doivent rester séparés. Les anciens enregistrements WorkBuddy utilisant `harness` restent lisibles ;
ce fournisseur n'est ni renommé ni migré globalement. Les ID de notification d'activité WorkBuddy utilisent
une séparation explicite fournisseur/tâche (`ai-active-workbuddy:<id>` ou `ai-active-workbuddy-ai:<id>`),
afin qu'une tâche WorkBuddy manuelle dont l'ID commence par `ai-` ne soit pas confondue avec WorkBuddy AI.

La surveillance IA affiche les bots de Rakazo Desktop en cours d’exécution. Zisla lit les métadonnées de tokens enregistrées dans la base PostgreSQL native de `~/Library/Application Support/Rakazo/stack` même si l’application de bureau est fermée. Le coût en tokens est attribué à `pi`, inclut les lectures et écritures de cache et les tokens mesurés restent pris en compte même si leur coût est estimé. Grok Build : lit les compteurs par tour `turn_completed` dans `~/.grok/sessions/**/updates.jsonl`, tout en conservant la prise en charge des anciens rapports cumulés. Les dates et modèles d’origine sont conservés sans doublons après une nouvelle analyse ou un redémarrage.

### Détection automatique de Delta, Orca, WorkBuddy et WorkBuddy AI

- Delta : lit les métadonnées indexées des fils en diffusion depuis `Library/Application Support/Delta/user_*/data.sqlite`
  et l'ancienne base racine. Les fils archivés, inactifs et périmés sont exclus. L'utilisation numérique provient
  du registre `app_model_usage_daily` de Delta, lectures et écritures de cache comprises. Une version sans
  ce registre ne rapporte aucune utilisation automatique ; elle ne déduit pas les comptes des conversations.
- Orca : lit les instantanés locaux `agent-hooks/last-status.json` et l'état actuel des tours de conversation structurée
  depuis `agent-session-journal.db`, y compris les dossiers de profils et les enregistrements v1/v2/v3.
  Les révisions les plus élevées et l'ordre original des tours sont respectés. Les sessions terminées, expirées, distantes
  et limitées à l'identité sont exclues. Les chemins de transcription de référence et les dossiers de compte Claude/Codex
  épinglés contribuent aussi aux tokens. Ces échantillons conservent le fournisseur CLI sous-jacent et
  l'identité de l'événement, empêchant un second comptage par le détecteur CLI habituel. Les caches d'utilisation
  globaux de la machine d'Orca ne sont volontairement pas importés comme utilisation supplémentaire.
- WorkBuddy : lit sa propre base `~/.workbuddy/workbuddy.db` avec le fournisseur `workbuddy`,
  l'icône WorkBuddy et les liens `workbuddy://chat/<id>`. Il n'inspecte pas le stockage de WorkBuddy AI.
- WorkBuddy AI : lit l'état des sessions, les titres, le modèle et les horodatages depuis
  `~/.workbuddy-ai/workbuddy.db`, indépendamment de `~/.workbuddy/workbuddy.db` de WorkBuddy.
  Les sessions terminées, supprimées et périmées sont exclues ; la valeur la plus récente entre `updated_at` et
  `last_activity_at` garde les longues sessions visibles. Les tâches utilisent le fournisseur `workbuddy-ai`,
  l'icône WorkBuddy AI et les liens `workbuddy-ai://chat/<id>`. L'intégration détecte seulement les sessions :
  `session_usage.used` représente l'occupation du contexte et les crédits ne sont pas une utilisation USD/tokens ;
  aucun n'est donc importé comme tokens facturés. L'utilisation numérique manuelle peut être signalée par `zislactl usage`.
- Toutes les intégrations sont en lecture seule et au mieux des données disponibles ; un stockage absent ou incompatible ne renvoie rien.
  Elles n'interrogent ni les contenus répliqués des fils Delta ni les messages du journal Orca. Utilisez `zislactl usage`
  pour les outils ou versions qui n'exposent pas d'utilisation numérique enregistrée.

## Syntaxe des options

- Écrivez une option sous la forme `--key value` ou `--key=value`. Chaque option ne peut apparaître qu'une fois par commande ; une répétition est une erreur d'utilisation, code de sortie 64.
- Une valeur peut commencer par `--`, comme `--detail --verbose`. Exception : un indicateur de la même commande, `--failed` pour `finish` ou `--queued` pour `update`, n'est jamais pris comme valeur. Une variable vide non entre guillemets dans `--detail $DETAIL --failed` marque donc toujours la tâche comme échouée. Pour transmettre cette valeur littérale, utilisez `--detail=--failed`.
- `--failed` et `--queued` sont des indicateurs. Seuls, ils signifient vrai ; `--failed=false` ou `--failed false`, de même pour `--queued`, les désactivent. Toute autre valeur est une erreur d'utilisation.

## `update`

Crée ou remplace une tâche portant le même `id`.

```text
zislactl update --id <id> --provider <provider> --title <title>
  [--progress <0-100>] [--detail <text>] [--pid <process PID>]
  [--status <running|queued|blocked|error>] [--queued]
```

- Sans `--progress`, l'interface affiche une progression indéterminée.
- `--pid` est facultatif et doit être fourni seulement si l'appelant peut identifier le processus de la tâche.
- `--status` signale explicitement l'exécution, la mise en file, l'attente d'une action utilisateur ou une erreur pendant l'exécution.
- `--queued` est un alias de `--status queued` ; sans état explicite, la tâche est en cours. Un `--status` explicite a priorité sur `--queued`.

## `finish`

```text
zislactl finish --id <id> [--failed] [--detail <text>]
```

Les tâches réussies passent à 100 % ; celles qui échouent conservent leur dernière progression.

## `remove`

```text
zislactl remove --id <id>
```

Quitte avec le code 65 lorsque la tâche n'existe pas.

## `clear`

```text
zislactl clear
```

Efface les tâches en conservant l'historique d'utilisation et les notifications.

## `list`

```text
zislactl list
```

Imprime l'état actuel de la tâche, le fournisseur, le titre et le pourcentage, une ligne à la fois.

## `usage`

```text
zislactl usage --provider <provider>
  --input-tokens <n> --output-tokens <n>
  [--cost <USD>] [--model <model>] [--timestamp <Unix seconds>]
```

L'utilisation alimente le graphique sur 12 heures et la carte thermique 7x24.

## `notify`

```text
zislactl notify --title <title>
  [--detail <text>]
  [--kind <info|success|warning|error>]
  [--side <left|right>]
```

La nouvelle notification apparaît du côté choisi et suspend sa fermeture automatique pendant le survol.

## `message`

Envoie une notification de message des deux côtés de l'îlot : le côté gauche affiche le logo et l'expéditeur, le côté droit fait défiler le contenu.

```text
zislactl message --app <app> --sender <sender> --content <content>
  [--app-bundle-id <bundle id>]
```

Exemple :

```bash
zislactl message \
  --app "Messages" \
  --sender "Alice" \
  --content "Meet in the conference room at 7 PM" \
  --app-bundle-id com.apple.MobileSMS
```

- `--app`, `--sender` et `--content` sont requis ; `--app-bundle-id` est facultatif et aide à trouver l'icône de l'application installée.
- Les sauts de ligne et espaces superflus sont regroupés et le contenu est tronqué à environ 48 caractères avec des points de suspension.
- Une seule transaction SQLite conserve les deux entrées `IslandNotice` sans changer le comportement existant de `notify`.

## `card-update` / `card-list` / `card-remove`

Les cartes d’état envoyées via zislactl apparaissent directement dans l’onglet Accueil de l’îlot, avec une action rapide facultative.

```text
zislactl card-update --id <id> --title <title> --value <value>
  [--status <text>] [--ttl <1-604800 seconds>]
  [--open-https <URL> | --copy-ssh-target <[user@]host> |
   --copy-ssh-command <[user@]host> | --stop-tcp-port <1-65535>]
zislactl card-list
zislactl card-remove --id <id>
```

Une mise à jour remplace tous les champs du même identifiant. Celui-ci commence par une lettre ou un chiffre ASCII et peut contenir `.`, `_` et `-`, sur 64 octets au maximum. Le titre et la valeur occupent chacun une ligne de 256 octets au maximum. L’état facultatif est limité à 128 octets. Jusqu’à 32 cartes peuvent être actives. `--ttl` fixe la durée à compter de la mise à jour en secondes entières. Sans ce paramètre, la carte reste visible jusqu’à son retrait. `card-list` imprime un objet JSON par carte active, avec `expiresAt` en secondes Unix si cette valeur existe. `card-remove` renvoie 65 si l’identifiant est inconnu.

Chaque carte accepte une action facultative. Un clic peut ouvrir un lien HTTPS dans le navigateur par défaut ou copier `[user@]host` ou `ssh [user@]host` dans le presse-papiers. Une action TCP affiche le processus et demande une confirmation. Zisla envoie `SIGTERM` uniquement s’il vérifie qu’un seul processus écoute, qu’il appartient à votre compte et que son identité correspond toujours. Lancez `zislactl` sur le Mac qui exécute Zisla.

L’exemple affiche une vérification en attente pour une PR GitHub. Remplacez OWNER et REPO par le propriétaire et le nom du dépôt.

```bash
zislactl card-update --id github-pr-53 --title "GitHub PR #53" \
  --value "2/3" --status "Checks pending" --ttl 600 \
  --open-https https://github.com/OWNER/REPO/pull/53/checks
```

## `live-activity` (SDK local d’activités en direct)

Les activités en direct utilisent le schéma JSON versionné `schemaVersion: 1` (16 KiB max. par requête, 32 entrées actives max.) et s’affichent dans l’onglet Accueil de l’île, avec projection optionnelle sur l’île repliée (`--show-in-collapsed`).

```text
zislactl live-activity push|update --id <id> --source <source> --title <title> --value <value>
  [--subtitle <text>] [--symbol <SF Symbol>] [--progress <0-1>]
  [--tone <neutral|info|success|warning|error>] [--ttl <1-604800>]
  [--priority <-1000..1000>] [--show-in-collapsed] [--action-url <URL>]
zislactl live-activity remove --id <id>
zislactl live-activity list
```

- `zislactl` se connecte d’abord à `~/Library/Application Support/zisla/live-activity.sock` (`0600`, protégé contre les liens symboliques) et se replie proprement sur SQLite lorsque Zisla est arrêté. `zislactl` est intégré dans `Contents/Helpers/zislactl` : l’appeler depuis `zisla-debug.app` cible automatiquement `~/Library/Application Support/zisla-debug/` ; définissez `ZISLA_DEBUG=1` avec un binaire autonome.
- `push` crée ou remplace l’activité ; `update` remplace un ID existant (code `65` s’il est absent) ; `remove` supprime un ID existant (code `65` s’il est absent) ; `list` affiche des JSON Lines triées par priorité et récence.
- `actionURL` autorise uniquement `https`, `http` ou les routes `zisla://` approuvées (`home`, `dashboard`, `settings`, `plugins`, `module`, `open`) sans identifiants, barres obliques inverses, espaces, traversée de chemin ni caractères de contrôle.
- L’extension officielle **Activité en direct** (`dev.zisla.live-activity`, catégorie Développement) est **désactivée par défaut** et doit être activée dans Réglages → Extensions avant le démarrage du socket ou du serveur HTTP. L’API HTTP JSON optionnelle sur `127.0.0.1` est également **désactivée par défaut** et s’active dans Réglages → Extensions → Activité en direct. Toutes les routes (`GET /v1/live-activities`, `POST /v1/live-activities`, `PUT /v1/live-activities/<id>`, `DELETE /v1/live-activities/<id>`) exigent `Authorization: Bearer <token>` vérifié en temps constant avec le jeton renouvelable `0600` situé dans `~/Library/Application Support/zisla/live-activity.token`, valident l’en-tête `Host`, limitent le corps à 16 KiB (`413` si chunked ou trop grand) et appliquent des limites de concurrence et de débit.

## `response-poll` / `response-wait` / `response-clear`

L’option « Approbation et réponse rapide IA dans l’îlot » (Réglages → IA) est désactivée par défaut. Une fois activée, les tâches IA en attente (`blocked`) affichent Autoriser, Refuser et une réponse rapide qui placent une réponse structurée en file locale pour les hooks `zislactl`, sans lire les invites ni les réponses.

```text
zislactl response-poll [--id <id>] [--provider <provider>] [--since <Unix seconds>] [--consume]
zislactl response-wait (--id <id> | --provider <provider>) [--timeout <1-3600>] [--since <Unix seconds>]
zislactl response-clear [--id <id>] [--provider <provider>]
```

Les réponses sont stockées dans SQLite (`task_responses`, limité aux 256 plus récentes) et affichées en JSON Lines avec `createdAt` en secondes Unix, `decision` (`allow|deny|reply`) et un `message` optionnel jusqu’à 4096 octets. `--consume` consomme les entrées de façon atomique ; `response-wait` renvoie le code `75` en cas de délai dépassé.

```bash
zislactl update --id build-42 --provider gemini --title "Deploy" --status blocked
zislactl response-wait --id build-42 --timeout 120
zislactl response-wait --provider cursor --timeout 120
```

## Codes de sortie

| Code | Signification |
| --- | --- |
| `0` | Réussite |
| `64` | Argument ou sous-commande invalide |
| `65` | Erreur de données, tâche absente ou base corrompue |
| `70` | Erreur du système de fichiers ou autre erreur d'exécution |
| `75` | Délai dépassé en attendant une réponse de tâche |
