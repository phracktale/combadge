import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skald/main.dart';
import 'package:skald/skald_device.dart';

import 'fakes.dart';
import 'helpers.dart';

const _badge = FoundBadge(id: 'AA:BB:CC:DD:A1:B2', name: 'Skald-A1B2');

void main() {
  late FakeSkaldBluetooth bluetooth;

  setUp(() => bluetooth = FakeSkaldBluetooth());

  Future<void> startSearch(WidgetTester tester) async {
    await tester.pumpWidget(SkaldApp(bluetooth: bluetooth));
    await tester.tap(find.text('Rechercher mon insigne'));
    await tester.pump();
  }

  /// Laisse la recherche simulée (1 seconde) se terminer.
  Future<void> finishSearch(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  /// Choisit un insigne pendant la recherche : l'app arrête d'abord la
  /// recherche, puis se connecte.
  Future<void> chooseBadge(WidgetTester tester, String name) async {
    await tester.tap(find.text(name));
    await finishSearch(tester);
  }

  testWidgets("explique le mode réglage et n'utilise pas le Bluetooth avant "
      "qu'on le demande", (tester) async {
    await tester.pumpWidget(SkaldApp(bluetooth: bluetooth));

    expect(
      find.textContaining('appuyez dessus 4\u00A0secondes'),
      findsOneWidget,
    );
    expect(find.textContaining('pas encore configuré'), findsOneWidget);
    expect(bluetooth.scanCount, 0);
  });

  testWidgets('liste les insignes trouvés', (tester) async {
    bluetooth.badges = [
      _badge,
      const FoundBadge(id: 'AA:BB:CC:DD:C3:D4', name: 'Skald-C3D4'),
    ];
    await startSearch(tester);

    expect(find.textContaining('Recherche en cours'), findsOneWidget);
    expect(find.text('Skald-A1B2'), findsOneWidget);
    expect(find.text('Skald-C3D4'), findsOneWidget);

    await finishSearch(tester);

    expect(find.text('2 insignes trouvés'), findsOneWidget);
    expect(find.text('Relancer la recherche'), findsOneWidget);
  });

  testWidgets("dit quoi faire quand aucun insigne n'est trouvé", (
    tester,
  ) async {
    await startSearch(tester);
    await finishSearch(tester);

    expect(find.text('Aucun insigne trouvé'), findsOneWidget);
    expect(find.textContaining('relancez la recherche'), findsOneWidget);
  });

  testWidgets('signale le Bluetooth éteint, puis permet de relancer', (
    tester,
  ) async {
    bluetooth.scanError = SkaldError.bluetoothOff;
    await startSearch(tester);
    await tester.pump();

    expect(find.textContaining('Le Bluetooth est éteint'), findsOneWidget);

    bluetooth.scanError = null;
    bluetooth.badges = [_badge];
    await tester.tap(find.text('Relancer la recherche'));
    await tester.pump();

    expect(find.textContaining('Le Bluetooth est éteint'), findsNothing);
    expect(find.text('Skald-A1B2'), findsOneWidget);
    await finishSearch(tester);
  });

  testWidgets("explique comment accorder l'autorisation refusée", (
    tester,
  ) async {
    bluetooth.scanError = SkaldError.permissionDenied;
    await startSearch(tester);
    await tester.pump();

    expect(find.textContaining("n'est pas autorisé"), findsOneWidget);
    expect(find.textContaining('Appareils à proximité'), findsOneWidget);
  });

  testWidgets(
    'sur iPhone, renvoie vers les réglages iOS',
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      bluetooth.scanError = SkaldError.permissionDenied;
      await startSearch(tester);
      await tester.pump();

      expect(
        find.textContaining('Ouvrez Réglages, puis Skald'),
        findsOneWidget,
      );
    },
  );

  testWidgets("ouvre l'écran de l'insigne choisi", (tester) async {
    bluetooth.badges = [_badge];
    await startSearch(tester);

    await chooseBadge(tester, 'Skald-A1B2');

    expect(find.text('État de Skald-A1B2'), findsOneWidget);
    expect(find.text('Connexion réussie'), findsOneWidget);
  });

  testWidgets('explique un échec de connexion', (tester) async {
    bluetooth.badges = [_badge];
    bluetooth.connectError = SkaldError.connectionFailed;
    await startSearch(tester);

    await chooseBadge(tester, 'Skald-A1B2');

    expect(
      find.textContaining("Impossible de se connecter à l'insigne"),
      findsOneWidget,
    );
    expect(find.text('Relancer la recherche'), findsOneWidget);
  });

  testWidgets('parcours complet : recherche, synchronisation, retour', (
    tester,
  ) async {
    bluetooth.badges = [_badge];
    await startSearch(tester);
    await chooseBadge(tester, 'Skald-A1B2');

    await tapVisible(tester, find.text('Synchroniser maintenant'));
    await tester.pump();

    expect(bluetooth.device.commands.last, 'sync');
    expect(find.text('Synchronisation lancée'), findsOneWidget);

    await tester.tap(find.text('Revenir à la recherche'));
    await tester.pumpAndSettle();

    expect(find.text('Rechercher mon insigne'), findsOneWidget);
    expect(find.text('Skald-A1B2'), findsNothing);
    expect(bluetooth.device.disconnectCalled, isTrue);
  });

  for (final brightness in Brightness.values) {
    testWidgets('accessibilité en thème ${brightness.name}', (tester) async {
      useTallScreen(tester);
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      bluetooth.badges = [_badge];
      await startSearch(tester);
      await finishSearch(tester);

      await expectAccessible(tester);

      // Même vérification sur un message d'erreur.
      bluetooth.scanError = SkaldError.bluetoothOff;
      await tester.tap(find.text('Relancer la recherche'));
      await tester.pumpAndSettle();

      await expectAccessible(tester);
    });
  }

  testWidgets('texte à 200 % sur petit écran : rien ne déborde ni ne se '
      'tronque', (tester) async {
    useSmallPhoneWithLargeText(tester);
    bluetooth.badges = [_badge];
    await startSearch(tester);
    await finishSearch(tester);

    expectNoTruncatedText(tester);

    bluetooth.scanError = SkaldError.permissionDenied;
    await tester.tap(find.text('Relancer la recherche'));
    await tester.pumpAndSettle();

    expectNoTruncatedText(tester);
  });

  testWidgets("l'avancement de la recherche est annoncé aux lecteurs d'écran", (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await startSearch(tester);
    await finishSearch(tester);

    expect(
      tester.getSemantics(find.text('Aucun insigne trouvé')),
      isSemantics(isLiveRegion: true),
    );
    semantics.dispose();
  });
}
