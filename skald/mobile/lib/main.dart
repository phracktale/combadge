import 'package:material_ui/material_ui.dart';

import 'ble_skald_device.dart';
import 'search_screen.dart';
import 'skald_device.dart';

void main() => runApp(SkaldApp(bluetooth: BleSkaldBluetooth()));

class SkaldApp extends StatelessWidget {
  const SkaldApp({super.key, required this.bluetooth});

  final SkaldBluetooth bluetooth;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Skald',
      // L'interface est en français : les libellés du système (bouton
      // « Retour », menu « Coller »…) doivent l'être aussi.
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: skaldTheme(Brightness.light),
      darkTheme: skaldTheme(Brightness.dark),
      home: SearchScreen(bluetooth: bluetooth),
    );
  }
}

/// Thème clair ou sombre, selon le réglage du téléphone.
///
/// Les couleurs viennent du jeu de couleurs Material 3, dont les paires
/// texte/fond respectent le contraste AA.
ThemeData skaldTheme(Brightness brightness) {
  // Hauteur minimale des boutons : la cible tactile recommandée.
  const minimumButtonSize = Size(64, 48);
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF1F5E7A),
      brightness: brightness,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: minimumButtonSize),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: minimumButtonSize),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: minimumButtonSize),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      // Les aides et les erreurs passent à la ligne au lieu d'être tronquées
      // (sans cette limite haute, Flutter les coupe à une seule ligne).
      helperMaxLines: 20,
      errorMaxLines: 20,
    ),
  );
}
