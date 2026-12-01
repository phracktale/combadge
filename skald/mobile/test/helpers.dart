/// Outils communs aux tests de widgets.
library;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skald/main.dart';

/// Place [home] dans une app identique à la vraie (thème, langue).
Widget testApp(Widget home, {Brightness brightness = Brightness.light}) {
  return MaterialApp(
    locale: const Locale('fr'),
    supportedLocales: const [Locale('fr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: skaldTheme(brightness),
    home: home,
  );
}

/// Simule un écran très haut : tout le contenu de la page est construit, donc
/// vérifié, sans avoir à faire défiler.
void useTallScreen(WidgetTester tester, {double width = 400}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 6000);
  addTearDown(tester.view.reset);
}

/// Simule un petit téléphone (320 dp de large) avec le texte système à 200 %.
void useSmallPhoneWithLargeText(WidgetTester tester) {
  useTallScreen(tester, width: 320);
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Vérifie qu'aucun texte n'est coupé par des points de suspension.
/// (Un débordement de mise en page fait déjà échouer le test tout seul.)
void expectNoTruncatedText(WidgetTester tester) {
  final paragraphs = tester.renderObjectList<RenderParagraph>(
    find.byType(RichText),
  );
  for (final paragraph in paragraphs) {
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: 'Texte tronqué : « ${paragraph.text.toPlainText()} »',
    );
  }
}

/// Vérifie les règles d'accessibilité contrôlables automatiquement : taille
/// des cibles tactiles (48 dp), libellés des éléments actionnables, contraste
/// des textes.
Future<void> expectAccessible(WidgetTester tester) async {
  final semantics = tester.ensureSemantics();
  // Laisse finir les transitions : une couleur en cours de fondu fausserait
  // la mesure du contraste.
  await tester.pumpAndSettle();
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  semantics.dispose();
}

/// Fait défiler jusqu'au widget puis appuie dessus.
Future<void> tapVisible(WidgetTester tester, FinderBase<Element> finder) async {
  // Laisse d'abord finir un éventuel défilement en cours (curseur de saisie).
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
}
