# Skald — application mobile

Application Flutter (Android et iOS) qui sert à **régler l'insigne Skald en
Bluetooth** : lui donner le Wi-Fi, l'adresse du serveur et son jeton, voir son
état, lancer l'envoi des enregistrements.

Elle ne transporte et ne lit jamais d'audio : les enregistrements partent de
l'insigne vers le serveur en Wi-Fi. Le contrat Bluetooth est décrit dans
[`../docs/protocole.md`](../docs/protocole.md), section 3.

## Ce que fait l'application

1. **Recherche** — explique comment mettre l'insigne en mode réglage, puis
   liste les insignes `Skald-XXXX` trouvés.
2. **Insigne** — affiche l'état relu toutes les 2 secondes (état, batterie,
   enregistrements en attente, résultat du test de connexion), envoie les
   réglages, lance la synchronisation, réinitialise les réglages.

À chaque connexion, l'application règle l'horloge de l'insigne.

## Vie privée

- Aucune donnée ne quitte le téléphone : l'application ne parle qu'à
  l'insigne, en Bluetooth. La version publiée ne demande même pas l'accès à
  Internet (seule la version de développement le demande, pour les outils
  Flutter).
- Rien n'est enregistré sur le téléphone : ni le mot de passe du Wi-Fi, ni le
  jeton, ni l'adresse du serveur.
