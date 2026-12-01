# Skald — backend

Le serveur web de Skald. Il fait trois choses :

1. il **reçoit** en Wi-Fi les enregistrements envoyés par l'insigne (API « appareil ») ;
2. il les **fait transcrire et résumer** par le pipeline Python, à travers une file d'attente ;
3. il les **présente** dans une interface web : écoute, résumé, transcription, traduction.

Les échanges avec l'insigne et avec le pipeline suivent à la lettre
[`../docs/protocole.md`](../docs/protocole.md) (sections 1 et 2). Toute évolution
d'un échange commence par ce document.

**Technique :** Symfony 7.4, PHP ≥ 8.2, Doctrine ORM, PostgreSQL 16, Twig, Bootstrap 5
(compilé avec Webpack Encore et yarn), EasyAdmin 4, Symfony Messenger (file d'attente
en base de données : pas de Redis).

## Installation

Il faut PHP ≥ 8.2 (extensions `pdo_pgsql` et `intl`), Composer, Node.js avec yarn,
et un PostgreSQL 16.

```bash
composer install
yarn install
yarn build
```

Créez ensuite un fichier `.env.local` (jamais versionné) avec vos réglages, au minimum
l'accès à la base de données :

```dotenv
DATABASE_URL="postgresql://skald:motdepasse@127.0.0.1:5432/skald?serverVersion=16&charset=utf8"
```

Puis créez les tables et un premier compte :

```bash
php bin/console doctrine:migrations:migrate
php bin/console app:user:create vous@example.org --admin
```

La commande demande le mot de passe sans l'afficher (8 caractères au minimum). Il peut
aussi être donné en second argument. Sans `--admin`, le compte n'a pas accès à
l'administration.

## Lancement

Deux processus tournent en permanence : le serveur web et le « worker » qui traite
les enregistrements.

```bash
# Serveur web de développement
php -S 127.0.0.1:8080 -t public

# Worker : envoie les enregistrements en attente au pipeline
php bin/console messenger:consume async -vv
```

L'interface est alors sur <http://127.0.0.1:8080>. Pendant le développement,
`yarn watch` recompile les assets à chaque modification.

Sans insigne, le simulateur [`../tools/fake_badge.py`](../tools/fake_badge.py) envoie
un fichier WAV exactement comme le ferait l'insigne.

### En production

- Définissez `APP_ENV=prod` et un `APP_SECRET` aléatoire, lancez `yarn build`
  et `composer install --no-dev --optimize-autoloader`.
- Le worker doit être relancé automatiquement s'il s'arrête (systemd, Supervisor
  ou Docker) ; `--time-limit=3600` le fait redémarrer proprement chaque heure.
- Le serveur web et le worker doivent voir le **même dossier de stockage**.
- Servez le site en **HTTPS** : l'insigne y envoie de l'audio et un jeton.
- Un `Dockerfile` (FrankenPHP) construit une image qui sert aux deux processus.
  Il écoute en HTTP sur le port 80 ; voir ses commentaires pour le HTTPS.

## Variables d'environnement

Les valeurs par défaut sont dans `.env` (versionné, sans secret). Surchargez-les dans
`.env.local` ou par de vraies variables d'environnement.

| Variable | Rôle | Valeur par défaut |
|---|---|---|
| `APP_ENV` | `dev`, `prod` ou `test` | `dev` |
| `APP_SECRET` | Chaîne aléatoire propre à l'installation (obligatoire en production) | vide |
| `DATABASE_URL` | Connexion à PostgreSQL | base `skald` locale |
| `DEFAULT_URI` | Adresse publique du serveur, sans barre finale. Elle est affichée à la création d'un appareil pour être saisie dans l'app mobile : l'insigne doit pouvoir la joindre | `http://localhost:8080` |
| `MESSENGER_TRANSPORT_DSN` | File d'attente ; par défaut dans la base de données | `doctrine://default?auto_setup=0` |
| `SKALD_STORAGE_DIR` | Dossier des fichiers audio | `var/storage` |
| `SKALD_TRANSLATE_TO` | Langue de traduction des transcriptions (code ISO 639-1). Vide : pas de traduction | `fr` |
| `SKALD_TIMEZONE` | Fuseau horaire d'affichage des dates | `Europe/Paris` |
| `PIPELINE_URL` | Adresse du pipeline | `http://127.0.0.1:8000` |
| `PIPELINE_API_KEY` | Clé partagée avec le pipeline (la même des deux côtés) | `changez-moi` |
| `PIPELINE_TIMEOUT` | Attente maximale de la réponse du pipeline, en secondes | `1800` |

