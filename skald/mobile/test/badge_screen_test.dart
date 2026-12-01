import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skald/badge_screen.dart';
import 'package:skald/protocol.dart';
import 'package:skald/skald_device.dart';

import 'fakes.dart';
import 'helpers.dart';

/// Le champ de saisie placé sous le libellé donné.
Finder field(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
  matching: find.byType(TextFormField),
);

void main() {
  late FakeSkaldDevice device;

  setUp(() => device = FakeSkaldDevice());

  Future<void> openScreen(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
  }) async {
    await tester.pumpWidget(
      testApp(BadgeScreen(device: device), brightness: brightness),
    );
    await tester.pump();
  }

  /// Attend la prochaine relecture de l'état.
  Future<void> waitForNextStatus(WidgetTester tester) async {
    await tester.pump(statusPollInterval);
    await tester.pump();
  }

  Future<void> fillForm(
    WidgetTester tester, {
    String ssid = 'MaBox',
    String password = 'motdepasse',
    String url = 'https://skald.example.org',
    String token = 'abc123',
  }) async {
    await tester.enterText(field('Nom du Wi-Fi'), ssid);
    await tester.enterText(field('Mot de passe du Wi-Fi'), password);
    await tester.enterText(field('Adresse du serveur'), url);
    await tester.enterText(field('Jeton'), token);
  }

  Future<void> sendConfig(WidgetTester tester) async {
    await tapVisible(tester, find.text("Envoyer les réglages à l'insigne"));
    await tester.pump();
  }

  group('connexion', () {
    testWidgets("règle d'abord l'horloge de l'insigne", (tester) async {
      final before = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      await openScreen(tester);

      expect(device.commands, hasLength(1));
      final match = RegExp(r'^time=(\d+)$').firstMatch(device.commands.single);
      expect(match, isNotNull);
      expect(int.parse(match!.group(1)!), greaterThanOrEqualTo(before));
    });

    testWidgets("déconnecte l'insigne en quittant l'écran", (tester) async {
      await openScreen(tester);

      await tester.pumpWidget(testApp(const SizedBox()));

      expect(device.disconnectCalled, isTrue);
    });
  });

  group('état', () {
    testWidgets("affiche l'état lu sur l'insigne", (tester) async {
      await openScreen(tester);

      expect(find.text('État de Skald-A1B2'), findsOneWidget);
      expect(find.text('Mode réglage'), findsOneWidget);
      expect(find.text('Batterie\u00A0: 87\u00A0%'), findsOneWidget);
      expect(find.text('2 enregistrements en attente'), findsOneWidget);
      expect(find.text('Insigne configuré'), findsOneWidget);
      expect(find.text('Connexion réussie'), findsOneWidget);
      expect(find.text('Version du firmware\u00A0: 1.0.0'), findsOneWidget);
    });

    testWidgets("relit l'état toutes les 2 secondes", (tester) async {
      await openScreen(tester);

      device.status = statusWith(battery: 86, pending: 0);
      await tester.pump(const Duration(milliseconds: 1900));
      expect(find.text('Batterie\u00A0: 87\u00A0%'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('Batterie\u00A0: 86\u00A0%'), findsOneWidget);
      expect(find.text('Aucun enregistrement en attente'), findsOneWidget);
    });

    for (final (link, label) in [
      ('unknown', 'Connexion pas encore testée'),
      ('testing', 'Test de connexion en cours…'),
      ('ok', 'Connexion réussie'),
      ('wifi_fail', 'Wi-Fi injoignable ou mot de passe incorrect'),
      ('server_fail', 'Serveur injoignable'),
      ('auth_fail', 'Jeton refusé'),
    ]) {
      testWidgets('affiche « $label » pour link=$link', (tester) async {
        device.status = statusWith(link: link);
        await openScreen(tester);

        expect(find.text(label), findsOneWidget);
      });
    }

    testWidgets('un échec du test dit quoi faire', (tester) async {
      device.status = statusWith(link: 'auth_fail');
      await openScreen(tester);

      expect(find.textContaining('Vérifiez le jeton'), findsOneWidget);
    });

    testWidgets('signale un insigne pas encore configuré', (tester) async {
      device.status = statusWith(provisioned: false, link: 'unknown');
      await openScreen(tester);

      expect(find.text('Insigne pas encore configuré'), findsOneWidget);
    });

    testWidgets('signale un état illisible, puis se rétablit', (tester) async {
      device.statusError = SkaldError.invalidStatus;
      await openScreen(tester);

      expect(find.textContaining('est illisible'), findsOneWidget);

      device.statusError = null;
      await waitForNextStatus(tester);

      expect(find.textContaining('est illisible'), findsNothing);
      expect(find.text('Mode réglage'), findsOneWidget);
    });

    testWidgets('signale la perte de connexion et cesse de relire', (
      tester,
    ) async {
      await openScreen(tester);

      device.connectionLost = true;
      await waitForNextStatus(tester);

      expect(find.text('Connexion perdue'), findsOneWidget);
      expect(find.textContaining('mode réglage'), findsWidgets);
      expect(find.text('Revenir à la recherche'), findsOneWidget);
      expect(find.text("Envoyer les réglages à l'insigne"), findsNothing);
    });
  });

  group('réglages', () {
    testWidgets('envoie les réglages saisis', (tester) async {
      await openScreen(tester);
      await fillForm(tester);

      await sendConfig(tester);

      final config = device.configs.single;
      expect(config.ssid, 'MaBox');
      expect(config.password, 'motdepasse');
      expect(config.url, 'https://skald.example.org');
      expect(config.token, 'abc123');
      expect(find.textContaining('Réglages envoyés'), findsOneWidget);
    });

    testWidgets('affiche ensuite le résultat du test de connexion', (
      tester,
    ) async {
      await openScreen(tester);
      await fillForm(tester);

      await sendConfig(tester);
      expect(find.text('Test de connexion en cours…'), findsOneWidget);

      device.status = statusWith(link: 'wifi_fail');
      await waitForNextStatus(tester);
      expect(
        find.text('Wi-Fi injoignable ou mot de passe incorrect'),
        findsOneWidget,
      );
    });

    testWidgets("retire la barre finale de l'adresse et les espaces autour "
        'du jeton', (tester) async {
      await openScreen(tester);
      await fillForm(
        tester,
        url: ' https://skald.example.org/ ',
        token: ' abc123\n',
      );

      await sendConfig(tester);

      expect(device.configs.single.url, 'https://skald.example.org');
      expect(device.configs.single.token, 'abc123');
    });

    testWidgets('accepte un réseau Wi-Fi sans mot de passe', (tester) async {
      await openScreen(tester);
      await fillForm(tester, password: '');

      await sendConfig(tester);

      expect(device.configs.single.password, '');
    });

    testWidgets("n'envoie rien tant que des champs requis sont vides", (
      tester,
    ) async {
      await openScreen(tester);

      await sendConfig(tester);

      expect(device.configs, isEmpty);
      expect(
        find.text('Saisissez le nom de votre réseau Wi-Fi.'),
        findsOneWidget,
      );
      expect(
        find.textContaining("Saisissez l'adresse du serveur"),
        findsOneWidget,
      );
      expect(find.textContaining('Saisissez le jeton'), findsOneWidget);
    });

    testWidgets('place le curseur dans le premier champ en erreur', (
      tester,
    ) async {
      await openScreen(tester);
      await fillForm(tester, url: 'skald.example.org');

      await sendConfig(tester);

      expect(device.configs, isEmpty);
      expect(
        find.textContaining("L'adresse doit commencer par https://"),
        findsOneWidget,
      );
      final urlField = tester.widget<EditableText>(
        find.descendant(
          of: field('Adresse du serveur'),
          matching: find.byType(EditableText),
        ),
      );
      expect(urlField.focusNode.hasFocus, isTrue);
    });

    testWidgets('refuse des réglages de plus de 500 octets', (tester) async {
      await openScreen(tester);
      await fillForm(tester, token: 'x' * 500);

      await sendConfig(tester);

      expect(device.configs, isEmpty);
      expect(find.textContaining('500 au maximum'), findsOneWidget);
    });

    testWidgets("explique un échec d'appairage", (tester) async {
      device.writeConfigError = SkaldError.pairingFailed;
      await openScreen(tester);
      await fillForm(tester);

      await sendConfig(tester);

      expect(find.textContaining("demande d'appairage"), findsOneWidget);
      expect(find.textContaining('Réglages envoyés'), findsNothing);
    });

    testWidgets('le mot de passe est masqué, avec un bouton pour '
        "l'afficher", (tester) async {
      await openScreen(tester);
      EditableText passwordField() => tester.widget<EditableText>(
        find.descendant(
          of: field('Mot de passe du Wi-Fi'),
          matching: find.byType(EditableText),
        ),
      );

      expect(passwordField().obscureText, isTrue);

      await tapVisible(tester, find.byTooltip('Afficher le mot de passe'));
      expect(passwordField().obscureText, isFalse);

      await tapVisible(tester, find.byTooltip('Masquer le mot de passe'));
      expect(passwordField().obscureText, isTrue);
    });

    testWidgets("avertit quand l'adresse n'est pas en https", (tester) async {
      await openScreen(tester);

      await tester.enterText(
        field('Adresse du serveur'),
        'http://192.168.1.10',
      );
      await tester.pump();

      expect(find.textContaining('sans https'), findsOneWidget);
    });
  });

  group('synchronisation', () {
    testWidgets("prévient que l'insigne va se déconnecter", (tester) async {
      await openScreen(tester);

      expect(
        find.textContaining(
          "se déconnecte de l'application\u00A0: c'est normal",
        ),
        findsOneWidget,
      );
    });

    testWidgets('envoie sync puis explique la déconnexion', (tester) async {
      await openScreen(tester);

      await tapVisible(tester, find.text('Synchroniser maintenant'));
      await tester.pump();

      expect(device.commands.last, 'sync');
      expect(find.text('Synchronisation lancée'), findsOneWidget);
      expect(find.textContaining("c'est normal"), findsOneWidget);
      expect(find.text('Connexion perdue'), findsNothing);

      // La déconnexion attendue ne doit pas devenir une erreur ensuite.
      await waitForNextStatus(tester);
      expect(find.text('Synchronisation lancée'), findsOneWidget);
      expect(find.text('Connexion perdue'), findsNothing);
    });

    testWidgets("n'est pas proposée tant que l'insigne n'est pas configuré", (
      tester,
    ) async {
      device.status = statusWith(provisioned: false, link: 'unknown');
      await openScreen(tester);

      final button = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Synchroniser maintenant'),
          matching: find.bySubtype<FilledButton>(),
        ),
      );
      expect(button.enabled, isFalse);
      expect(
        find.textContaining('une fois les réglages enregistrés'),
        findsOneWidget,
      );
    });

    testWidgets("reste prudent si l'insigne se déconnecte avant de confirmer", (
      tester,
    ) async {
      await openScreen(tester);

      device.connectionLost = true;
      await tapVisible(tester, find.text('Synchroniser maintenant'));
      await tester.pump();

      expect(find.text('Insigne déconnecté'), findsOneWidget);
      expect(find.textContaining('a peut-être commencé'), findsOneWidget);
    });
  });

  group('réinitialisation', () {
    testWidgets("demande confirmation et n'envoie rien si on annule", (
      tester,
    ) async {
      await openScreen(tester);

      await tapVisible(tester, find.text('Réinitialiser les réglages'));
      await tester.pumpAndSettle();
      expect(find.text('Réinitialiser les réglages\u00A0?'), findsOneWidget);

      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();

      expect(device.commands, isNot(contains('reset')));
    });

    testWidgets('envoie reset après confirmation', (tester) async {
      await openScreen(tester);

      await tapVisible(tester, find.text('Réinitialiser les réglages'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Réinitialiser'));
      await tester.pumpAndSettle();

      expect(device.commands.last, 'reset');
      expect(find.textContaining('Réglages effacés'), findsOneWidget);
      expect(find.text('Insigne pas encore configuré'), findsOneWidget);
    });
  });

  group('accessibilité', () {
    for (final brightness in Brightness.values) {
      testWidgets('règles automatiques en thème ${brightness.name}', (
        tester,
      ) async {
        useTallScreen(tester);
        device.status = statusWith(link: 'wifi_fail');
        await openScreen(tester, brightness: brightness);

        await expectAccessible(tester);

        // Avec les erreurs de saisie et le message d'erreur affichés.
        device.writeConfigError = SkaldError.pairingFailed;
        await sendConfig(tester);
        await expectAccessible(tester);
        await fillForm(tester);
        await sendConfig(tester);
        await expectAccessible(tester);

        // Fenêtre de confirmation.
        await tapVisible(tester, find.text('Réinitialiser les réglages'));
        await tester.pumpAndSettle();
        await expectAccessible(tester);
      });

      testWidgets('écran de fin en thème ${brightness.name}', (tester) async {
        await openScreen(tester, brightness: brightness);
        await tapVisible(tester, find.text('Synchroniser maintenant'));

        await expectAccessible(tester);
      });
    }

    testWidgets('texte à 200 % sur petit écran : rien ne déborde ni ne se '
        'tronque', (tester) async {
      useSmallPhoneWithLargeText(tester);
      device.status = statusWith(link: 'wifi_fail', pending: 12);
      device.writeConfigError = SkaldError.pairingFailed;
      await openScreen(tester);

      // Erreurs de saisie affichées sous chaque champ.
      await sendConfig(tester);
      expectNoTruncatedText(tester);

      // Message d'erreur le plus long.
      await fillForm(tester, url: 'http://192.168.1.10:8000');
      await sendConfig(tester);
      expect(find.textContaining("demande d'appairage"), findsOneWidget);
      expectNoTruncatedText(tester);

      await tapVisible(tester, find.text('Réinitialiser les réglages'));
      await tester.pumpAndSettle();
      expectNoTruncatedText(tester);
    });

    testWidgets('chaque champ est nommé pour les lecteurs d\'écran', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openScreen(tester);

      for (final label in [
        'Nom du Wi-Fi',
        'Mot de passe du Wi-Fi',
        'Adresse du serveur',
        'Jeton',
      ]) {
        final editable = find.descendant(
          of: field(label),
          matching: find.byType(EditableText),
        );
        final node = tester.getSemantics(editable);
        expect(node.label, startsWith(label), reason: label);
        expect(node.flagsCollection.isTextField, isTrue, reason: label);
      }
      semantics.dispose();
    });

    testWidgets("le résultat du test et les messages sont annoncés aux "
        "lecteurs d'écran", (tester) async {
      final semantics = tester.ensureSemantics();
      await openScreen(tester);
      await fillForm(tester);
      await sendConfig(tester);

      expect(
        tester.getSemantics(find.text('Test de connexion en cours…')),
        isSemantics(label: 'Test de connexion en cours…', isLiveRegion: true),
      );
      expect(
        tester.getSemantics(find.textContaining('Réglages envoyés')),
        isSemantics(isLiveRegion: true),
      );

      // Un échec est annoncé avec son conseil, en une seule fois.
      device.status = statusWith(link: 'server_fail');
      await waitForNextStatus(tester);
      expect(
        tester.getSemantics(find.text('Serveur injoignable')),
        isSemantics(
          label:
              'Serveur injoignable\n'
              "Vérifiez l'adresse du serveur et assurez-vous qu'il est en "
              'ligne.',
          isLiveRegion: true,
        ),
      );
      semantics.dispose();
    });

    testWidgets('les titres de section sont des titres', (tester) async {
      final semantics = tester.ensureSemantics();
      await openScreen(tester);

      for (final title in [
        'État de Skald-A1B2',
        'Réglages',
        'Synchronisation',
        'Réinitialisation',
      ]) {
        expect(
          tester.getSemantics(find.text(title)),
          isSemantics(isHeader: true),
          reason: title,
        );
      }
      semantics.dispose();
    });
  });
}