- L'app installée n'envoie rien à personne : ni télémétrie, ni service tiers. Elle ne
  demande même pas l'accès à Internet. (La **compilation** Android, elle, envoie un
  signal à l'éditeur du greffon Bluetooth : voir
  [Dépendance Bluetooth](#dépendance-bluetooth--une-licence-à-connaître).)

## Prérequis

- [Flutter](https://docs.flutter.dev/get-started/install) stable 3.50.1
  (Dart 3.14) ou plus récent.
- Pour Android : Android Studio ou le SDK Android. L'application demande
  Android 7.0 au minimum.
- Pour iOS : un Mac avec Xcode. L'application demande iOS 15 au minimum.
- **Un vrai téléphone** : les émulateurs Android et le simulateur iOS n'ont pas
  de Bluetooth basse consommation.

## Lancer l'application

```sh
flutter pub get
flutter run
```

## Compiler

### Android

```sh
flutter build apk          # fichier à installer directement
flutter build appbundle    # fichier destiné au Play Store
```

La signature de publication n'est pas configurée : le projet signe avec la clé
de développement, comme le modèle Flutter d'origine. Voir
[la documentation Flutter](https://docs.flutter.dev/deployment/android#sign-the-app)
avant toute diffusion.

### iOS

```sh
flutter build ipa
```

Il faut d'abord choisir une équipe de signature dans Xcode
(`ios/Runner.xcworkspace`, cible Runner, onglet « Signing & Capabilities »).

L'identifiant de l'application est `org.combadge.skald` sur les deux systèmes.

## Tests

```sh
flutter analyze
flutter test
```

Les tests n'ont besoin ni de téléphone ni d'insigne : le Bluetooth y est
remplacé par un double (`test/fakes.dart`).

| Fichier | Ce qu'il vérifie |
|---|---|
| `test/protocol_test.dart` | UUID, décodage de l'état, encodage des réglages, commandes |
| `test/config_validation_test.dart` | champs requis, adresse du serveur, limite de 500 octets |
| `test/texts_test.dart` | traduction en clair du champ `link`, des états et des erreurs |
| `test/search_screen_test.dart` | recherche, Bluetooth éteint, autorisation refusée, aucun insigne, parcours complet |
| `test/badge_screen_test.dart` | affichage de l'état, envoi des réglages, synchronisation, réinitialisation, perte de connexion |

## Organisation du code

Le code tient dans `lib/`, sans gestionnaire d'état : chaque écran est un
`StatefulWidget`.

| Fichier | Rôle |
|---|---|
| `protocol.dart` | le contrat Bluetooth : UUID, JSON d'état, JSON de réglages, commandes |
| `config_validation.dart` | validation du formulaire de réglages |
| `texts.dart` | traduction en clair des valeurs du protocole et des erreurs |
| `skald_device.dart` | interfaces `SkaldBluetooth` et `SkaldDevice`, qui isolent le Bluetooth |
| `ble_skald_device.dart` | leur implémentation réelle, seul fichier qui utilise `flutter_blue_plus` |
| `search_screen.dart` | écran de recherche |
| `badge_screen.dart` | écran de l'insigne |
| `widgets.dart` | petits composants partagés |
| `main.dart` | point d'entrée et thème |

## Accessibilité

Vérifié automatiquement par les tests, en thème clair et en thème sombre :

- cibles tactiles d'au moins 48 dp et éléments actionnables tous nommés ;
- contraste des textes (seuil AA) ;
- texte système à 200 % sur un écran de 320 dp de large : aucun débordement,
  aucun texte tronqué ;
- champs de formulaire nommés, titres de section balisés, messages et résultat
  du test de connexion annoncés aux lecteurs d'écran.

Choix de conception :

- un état n'est jamais porté par la seule couleur : toujours une icône et un
  texte ;
- chaque message d'erreur dit quoi faire ;
- les libellés des champs sont au-dessus des champs, donc toujours visibles et
  jamais tronqués ;
- après une saisie invalide, le curseur va dans le premier champ en erreur ;
- la demande d'autorisation Bluetooth n'arrive qu'après l'explication, quand
  on lance la recherche.

Reste à vérifier à la main sur de vrais téléphones : le parcours complet avec
TalkBack et VoiceOver.

## Dépendance Bluetooth : une licence à connaître

L'app utilise `flutter_blue_plus` en version 2 (2.3.16 au moment de la mise à jour),
la branche maintenue du greffon. Deux conséquences, à connaître avant de compiler et
surtout avant de distribuer l'app.

### Le greffon n'est pas un logiciel libre

Depuis sa version 2, il est publié sous la « FlutterBluePlus License » :

| Usage | Condition |
|---|---|
| Personnel, association déclarée, établissement d'enseignement | gratuit |
| Par ou pour une structure à but lucratif, **développement et essais compris** | licence commerciale payante, à acheter auprès de l'éditeur du greffon |

Le code de Skald reste sous licence MIT, mais **cette licence ne couvre pas le greffon** :
quiconque compile l'app doit respecter celle du greffon pour son propre usage.

Le régime est déclaré dans le code, en tête de `lib/ble_skald_device.dart` :

```dart
const _fbpLicense = License.nonprofit;
```

Il est réglé sur l'usage non lucratif. Si l'app est utilisée dans un cadre
professionnel, achetez la licence puis remplacez cette valeur par `License.commercial`.
En cas de doute sur votre situation, lisez le texte complet de la licence (fichier
`LICENSE` du greffon) : ce README n'est pas un avis juridique.

### Un signal est envoyé à l'éditeur à chaque compilation Android

Le script de compilation du greffon (`license_ping.gradle`) envoie à son éditeur, à
chaque compilation Android : l'identifiant de l'application (`org.combadge.skald`),
son nom, sa version, la version du greffon et la date du jour.

- Cela concerne **la machine qui compile**, pas le téléphone : je n'ai trouvé aucun
  envoi de ce genre dans le code du greffon exécuté par l'app. Les données de
  l'utilisateur et de l'insigne ne sont pas concernées.
- La compilation aboutit même si l'envoi échoue (machine hors ligne, par exemple).
- Je n'ai pas trouvé d'équivalent dans la partie iOS du greffon.

Le principe « aucune télémétrie » de la plateforme reste donc vrai pour l'app
installée, mais plus tout à fait pour qui la compile.

### L'alternative écartée

La version 1.36.8 est la dernière sous licence BSD, sans signal à la compilation.
L'app l'a utilisée dans un premier temps ; elle a été abandonnée parce que cette
branche ne reçoit plus de correctifs. Tout le Bluetooth étant isolé dans
`lib/ble_skald_device.dart`, changer de greffon ne touche que ce fichier : pour
revenir en arrière, remettez `flutter_blue_plus: 1.36.8` dans `pubspec.yaml` et
retirez l'argument `license:` de l'appel à `connect`.

## Limites connues

- **Pas encore essayée sur un vrai insigne ni sur un vrai téléphone.** Les
  tests couvrent la logique et les écrans avec un Bluetooth simulé ;
  l'appairage, l'écriture longue et les autorisations système restent à
  valider en conditions réelles.
- Interface en français uniquement.
- Aucun réglage n'est mémorisé : le formulaire est vide à chaque connexion
  (il garde la saisie tant qu'on reste sur l'écran de l'insigne).
- Si le téléphone a gardé un ancien appairage que l'insigne a oublié,
  l'envoi des réglages échoue : il faut « oublier » l'insigne dans les
  réglages Bluetooth du téléphone, puis se reconnecter (l'application le
  rappelle dans son message d'erreur).
- Sur Android 11 et antérieurs, le système impose l'autorisation de
  localisation pour toute recherche Bluetooth. L'application n'utilise pas la
  position.
- L'icône de l'application est encore celle du modèle Flutter.