## Fonctionnement

### De l'insigne au résultat

1. Dans l'interface, page **Appareils**, on ajoute un appareil. Le **jeton** et l'adresse
   du serveur s'affichent une seule fois : on les saisit dans l'app mobile, qui les
   transmet à l'insigne. Le serveur ne conserve que l'empreinte SHA-256 du jeton.
2. L'insigne envoie l'audio par morceaux (`PUT /api/device/recordings/{id}/chunk`).
   Le serveur écrit directement un fichier WAV, sans jamais charger un morceau entier
   en mémoire. Après une coupure, l'insigne reprend là où le serveur s'est arrêté.
3. À la finalisation (`POST …/complete`), l'enregistrement passe « en attente » et un
   message `ProcessRecording` entre dans la file.
4. Le worker envoie le fichier au pipeline (`POST /v1/process`) et enregistre le résultat.

### Statuts d'un enregistrement

| Statut | Signification |
|---|---|
| Envoi en cours (`uploading`) | l'insigne n'a pas fini d'envoyer l'audio |
| En attente (`queued`) | dans la file, y compris entre deux essais |
| Traitement en cours (`processing`) | le pipeline travaille |
| Terminé (`done`) | transcription disponible |
| Échec (`failed`) | abandon ; le motif est affiché et le traitement peut être relancé |

Quand le pipeline échoue (panne, erreur 502), Messenger réessaie après 1, 5 puis
25 minutes, puis l'enregistrement passe en échec. Si le pipeline refuse la requête
(clé d'API invalide, fichier illisible), réessayer ne sert à rien : l'échec est immédiat.

### Où se trouve quoi

| Dossier | Contenu |
|---|---|
| `src/Controller/DeviceApiController.php` | l'API « appareil » |
| `src/Security/DeviceTokenAuthenticator.php` | l'authentification par jeton de l'insigne |
| `src/Service/AudioStorage.php` | l'écriture des fichiers WAV |
| `src/MessageHandler/` | l'appel au pipeline |
| `src/Controller/` | l'interface web (`RecordingController`, `DeviceController`) |
| `src/Controller/Admin/` | l'administration EasyAdmin, sous `/admin` |
| `templates/`, `assets/` | les pages Twig, les styles et le peu de JavaScript |

## Vie privée

- **Application privée.** Aucune page ne doit apparaître dans un moteur de recherche :
  chaque page porte `<meta name="robots" content="noindex, nofollow">`, chaque réponse
  l'en-tête `X-Robots-Tag: noindex`, et `public/robots.txt` interdit toute exploration.
- **Cloisonnement.** Un utilisateur ne voit et ne modifie que ses appareils et ses
  enregistrements. Ceux des autres répondent « 404 », comme s'ils n'existaient pas.
- **Droit à l'effacement.** Supprimer un enregistrement efface aussi son fichier audio,
  définitivement. Supprimer un utilisateur (dans l'administration) efface ses appareils,
  ses enregistrements et leurs fichiers audio.
- **Révoquer un appareil** invalide aussitôt son jeton. Les enregistrements déjà reçus
  restent à leur propriétaire.
- Les enregistrements ne quittent le serveur que vers le pipeline que vous avez configuré.

## Accessibilité et qualité

L'interface vise les bonnes pratiques OPQUAST et le niveau AA du RGAA : HTML sémantique,
un seul `h1` et un titre unique par page, lien d'évitement, formulaires étiquetés,
focus visible, contrastes vérifiés, statuts toujours écrits en toutes lettres, langue
indiquée sur les transcriptions et les traductions, animations réduites sur demande.

Tout fonctionne **sans JavaScript**. Le seul script (`assets/app.js`) est un confort :
un clic sur un horodatage de la transcription place le lecteur audio à cet instant ;
sans lui, le même lien ouvre l'audio à cet instant.

## Tests

```bash
php bin/phpunit
```

Les tests utilisent SQLite et un dossier de stockage temporaire dans `var/` : aucun
service à installer ni à démarrer. Le pipeline y est simulé. Ils couvrent le parcours
complet de l'API « appareil », le traitement (succès et échecs), le cloisonnement entre
utilisateurs et les pages de l'interface.

## Modifier le schéma de la base

Après avoir modifié une entité, générez la migration sur un PostgreSQL 16, relisez-la,
puis appliquez-la :

```bash
php bin/console doctrine:migrations:diff
php bin/console doctrine:migrations:migrate
```
